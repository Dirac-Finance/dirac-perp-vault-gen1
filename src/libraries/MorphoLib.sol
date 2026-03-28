// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IMorpho, MarketParams, MorphoMarketLib, Id, Position, Market, IMorphoOracle} from "../interfaces/IMorpho.sol";
import {SwapLib} from "./SwapLib.sol";
import {Events} from "../events/Events.sol";

/// @title MorphoLib
/// @notice Shared helpers for Morpho Blue: queries, total assets, leverage, repay-with-collateral
library MorphoLib {
    using SafeERC20 for IERC20;
    using MorphoMarketLib for MarketParams;

    // ======================== Queries ========================

    /// @notice Get the current position on Morpho Blue
    /// @param morpho The Morpho contract
    /// @param marketParams The market parameters
    /// @return collateral The collateral amount
    /// @return borrowAssets The borrow amount in assets (converted from shares, rounded up)
    function getPosition(
        IMorpho morpho,
        MarketParams memory marketParams
    ) public view returns (uint256 collateral, uint256 borrowAssets) {
        Id marketId = marketParams.id();
        Position memory pos = morpho.position(marketId, address(this));
        collateral = pos.collateral;

        if (pos.borrowShares > 0) {
            borrowAssets = borrowSharesToAssets(morpho, marketId, pos.borrowShares);
        }
    }

    /// @notice Convert borrow shares to assets (round up for debt)
    /// @param morpho The Morpho contract
    /// @param marketId The market ID
    /// @param shares The borrow shares to convert
    /// @return assets The equivalent assets (rounded up)
    function borrowSharesToAssets(
        IMorpho morpho,
        Id marketId,
        uint256 shares
    ) public view returns (uint256 assets) {
        Market memory mkt = morpho.market(marketId);
        if (mkt.totalBorrowShares == 0) return shares;
        assets = (shares * uint256(mkt.totalBorrowAssets) + uint256(mkt.totalBorrowShares) - 1) / uint256(mkt.totalBorrowShares);
    }

    /// @notice Convert supply shares to assets (round down)
    /// @param morpho The Morpho contract
    /// @param marketId The market ID
    /// @param shares The supply shares to convert
    /// @return assets The equivalent assets (rounded down)
    function supplySharesToAssets(
        IMorpho morpho,
        Id marketId,
        uint256 shares
    ) public view returns (uint256 assets) {
        Market memory mkt = morpho.market(marketId);
        if (mkt.totalSupplyShares == 0) return shares;
        assets = (shares * uint256(mkt.totalSupplyAssets)) / uint256(mkt.totalSupplyShares);
    }

    // ======================== Total Assets ========================

    /// @notice Compute total vault assets including Morpho position
    /// @dev collateral value = collateral * oraclePrice / 1e36
    ///      Oracle price format: collateralPrice / loanPrice * 10^(36 + loanDecimals - collateralDecimals)
    ///      So: collateral (in collateral decimals) * price / 1e36 = value in loan token decimals
    /// @param morpho The Morpho contract
    /// @param marketParams The market parameters
    /// @param vaultBalance The vault's direct asset balance
    /// @param totalAssetsInOrderly Assets tracked in Orderly
    /// @return Total assets denominated in the deposit asset
    function computeTotalAssets(
        IMorpho morpho,
        MarketParams memory marketParams,
        uint256 vaultBalance,
        uint256 totalAssetsInOrderly
    ) public view returns (uint256) {
        uint256 fallbackValue = vaultBalance + totalAssetsInOrderly;

        // Get position (inlined to avoid library self-call)
        uint256 collateral;
        uint256 borrowAssets;
        Id marketId = marketParams.id();
        try morpho.position(marketId, address(this)) returns (Position memory pos) {
            collateral = pos.collateral;
            if (pos.borrowShares > 0) {
                try morpho.market(marketId) returns (Market memory mkt) {
                    if (mkt.totalBorrowShares > 0) {
                        borrowAssets = (pos.borrowShares * uint256(mkt.totalBorrowAssets) + uint256(mkt.totalBorrowShares) - 1) / uint256(mkt.totalBorrowShares);
                    } else {
                        borrowAssets = pos.borrowShares;
                    }
                } catch {
                    return fallbackValue;
                }
            }
        } catch {
            return fallbackValue;
        }

        if (collateral == 0) {
            return fallbackValue;
        }

        // Get oracle price
        uint256 oraclePrice;
        try IMorphoOracle(marketParams.oracle).price() returns (uint256 p) {
            oraclePrice = p;
        } catch {
            return fallbackValue;
        }

        // Convert collateral to loan token value
        // collateral * oraclePrice / 1e36
        uint256 collateralValue = (collateral * oraclePrice) / 1e36;

        uint256 gross = vaultBalance + collateralValue + totalAssetsInOrderly;

        if (borrowAssets >= gross) return 0;
        return gross - borrowAssets;
    }

    // ======================== Leverage ========================

    /// @notice Compute leverage ratio
    /// @param marketParams The market parameters (used for oracle)
    /// @param totalCollateral Total collateral deposited
    /// @param totalBorrowed Total assets borrowed
    /// @return Leverage ratio (1e18 scale, 1e18 = 1x)
    function computeLeverageRatio(
        MarketParams memory marketParams,
        uint256 totalCollateral,
        uint256 totalBorrowed
    ) public view returns (uint256) {
        if (totalCollateral == 0) return 1e18;

        uint256 oraclePrice;
        try IMorphoOracle(marketParams.oracle).price() returns (uint256 p) {
            oraclePrice = p;
        } catch {
            return 1e18;
        }

        uint256 collateralValue = (totalCollateral * oraclePrice) / 1e36;
        if (collateralValue == 0) return 1e18;

        return ((collateralValue + totalBorrowed) * 1e18) / collateralValue;
    }

    // ======================== Repay with Collateral ========================

    struct RepayWithCollateralParams {
        IMorpho morpho;
        MarketParams marketParams;
        address swapRouter;
        uint256 minAmountOut;
        bytes swapData;
    }

    /// @notice Repay all debt from encoded calldata (decode + dispatch)
    function executeRepayDebtWithCollateralFromData(
        IMorpho morpho,
        MarketParams memory marketParams,
        uint256 minAmountOut,
        bytes calldata data
    ) public returns (uint256) {
        (address swapRouter, bytes memory swapData) = abi.decode(data, (address, bytes));
        return executeRepayDebtWithCollateral(RepayWithCollateralParams({
            morpho: morpho, marketParams: marketParams,
            swapRouter: swapRouter, minAmountOut: minAmountOut, swapData: swapData
        }));
    }

    /// @notice Repay all debt using a partial collateral withdrawal + swap strategy
    /// @dev Steps: withdraw portion of collateral → swap to borrow asset → repay debt → withdraw remaining collateral
    /// @param params The repay parameters
    /// @return collateralUsed Total collateral consumed (partial swap + remainder withdrawn)
    function executeRepayDebtWithCollateral(
        RepayWithCollateralParams memory params
    ) public returns (uint256 collateralUsed) {
        Id marketId = params.marketParams.id();
        Position memory pos = params.morpho.position(marketId, address(this));

        if (pos.collateral == 0) revert Events.NoCollateralToZap();
        if (pos.borrowShares == 0) revert Events.ZeroAmount();

        collateralUsed = pos.collateral;

        // 1. Calculate debt in assets
        Market memory mkt = params.morpho.market(marketId);
        uint256 debtAssets = _borrowSharesToAssetsUp(pos.borrowShares, mkt.totalBorrowAssets, mkt.totalBorrowShares);

        // 2. Calculate collateral portion needed to cover debt
        //    oraclePrice = collateral value in loan token, scaled 1e36
        //    collateralNeeded = debtAssets * 1e36 / oraclePrice + 10% buffer for slippage
        uint256 oraclePrice = IMorphoOracle(params.marketParams.oracle).price();
        uint256 collateralForDebt = (debtAssets * 1e36) / oraclePrice;
        uint256 collateralToWithdraw = (collateralForDebt * 11_000) / 10_000; // +10% slippage buffer
        if (collateralToWithdraw > pos.collateral) {
            collateralToWithdraw = pos.collateral;
        }

        // 3. Withdraw partial collateral (position stays healthy)
        params.morpho.withdrawCollateral(
            params.marketParams,
            collateralToWithdraw,
            address(this),
            address(this)
        );

        // 4. Swap collateral → borrow asset
        SwapLib.executeSwap(
            params.marketParams.collateralToken,
            collateralToWithdraw,
            params.marketParams.loanToken,
            params.minAmountOut,
            params.swapRouter,
            params.swapData
        );

        // 5. Repay all debt via shares (re-read market for accurate assets after swap)
        IERC20 borrowToken = IERC20(params.marketParams.loanToken);
        Market memory mktNow = params.morpho.market(marketId);
        uint256 assetsNeeded = _borrowSharesToAssetsUp(pos.borrowShares, mktNow.totalBorrowAssets, mktNow.totalBorrowShares);
        borrowToken.safeIncreaseAllowance(address(params.morpho), assetsNeeded);
        params.morpho.repay(
            params.marketParams,
            0,
            pos.borrowShares,
            address(this),
            bytes("")
        );
        borrowToken.forceApprove(address(params.morpho), 0);

        // 6. Withdraw remaining collateral (debt = 0, no LTV check)
        Position memory posAfter = params.morpho.position(marketId, address(this));
        if (posAfter.collateral > 0) {
            params.morpho.withdrawCollateral(
                params.marketParams,
                posAfter.collateral,
                address(this),
                address(this)
            );
        }

        uint256 remainingBorrowAsset = borrowToken.balanceOf(address(this));
        emit Events.MorphoDebtRepaidWithCollateral(collateralUsed, remainingBorrowAsset);
    }

    /// @dev Convert borrow shares to assets, rounding up (for debt)
    function _borrowSharesToAssetsUp(
        uint256 shares,
        uint128 totalBorrowAssets,
        uint128 totalBorrowShares
    ) private pure returns (uint256) {
        if (totalBorrowShares == 0) return shares;
        return (shares * uint256(totalBorrowAssets) + uint256(totalBorrowShares) - 1) / uint256(totalBorrowShares);
    }
}
