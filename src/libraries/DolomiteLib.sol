// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {
    IDolomiteMargin,
    IDolomiteIsolationModeToken,
    IGenericTraderBase
} from "../interfaces/IDolomite.sol";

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

    /// @notice Builds the 2-step trader path for collateral zap (diBGT -> iBGT -> USDC)
    /// @dev Public pure to deploy in library bytecode and reduce main contract size
    function buildZapTradersPath(
        address unwrapperTrader,
        address traderAddress,
        bytes calldata tradeData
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
            trader: traderAddress,
            tradeData: tradeData
        });
    }

}
