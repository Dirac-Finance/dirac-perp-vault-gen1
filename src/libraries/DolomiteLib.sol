// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {
    IDolomiteMargin,
    IDolomiteIsolationModeToken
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
}
