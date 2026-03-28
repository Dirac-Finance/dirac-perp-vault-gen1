
// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {
    IDolomiteMargin,
    IDolomiteIsolationModeToken,
    IGenericTraderBase,
    IGenericTraderProxyV2,
    IGenericTraderRouter,
    IOogaBoogaRouter,
    AccountBalanceLib,
    IBorrowPositionRouter,
    IDepositWithdrawalRouter
} from "../interfaces/IDolomite.sol";
import {DiracConstants} from "./DiracConstants.sol";
import {Events} from "../events/Events.sol";
import {Data} from "../data/Data.sol";

/// @title DolomiteLib
/// @notice Shared helpers for Dolomite balance queries and Wei conversions
library DolomiteLib {
    /// @notice Resolves the Dolomite vault owner for this contract's isolation mode position
    /// @param dolomiteMargin The Dolomite margin contract
    /// @param dibgtMarketId The diBGT market ID
    /// @return owner The resolved vault owner address
    function getDolomiteOwner(
        IDolomiteMargin dolomiteMargin,
        uint256 dibgtMarketId
    ) internal view returns (address owner) {
        owner = IDolomiteIsolationModeToken(
            dolomiteMargin.getMarketTokenAddress(dibgtMarketId)
        ).getVaultByAccount(address(this));
        if (owner == address(0)) owner = address(this);
    }

    /// @notice Converts a Dolomite Wei struct to a signed int256
    /// @param w The Wei struct from Dolomite
    /// @return Signed balance (positive = asset, negative = debt)
    function weiToSignedInt(
        IDolomiteMargin.Wei memory w
    ) internal pure returns (int256) {
        return w.sign ? int256(w.value) : -int256(w.value);
    }

    /// @notice Queries the balance of a specific market in a specific account
    /// @param dolomiteMargin The Dolomite margin contract
    /// @param owner The account owner
    /// @param accountNumber The account number
    /// @param marketId The market ID to query
    /// @return Signed balance
    function getAccountBalance(
        IDolomiteMargin dolomiteMargin,
        address owner,
        uint256 accountNumber,
        uint256 marketId
    ) internal view returns (int256) {
        IDolomiteMargin.Wei memory w = dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: owner, number: accountNumber}),
            marketId
        );
        return weiToSignedInt(w);
    }

    /// @notice Computes total vault assets including Dolomite positions
    /// @dev Public so it's deployed in the library (DELEGATECALL) and reduces main contract size
    function computeTotalAssets(
        IDolomiteMargin dolomiteMargin,
        uint256 dibgtMarketId,
        uint256 ibgtMarketId,
        uint256 usdcMarketId,
        uint256 mainAccount,
        uint256 borrowAccount,
        uint256 vaultBalance,
        uint256 totalAssetsInOrderly
    ) public view returns (uint256) {
        uint256 fallbackValue = vaultBalance + totalAssetsInOrderly;

        // Resolve Dolomite vault owner
        address dolomiteOwner;
        try dolomiteMargin.getMarketTokenAddress(dibgtMarketId) returns (address tokenAddr) {
            try IDolomiteIsolationModeToken(tokenAddr).getVaultByAccount(address(this)) returns (address o) {
                dolomiteOwner = o == address(0) ? address(this) : o;
            } catch {
                return fallbackValue;
            }
        } catch {
            return fallbackValue;
        }

        // Main account collateral
        int256 mainCollateral;
        try dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: dolomiteOwner, number: mainAccount}),
            dibgtMarketId
        ) returns (IDolomiteMargin.Wei memory w) {
            mainCollateral = weiToSignedInt(w);
        } catch {
            return fallbackValue;
        }

        // Borrow account collateral and debt
        int256 borrowCollateral;
        int256 borrowDebt;
        try dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: dolomiteOwner, number: borrowAccount}),
            dibgtMarketId
        ) returns (IDolomiteMargin.Wei memory w) {
            borrowCollateral = weiToSignedInt(w);
        } catch {
            return fallbackValue;
        }

        try dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: dolomiteOwner, number: borrowAccount}),
            usdcMarketId
        ) returns (IDolomiteMargin.Wei memory w) {
            borrowDebt = weiToSignedInt(w);
        } catch {
            return fallbackValue;
        }

        // Total collateral across both accounts
        int256 totalCollateral = mainCollateral + borrowCollateral;
        if (totalCollateral <= 0) {
            return fallbackValue;
        }

        // Get iBGT price from Dolomite
        uint256 ibgtPrice;
        try dolomiteMargin.getMarketPrice(ibgtMarketId) returns (IDolomiteMargin.MonetaryPrice memory p) {
            ibgtPrice = p.value;
        } catch {
            return fallbackValue;
        }

        // Convert iBGT collateral to USDC equivalent:
        // amount (1e18) * price (1e18) / 1e30 = result in 1e6 (USDC decimals)
        uint256 collateralValueUSDC = (uint256(totalCollateral) * ibgtPrice) / 1e30;

        // Net asset value
        uint256 gross = vaultBalance + collateralValueUSDC + totalAssetsInOrderly;

        // Subtract actual debt (borrowDebt is negative when debt exists)
        uint256 debt = borrowDebt < 0 ? uint256(-borrowDebt) : 0;

        if (debt >= gross) return 0;
        return gross - debt;
    }

    /// @notice Queries both collateral and borrow balances for a given account
    /// @param dolomiteMargin The Dolomite margin contract
    /// @param dibgtMarketId The diBGT market ID (for owner resolution)
    /// @param accountNumber The account number to query
    /// @param collateralMarketId The collateral market ID
    /// @param borrowMarketId The borrow market ID
    /// @return collateralBalance Signed collateral balance
    /// @return borrowBalance Signed borrow balance
    function getAccountBalances(
        IDolomiteMargin dolomiteMargin,
        uint256 dibgtMarketId,
        uint256 accountNumber,
        uint256 collateralMarketId,
        uint256 borrowMarketId
    ) internal view returns (int256 collateralBalance, int256 borrowBalance) {
        address owner = getDolomiteOwner(dolomiteMargin, dibgtMarketId);

        collateralBalance = getAccountBalance(
            dolomiteMargin,
            owner,
            accountNumber,
            collateralMarketId
        );

        borrowBalance = getAccountBalance(
            dolomiteMargin,
            owner,
            accountNumber,
            borrowMarketId
        );
    }

    /// @notice Queries both collateral and borrow balances for non-isolate mode
    /// @dev Uses address(this) directly as owner (no isolation mode vault resolution)
    function getAccountBalancesNonIsolate(
        IDolomiteMargin dolomiteMargin,
        uint256 accountNumber,
        uint256 collateralMarketId,
        uint256 borrowMarketId
    ) internal view returns (int256 collateralBalance, int256 borrowBalance) {
        collateralBalance = getAccountBalance(
            dolomiteMargin,
            address(this),
            accountNumber,
            collateralMarketId
        );

        borrowBalance = getAccountBalance(
            dolomiteMargin,
            address(this),
            accountNumber,
            borrowMarketId
        );
    }

    /// @notice Computes total vault assets for non-isolate mode
    /// @dev Simplified version: owner = address(this), single account (MAIN=0), no isolation mode resolution
    function computeTotalAssetsNonIsolate(
        IDolomiteMargin dolomiteMargin,
        uint256 collateralMarketId,
        uint256 borrowMarketId,
        uint256 pricingMarketId,
        uint256 mainAccount,
        uint256 vaultBalance,
        uint256 totalAssetsInOrderly
    ) public view returns (uint256) {
        uint256 fallbackValue = vaultBalance + totalAssetsInOrderly;

        // Collateral in main account
        int256 mainCollateral;
        try dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: address(this), number: mainAccount}),
            collateralMarketId
        ) returns (IDolomiteMargin.Wei memory w) {
            mainCollateral = weiToSignedInt(w);
        } catch {
            return fallbackValue;
        }

        // Debt in main account
        int256 borrowDebt;
        try dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({owner: address(this), number: mainAccount}),
            borrowMarketId
        ) returns (IDolomiteMargin.Wei memory w) {
            borrowDebt = weiToSignedInt(w);
        } catch {
            return fallbackValue;
        }

        if (mainCollateral <= 0) {
            return fallbackValue;
        }

        // Get collateral price from Dolomite
        uint256 collateralPrice;
        try dolomiteMargin.getMarketPrice(pricingMarketId) returns (IDolomiteMargin.MonetaryPrice memory p) {
            collateralPrice = p.value;
        } catch {
            return fallbackValue;
        }

        // Convert collateral to USDC equivalent
        uint256 collateralValueUSDC = (uint256(mainCollateral) * collateralPrice) / 1e30;

        uint256 gross = vaultBalance + collateralValueUSDC + totalAssetsInOrderly;
        uint256 debt = borrowDebt < 0 ? uint256(-borrowDebt) : 0;

        if (debt >= gross) return 0;
        return gross - debt;
    }

    /// @notice Unified total-assets computation: routes to isolation or non-isolation
    function computeTotalAssetsAny(
        IDolomiteMargin dolomiteMargin,
        uint256 isolationMarketId,
        uint256 collateralMarketId,
        uint256 borrowMarketId,
        uint256 pricingMarketId,
        uint256 mainAccount,
        uint256 borrowAccount,
        uint256 vaultBalance,
        uint256 totalAssetsInOrderly,
        bool isIsolationMode
    ) public view returns (uint256) {
        if (isIsolationMode) {
            return computeTotalAssets(
                dolomiteMargin, isolationMarketId, pricingMarketId, borrowMarketId,
                mainAccount, borrowAccount, vaultBalance, totalAssetsInOrderly
            );
        }
        return computeTotalAssetsNonIsolate(
            dolomiteMargin, collateralMarketId, borrowMarketId, pricingMarketId,
            mainAccount, vaultBalance, totalAssetsInOrderly
        );
    }

    /// @notice Computes leverage ratio normalized to USD values
    function computeLeverageRatio(
        IDolomiteMargin dolomiteMargin,
        uint256 ibgtMarketId,
        uint256 totalCollateralDeposited,
        uint256 totalAssetBorrowed
    ) public view returns (uint256) {
        if (totalCollateralDeposited == 0) return 1e18;
        uint256 ibgtPrice = dolomiteMargin.getMarketPrice(ibgtMarketId).value;
        uint256 collateralValueUSDC = (totalCollateralDeposited * ibgtPrice) / 1e30;
        if (collateralValueUSDC == 0) return 1e18;
        return ((collateralValueUSDC + totalAssetBorrowed) * 1e18) / collateralValueUSDC;
    }

    /// @notice Builds the 2-step trader path for collateral zap via OogaBooga (diBGT -> iBGT -> USDC)
    /// @dev Public to deploy in library bytecode and reduce main contract size
    function buildOogaBoogaZapTradersPath(
        address unwrapperTrader,
        address oogaAdapter,
        address oogaExecutor,
        address inputToken,
        uint256 inputAmount,
        address outputToken,
        uint256 expectedAmountOut,
        uint256 minAmountOut,
        bytes memory pathDefinition
    ) public pure returns (IGenericTraderBase.TraderParam[] memory tradersPath) {
        tradersPath = new IGenericTraderBase.TraderParam[](2);

        tradersPath[0] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.IsolationModeUnwrapper,
            makerAccountIndex: 0,
            trader: unwrapperTrader,
            tradeData: bytes("")
        });

        IOogaBoogaRouter.swapTokenInfo memory tokenInfo = IOogaBoogaRouter.swapTokenInfo({
            inputToken: inputToken,
            inputAmount: inputAmount,
            outputToken: outputToken,
            outputQuote: expectedAmountOut,
            outputMin: minAmountOut,
            outputReceiver: oogaAdapter
        });

        tradersPath[1] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.ExternalLiquidity,
            makerAccountIndex: 0,
            trader: oogaAdapter,
            tradeData: abi.encode(tokenInfo, pathDefinition, oogaExecutor, 2)
        });
    }

    struct RepayWithCollateralParams {
        IGenericTraderRouter genericTraderRouter;
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address unwrapperTrader;
        address oogaAdapter;
        address oogaExecutor;
        address inputToken;
        address outputToken;
        address dolomiteIsolationProxy;
        uint256 dibgtMarketId;
        uint256 ibgtMarketId;
        uint256 usdcMarketId;
        uint256 borrowAccount;
        uint256 mainAccount;
        uint256 minAmountOut;
        uint256 expectedAmountOut;
    }

    /// @notice Full repay-debt-with-collateral flow: zap collateral + withdraw surplus USDC
    function executeRepayDebtWithCollateral(
        RepayWithCollateralParams memory p,
        int256 collateralBalance,
        bytes memory pathDefinition
    ) public returns (uint256 zapAmount) {
        if (collateralBalance <= 0) revert Events.NoCollateralToZap();
        zapAmount = uint256(collateralBalance);

        executeCollateralZap(
            CollateralZapParams({
                genericTraderRouter: p.genericTraderRouter,
                unwrapperTrader: p.unwrapperTrader,
                oogaAdapter: p.oogaAdapter,
                oogaExecutor: p.oogaExecutor,
                inputToken: p.inputToken,
                outputToken: p.outputToken,
                zapAmount: zapAmount,
                minAmountOut: p.minAmountOut,
                expectedAmountOut: p.expectedAmountOut,
                dibgtMarketId: p.dibgtMarketId,
                ibgtMarketId: p.ibgtMarketId,
                usdcMarketId: p.usdcMarketId,
                borrowAccount: p.borrowAccount
            }),
            pathDefinition
        );

        if (p.dolomiteIsolationProxy == address(0)) revert Events.ZeroAddress();
        withdrawSurplusUSDC(
            p.dolomiteMargin,
            p.borrowPositionRouter,
            p.depositWithdrawalRouter,
            p.dolomiteIsolationProxy,
            p.dibgtMarketId,
            p.usdcMarketId,
            p.borrowAccount,
            p.mainAccount
        );
    }

    struct CollateralZapParams {
        IGenericTraderRouter genericTraderRouter;
        address unwrapperTrader;
        address oogaAdapter;
        address oogaExecutor;
        address inputToken;
        address outputToken;
        uint256 zapAmount;
        uint256 minAmountOut;
        uint256 expectedAmountOut;
        uint256 dibgtMarketId;
        uint256 ibgtMarketId;
        uint256 usdcMarketId;
        uint256 borrowAccount;
    }

    /// @notice Executes a full collateral zap: build traders path + swap via GenericTraderRouter
    /// @dev Public so it's deployed in library bytecode (DELEGATECALL) to reduce main contract size
    function executeCollateralZap(
        CollateralZapParams memory p,
        bytes memory pathDefinition
    ) public {
        IGenericTraderBase.TraderParam[] memory tradersPath = buildOogaBoogaZapTradersPath(
            p.unwrapperTrader, p.oogaAdapter, p.oogaExecutor,
            p.inputToken, p.zapAmount, p.outputToken,
            p.expectedAmountOut, p.minAmountOut, pathDefinition
        );

        uint256[] memory marketIdsPath = new uint256[](3);
        marketIdsPath[0] = p.dibgtMarketId;
        marketIdsPath[1] = p.ibgtMarketId;
        marketIdsPath[2] = p.usdcMarketId;

        p.genericTraderRouter.swapExactInputForOutput(
            p.dibgtMarketId,
            IGenericTraderProxyV2.SwapExactInputForOutputParams({
                accountNumber: p.borrowAccount,
                marketIdsPath: marketIdsPath,
                inputAmountWei: p.zapAmount,
                minOutputAmountWei: p.minAmountOut,
                tradersPath: tradersPath,
                makerAccounts: new IDolomiteMargin.AccountInfo[](0),
                userConfig: IGenericTraderProxyV2.UserConfig({
                    deadline: block.timestamp + DiracConstants.SWAP_DEADLINE_BUFFER,
                    balanceCheckFlag: AccountBalanceLib.BalanceCheckFlag.Both,
                    eventType: IGenericTraderProxyV2.EventEmissionType.None
                })
            })
        );
    }

    /// @notice Reads USDC surplus from isolation proxy and withdraws it
    /// @dev Public so it's deployed in library bytecode (DELEGATECALL) to reduce main contract size
    function withdrawSurplusUSDC(
        IDolomiteMargin dolomiteMargin,
        IBorrowPositionRouter borrowPositionRouter,
        IDepositWithdrawalRouter depositWithdrawalRouter,
        address isolationProxy,
        uint256 dibgtMarketId,
        uint256 usdcMarketId,
        uint256 borrowAccount,
        uint256 mainAccount
    ) public {
        IDolomiteMargin.Wei memory surplusWei = dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({ owner: isolationProxy, number: borrowAccount }),
            usdcMarketId
        );

        if (surplusWei.sign && surplusWei.value > 0) {
            borrowPositionRouter.transferBetweenAccounts(
                dibgtMarketId,
                borrowAccount,
                mainAccount,
                usdcMarketId,
                surplusWei.value,
                IBorrowPositionRouter.BalanceCheckFlag.None
            );

            depositWithdrawalRouter.withdrawWei(
                0,
                mainAccount,
                usdcMarketId,
                surplusWei.value,
                IDepositWithdrawalRouter.EventFlag.None
            );
        }
    }

    // ======================== Odos ========================

    struct RepayWithCollateralOdosParams {
        IGenericTraderRouter genericTraderRouter;
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address unwrapperTrader;
        address odosTrader;
        address dolomiteIsolationProxy;
        uint256 dibgtMarketId;
        uint256 ibgtMarketId;
        uint256 usdcMarketId;
        uint256 borrowAccount;
        uint256 mainAccount;
        uint256 minAmountOut;
    }

    /// @notice Builds the 2-step trader path for collateral zap via Odos (diBGT -> iBGT -> USDC)
    function buildOdosZapTradersPath(
        address unwrapperTrader,
        address odosTrader,
        uint256 minAmountOut,
        bytes calldata odosOrderData
    ) public pure returns (IGenericTraderBase.TraderParam[] memory tradersPath) {
        tradersPath = new IGenericTraderBase.TraderParam[](2);

        tradersPath[0] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.IsolationModeUnwrapper,
            makerAccountIndex: 0,
            trader: unwrapperTrader,
            tradeData: bytes("")
        });

        tradersPath[1] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.ExternalLiquidity,
            makerAccountIndex: 0,
            trader: odosTrader,
            tradeData: abi.encode(minAmountOut, odosOrderData)
        });
    }

    /// @notice Executes a full collateral zap via Odos: build traders path + swap via GenericTraderRouter
    function executeCollateralZapOdos(
        RepayWithCollateralOdosParams memory p,
        uint256 zapAmount,
        bytes calldata odosOrderData
    ) public {
        IGenericTraderBase.TraderParam[] memory tradersPath = buildOdosZapTradersPath(
            p.unwrapperTrader, p.odosTrader, p.minAmountOut, odosOrderData
        );

        uint256[] memory marketIdsPath = new uint256[](3);
        marketIdsPath[0] = p.dibgtMarketId;
        marketIdsPath[1] = p.ibgtMarketId;
        marketIdsPath[2] = p.usdcMarketId;

        p.genericTraderRouter.swapExactInputForOutput(
            p.dibgtMarketId,
            IGenericTraderProxyV2.SwapExactInputForOutputParams({
                accountNumber: p.borrowAccount,
                marketIdsPath: marketIdsPath,
                inputAmountWei: zapAmount,
                minOutputAmountWei: p.minAmountOut,
                tradersPath: tradersPath,
                makerAccounts: new IDolomiteMargin.AccountInfo[](0),
                userConfig: IGenericTraderProxyV2.UserConfig({
                    deadline: block.timestamp + DiracConstants.SWAP_DEADLINE_BUFFER,
                    balanceCheckFlag: AccountBalanceLib.BalanceCheckFlag.Both,
                    eventType: IGenericTraderProxyV2.EventEmissionType.None
                })
            })
        );
    }

    /// @notice Full repay-debt-with-collateral flow via Odos: zap collateral + withdraw surplus USDC
    function executeRepayDebtWithCollateralOdos(
        RepayWithCollateralOdosParams memory p,
        int256 collateralBalance,
        bytes calldata odosOrderData
    ) public returns (uint256 zapAmount) {
        if (collateralBalance <= 0) revert Events.NoCollateralToZap();
        zapAmount = uint256(collateralBalance);

        executeCollateralZapOdos(p, zapAmount, odosOrderData);

        if (p.dolomiteIsolationProxy == address(0)) revert Events.ZeroAddress();
        withdrawSurplusUSDC(
            p.dolomiteMargin,
            p.borrowPositionRouter,
            p.depositWithdrawalRouter,
            p.dolomiteIsolationProxy,
            p.dibgtMarketId,
            p.usdcMarketId,
            p.borrowAccount,
            p.mainAccount
        );
    }

    // ======================== Non-Isolation Mode ========================

    struct RepayWithCollateralNonIsolateParams {
        IGenericTraderRouter genericTraderRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address oogaAdapter;
        address oogaExecutor;
        address inputToken;
        address outputToken;
        uint256 collateralMarketId;
        uint256 usdcMarketId;
        uint256 mainAccount;
        uint256 minAmountOut;
        uint256 expectedAmountOut;
    }

    struct CollateralZapNonIsolateParams {
        IGenericTraderRouter genericTraderRouter;
        address oogaAdapter;
        address oogaExecutor;
        address inputToken;
        address outputToken;
        uint256 zapAmount;
        uint256 minAmountOut;
        uint256 expectedAmountOut;
        uint256 collateralMarketId;
        uint256 usdcMarketId;
        uint256 mainAccount;
    }

    struct RepayWithCollateralOdosNonIsolateParams {
        IGenericTraderRouter genericTraderRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address odosTrader;
        uint256 collateralMarketId;
        uint256 usdcMarketId;
        uint256 mainAccount;
        uint256 minAmountOut;
    }

    /// @notice Builds single-step trader path for non-isolation collateral zap via OogaBooga
    function buildOogaBoogaZapTraderPathNonIsolate(
        address oogaAdapter,
        address oogaExecutor,
        address inputToken,
        uint256 inputAmount,
        address outputToken,
        uint256 expectedAmountOut,
        uint256 minAmountOut,
        bytes memory pathDefinition
    ) public pure returns (IGenericTraderBase.TraderParam[] memory tradersPath) {
        tradersPath = new IGenericTraderBase.TraderParam[](1);

        IOogaBoogaRouter.swapTokenInfo memory tokenInfo = IOogaBoogaRouter.swapTokenInfo({
            inputToken: inputToken,
            inputAmount: inputAmount,
            outputToken: outputToken,
            outputQuote: expectedAmountOut,
            outputMin: minAmountOut,
            outputReceiver: oogaAdapter
        });

        tradersPath[0] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.ExternalLiquidity,
            makerAccountIndex: 0,
            trader: oogaAdapter,
            tradeData: abi.encode(tokenInfo, pathDefinition, oogaExecutor, 2)
        });
    }

    /// @notice Builds single-step trader path for non-isolation collateral zap via Odos
    function buildOdosZapTraderPathNonIsolate(
        address odosTrader,
        uint256 minAmountOut,
        bytes calldata odosOrderData
    ) public pure returns (IGenericTraderBase.TraderParam[] memory tradersPath) {
        tradersPath = new IGenericTraderBase.TraderParam[](1);

        tradersPath[0] = IGenericTraderBase.TraderParam({
            traderType: IGenericTraderBase.TraderType.ExternalLiquidity,
            makerAccountIndex: 0,
            trader: odosTrader,
            tradeData: abi.encode(minAmountOut, odosOrderData)
        });
    }

    /// @notice Executes collateral zap for non-isolation mode via OogaBooga
    function executeCollateralZapNonIsolate(
        CollateralZapNonIsolateParams memory p,
        bytes memory pathDefinition
    ) public {
        IGenericTraderBase.TraderParam[] memory tradersPath = buildOogaBoogaZapTraderPathNonIsolate(
            p.oogaAdapter, p.oogaExecutor,
            p.inputToken, p.zapAmount, p.outputToken,
            p.expectedAmountOut, p.minAmountOut, pathDefinition
        );

        uint256[] memory marketIdsPath = new uint256[](2);
        marketIdsPath[0] = p.collateralMarketId;
        marketIdsPath[1] = p.usdcMarketId;

        p.genericTraderRouter.swapExactInputForOutput(
            0,
            IGenericTraderProxyV2.SwapExactInputForOutputParams({
                accountNumber: p.mainAccount,
                marketIdsPath: marketIdsPath,
                inputAmountWei: p.zapAmount,
                minOutputAmountWei: p.minAmountOut,
                tradersPath: tradersPath,
                makerAccounts: new IDolomiteMargin.AccountInfo[](0),
                userConfig: IGenericTraderProxyV2.UserConfig({
                    deadline: block.timestamp + DiracConstants.SWAP_DEADLINE_BUFFER,
                    balanceCheckFlag: AccountBalanceLib.BalanceCheckFlag.Both,
                    eventType: IGenericTraderProxyV2.EventEmissionType.None
                })
            })
        );
    }

    /// @notice Executes collateral zap for non-isolation mode via Odos
    function executeCollateralZapOdosNonIsolate(
        RepayWithCollateralOdosNonIsolateParams memory p,
        uint256 zapAmount,
        bytes calldata odosOrderData
    ) public {
        IGenericTraderBase.TraderParam[] memory tradersPath = buildOdosZapTraderPathNonIsolate(
            p.odosTrader, p.minAmountOut, odosOrderData
        );

        uint256[] memory marketIdsPath = new uint256[](2);
        marketIdsPath[0] = p.collateralMarketId;
        marketIdsPath[1] = p.usdcMarketId;

        p.genericTraderRouter.swapExactInputForOutput(
            0,
            IGenericTraderProxyV2.SwapExactInputForOutputParams({
                accountNumber: p.mainAccount,
                marketIdsPath: marketIdsPath,
                inputAmountWei: zapAmount,
                minOutputAmountWei: p.minAmountOut,
                tradersPath: tradersPath,
                makerAccounts: new IDolomiteMargin.AccountInfo[](0),
                userConfig: IGenericTraderProxyV2.UserConfig({
                    deadline: block.timestamp + DiracConstants.SWAP_DEADLINE_BUFFER,
                    balanceCheckFlag: AccountBalanceLib.BalanceCheckFlag.Both,
                    eventType: IGenericTraderProxyV2.EventEmissionType.None
                })
            })
        );
    }

    /// @notice Reads USDC surplus from main account and withdraws it (non-isolation mode)
    function withdrawSurplusUSDCNonIsolate(
        IDolomiteMargin dolomiteMargin,
        IDepositWithdrawalRouter depositWithdrawalRouter,
        uint256 usdcMarketId,
        uint256 mainAccount
    ) public {
        IDolomiteMargin.Wei memory surplusWei = dolomiteMargin.getAccountWei(
            IDolomiteMargin.AccountInfo({ owner: address(this), number: mainAccount }),
            usdcMarketId
        );

        if (surplusWei.sign && surplusWei.value > 0) {
            depositWithdrawalRouter.withdrawWei(
                0,
                mainAccount,
                usdcMarketId,
                surplusWei.value,
                IDepositWithdrawalRouter.EventFlag.None
            );
        }
    }

    /// @notice Full repay-debt-with-collateral flow for non-isolation mode via OogaBooga
    function executeRepayDebtWithCollateralNonIsolate(
        RepayWithCollateralNonIsolateParams memory p,
        int256 collateralBalance,
        bytes memory pathDefinition
    ) public returns (uint256 zapAmount) {
        if (collateralBalance <= 0) revert Events.NoCollateralToZap();
        zapAmount = uint256(collateralBalance);

        executeCollateralZapNonIsolate(
            CollateralZapNonIsolateParams({
                genericTraderRouter: p.genericTraderRouter,
                oogaAdapter: p.oogaAdapter,
                oogaExecutor: p.oogaExecutor,
                inputToken: p.inputToken,
                outputToken: p.outputToken,
                zapAmount: zapAmount,
                minAmountOut: p.minAmountOut,
                expectedAmountOut: p.expectedAmountOut,
                collateralMarketId: p.collateralMarketId,
                usdcMarketId: p.usdcMarketId,
                mainAccount: p.mainAccount
            }),
            pathDefinition
        );

        withdrawSurplusUSDCNonIsolate(
            p.dolomiteMargin,
            p.depositWithdrawalRouter,
            p.usdcMarketId,
            p.mainAccount
        );
    }

    /// @notice Full repay-debt-with-collateral flow for non-isolation mode via Odos
    function executeRepayDebtWithCollateralOdosNonIsolate(
        RepayWithCollateralOdosNonIsolateParams memory p,
        int256 collateralBalance,
        bytes calldata odosOrderData
    ) public returns (uint256 zapAmount) {
        if (collateralBalance <= 0) revert Events.NoCollateralToZap();
        zapAmount = uint256(collateralBalance);

        executeCollateralZapOdosNonIsolate(p, zapAmount, odosOrderData);

        withdrawSurplusUSDCNonIsolate(
            p.dolomiteMargin,
            p.depositWithdrawalRouter,
            p.usdcMarketId,
            p.mainAccount
        );
    }

    // ======================== Routed (reduces main contract size) ========================

    struct RepayWithCollateralRoutedParams {
        IGenericTraderRouter genericTraderRouter;
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address unwrapperTrader;
        address oogaAdapter;
        address oogaExecutor;
        address inputToken;
        address outputToken;
        address dolomiteIsolationProxy;
        uint256 isolationMarketId;
        uint256 pricingMarketId;
        uint256 collateralMarketId;
        uint256 borrowMarketId;
        uint256 borrowAccount;
        uint256 mainAccount;
        uint256 minAmountOut;
        uint256 expectedAmountOut;
        bool isIsolationMode;
    }

    /// @notice Routes repay-with-collateral (OogaBooga) to isolation or non-isolation path
    function executeRepayDebtWithCollateralRouted(
        RepayWithCollateralRoutedParams memory p,
        int256 collateralBalance,
        bytes memory pathDefinition
    ) public returns (uint256) {
        if (p.isIsolationMode) {
            return executeRepayDebtWithCollateral(
                RepayWithCollateralParams({
                    genericTraderRouter: p.genericTraderRouter,
                    borrowPositionRouter: p.borrowPositionRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    unwrapperTrader: p.unwrapperTrader,
                    oogaAdapter: p.oogaAdapter,
                    oogaExecutor: p.oogaExecutor,
                    inputToken: p.inputToken,
                    outputToken: p.outputToken,
                    dolomiteIsolationProxy: p.dolomiteIsolationProxy,
                    dibgtMarketId: p.isolationMarketId,
                    ibgtMarketId: p.pricingMarketId,
                    usdcMarketId: p.borrowMarketId,
                    borrowAccount: p.borrowAccount,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut,
                    expectedAmountOut: p.expectedAmountOut
                }),
                collateralBalance,
                pathDefinition
            );
        } else {
            return executeRepayDebtWithCollateralNonIsolate(
                RepayWithCollateralNonIsolateParams({
                    genericTraderRouter: p.genericTraderRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    oogaAdapter: p.oogaAdapter,
                    oogaExecutor: p.oogaExecutor,
                    inputToken: p.inputToken,
                    outputToken: p.outputToken,
                    collateralMarketId: p.collateralMarketId,
                    usdcMarketId: p.borrowMarketId,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut,
                    expectedAmountOut: p.expectedAmountOut
                }),
                collateralBalance,
                pathDefinition
            );
        }
    }

    struct RepayWithCollateralOdosRoutedParams {
        IGenericTraderRouter genericTraderRouter;
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address unwrapperTrader;
        address odosTrader;
        address dolomiteIsolationProxy;
        uint256 isolationMarketId;
        uint256 pricingMarketId;
        uint256 collateralMarketId;
        uint256 borrowMarketId;
        uint256 borrowAccount;
        uint256 mainAccount;
        uint256 minAmountOut;
        bool isIsolationMode;
    }

    /// @notice Routes repay-with-collateral (Odos) to isolation or non-isolation path
    function executeRepayDebtWithCollateralOdosRouted(
        RepayWithCollateralOdosRoutedParams memory p,
        int256 collateralBalance,
        bytes calldata odosOrderData
    ) public returns (uint256) {
        if (p.isIsolationMode) {
            return executeRepayDebtWithCollateralOdos(
                RepayWithCollateralOdosParams({
                    genericTraderRouter: p.genericTraderRouter,
                    borrowPositionRouter: p.borrowPositionRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    unwrapperTrader: p.unwrapperTrader,
                    odosTrader: p.odosTrader,
                    dolomiteIsolationProxy: p.dolomiteIsolationProxy,
                    dibgtMarketId: p.isolationMarketId,
                    ibgtMarketId: p.pricingMarketId,
                    usdcMarketId: p.borrowMarketId,
                    borrowAccount: p.borrowAccount,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut
                }),
                collateralBalance,
                odosOrderData
            );
        } else {
            return executeRepayDebtWithCollateralOdosNonIsolate(
                RepayWithCollateralOdosNonIsolateParams({
                    genericTraderRouter: p.genericTraderRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    odosTrader: p.odosTrader,
                    collateralMarketId: p.collateralMarketId,
                    usdcMarketId: p.borrowMarketId,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut
                }),
                collateralBalance,
                odosOrderData
            );
        }
    }

    // ======================== Unified Repay With Collateral ========================

    struct RepayWithCollateralUnifiedParams {
        IGenericTraderRouter genericTraderRouter;
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        address unwrapperTrader;
        address oogaAdapter;
        address oogaExecutor;
        address odosTrader;
        address inputToken;
        address outputToken;
        address dolomiteIsolationProxy;
        uint256 isolationMarketId;
        uint256 pricingMarketId;
        uint256 collateralMarketId;
        uint256 borrowMarketId;
        uint256 borrowAccount;
        uint256 mainAccount;
        uint256 minAmountOut;
        bool isIsolationMode;
        Data.DolomiteSwapRouter swapRouter;
    }

    /// @notice Unified repay-with-collateral: dispatches to OogaBooga or Odos based on swapRouter
    function executeRepayDebtWithCollateralUnified(
        RepayWithCollateralUnifiedParams memory p,
        int256 collateralBalance,
        bytes calldata data
    ) public returns (uint256) {
        if (p.swapRouter == Data.DolomiteSwapRouter.OOGA_BOOGA) {
            (uint256 expectedAmountOut, bytes memory pathDefinition) = abi.decode(data, (uint256, bytes));
            return executeRepayDebtWithCollateralRouted(
                RepayWithCollateralRoutedParams({
                    genericTraderRouter: p.genericTraderRouter,
                    borrowPositionRouter: p.borrowPositionRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    unwrapperTrader: p.unwrapperTrader,
                    oogaAdapter: p.oogaAdapter,
                    oogaExecutor: p.oogaExecutor,
                    inputToken: p.inputToken,
                    outputToken: p.outputToken,
                    dolomiteIsolationProxy: p.dolomiteIsolationProxy,
                    isolationMarketId: p.isolationMarketId,
                    pricingMarketId: p.pricingMarketId,
                    collateralMarketId: p.collateralMarketId,
                    borrowMarketId: p.borrowMarketId,
                    borrowAccount: p.borrowAccount,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut,
                    expectedAmountOut: expectedAmountOut,
                    isIsolationMode: p.isIsolationMode
                }),
                collateralBalance,
                pathDefinition
            );
        } else {
            return executeRepayDebtWithCollateralOdosRouted(
                RepayWithCollateralOdosRoutedParams({
                    genericTraderRouter: p.genericTraderRouter,
                    borrowPositionRouter: p.borrowPositionRouter,
                    depositWithdrawalRouter: p.depositWithdrawalRouter,
                    dolomiteMargin: p.dolomiteMargin,
                    unwrapperTrader: p.unwrapperTrader,
                    odosTrader: p.odosTrader,
                    dolomiteIsolationProxy: p.dolomiteIsolationProxy,
                    isolationMarketId: p.isolationMarketId,
                    pricingMarketId: p.pricingMarketId,
                    collateralMarketId: p.collateralMarketId,
                    borrowMarketId: p.borrowMarketId,
                    borrowAccount: p.borrowAccount,
                    mainAccount: p.mainAccount,
                    minAmountOut: p.minAmountOut,
                    isIsolationMode: p.isIsolationMode
                }),
                collateralBalance,
                data
            );
        }
    }

}
