// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

library Data {

    // The trade cycle status
    enum TradeCycleStatus {
        INIT,
        OPEN,
        PENDING,
        CLOSED
    }

    struct TradeCycle {
        TradeCycleStatus status; // The status of the trade cycle
        uint256 startedAt; // The time when the trade cycle started
        uint256 endedAt; // The time when the trade cycle ended
        uint256 AmountAvailable;
    }
}
