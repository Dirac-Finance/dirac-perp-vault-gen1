// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC4626Upgradeable.sol";
import {Controller} from "../controls/Controller.sol";
import {IVault, VaultTypes} from "../interfaces/IOrderly.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {
    IDolomiteMargin,
    IDolomiteIsolationModeToken,
    IDepositWithdrawalRouter,
    AccountBalanceLib,
    IBorrowPositionRouter,
    IsolationModeUpgradeableProxy,
    IGenericTraderProxyV2,
    IGenericTraderBase,
    IOogaBoogaRouter
} from "../interfaces/IDolomite.sol";
import {Data} from "../data/Data.sol";
import {IKXRouter} from "../interfaces/IKXRouter.sol";
import {Events} from "../events/Events.sol";
import {DolomiteLib} from "../libraries/DolomiteLib.sol";
import {DolomiteOpsLib} from "../libraries/DolomiteOpsLib.sol";
import {SwapLib} from "../libraries/SwapLib.sol";
import {DiracConstants} from "../libraries/DiracConstants.sol";

 /// @custom:oz-upgrades-from  DiracHoneyPotV1
contract DiracUp is Controller, ERC4626Upgradeable {
    using SafeERC20 for IERC20;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(
        Data.VaultConfig calldata config
    ) external initializer {
        if (config.assetDeposit == address(0)) {
            revert Events.ZeroAddress();
        }

        __ERC20_init(config.name, config.symbol);
        __ERC4626_init(IERC20(config.assetDeposit));
        __Controller_init(config);

        _setOperators();
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////////// ERC4626 OVERRIDES /////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function deposit(
        uint256 _assets,
        address _receiver
    )
        public
        override
        whenTradeClosed
        whenNotPaused
        nonReentrant
        returns (uint256 shares)
    {
        if (_assets == 0) {
            revert Events.ZeroAmount();
        }
        if (_receiver == address(0)) {
            revert Events.ZeroAddress();
        }

        if (userDeposits[_receiver] == 0) {
            totalUsers++;
        }
        userDeposits[_receiver] += _assets;
        totalTVL = totalTVL + _assets;
        shares = super.deposit(_assets, _receiver);
    }

    function mint(
        uint256 _shares,
        address _receiver
    )
        public
        override
        whenTradeClosed
        whenNotPaused
        nonReentrant
        returns (uint256 assets)
    {
        assets = previewMint(_shares);
        if (assets == 0) {
            revert Events.ZeroAmount();
        }

        if (userDeposits[_receiver] == 0) {
            totalUsers++;
        }
        userDeposits[_receiver] += assets;
        totalTVL += assets;

        super.mint(_shares, _receiver);
    }

    function withdraw(
        uint256 _assets,
        address _receiver,
        address _owner
    )
        public
        override
        whenTradeClosed
        whenNotPaused
        nonReentrant
        returns (uint256 shares)
    {
        if (_assets == 0) {
            revert Events.ZeroAmount();
        }

        if (userDeposits[_owner] > _assets) {
            userDeposits[_owner] -= _assets;
        } else {
            delete userDeposits[_owner];
            if (totalUsers > 0) {
                totalUsers--;
            }
        }
        totalTVL = _assets > totalTVL ? 0 : totalTVL - _assets;
        shares = super.withdraw(_assets, _receiver, _owner);
    }

    function redeem(
        uint256 _shares,
        address _receiver,
        address _owner
    )
        public
        override
        whenTradeClosed
        whenNotPaused
        nonReentrant
        returns (uint256 assets)
    {
        assets = previewRedeem(_shares);

        if (assets == 0) {
            revert Events.ZeroAmount();
        }

        if (userDeposits[_owner] > assets) {
            userDeposits[_owner] -= assets;
        } else {
            delete userDeposits[_owner];
            if (totalUsers > 0) {
                totalUsers--;
            }
        }
        totalTVL = assets > totalTVL ? 0 : totalTVL - assets;

        super.redeem(_shares, _receiver, _owner);
    }

    function totalAssets() public view override returns (uint256) {
        if (isIsolationMode) {
            return DolomiteLib.computeTotalAssets(
                dolomiteMargin,
                isolationMarketId,
                pricingMarketId,
                borrowMarketId,
                MAIN_ACCOUNT,
                BORROW_ACCOUNT,
                super.totalAssets(),
                totalAssetsInOrderly
            );
        } else {
            return DolomiteLib.computeTotalAssetsNonIsolate(
                dolomiteMargin,
                collateralMarketId,
                borrowMarketId,
                pricingMarketId,
                MAIN_ACCOUNT,
                super.totalAssets(),
                totalAssetsInOrderly
            );
        }
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////////// SWAP FUNCTIONS ////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function swapKodiak(
        address tokenIn,
        bool wrapIn,
        uint256 amountIn,
        address tokenOut,
        bool unwrapOut,
        uint256 minAmountOut,
        IKXRouter.SwapData calldata swapDatas,
        IKXRouter.FeeData calldata feeDatas
    ) external nonReentrant onlyRole(OPERATOR_ROLE) {
        if (!_isAllowedSwapToken(tokenIn) || !_isAllowedSwapToken(tokenOut)) {
            revert Events.SwapTokenNotAllowed();
        }
        SwapLib.executeSwap(
            kxRouter,
            tokenIn,
            wrapIn,
            amountIn,
            tokenOut,
            unwrapOut,
            minAmountOut,
            swapDatas,
            feeDatas
        );
        _recordPosition(Data.OperationType.SWAP, amountIn);
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////// ORDERLY FUNCTIONS /////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function delegateSigner(
        VaultTypes.VaultDelegate calldata data
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        IVault(address(ivault)).delegateSigner(data);
        emit Events.DelegateSignerSet(data.brokerHash, data.delegateSigner);
    }

    function depositToOrderly(
        VaultTypes.VaultDepositFE calldata data,
        uint256 fee
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        totalAssetsInOrderly += data.tokenAmount;
        IERC20(assetDeposit).safeIncreaseAllowance(ivault, data.tokenAmount);
        IVault(ivault).deposit{value: fee}(data);
        _recordPosition(Data.OperationType.DEPOSIT_ORDERLY, data.tokenAmount);
        IERC20(assetDeposit).safeIncreaseAllowance(ivault, 0);
    }

    function withdrawFromOrderly(
        uint256 _amountReceived
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        if (totalAssetsInOrderly > _amountReceived) {
            accumulatedOrderlyPerte += totalAssetsInOrderly - _amountReceived;
        }
        totalAssetsInOrderly = 0;
        _recordPosition(Data.OperationType.WITHDRAW_ORDERLY, _amountReceived);
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////// DOLOMITE FUNCTIONS ////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function _setOperators() internal {
        DolomiteOpsLib.setOperators(_buildDolomiteContext(), genericTraderRouter, isIsolationMode);
    }

    function supplyCollateralToDolomite(
        uint256 _amount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (_amount == 0) revert Events.ZeroAmount();

        uint256 contractBalance = collateralAsset.balanceOf(address(this));
        if (_amount > contractBalance) revert Events.InsufficientBalance();

        collateralAsset.safeIncreaseAllowance(address(depositWithdrawalRouter), _amount);

        if (isIsolationMode) {
            depositWithdrawalRouter.depositWei(
                isolationMarketId,
                MAIN_ACCOUNT,
                isolationMarketId,
                _amount,
                IDepositWithdrawalRouter.EventFlag.None
            );
        } else {
            depositWithdrawalRouter.depositWei(
                0,
                MAIN_ACCOUNT,
                collateralMarketId,
                _amount,
                IDepositWithdrawalRouter.EventFlag.None
            );
        }

        totalCollateralDeposited += _amount;

        emit Events.CollateralSupplied(_amount);
        _recordPosition(Data.OperationType.SUPPLY_COLLATERAL, _amount);
    }

    function borrowAssetFromDolomite(
        uint256 _borrowAmount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (_borrowAmount == 0) revert Events.ZeroAmount();

        if (isIsolationMode) {
            _borrowIsolate(_borrowAmount);
        } else {
            _borrowNonIsolate(_borrowAmount);
        }

        totalAssetBorrowed += _borrowAmount;

        emit Events.AssetBorrowed(_borrowAmount);
        _recordPosition(Data.OperationType.BORROW_ASSET, _borrowAmount);
    }

    function repayDebtToDolomite(
        uint256 _amount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (isIsolationMode) {
            _repayIsolate(_amount);
        } else {
            _repayNonIsolate(_amount);
        }
    }

    function repayDebtWithCollateral(
        uint256 minAmountOut,
        uint256 expectedAmountOut,
        bytes calldata pathDefinition
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (!isIsolationMode) revert Events.IsolationModeRequired();
        (int256 collateralBalance, ) = getDebtAccountBalanceFromDolomite();

        uint256 zapAmount = DolomiteLib.executeRepayDebtWithCollateral(
            DolomiteLib.RepayWithCollateralParams({
                genericTraderRouter: genericTraderRouter,
                borrowPositionRouter: borrowPositionRouter,
                depositWithdrawalRouter: depositWithdrawalRouter,
                dolomiteMargin: dolomiteMargin,
                unwrapperTrader: unwrapperTrader,
                oogaAdapter: oogaAdapter,
                oogaExecutor: oogaExecutor,
                inputToken: address(collateralAsset),
                outputToken: address(borrowAsset),
                dolomiteIsolationProxy: dolomiteIsolationProxy,
                dibgtMarketId: isolationMarketId,
                ibgtMarketId: pricingMarketId,
                usdcMarketId: borrowMarketId,
                borrowAccount: BORROW_ACCOUNT,
                mainAccount: MAIN_ACCOUNT,
                minAmountOut: minAmountOut,
                expectedAmountOut: expectedAmountOut
            }),
            collateralBalance,
            pathDefinition
        );

        _finishRepayDebtWithCollateral(zapAmount);
    }

    function repayDebtWithCollateralOdos(
        uint256 minAmountOut,
        bytes calldata odosOrderData
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (!isIsolationMode) revert Events.IsolationModeRequired();
        (int256 collateralBalance, ) = getDebtAccountBalanceFromDolomite();

        uint256 zapAmount = DolomiteLib.executeRepayDebtWithCollateralOdos(
            DolomiteLib.RepayWithCollateralOdosParams({
                genericTraderRouter: genericTraderRouter,
                borrowPositionRouter: borrowPositionRouter,
                depositWithdrawalRouter: depositWithdrawalRouter,
                dolomiteMargin: dolomiteMargin,
                unwrapperTrader: unwrapperTrader,
                odosTrader: odosTrader,
                dolomiteIsolationProxy: dolomiteIsolationProxy,
                dibgtMarketId: isolationMarketId,
                ibgtMarketId: pricingMarketId,
                usdcMarketId: borrowMarketId,
                borrowAccount: BORROW_ACCOUNT,
                mainAccount: MAIN_ACCOUNT,
                minAmountOut: minAmountOut
            }),
            collateralBalance,
            odosOrderData
        );

        _finishRepayDebtWithCollateral(zapAmount);
    }

    function withdrawCollateralFromDolomite(
        uint256 _amount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (isIsolationMode) {
            (, int256 actualDebt) = getDebtAccountBalanceFromDolomite();
            if (actualDebt < 0) revert Events.DebtExists();
            _withdrawCollateralIsolate(_amount);
        } else {
            _withdrawCollateralNonIsolate(_amount);
        }

        _recordPosition(Data.OperationType.WITHDRAW_COLLATERAL, _amount);
    }

    function claimRewardsFromDolomite()
        external
        onlyRole(OPERATOR_ROLE)
        whenNotPaused
        nonReentrant
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
    {
        if (dolomiteIsolationProxy == address(0)) revert Events.ZeroAddress();
        IsolationModeUpgradeableProxy(dolomiteIsolationProxy).getReward();
        emit Events.ClaimedRewards();
    }

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// SETTERS FUNCTIONS //////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function setDolomiteIsolationProxy(address _proxy) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_proxy == address(0)) revert Events.ZeroAddress();
        dolomiteIsolationProxy = _proxy;
    }

    function setOdosTrader(address _trader) external onlyRole(DEFAULT_ADMIN_ROLE) {
        odosTrader = _trader;
    }

    function fixCorruptedStorage() external onlyRole(DEFAULT_ADMIN_ROLE) {
        collateralAsset = IERC20(0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b); // iBGT
        borrowAsset = IERC20(0x549943e04f40284185054145c6E4e9568C1D3241);     // USDC
        assetDeposit = IERC20(0x549943e04f40284185054145c6E4e9568C1D3241);     // USDC
        ivault = 0x816f722424B49Cf1275cc86DA9840Fbd5a6167e9;
        dolomiteIsolationProxy = 0xF61F9Bb180FD22f328C2e00772F7f73873d6B672;
        totalCollateralDeposited = 0;
        totalAssetBorrowed = 0;
        totalAssetsInOrderly = 0;
        isBorrowPositionOpen = false;
        interestBufferBps = 500;
        accumulatedOrderlyPerte = 0;
        totalReceived = 0;
        currentTradeCycleId = 0;
        _tradeCycles[0].status = Data.TradeCycleStatus.INIT;
    }

    function withdrawETH(address payable _to, uint256 _amount) external onlyRole(DEFAULT_ADMIN_ROLE) nonReentrant {
        if (_to == address(0)) revert Events.ZeroAddress();
        uint256 amount = _amount == 0 ? address(this).balance : _amount;
        if (amount == 0) revert Events.ZeroAmount();
        (bool success, ) = _to.call{value: amount}("");
        if (!success) revert Events.TransferFailed();
    }

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// VIEW FUNCTIONS /////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function getDebtAccountBalanceFromDolomite()
        public
        view
        returns (int256 collateralBalance, int256 borrowBalance)
    {
        return DolomiteLib.getAccountBalances(
            dolomiteMargin,
            isolationMarketId,
            BORROW_ACCOUNT,
            isolationMarketId,
            borrowMarketId
        );
    }

    function getMainAccountBalanceFromDolomite()
        public
        view
        returns (int256 collateralBalance, int256 borrowBalance)
    {
        if (isIsolationMode) {
            return DolomiteLib.getAccountBalances(
                dolomiteMargin,
                isolationMarketId,
                MAIN_ACCOUNT,
                isolationMarketId,
                borrowMarketId
            );
        } else {
            return DolomiteLib.getAccountBalancesNonIsolate(
                dolomiteMargin,
                MAIN_ACCOUNT,
                collateralMarketId,
                borrowMarketId
            );
        }
    }

    function getDolomitePosition()
        external
        view
        returns (uint256 collateral, uint256 borrowed)
    {
        return (totalCollateralDeposited, totalAssetBorrowed);
    }

    function getContractBalances()
        external
        view
        returns (uint256, uint256, uint256)
    {
        return (
            collateralAsset.balanceOf(address(this)),
            borrowAsset.balanceOf(address(this)),
            IERC20(asset()).balanceOf(address(this))
        );
    }

    function getLeverageRatio() external view returns (uint256) {
        return DolomiteLib.computeLeverageRatio(
            dolomiteMargin, pricingMarketId, totalCollateralDeposited, totalAssetBorrowed
        );
    }

    receive() external payable {
        totalReceived += msg.value;
    }

    fallback() external payable {
        totalReceived += msg.value;
    }

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// INTERNAL HELPERS ///////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function _buildDolomiteContext() private view returns (DolomiteOpsLib.DolomiteContext memory) {
        return DolomiteOpsLib.DolomiteContext({
            borrowPositionRouter: borrowPositionRouter,
            depositWithdrawalRouter: depositWithdrawalRouter,
            dolomiteMargin: dolomiteMargin,
            borrowAsset: borrowAsset,
            dolomiteIsolationProxy: dolomiteIsolationProxy,
            isolationMarketId: isolationMarketId,
            borrowMarketId: borrowMarketId,
            collateralMarketId: collateralMarketId,
            mainAccount: MAIN_ACCOUNT,
            borrowAccount: BORROW_ACCOUNT,
            interestBufferBps: interestBufferBps,
            totalCollateralDeposited: totalCollateralDeposited,
            isBorrowPositionOpen: isBorrowPositionOpen
        });
    }

    function _borrowIsolate(uint256 _borrowAmount) internal {
        isBorrowPositionOpen = DolomiteOpsLib.borrowIsolate(_buildDolomiteContext(), _borrowAmount);
    }

    function _borrowNonIsolate(uint256 _borrowAmount) internal {
        DolomiteOpsLib.borrowNonIsolate(_buildDolomiteContext(), _borrowAmount);
    }

    function _repayIsolate(uint256 _amount) internal {
        (uint256 repayAmount, uint256 newCollateral) = DolomiteOpsLib.repayIsolate(_buildDolomiteContext(), _amount);
        totalAssetBorrowed = 0;
        isBorrowPositionOpen = false;
        totalCollateralDeposited = newCollateral;
        _recordPosition(Data.OperationType.REPAY_DEBT, repayAmount);
    }

    function _repayNonIsolate(uint256 _amount) internal {
        uint256 repayAmount = DolomiteOpsLib.repayNonIsolate(_buildDolomiteContext(), _amount);
        totalAssetBorrowed = 0;
        _recordPosition(Data.OperationType.REPAY_DEBT, repayAmount);
    }

    function _withdrawCollateralIsolate(uint256 _amount) internal {
        (, uint256 newCollateral) = DolomiteOpsLib.withdrawCollateralIsolate(_buildDolomiteContext(), _amount);
        totalCollateralDeposited = newCollateral;
    }

    function _withdrawCollateralNonIsolate(uint256 _amount) internal {
        (, uint256 newCollateral) = DolomiteOpsLib.withdrawCollateralNonIsolate(_buildDolomiteContext(), _amount);
        totalCollateralDeposited = newCollateral;
    }

    function _finishRepayDebtWithCollateral(uint256 zapAmount) internal {
        totalAssetBorrowed = 0;
        totalCollateralDeposited = 0;
        emit Events.DebtRepaidWithCollateralAsset(borrowAsset.balanceOf(address(this)));
        _recordPosition(Data.OperationType.REPAY_DEBT_WITH_COLLATERAL, zapAmount);
    }

    function _isTradeClosed() internal view returns (bool) {
        Data.TradeCycleStatus status = _tradeCycles[currentTradeCycleId].status;
        return status == Data.TradeCycleStatus.INIT || status == Data.TradeCycleStatus.CLOSED;
    }

    function _isAllowedSwapToken(address token) internal view returns (bool) {
        return token == address(assetDeposit) ||
               token == address(collateralAsset) ||
               token == address(borrowAsset) ||
               (address(rewardToken) != address(0) && token == address(rewardToken));
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////////// ADMIN SETTERS /////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function setAllowedTrader(address _trader, bool _allowed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_trader == address(0)) revert Events.ZeroAddress();
        allowedTraders[_trader] = _allowed;
    }

    function rescueToken(address _token, address _to) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_to == address(0)) revert Events.ZeroAddress();
        uint256 balance = IERC20(_token).balanceOf(address(this));
        if (balance == 0) revert Events.ZeroAmount();
        IERC20(_token).safeTransfer(_to, balance);
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////////// STORAGE ///////////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /// @notice Whitelisted trader addresses for Dolomite zap operations
    mapping(address => bool) public allowedTraders;

    /// @dev Reserved storage gap for future DiracHoneyPotV1 upgrades
    uint256[49] private __gap_v1;
}
