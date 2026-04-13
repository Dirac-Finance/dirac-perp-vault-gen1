// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

interface IHyperliquidBridge {
    /// @notice Deposit USDC to the Hyperliquid L1 bridge
    /// @param destination The Hyperliquid address to credit
    /// @param amount The amount of USDC to deposit (in USDC decimals)
    function sendUsd(address destination, uint64 amount) external;
}