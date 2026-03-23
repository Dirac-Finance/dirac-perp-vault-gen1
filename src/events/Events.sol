// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

library Events {
    // Trade Cycle Events
    event DelegateSignerSet(
        bytes32 indexed brokerHash,
        address indexed delegateSigner
    );
    event TradeCycleStarted(
        uint256 indexed tradeCycleId,
        uint256 honeyDeposit,
        uint256 startedAt,
        uint256 expiresAt
    );
    event TradeCyclePendingEnd(uint256 indexed tradeCycleId);
    event TradeCycleInit(uint256 indexed tradeCycleId);
    event TradeCycleEnded(uint256 indexed tradeCycleId, uint256 endedAt);

    // Dolomite Events
    event CollateralSupplied(uint256 amount);
    event AssetBorrowed(uint256 amount);
    event DebtRepaid(uint256 amount);
    event CollateralWithdrawn(uint256 amount);
    event ClaimedRewards();
    event DebtRepaidWithCollateralAsset(uint256 remainingCollateral);
    event InterestBufferUpdated(uint256 newBps);
    event OrderlyAssetsUpdated(uint256 oldAmount, uint256 newAmount);

    // Factory Events
    event VaultCreated(address indexed vault, address indexed curator);

    // Position tracking
    event PositionRecorded(uint256 indexed tradeCycleId, uint8 indexed operationType, uint256 amount);

    // Errors
    error OperationFailed();
    error ZeroAddress();
    error ZeroAmount();
    error InsufficientBalance();
    error TransferFailed();
    error DebtExists();
    error NoCollateralToZap();
    error InvalidBufferBps();
    error SlippageTooHigh();
    error CycleNotClosed();
    error TraderNotAllowed();
    error SwapTokenNotAllowed();
    error InvalidEndDate();
    error IsolationModeRequired();
}
