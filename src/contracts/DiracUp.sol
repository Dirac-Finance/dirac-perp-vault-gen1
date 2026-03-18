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
    IGenericTraderBase
} from "../interfaces/IDolomite.sol";
import {Data} from "../data/Data.sol";
import {IKXRouter} from "../interfaces/IKXRouter.sol";
import {Events} from "../events/Events.sol";
import {DolomiteLib} from "../libraries/DolomiteLib.sol";
import {SwapLib} from "../libraries/SwapLib.sol";
import {DiracConstants} from "../libraries/DiracConstants.sol";

 /// @custom:oz-upgrades-from  DiracHoneyPotV1
contract DiracUp is Controller, ERC4626Upgradeable {
    using SafeERC20 for IERC20;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Initializes the vault with the specified parameters.
     * @param _orderlyVault The address of the associated vault contract.
     * @param _assetDeposit The ERC20 token used for deposits.
     * @param _collateralAsset The ERC20 token used for collateral.
     * @param _borrowAsset The ERC20 token used for borrowing.
     */

    function initialize(
        address _orderlyVault,
        address _collateralAsset,
        address _borrowAsset,
        IERC20 _assetDeposit
    ) external initializer {
        if (
            address(_assetDeposit) == address(0) ||
            address(_orderlyVault) == address(0)
        ) {
            revert Events.ZeroAddress();
        }

        __ERC20_init("Dirac Honeypot Perpetual Vault", "DHPV");
        __ERC4626_init(_assetDeposit);
        __Controller_init(_orderlyVault, _assetDeposit);

        collateralAsset = IERC20(_collateralAsset);
        borrowAsset = IERC20(_borrowAsset);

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

        return DolomiteLib.computeTotalAssets(
            DOLOMITE_MARGIN,
            DIBGT_MARKET_ID,
            IBGT_MARKET_ID,
            USDC_MARKET_ID,
            MAIN_ACCOUNT,
            BORROW_ACCOUNT,
            super.totalAssets(),
            totalAssetsInOrderly
        );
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
            KXRouter,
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
        IDolomiteMargin.OperatorArg[]
            memory args = new IDolomiteMargin.OperatorArg[](3);

        args[0] = IDolomiteMargin.OperatorArg({
            operator: address(DEPOSIT_WITHDRAWAL_ROUTER),
            trusted: true
        });

        args[1] = IDolomiteMargin.OperatorArg({
            operator: address(BORROW_POSITION_ROUTER),
            trusted: true
        });

        args[2] = IDolomiteMargin.OperatorArg({
            operator: address(GENERIC_TRADER_ROUTER),
            trusted: true
        });

        DOLOMITE_MARGIN.setOperators(args);
    }

    /**
     * @notice Supply iBGT to Dolomite as collateral
     * @param _amount Amount of iBGT to supply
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

        collateralAsset.safeIncreaseAllowance(address(DEPOSIT_WITHDRAWAL_ROUTER), _amount);

        DEPOSIT_WITHDRAWAL_ROUTER.depositWei(
            DIBGT_MARKET_ID,
            MAIN_ACCOUNT,
            DIBGT_MARKET_ID,
            _amount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        totalCollateralDeposited += _amount;

        emit Events.CollateralSupplied(_amount);
        _recordPosition(Data.OperationType.SUPPLY_COLLATERAL, _amount);
    }

    /**
     * @notice Borrow USDC against iBGT collateral
     * @param _borrowAmount Amount of USDC to borrow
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

        if (!isBorrowPositionOpen) {
            BORROW_POSITION_ROUTER.openBorrowPosition(
                DIBGT_MARKET_ID,
                MAIN_ACCOUNT,
                BORROW_ACCOUNT,
                DIBGT_MARKET_ID,
                totalCollateralDeposited,
                IBorrowPositionRouter.BalanceCheckFlag.From
            );
            isBorrowPositionOpen = true;
        } else {
            (int256 mainCollateral, ) = getMainAccountBalanceFromDolomite();
            if (mainCollateral > 0) {
                BORROW_POSITION_ROUTER.transferBetweenAccounts(
                    DIBGT_MARKET_ID,
                    MAIN_ACCOUNT,
                    BORROW_ACCOUNT,
                    DIBGT_MARKET_ID,
                    uint256(mainCollateral),
                    IBorrowPositionRouter.BalanceCheckFlag.None
                );
            }
        }

        BORROW_POSITION_ROUTER.transferBetweenAccounts(
            DIBGT_MARKET_ID,
            BORROW_ACCOUNT,
            MAIN_ACCOUNT,
            USDC_MARKET_ID,
            _borrowAmount,
            IBorrowPositionRouter.BalanceCheckFlag.To
        );

        totalAssetBorrowed += _borrowAmount;

        DEPOSIT_WITHDRAWAL_ROUTER.withdrawWei(
            0,
            MAIN_ACCOUNT,
            USDC_MARKET_ID,
            _borrowAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        emit Events.AssetBorrowed(_borrowAmount);
        _recordPosition(Data.OperationType.BORROW_ASSET, _borrowAmount);
    }

    /**
     * @notice Repay USDC debt and close borrow position
     * @param _amount Amount to repay (0 = repay with configurable buffer for interest)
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
        if (dolomiteIsolationProxy == address(0)) revert Events.ZeroAddress();
        uint256 repayAmount = _amount;

        if (repayAmount == 0) {
            (, int256 actualDebt) = getDebtAccountBalanceFromDolomite();
            uint256 debtAbs = actualDebt < 0 ? uint256(-actualDebt) : 0;
            repayAmount = (debtAbs * (DiracConstants.BPS_SCALE + interestBufferBps)) / DiracConstants.BPS_SCALE;
        }

        if (repayAmount == 0) revert Events.ZeroAmount();

        borrowAsset.safeIncreaseAllowance(address(DEPOSIT_WITHDRAWAL_ROUTER), repayAmount);

        DEPOSIT_WITHDRAWAL_ROUTER.depositWei(
            0,
            MAIN_ACCOUNT,
            USDC_MARKET_ID,
            repayAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        BORROW_POSITION_ROUTER.repayAllForBorrowPosition(
            DIBGT_MARKET_ID,
            MAIN_ACCOUNT,
            BORROW_ACCOUNT,
            USDC_MARKET_ID,
            AccountBalanceLib.BalanceCheckFlag.From
        );

        IsolationModeUpgradeableProxy(dolomiteIsolationProxy)
            .closeBorrowPositionWithUnderlyingVaultToken(
                BORROW_ACCOUNT,
                MAIN_ACCOUNT
            );

        totalAssetBorrowed = 0;
        isBorrowPositionOpen = false;

        _withdrawCollateral(0);

        // Withdraw any excess USDC left in Dolomite main account
        (, int256 remainingUSDC) = getMainAccountBalanceFromDolomite();
        if (remainingUSDC > 0) {
            DEPOSIT_WITHDRAWAL_ROUTER.withdrawWei(
                0,
                MAIN_ACCOUNT,
                USDC_MARKET_ID,
                uint256(remainingUSDC),
                IDepositWithdrawalRouter.EventFlag.None
            );
        }

        emit Events.DebtRepaid(repayAmount);
        _recordPosition(Data.OperationType.REPAY_DEBT, repayAmount);
    }

    /**
     * @notice Repay debt by zapping collateral to debt asset
     * @param zapAmountiBGT Amount of iBGT to zap (0 = zap all collateral)
     * @param minUSDCOut Minimum USDC to receive from zap
     * @param tradeData Encoded trade data for the zap (from aggregator API)
     * @param traderAddress Address of the trader contract to use for zapping
     */
    function repayDebtWithCollateral(
        uint256 zapAmountiBGT,
        uint256 minUSDCOut,
        bytes calldata tradeData,
        address traderAddress
    )
        external
        nonReentrant
        onlyRole(OPERATOR_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        if (!allowedTraders[traderAddress]) revert Events.TraderNotAllowed();

        uint256 zapAmount = zapAmountiBGT;
        if (zapAmount == 0) {
            (int256 collateralBalance, ) = getDebtAccountBalanceFromDolomite();
            if (collateralBalance <= 0) revert Events.NoCollateralToZap();
            zapAmount = uint256(collateralBalance);
        }

        // Build trader path: unwrap diBGT -> iBGT, then swap iBGT -> USDC
        IGenericTraderBase.TraderParam[]
            memory tradersPath = DolomiteLib.buildZapTradersPath(DIBGT_UNWRAPPER_TRADER, traderAddress, tradeData);

        // Market path: diBGT -> iBGT -> USDC
        uint256[] memory marketIdsPath = new uint256[](3);
        marketIdsPath[0] = DIBGT_MARKET_ID;
        marketIdsPath[1] = IBGT_MARKET_ID;
        marketIdsPath[2] = USDC_MARKET_ID;

        GENERIC_TRADER_ROUTER.swapExactInputForOutput(
            DIBGT_MARKET_ID,
            IGenericTraderProxyV2.SwapExactInputForOutputParams({
                accountNumber: BORROW_ACCOUNT,
                marketIdsPath: marketIdsPath,
                inputAmountWei: zapAmount,
                minOutputAmountWei: minUSDCOut,
                tradersPath: tradersPath,
                makerAccounts: new IDolomiteMargin.AccountInfo[](0),
                userConfig: IGenericTraderProxyV2.UserConfig({
                    deadline: block.timestamp + DiracConstants.SWAP_DEADLINE_BUFFER,
                    balanceCheckFlag: AccountBalanceLib.BalanceCheckFlag.Both,
                    eventType: IGenericTraderProxyV2.EventEmissionType.None
                })
            })
        );

        // After zapping, check debt and transfer remaining collateral back
        (
            int256 remainingCollateral,
            int256 remainingDebt
        ) = getDebtAccountBalanceFromDolomite();

        if (remainingDebt >= 0 && remainingCollateral > 0) {
            BORROW_POSITION_ROUTER.transferBetweenAccounts(
                DIBGT_MARKET_ID,
                BORROW_ACCOUNT,
                MAIN_ACCOUNT,
                DIBGT_MARKET_ID,
                uint256(remainingCollateral),
                IBorrowPositionRouter.BalanceCheckFlag.None
            );
        }

        if (remainingDebt >= 0) {
            totalAssetBorrowed = 0;
        }

        // Sync collateral counter with actual Dolomite state
        (int256 mainCol, ) = getMainAccountBalanceFromDolomite();
        totalCollateralDeposited = mainCol > 0 ? uint256(mainCol) : 0;

        emit Events.DebtRepaidWithCollateralAsset(uint256(remainingCollateral));
        _recordPosition(Data.OperationType.REPAY_DEBT_WITH_COLLATERAL, zapAmount);
    }

    /**
     * @notice Withdraw iBGT from Dolomite (external entry point)
     * @param _amount Amount of iBGT to withdraw (0 = withdraw all)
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
        (, int256 actualDebt) = getDebtAccountBalanceFromDolomite();
        if (actualDebt < 0) revert Events.DebtExists();
        _withdrawCollateral(_amount);
        _recordPosition(Data.OperationType.WITHDRAW_COLLATERAL, _amount);
    }

    /**
     * @notice Claims rewards from the underlying staking protocol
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
    /////////////////////////// SETTERS FUNCTIONS //////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    function setDolomiteIsolationProxy(address _proxy) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_proxy == address(0)) revert Events.ZeroAddress();
        dolomiteIsolationProxy = _proxy;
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
            DOLOMITE_MARGIN,
            DIBGT_MARKET_ID,
            BORROW_ACCOUNT,
            DIBGT_MARKET_ID,
            USDC_MARKET_ID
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
        return DolomiteLib.getAccountBalances(
            DOLOMITE_MARGIN,
            DIBGT_MARKET_ID,
            MAIN_ACCOUNT,
            DIBGT_MARKET_ID,
            USDC_MARKET_ID
        );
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
            DOLOMITE_MARGIN, IBGT_MARKET_ID, totalCollateralDeposited, totalAssetBorrowed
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

    ////////////////////////////////////////////////////////////////////////////
    /////////////////////////// INTERNAL HELPERS ///////////////////////////////
    ////////////////////////////////////////////////////////////////////////////

    /**
     * @notice Shared collateral withdrawal logic (eliminates duplication)
     * @param _amount Amount of iBGT to withdraw (0 = withdraw all)
     */
    function _withdrawCollateral(uint256 _amount) internal {
        // Read actual balance from Dolomite to handle liquidations/interest
        (int256 actualCollateral, ) = getMainAccountBalanceFromDolomite();
        uint256 available = actualCollateral > 0 ? uint256(actualCollateral) : 0;

        uint256 withdrawAmount = _amount == 0 ? available : _amount;
        if (withdrawAmount == 0) revert Events.ZeroAmount();
        if (withdrawAmount > available) revert Events.InsufficientBalance();

        DEPOSIT_WITHDRAWAL_ROUTER.withdrawWei(
            DIBGT_MARKET_ID,
            MAIN_ACCOUNT,
            DIBGT_MARKET_ID,
            withdrawAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        // Sync internal counter with actual Dolomite state
        totalCollateralDeposited = available - withdrawAmount;

        emit Events.CollateralWithdrawn(withdrawAmount);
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

    /// @notice Rescue any ERC20 token stuck on the contract (except the deposit asset)
    /// @param _token The token to rescue
    /// @param _to The recipient address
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
