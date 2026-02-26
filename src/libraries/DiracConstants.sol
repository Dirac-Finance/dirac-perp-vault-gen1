// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

library DiracConstants {
    /// @notice Basis point scale (100% = 10_000)
    uint256 internal constant BPS_SCALE = 10_000;

    /// @notice Default swap deadline buffer in seconds
    uint256 internal constant SWAP_DEADLINE_BUFFER = 300;

    /// @notice Minimum trade cycle duration (1 hour)
    uint256 internal constant MIN_TRADE_CYCLE_DURATION = 1 hours;
}
