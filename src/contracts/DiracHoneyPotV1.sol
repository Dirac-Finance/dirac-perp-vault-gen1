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

contract DiracHoneyPotV1 is Controller, ERC4626Upgradeable {
    using SafeERC20 for IERC20;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializes the vault with the specified configuration.
     * @param config The vault configuration struct
     */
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

    /**
     * @notice Deposits assets and mints corresponding shares.
     * @param _assets The amount of assets to deposit.
     * @param _receiver The address receiving the minted shares.
     * @return shares The number of shares minted.
     */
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

    /**
     * @notice Mints shares corresponding to the specified amount of assets.
     * @param _shares The number of shares to mint.
     * @param _receiver The address receiving the minted shares.
     * @return assets The amount of assets corresponding to the minted shares.
     */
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

    /**
     * @notice Withdraws assets by burning shares.
     * @param _assets The amount of assets to withdraw.
     * @param _receiver The address receiving the withdrawn assets.
     * @param _owner The owner of the shares being burned.
     * @return shares The number of shares burned.
     */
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

    /**
     * @notice Redeems shares for assets.
     * @param _shares The number of shares to redeem.
     * @param _receiver The address receiving the redeemed assets.
     * @param _owner The owner of the shares being redeemed.
     * @return assets The amount of assets received.
     */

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

    /**
     * @notice Returns the total amount of assets held by the vault and deployed to Dolomite.
     * @return The total assets in USDC (6 decimals).
     */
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

    /**
     * @notice Executes a token swap using the KXRouter.
     * @param tokenIn The address of the input token.
     * @param wrapIn Whether to wrap the input token.
     * @param amountIn The amount of the input token to swap.
     * @param tokenOut The address of the output token.
     * @param unwrapOut Whether to unwrap the output token.
     * @param minAmountOut The minimum acceptable amount of the output token.
     * @param swapDatas The swap data containing router address and encoded swap instructions.
     * @param feeDatas The fee data including fee quote, surplus fee, referral code, and referral fee.
     */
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

    /**
     * @notice Delegates signer for Orderly
     * @param data The data for the delegate signer
     */
    function delegateSigner(
        VaultTypes.VaultDelegate calldata data
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        IVault(address(ivault)).delegateSigner(data);
        emit Events.DelegateSignerSet(data.brokerHash, data.delegateSigner);
    }

    /**
     * @notice Deposits to Orderly/HoneyPot for perpetuals
     * @param data The data for the deposit
     * @param fee The fee for the deposit
     */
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

    /**
     * @notice Accounting update when funds are withdrawn from Orderly
     * @param _amountReceived The actual amount received back from Orderly
     */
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

    /**
     * @notice Internal function to authorize Dolomite routers
     */
    function _setOperators() internal {
        DolomiteOpsLib.setOperators(_buildDolomiteContext(), genericTraderRouter, isIsolationMode);
    }

    /**
     * @notice Supply collateral to Dolomite
     * @dev Routes to isolate or non-isolate logic based on isIsolationMode config
     * @param _amount Amount of collateral to supply
     */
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

    /**
     * @notice Borrow asset from Dolomite against collateral
     * @dev Isolate: BorrowPositionRouter flow. Non-isolate: operate() direct withdraw.
     * @param _borrowAmount Amount to borrow
     */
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

    /**
     * @notice Repay debt to Dolomite
     * @dev Isolate: repay + close borrow position + withdraw collateral. Non-isolate: depositWei to repay.
     * @param _amount Amount to repay (0 = auto-calculate with buffer)
     */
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

    /**
     * @notice Withdraw collateral from Dolomite
     * @dev Requires all debt to be repaid first
     * @param _amount Amount to withdraw (0 = withdraw all)
     */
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

    /**
     * @notice Repay debt by swapping collateral via GenericTrader + OogaBooga (isolate mode only)
     */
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

    /**
     * @notice Repay debt by swapping collateral via GenericTrader + Odos (isolate mode only)
     */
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

    /**
     * @notice Claims rewards from the underlying staking protocol (isolate mode only)
     */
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
    //////////////////////// INTERNAL DOLOMITE LOGIC ////////////////////////////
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

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// SETTERS FUNCTIONS //////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function setUnwrapperTrader(address _trader) external onlyRole(DEFAULT_ADMIN_ROLE) {
        unwrapperTrader = _trader;
    }

    function setOogaAdapter(address _adapter) external onlyRole(DEFAULT_ADMIN_ROLE) {
        oogaAdapter = _adapter;
    }

    function setOogaExecutor(address _executor) external onlyRole(DEFAULT_ADMIN_ROLE) {
        oogaExecutor = _executor;
    }

    function setOdosTrader(address _trader) external onlyRole(DEFAULT_ADMIN_ROLE) {
        odosTrader = _trader;
    }

    function setDolomiteIsolationProxy(address _proxy) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_proxy == address(0)) revert Events.ZeroAddress();
        dolomiteIsolationProxy = _proxy;
    }

    /**
     * @notice Withdraw native ETH/BERA from the vault
     * @param _to The address to send the ETH/BERA to
     * @param _amount The amount to withdraw (0 = withdraw all)
     */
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

    /**
     * @notice Get balances for BORROW_ACCOUNT
     * @return collateralBalance iBGT collateral (positive) or debt (negative)
     * @return borrowBalance USDC balance (positive) or debt (negative)
     */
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

    /**
     * @notice Get balances for MAIN_ACCOUNT (account 0)
     * @return collateralBalance iBGT balance (positive) or debt (negative)
     * @return borrowBalance USDC balance (positive) or debt (negative)
     */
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

    /**
     * @notice Dolomite position
     * @return collateral Total iBGT in Dolomite
     * @return borrowed Total USDC debt
     */
    function getDolomitePosition()
        external
        view
        returns (uint256 collateral, uint256 borrowed)
    {
        return (totalCollateralDeposited, totalAssetBorrowed);
    }

    /**
     * @notice Contract token balances
     * @return iBGT balance
     * @return USDC balance
     * @return Deposit asset balance
     */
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

    /**
     * @notice Leverage ratio normalized to USD values
     * @return Leverage (1e18 scale, 1e18 = 1x)
     */
    function getLeverageRatio() external view returns (uint256) {
        return DolomiteLib.computeLeverageRatio(
            dolomiteMargin, pricingMarketId, totalCollateralDeposited, totalAssetBorrowed
        );
    }

    /**
     * @notice Receives ETH from the caller
     */
    receive() external payable {
        totalReceived += msg.value;
    }

    fallback() external payable {
        totalReceived += msg.value;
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

   

    function maxDeposit(address) public view override returns (uint256) {
        return _isTradeClosed() && !paused() ? type(uint256).max : 0;
    }

    function maxMint(address) public view override returns (uint256) {
        return _isTradeClosed() && !paused() ? type(uint256).max : 0;
    }

    function maxWithdraw(address owner) public view override returns (uint256) {
        return _isTradeClosed() && !paused() ? super.maxWithdraw(owner) : 0;
    }

    function maxRedeem(address owner) public view override returns (uint256) {
        return _isTradeClosed() && !paused() ? super.maxRedeem(owner) : 0;
    }

  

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
  

    /// @notice Whitelisted trader addresses for Dolomite zap operations
    mapping(address => bool) public allowedTraders;

    /// @dev Reserved storage gap for future DiracHoneyPotV1 upgrades
    uint256[49] private __gap_v1;
}
