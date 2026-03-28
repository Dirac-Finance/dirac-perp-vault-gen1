// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {
    IDolomiteMargin,
    IDepositWithdrawalRouter,
    AccountBalanceLib,
    IBorrowPositionRouter,
    IsolationModeUpgradeableProxy,
    IGenericTraderRouter
} from "../interfaces/IDolomite.sol";
import {DolomiteLib} from "./DolomiteLib.sol";
import {DiracConstants} from "./DiracConstants.sol";
import {Events} from "../events/Events.sol";

/// @title DolomiteOpsLib
/// @notice Extracted Dolomite operations (borrow, repay, withdraw, operators) to reduce contract size
library DolomiteOpsLib {
    using SafeERC20 for IERC20;

    struct DolomiteContext {
        IBorrowPositionRouter borrowPositionRouter;
        IDepositWithdrawalRouter depositWithdrawalRouter;
        IDolomiteMargin dolomiteMargin;
        IERC20 borrowAsset;
        address dolomiteIsolationProxy;
        uint256 isolationMarketId;
        uint256 borrowMarketId;
        uint256 collateralMarketId;
        uint256 mainAccount;
        uint256 borrowAccount;
        uint256 interestBufferBps;
        uint256 totalCollateralDeposited;
        bool isBorrowPositionOpen;
    }

    /// @notice Supply collateral to Dolomite (isolation or non-isolation mode)
    function supplyCollateralDolomite(
        DolomiteContext memory ctx,
        IERC20 _collateralAsset,
        uint256 _amount,
        bool _isIsolationMode
    ) public {
        _collateralAsset.safeIncreaseAllowance(address(ctx.depositWithdrawalRouter), _amount);
        if (_isIsolationMode) {
            ctx.depositWithdrawalRouter.depositWei(
                ctx.isolationMarketId,
                ctx.mainAccount,
                ctx.isolationMarketId,
                _amount,
                IDepositWithdrawalRouter.EventFlag.None
            );
        } else {
            ctx.depositWithdrawalRouter.depositWei(
                0,
                ctx.mainAccount,
                ctx.collateralMarketId,
                _amount,
                IDepositWithdrawalRouter.EventFlag.None
            );
        }
    }

    /// @notice Opens or extends a borrow position in isolation mode
    /// @return Always true (borrow position is open after this call)
    function borrowIsolate(
        DolomiteContext memory ctx,
        uint256 _borrowAmount
    ) public returns (bool) {
        if (!ctx.isBorrowPositionOpen) {
            ctx.borrowPositionRouter.openBorrowPosition(
                ctx.isolationMarketId,
                ctx.mainAccount,
                ctx.borrowAccount,
                ctx.isolationMarketId,
                ctx.totalCollateralDeposited,
                IBorrowPositionRouter.BalanceCheckFlag.From
            );
        } else {
            (int256 mainCollateral, ) = DolomiteLib.getAccountBalances(
                ctx.dolomiteMargin,
                ctx.isolationMarketId,
                ctx.mainAccount,
                ctx.isolationMarketId,
                ctx.borrowMarketId
            );
            if (mainCollateral > 0) {
                ctx.borrowPositionRouter.transferBetweenAccounts(
                    ctx.isolationMarketId,
                    ctx.mainAccount,
                    ctx.borrowAccount,
                    ctx.isolationMarketId,
                    uint256(mainCollateral),
                    IBorrowPositionRouter.BalanceCheckFlag.None
                );
            }
        }

        ctx.borrowPositionRouter.transferBetweenAccounts(
            ctx.isolationMarketId,
            ctx.borrowAccount,
            ctx.mainAccount,
            ctx.borrowMarketId,
            _borrowAmount,
            IBorrowPositionRouter.BalanceCheckFlag.To
        );

        ctx.depositWithdrawalRouter.withdrawWei(
            0,
            ctx.mainAccount,
            ctx.borrowMarketId,
            _borrowAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        return true;
    }

    /// @notice Borrows in non-isolation mode via operate()
    function borrowNonIsolate(
        DolomiteContext memory ctx,
        uint256 _borrowAmount
    ) public {
        IDolomiteMargin.AccountInfo[] memory accounts = new IDolomiteMargin.AccountInfo[](1);
        accounts[0] = IDolomiteMargin.AccountInfo({
            owner: address(this),
            number: ctx.mainAccount
        });

        IDolomiteMargin.ActionArgs[] memory actions = new IDolomiteMargin.ActionArgs[](1);
        actions[0] = IDolomiteMargin.ActionArgs({
            actionType: IDolomiteMargin.ActionType.Withdraw,
            accountId: 0,
            amount: IDolomiteMargin.AssetAmount({
                sign: false,
                denomination: IDolomiteMargin.AssetDenomination.Wei,
                ref: IDolomiteMargin.AssetReference.Delta,
                value: _borrowAmount
            }),
            primaryMarketId: ctx.borrowMarketId,
            secondaryMarketId: 0,
            otherAddress: address(this),
            otherAccountId: 0,
            data: bytes("")
        });

        ctx.dolomiteMargin.operate(accounts, actions);
    }

    /// @notice Full repay flow in isolation mode: repay debt, close borrow, withdraw collateral, withdraw remaining USDC
    /// @return repayAmount The actual amount repaid
    /// @return newTotalCollateralDeposited Updated collateral deposited (always 0 after full repay)
    function repayIsolate(
        DolomiteContext memory ctx,
        uint256 _amount
    ) public returns (uint256 repayAmount, uint256 newTotalCollateralDeposited) {
        if (ctx.dolomiteIsolationProxy == address(0)) revert Events.ZeroAddress();
        repayAmount = _amount;

        if (repayAmount == 0) {
            (, int256 actualDebt) = DolomiteLib.getAccountBalances(
                ctx.dolomiteMargin,
                ctx.isolationMarketId,
                ctx.borrowAccount,
                ctx.isolationMarketId,
                ctx.borrowMarketId
            );
            uint256 debtAbs = actualDebt < 0 ? uint256(-actualDebt) : 0;
            repayAmount = (debtAbs * (DiracConstants.BPS_SCALE + ctx.interestBufferBps)) / DiracConstants.BPS_SCALE;
        }

        if (repayAmount == 0) revert Events.ZeroAmount();

        ctx.borrowAsset.safeIncreaseAllowance(address(ctx.depositWithdrawalRouter), repayAmount);

        ctx.depositWithdrawalRouter.depositWei(
            0,
            ctx.mainAccount,
            ctx.borrowMarketId,
            repayAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        ctx.borrowPositionRouter.repayAllForBorrowPosition(
            ctx.isolationMarketId,
            ctx.mainAccount,
            ctx.borrowAccount,
            ctx.borrowMarketId,
            AccountBalanceLib.BalanceCheckFlag.From
        );

        IsolationModeUpgradeableProxy(ctx.dolomiteIsolationProxy)
            .closeBorrowPositionWithUnderlyingVaultToken(
                ctx.borrowAccount,
                ctx.mainAccount
            );

        // Withdraw all collateral (equivalent to _withdrawCollateralIsolate(0))
        (, newTotalCollateralDeposited) = withdrawCollateralIsolate(ctx, 0);

        // Withdraw remaining USDC from main account
        (, int256 remainingUSDC) = DolomiteLib.getAccountBalances(
            ctx.dolomiteMargin,
            ctx.isolationMarketId,
            ctx.mainAccount,
            ctx.isolationMarketId,
            ctx.borrowMarketId
        );
        if (remainingUSDC > 0) {
            ctx.depositWithdrawalRouter.withdrawWei(
                0,
                ctx.mainAccount,
                ctx.borrowMarketId,
                uint256(remainingUSDC),
                IDepositWithdrawalRouter.EventFlag.None
            );
        }

        emit Events.DebtRepaid(repayAmount);
    }

    /// @notice Repay debt in non-isolation mode
    /// @return repayAmount The actual amount repaid
    function repayNonIsolate(
        DolomiteContext memory ctx,
        uint256 _amount
    ) public returns (uint256 repayAmount) {
        repayAmount = _amount;

        if (repayAmount == 0) {
            (, int256 actualDebt) = DolomiteLib.getAccountBalancesNonIsolate(
                ctx.dolomiteMargin,
                ctx.mainAccount,
                ctx.collateralMarketId,
                ctx.borrowMarketId
            );
            uint256 debtAbs = actualDebt < 0 ? uint256(-actualDebt) : 0;
            repayAmount = (debtAbs * (DiracConstants.BPS_SCALE + ctx.interestBufferBps)) / DiracConstants.BPS_SCALE;
        }

        if (repayAmount == 0) revert Events.ZeroAmount();

        ctx.borrowAsset.safeIncreaseAllowance(address(ctx.depositWithdrawalRouter), repayAmount);

        ctx.depositWithdrawalRouter.depositWei(
            0,
            ctx.mainAccount,
            ctx.borrowMarketId,
            repayAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        emit Events.DebtRepaid(repayAmount);
    }

    /// @notice Withdraw collateral from Dolomite in isolation mode
    /// @return withdrawAmount Amount actually withdrawn
    /// @return newTotalCollateralDeposited Updated total collateral deposited
    function withdrawCollateralIsolate(
        DolomiteContext memory ctx,
        uint256 _amount
    ) public returns (uint256 withdrawAmount, uint256 newTotalCollateralDeposited) {
        (int256 actualCollateral, ) = DolomiteLib.getAccountBalances(
            ctx.dolomiteMargin,
            ctx.isolationMarketId,
            ctx.mainAccount,
            ctx.isolationMarketId,
            ctx.borrowMarketId
        );
        uint256 available = actualCollateral > 0 ? uint256(actualCollateral) : 0;

        withdrawAmount = _amount == 0 ? available : _amount;
        if (withdrawAmount == 0) revert Events.ZeroAmount();
        if (withdrawAmount > available) revert Events.InsufficientBalance();

        ctx.depositWithdrawalRouter.withdrawWei(
            ctx.isolationMarketId,
            ctx.mainAccount,
            ctx.isolationMarketId,
            withdrawAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        newTotalCollateralDeposited = available - withdrawAmount;
        emit Events.CollateralWithdrawn(withdrawAmount);
    }

    /// @notice Withdraw collateral from Dolomite in non-isolation mode
    /// @return withdrawAmount Amount actually withdrawn
    /// @return newTotalCollateralDeposited Updated total collateral deposited
    function withdrawCollateralNonIsolate(
        DolomiteContext memory ctx,
        uint256 _amount
    ) public returns (uint256 withdrawAmount, uint256 newTotalCollateralDeposited) {
        (int256 actualCollateral, int256 actualDebt) = DolomiteLib.getAccountBalancesNonIsolate(
            ctx.dolomiteMargin,
            ctx.mainAccount,
            ctx.collateralMarketId,
            ctx.borrowMarketId
        );
        if (actualDebt < 0) revert Events.DebtExists();

        uint256 available = actualCollateral > 0 ? uint256(actualCollateral) : 0;
        withdrawAmount = _amount == 0 ? available : _amount;
        if (withdrawAmount == 0) revert Events.ZeroAmount();
        if (withdrawAmount > available) revert Events.InsufficientBalance();

        ctx.depositWithdrawalRouter.withdrawWei(
            0,
            ctx.mainAccount,
            ctx.collateralMarketId,
            withdrawAmount,
            IDepositWithdrawalRouter.EventFlag.None
        );

        newTotalCollateralDeposited = available - withdrawAmount;
        emit Events.CollateralWithdrawn(withdrawAmount);
    }

    /// @notice Authorize Dolomite routers as operators
    function setOperators(
        DolomiteContext memory ctx,
        IGenericTraderRouter genericTraderRouter,
        bool isIsolationMode
    ) public {
        uint256 count = 1;
        if (isIsolationMode && address(ctx.borrowPositionRouter) != address(0)) count++;
        if (address(genericTraderRouter) != address(0)) count++;

        IDolomiteMargin.OperatorArg[] memory args = new IDolomiteMargin.OperatorArg[](count);

        uint256 idx = 0;
        args[idx++] = IDolomiteMargin.OperatorArg({
            operator: address(ctx.depositWithdrawalRouter),
            trusted: true
        });

        if (isIsolationMode && address(ctx.borrowPositionRouter) != address(0)) {
            args[idx++] = IDolomiteMargin.OperatorArg({
                operator: address(ctx.borrowPositionRouter),
                trusted: true
            });
        }

        if (address(genericTraderRouter) != address(0)) {
            args[idx++] = IDolomiteMargin.OperatorArg({
                operator: address(genericTraderRouter),
                trusted: true
            });
        }

        ctx.dolomiteMargin.setOperators(args);
    }
}
