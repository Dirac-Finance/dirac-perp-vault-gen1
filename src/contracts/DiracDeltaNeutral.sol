// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC4626Upgradeable.sol";
import {Controller} from "../controls/Controller.sol";
import {IHyperliquidBridge} from "../interfaces/IHyperliquid.sol";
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
import {IMorpho, MarketParams} from "../interfaces/IMorpho.sol";
import {Data} from "../data/Data.sol";
import {Events} from "../events/Events.sol";
import {DolomiteLib} from "../libraries/DolomiteLib.sol";
import {DolomiteOpsLib} from "../libraries/DolomiteOpsLib.sol";
import {MorphoLib} from "../libraries/MorphoLib.sol";
import {MorphoOpsLib} from "../libraries/MorphoOpsLib.sol";
import {SwapLib} from "../libraries/SwapLib.sol";
import {DiracConstants} from "../libraries/DiracConstants.sol";

contract DiracDeltaNeutral is Controller, ERC4626Upgradeable {
    using SafeERC20 for IERC20;

    /// @notice Hyperliquid bridge contract address
    address public hyperliquidBridge;

    /// @notice Total assets currently deposited in Hyperliquid
    uint256 public totalAssetsInHyperliquid;

    /// @notice Accumulated Hyperliquid losses (deposited - withdrawn)
    uint256 public accumulatedHyperliquidPerte;

    /// @notice Whitelisted trader addresses for Dolomite zap operations
    mapping(address => bool) public allowedTraders;

    /// @dev Reserved storage gap for future upgrades
    uint256[46] private __gap_v1;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializes the vault with the specified configuration.
     * @param config The vault configuration struct (config.orderlyVault is used as the Hyperliquid bridge address)
     */
    function initialize(
        Data.VaultConfig calldata config
    ) external initializer {
        if (config.assetDeposit == address(0)) {
            revert Events.ZeroAddress();
        }
        if (config.orderlyVault == address(0)) {
            revert Events.ZeroAddress();
        }

        __ERC20_init(config.name, config.symbol);
        __ERC4626_init(IERC20(config.assetDeposit));
        __Controller_init(config);

        hyperliquidBridge = config.orderlyVault;

        if (config.lendingProtocol == Data.LendingProtocol.DOLOMITE) {
            _setOperators();
        }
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
        if (_receiver == address(0)) revert Events.ZeroAddress();
        _addDeposit(_receiver, _assets);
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
        _addDeposit(_receiver, assets);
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
        _removeDeposit(_owner, _assets);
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
        _removeDeposit(_owner, assets);
        super.redeem(_shares, _receiver, _owner);
    }

    /**
     * @notice Returns the total amount of assets held by the vault and deployed to lending.
     * @return The total assets in deposit asset decimals.
     */
    function totalAssets() public view override returns (uint256) {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            return MorphoLib.computeTotalAssets(
                morpho, _buildMarketParams(), super.totalAssets(), totalAssetsInHyperliquid
            );
        }
        return DolomiteLib.computeTotalAssetsAny(
            dolomiteMargin, isolationMarketId, collateralMarketId,
            borrowMarketId, pricingMarketId, MAIN_ACCOUNT, BORROW_ACCOUNT,
            super.totalAssets(), totalAssetsInHyperliquid, isIsolationMode
        );
    }

    ////////////////////////////////////////////////////////////////////////////
    //////////////////////////// SWAP FUNCTIONS ////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function swap(
        address tokenIn,
        uint256 amountIn,
        address tokenOut,
        uint256 minAmountOut,
        address router,
        bytes calldata data
    ) external nonReentrant onlyRole(OPERATOR_ROLE) {
        if (!_isAllowedSwapToken(tokenIn) || !_isAllowedSwapToken(tokenOut)) {
            revert Events.SwapTokenNotAllowed();
        }
        SwapLib.executeSwap(tokenIn, amountIn, tokenOut, minAmountOut, router, data);
        _recordPosition(Data.OperationType.SWAP, amountIn);
    }

    ////////////////////////////////////////////////////////////////////////////
    ////////////////////// HYPERLIQUID FUNCTIONS ////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /**
     * @notice Transfer USDC to operator for Hyperliquid bridging
     * @dev The HL bridge requires EIP-2612 permit signatures which smart contracts
     *      cannot produce. The operator EOA receives the USDC, bridges it to HL via
     *      permit, and trades on behalf of the vault. Funds are returned via
     *      withdrawFromHyperliquid() after closing positions.
     * @param _amount Amount of USDC to transfer (6 decimals)
     * @param _destination The operator address that will bridge to Hyperliquid
     */
    function depositToHyperliquid(
        uint64 _amount,
        address _destination
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        if (_amount == 0) revert Events.ZeroAmount();
        if (_destination == address(0)) revert Events.ZeroAddress();
        totalAssetsInHyperliquid += _amount;
        IERC20(assetDeposit).safeTransfer(_destination, _amount);
        _recordPosition(Data.OperationType.DEPOSIT_ORDERLY, _amount);
    }

    /**
     * @notice Account for assets withdrawn from Hyperliquid (withdrawals are processed by Hyperliquid validators)
     * @param _amountReceived The amount of USDC received from Hyperliquid
     */
    function withdrawFromHyperliquid(
        uint256 _amountReceived
    ) external nonReentrant onlyRole(OPERATOR_ROLE) whenNotPaused {
        if (totalAssetsInHyperliquid > _amountReceived) {
            accumulatedHyperliquidPerte += totalAssetsInHyperliquid - _amountReceived;
        }
        totalAssetsInHyperliquid = 0;
        _recordPosition(Data.OperationType.WITHDRAW_ORDERLY, _amountReceived);
    }

    /**
     * @notice Update the tracked Hyperliquid balance (operator-only)
     * @param _amount New balance amount
     */
    function setTotalAssetsInHyperliquid(uint256 _amount) external onlyRole(OPERATOR_ROLE) {
        uint256 oldAmount = totalAssetsInHyperliquid;
        totalAssetsInHyperliquid = _amount;
        emit Events.OrderlyAssetsUpdated(oldAmount, _amount);
    }

    ////////////////////////////////////////////////////////////////////////////
    ////////////////////// UNIFIED LENDING FUNCTIONS ////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /**
     * @notice Internal function to authorize Dolomite routers
     */
    function _setOperators() internal {
        DolomiteOpsLib.setOperators(_buildDolomiteContext(), genericTraderRouter, isIsolationMode);
    }

    /**
     * @notice Supply collateral to the lending protocol
     * @param _amount Amount of collateral to supply
     */
    function supplyCollateral(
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

        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            MorphoOpsLib.supplyCollateral(_buildMorphoContext(), _amount);
        } else {
            DolomiteOpsLib.supplyCollateralDolomite(_buildDolomiteContext(), collateralAsset, _amount, isIsolationMode);
        }

        totalCollateralDeposited += _amount;

        emit Events.CollateralSupplied(_amount);
        _recordPosition(Data.OperationType.SUPPLY_COLLATERAL, _amount);
    }

    /**
     * @notice Borrow asset from lending protocol against collateral
     * @param _borrowAmount Amount to borrow
     */
    function borrow(
        uint256 _borrowAmount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (_borrowAmount == 0) revert Events.ZeroAmount();

        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            (uint256 assetsBorrowed,) = MorphoOpsLib.borrow(_buildMorphoContext(), _borrowAmount);
            totalAssetBorrowed += assetsBorrowed;
        } else {
            if (isIsolationMode) {
                _borrowIsolate(_borrowAmount);
            } else {
                _borrowNonIsolate(_borrowAmount);
            }
            totalAssetBorrowed += _borrowAmount;
        }

        emit Events.AssetBorrowed(_borrowAmount);
        _recordPosition(Data.OperationType.BORROW_ASSET, _borrowAmount);
    }

    /**
     * @notice Repay debt to lending protocol
     * @param _amount Amount to repay (0 = auto-calculate with buffer)
     */
    function repayDebt(
        uint256 _amount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            (uint256 assetsRepaid,) = MorphoOpsLib.repay(_buildMorphoContext(), _amount);
            totalAssetBorrowed = 0;
            _recordPosition(Data.OperationType.REPAY_DEBT, assetsRepaid);
        } else {
            if (isIsolationMode) {
                _repayIsolate(_amount);
            } else {
                _repayNonIsolate(_amount);
            }
        }
    }

    /**
     * @notice Withdraw collateral from lending protocol
     * @param _amount Amount to withdraw (0 = withdraw all)
     */
    function withdrawCollateral(
        uint256 _amount
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            uint256 withdrawAmount = MorphoOpsLib.withdrawCollateral(_buildMorphoContext(), _amount);
            totalCollateralDeposited = _amount == 0 ? 0 : totalCollateralDeposited - withdrawAmount;
        } else {
            if (isIsolationMode) {
                (, int256 actualDebt) = getDebtAccountBalanceFromDolomite();
                if (actualDebt < 0) revert Events.DebtExists();
                _withdrawCollateralIsolate(_amount);
            } else {
                _withdrawCollateralNonIsolate(_amount);
            }
        }

        _recordPosition(Data.OperationType.WITHDRAW_COLLATERAL, _amount);
    }

    ////////////////////////////////////////////////////////////////////////////
    ///////////////////// REPAY DEBT WITH COLLATERAL ///////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /**
     * @notice Repay debt by swapping collateral — routes automatically based on vault config
     * @param minAmountOut Minimum output amount (slippage protection)
     * @param data Encoded swap data:
     *   - MORPHO: abi.encode(address swapRouter, bytes swapData)
     *   - DOLOMITE + OOGA_BOOGA: abi.encode(uint256 expectedAmountOut, bytes pathDefinition)
     *   - DOLOMITE + ODOS: raw odosOrderData bytes
     */
    function repayDebtWithCollateral(
        uint256 minAmountOut,
        bytes calldata data
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            uint256 collateralUsed = MorphoLib.executeRepayDebtWithCollateralFromData(
                morpho, _buildMarketParams(), minAmountOut, data
            );
            totalAssetBorrowed = 0;
            totalCollateralDeposited = 0;
            _recordPosition(Data.OperationType.REPAY_DEBT_WITH_COLLATERAL, collateralUsed);
        } else {
            int256 collateralBalance;
            if (isIsolationMode) {
                (collateralBalance, ) = getDebtAccountBalanceFromDolomite();
            } else {
                (collateralBalance, ) = getMainAccountBalanceFromDolomite();
            }

            uint256 zapAmount = DolomiteLib.executeRepayDebtWithCollateralUnified(
                DolomiteLib.RepayWithCollateralUnifiedParams({
                    genericTraderRouter: genericTraderRouter,
                    borrowPositionRouter: borrowPositionRouter,
                    depositWithdrawalRouter: depositWithdrawalRouter,
                    dolomiteMargin: dolomiteMargin,
                    unwrapperTrader: unwrapperTrader,
                    oogaAdapter: oogaAdapter,
                    oogaExecutor: oogaExecutor,
                    odosTrader: odosTrader,
                    inputToken: address(collateralAsset),
                    outputToken: address(borrowAsset),
                    dolomiteIsolationProxy: dolomiteIsolationProxy,
                    isolationMarketId: isolationMarketId,
                    pricingMarketId: pricingMarketId,
                    collateralMarketId: collateralMarketId,
                    borrowMarketId: borrowMarketId,
                    borrowAccount: BORROW_ACCOUNT,
                    mainAccount: MAIN_ACCOUNT,
                    minAmountOut: minAmountOut,
                    isIsolationMode: isIsolationMode,
                    swapRouter: dolomiteSwapRouter
                }),
                collateralBalance,
                data
            );

            _finishRepayDebtWithCollateral(zapAmount);
        }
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

    function setHyperliquidBridge(address _bridge) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_bridge == address(0)) revert Events.ZeroAddress();
        hyperliquidBridge = _bridge;
    }

    function setDolomiteAddresses(
        address _unwrapperTrader,
        address _oogaAdapter,
        address _oogaExecutor,
        address _odosTrader,
        address _isolationProxy
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        unwrapperTrader = _unwrapperTrader;
        oogaAdapter = _oogaAdapter;
        oogaExecutor = _oogaExecutor;
        odosTrader = _odosTrader;
        if (_isolationProxy != address(0)) dolomiteIsolationProxy = _isolationProxy;
    }

    function setMorphoParams(
        address _morpho,
        address _oracle,
        address _irm,
        uint256 _lltv
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_morpho != address(0)) morpho = IMorpho(_morpho);
        if (_oracle != address(0)) morphoOracle = _oracle;
        if (_irm != address(0)) morphoIrm = _irm;
        morphoLltv = _lltv;
    }

    /**
     * @notice Withdraw native ETH from the vault
     * @param _to The address to send the ETH to
     * @param _amount The amount to withdraw (0 = withdraw all)
     */
    function withdrawETH(address payable _to, uint256 _amount) external onlyRole(DEFAULT_ADMIN_ROLE) nonReentrant {
        if (_to == address(0)) revert Events.ZeroAddress();
        uint256 amount = _amount == 0 ? address(this).balance : _amount;
        if (amount == 0) revert Events.ZeroAmount();
        (bool success, ) = _to.call{value: amount}("");
        if (!success) revert Events.TransferFailed();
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

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// VIEW FUNCTIONS /////////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /**
     * @notice Get balances for BORROW_ACCOUNT (Dolomite only)
     */
    function getDebtAccountBalanceFromDolomite()
        internal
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
     * @notice Get balances for MAIN_ACCOUNT (Dolomite only)
     */
    function getMainAccountBalanceFromDolomite()
        internal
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
     * @notice Get position from lending protocol
     * @param main For Dolomite: true = main account, false = debt account. Ignored for Morpho.
     * @return collateral Collateral balance
     * @return borrowed Borrow balance
     */
    function getPosition(bool main)
        external
        view
        returns (uint256 collateral, uint256 borrowed)
    {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            return MorphoLib.getPosition(morpho, _buildMarketParams());
        }
        (int256 col, int256 borrow) = main
            ? getMainAccountBalanceFromDolomite()
            : getDebtAccountBalanceFromDolomite();
        collateral = col > 0 ? uint256(col) : 0;
        borrowed = borrow < 0 ? uint256(-borrow) : 0;
    }

    /**
     * @notice Leverage ratio normalized to USD values
     * @return Leverage (1e18 scale, 1e18 = 1x)
     */
    function getLeverageRatio() external view returns (uint256) {
        if (lendingProtocol == Data.LendingProtocol.MORPHO) {
            return MorphoLib.computeLeverageRatio(
                _buildMarketParams(),
                totalCollateralDeposited,
                totalAssetBorrowed
            );
        }
        return DolomiteLib.computeLeverageRatio(
            dolomiteMargin, pricingMarketId, totalCollateralDeposited, totalAssetBorrowed
        );
    }

    receive() external payable {
        totalReceived += msg.value;
    }

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// INTERNAL HELPERS ///////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function _addDeposit(address user, uint256 amount) internal {
        if (amount == 0) revert Events.ZeroAmount();
        if (userDeposits[user] == 0) totalUsers++;
        userDeposits[user] += amount;
        totalTVL += amount;
    }

    function _removeDeposit(address user, uint256 amount) internal {
        if (amount == 0) revert Events.ZeroAmount();
        if (userDeposits[user] > amount) {
            userDeposits[user] -= amount;
        } else {
            delete userDeposits[user];
            if (totalUsers > 0) totalUsers--;
        }
        totalTVL = amount > totalTVL ? 0 : totalTVL - amount;
    }

    function _finishRepayDebtWithCollateral(uint256 zapAmount) internal {
        totalAssetBorrowed = 0;
        totalCollateralDeposited = 0;
        emit Events.DebtRepaidWithCollateralAsset(borrowAsset.balanceOf(address(this)));
        _recordPosition(Data.OperationType.REPAY_DEBT_WITH_COLLATERAL, zapAmount);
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
}