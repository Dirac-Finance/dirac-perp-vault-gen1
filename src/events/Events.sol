// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {Data} from "../data/Data.sol";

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
    event VaultCreated(
        address indexed vault,
        address indexed curator,
        bytes32 name,
        bytes32 symbol,
        address assetDeposit,
        address collateralAsset,
        address borrowAsset,
        Data.LendingProtocol lendingProtocol,
        uint256 performanceFeeBps,
        uint256 managementFeeBps,
        address feeRecipient,
        uint256 rebalancingThresholdBps,
        uint256 fundingFilterAbsBps,
        bool fundingFilterNegative
    );

    // Position tracking
    event PositionRecorded(uint256 indexed tradeCycleId, uint8 indexed operationType, uint256 amount);

    // Morpho Events
    event MorphoCollateralSupplied(uint256 amount);
    event MorphoAssetBorrowed(uint256 assets, uint256 shares);
    event MorphoDebtRepaid(uint256 assets, uint256 shares);
    event MorphoCollateralWithdrawn(uint256 amount);
    event MorphoDebtRepaidWithCollateral(uint256 collateralUsed, uint256 remainingBorrowAsset);

    // Fees & Risk Events
    event PerformanceFeeUpdated(address indexed vault, uint256 newBps);
    event ManagementFeeUpdated(address indexed vault, uint256 newBps);
    event FeeRecipientUpdated(address indexed vault, address newRecipient);
    event RebalancingThresholdUpdated(address indexed vault, uint256 newBps);
    event FundingFilterUpdated(address indexed vault, int256 newBps);

    // Errors
    error InvalidFeeBps();
    error MorphoMarketNotSet();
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
    error SwapFailed();
    error SwapTokenNotAllowed();
    error InvalidEndDate();
    error IsolationModeRequired();
    error WrongLendingProtocol();
}
