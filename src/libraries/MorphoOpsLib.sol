// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IMorpho, MarketParams, MorphoMarketLib, Id, Position, Market} from "../interfaces/IMorpho.sol";
import {Events} from "../events/Events.sol";
import {DiracConstants} from "./DiracConstants.sol";

/// @title MorphoOpsLib
/// @notice Core Morpho Blue operations (supply collateral, borrow, repay, withdraw)
library MorphoOpsLib {
    using SafeERC20 for IERC20;
    using MorphoMarketLib for MarketParams;

    struct MorphoContext {
        IMorpho morpho;
        IERC20 collateralAsset;
        IERC20 borrowAsset;
        MarketParams marketParams;
        uint256 interestBufferBps;
    }

    /// @notice Supply collateral to Morpho Blue
    /// @param ctx The Morpho context
    /// @param amount Amount of collateral to supply
    function supplyCollateral(MorphoContext memory ctx, uint256 amount) public {
        ctx.collateralAsset.safeIncreaseAllowance(address(ctx.morpho), amount);
        ctx.morpho.supplyCollateral(ctx.marketParams, amount, address(this), bytes(""));
        ctx.collateralAsset.forceApprove(address(ctx.morpho), 0);

        emit Events.MorphoCollateralSupplied(amount);
    }

    /// @notice Borrow assets from Morpho Blue
    /// @param ctx The Morpho context
    /// @param amount Amount of assets to borrow
    /// @return assetsBorrowed The actual amount borrowed
    /// @return sharesBorrowed The shares representing the borrow
    function borrow(
        MorphoContext memory ctx,
        uint256 amount
    ) public returns (uint256 assetsBorrowed, uint256 sharesBorrowed) {
        (assetsBorrowed, sharesBorrowed) = ctx.morpho.borrow(
            ctx.marketParams,
            amount,
            0,
            address(this),
            address(this)
        );

        emit Events.MorphoAssetBorrowed(assetsBorrowed, sharesBorrowed);
    }

    /// @notice Repay debt to Morpho Blue
    /// @dev If amount == 0, repays all debt using shares (avoids dust)
    /// @param ctx The Morpho context
    /// @param amount Amount to repay (0 = repay all via shares)
    /// @return assetsRepaid The actual amount repaid
    /// @return sharesRepaid The shares burned
    function repay(
        MorphoContext memory ctx,
        uint256 amount
    ) public returns (uint256 assetsRepaid, uint256 sharesRepaid) {
        Id marketId = ctx.marketParams.id();

        if (amount == 0) {
            // Repay all: use shares to avoid dust
            Position memory pos = ctx.morpho.position(marketId, address(this));
            if (pos.borrowShares == 0) revert Events.ZeroAmount();

            // Calculate assets needed (round up) + buffer
            Market memory mkt = ctx.morpho.market(marketId);
            uint256 assetsNeeded = _borrowSharesToAssetsUp(pos.borrowShares, mkt.totalBorrowAssets, mkt.totalBorrowShares);
            uint256 approveAmount = (assetsNeeded * (DiracConstants.BPS_SCALE + ctx.interestBufferBps)) / DiracConstants.BPS_SCALE;

            ctx.borrowAsset.safeIncreaseAllowance(address(ctx.morpho), approveAmount);
            (assetsRepaid, sharesRepaid) = ctx.morpho.repay(
                ctx.marketParams,
                0,
                pos.borrowShares,
                address(this),
                bytes("")
            );
        } else {
            ctx.borrowAsset.safeIncreaseAllowance(address(ctx.morpho), amount);
            (assetsRepaid, sharesRepaid) = ctx.morpho.repay(
                ctx.marketParams,
                amount,
                0,
                address(this),
                bytes("")
            );
        }

        ctx.borrowAsset.forceApprove(address(ctx.morpho), 0);
        emit Events.MorphoDebtRepaid(assetsRepaid, sharesRepaid);
    }

    /// @notice Withdraw collateral from Morpho Blue
    /// @dev If amount == 0, withdraws all collateral
    /// @param ctx The Morpho context
    /// @param amount Amount to withdraw (0 = withdraw all)
    /// @return withdrawAmount The actual amount withdrawn
    function withdrawCollateral(
        MorphoContext memory ctx,
        uint256 amount
    ) public returns (uint256 withdrawAmount) {
        if (amount == 0) {
            Id marketId = ctx.marketParams.id();
            Position memory pos = ctx.morpho.position(marketId, address(this));
            withdrawAmount = pos.collateral;
        } else {
            withdrawAmount = amount;
        }

        if (withdrawAmount == 0) revert Events.ZeroAmount();

        ctx.morpho.withdrawCollateral(ctx.marketParams, withdrawAmount, address(this), address(this));

        emit Events.MorphoCollateralWithdrawn(withdrawAmount);
    }

    /// @notice Set authorization for an address on Morpho Blue
    /// @param morpho The Morpho contract
    /// @param authorized The address to authorize
    /// @param isAuthorized Whether to authorize or revoke
    function setAuthorization(IMorpho morpho, address authorized, bool isAuthorized) public {
        morpho.setAuthorization(authorized, isAuthorized);
    }

    /// @dev Convert borrow shares to assets, rounding up (for debt)
    function _borrowSharesToAssetsUp(
        uint256 shares,
        uint128 totalBorrowAssets,
        uint128 totalBorrowShares
    ) private pure returns (uint256) {
        if (totalBorrowShares == 0) return shares;
        return (uint256(shares) * uint256(totalBorrowAssets) + uint256(totalBorrowShares) - 1) / uint256(totalBorrowShares);
    }
}
