// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import "../data/Data.sol";
import "../events/Events.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {
    IDolomiteMargin,
    IDepositWithdrawalRouter,
    IBorrowPositionRouter,
    IGenericTraderRouter,
    IOogaBoogaRouter
} from "../interfaces/IDolomite.sol";
import {IKXRouter} from "../interfaces/IKXRouter.sol";
import {DiracConstants} from "../libraries/DiracConstants.sol";
import {IMorpho, MarketParams} from "../interfaces/IMorpho.sol";
import {MorphoOpsLib} from "../libraries/MorphoOpsLib.sol";

contract Controller is
    Initializable,
    AccessControlUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable
{
    // ============ Role Constants ============
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    // ============ Core State Variables ============
    IERC20 public assetDeposit;
    address public ivault; // Orderly vault
    mapping(address => uint256) public userDeposits;
    uint256 public totalUsers;
    mapping(uint256 => Data.TradeCycle) internal _tradeCycles;
    uint256 public currentTradeCycleId;
    uint256 public totalTVL;

    // ============ Dolomite State Variables ============
    /// @notice Total BERA received (gas refunds)
    uint256 public totalReceived;
    /// @notice Collateral token (iBGT)
    IERC20 public collateralAsset;
    /// @notice Borrow token (USDC)
    IERC20 public borrowAsset;
    /// @notice Total iBGT deposited to Dolomite
    uint256 public totalCollateralDeposited;
    /// @notice Total USDC borrowed from Dolomite
    uint256 public totalAssetBorrowed;
    /// @notice Dolomite Isolation vault proxy address
    address public dolomiteIsolationProxy;

    /// @notice Interest buffer in basis points (default 500 = 5%)
    uint256 public interestBufferBps;

    /// @notice USDC balance tracked in Orderly (updated by operator)
    uint256 public totalAssetsInOrderly;

    /// @notice Whether a borrow position is currently open on Dolomite
    bool public isBorrowPositionOpen;

    /// @notice Reward token received from Dolomite staking
    IERC20 public rewardToken;

    /// @notice Accumulated Orderly losses (deposited - withdrawn)
    uint256 public accumulatedOrderlyPerte;

    // ============ Morpho State Variables ============
    /// @notice Which lending protocol this vault uses (default 0 = DOLOMITE)
    Data.LendingProtocol public lendingProtocol;
    /// @notice Morpho Blue core contract
    IMorpho public morpho;
    /// @notice Morpho oracle address for the market
    address public morphoOracle;
    /// @notice Morpho interest rate model address
    address public morphoIrm;
    /// @notice Morpho loan-to-value threshold
    uint256 public morphoLltv;

    /// @notice Which Dolomite swap router to use (OogaBooga or Odos)
    Data.DolomiteSwapRouter public dolomiteSwapRouter;

    /// @dev Reserved storage gap for future Controller upgrades
    uint256[41] private __gap;

    // ============ Dolomite Constants ============
    /// @notice Main vault account
    uint256 public constant MAIN_ACCOUNT = 0;
    /// @notice Borrow account - isolates borrow risk
    uint256 public constant BORROW_ACCOUNT = 123;

    // ============ Dolomite Protocol Addresses (storage) ============
    IDolomiteMargin public dolomiteMargin;
    IDepositWithdrawalRouter public depositWithdrawalRouter;
    IBorrowPositionRouter public borrowPositionRouter;
    IGenericTraderRouter public genericTraderRouter;
    IKXRouter public kxRouter;

    // ============ Market IDs (storage) ============
    uint256 public collateralMarketId;
    uint256 public borrowMarketId;
    uint256 public pricingMarketId;

    // ============ Mode ============
    bool public isIsolationMode;

    // ============ Isolation mode specific ============
    uint256 public isolationMarketId;
    address public unwrapperTrader;
    address public oogaAdapter;
    address public oogaExecutor;
    address public odosTrader;

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    /**
     * @notice Pauses all contract operations.
     * @dev Callable only by the admin.
     */

    function __Controller_init(
        Data.VaultConfig calldata config
    ) internal onlyInitializing {
        if (config.lendingProtocol == Data.LendingProtocol.DOLOMITE) {
            if (config.dolomiteMargin == address(0)) {
                revert Events.ZeroAddress();
            }
        } else {
            if (config.morpho == address(0)) {
                revert Events.ZeroAddress();
            }
        }

        __Controller_initBase(
            config.assetDeposit,
            config.collateralAsset,
            config.borrowAsset,
            config.orderlyVault
        );

        lendingProtocol = config.lendingProtocol;

        if (config.lendingProtocol == Data.LendingProtocol.DOLOMITE) {
            // Dolomite protocol addresses
            dolomiteMargin = IDolomiteMargin(config.dolomiteMargin);
            depositWithdrawalRouter = IDepositWithdrawalRouter(config.depositWithdrawalRouter);
            borrowPositionRouter = IBorrowPositionRouter(config.borrowPositionRouter);
            genericTraderRouter = IGenericTraderRouter(config.genericTraderRouter);
            kxRouter = IKXRouter(config.kxRouter);

            // Market IDs
            collateralMarketId = config.collateralMarketId;
            borrowMarketId = config.borrowMarketId;
            pricingMarketId = config.pricingMarketId;

            // Mode
            isIsolationMode = config.isIsolationMode;
            isolationMarketId = config.isolationMarketId;

            // Swap router
            dolomiteSwapRouter = config.dolomiteSwapRouter;
        } else {
            // Morpho Blue
            morpho = IMorpho(config.morpho);
            morphoOracle = config.morphoOracle;
            morphoIrm = config.morphoIrm;
            morphoLltv = config.morphoLltv;
        }

    }

    /// @notice Base init shared by all vault types (Dolomite, Morpho, etc.)
    function __Controller_initBase(
        address _assetDeposit,
        address _collateralAsset,
        address _borrowAsset,
        address _orderlyVault
    ) internal onlyInitializing {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(OPERATOR_ROLE, msg.sender);
        __AccessControl_init();
        __Pausable_init();
        __ReentrancyGuard_init();

        if (_assetDeposit == address(0)) {
            revert Events.ZeroAddress();
        }

        totalTVL = 0;
        ivault = _orderlyVault;
        assetDeposit = IERC20(_assetDeposit);
        collateralAsset = IERC20(_collateralAsset);
        borrowAsset = IERC20(_borrowAsset);
        interestBufferBps = 500; // 5% default
    }

    function emergencyPause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    /**
     * @notice Unpauses contract operations.
     * @dev Callable only by the admin.
     */
    function emergencyUnpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    function setInterestBufferBps(uint256 _bps) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_bps > DiracConstants.BPS_SCALE / 2) revert Events.InvalidBufferBps(); // max 50%
        interestBufferBps = _bps;
        emit Events.InterestBufferUpdated(_bps);
    }

    function setRewardToken(address _token) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_token == address(0)) revert Events.ZeroAddress();
        rewardToken = IERC20(_token);
    }

    function setTotalAssetsInOrderly(uint256 _amount) external onlyRole(OPERATOR_ROLE) {
        uint256 oldAmount = totalAssetsInOrderly;
        totalAssetsInOrderly = _amount;
        emit Events.OrderlyAssetsUpdated(oldAmount, _amount);
    }

    function setDolomiteSwapRouter(Data.DolomiteSwapRouter _router) external onlyRole(DEFAULT_ADMIN_ROLE) {
        dolomiteSwapRouter = _router;
    }

    /**
     * @notice Modifier to restrict function execution to the admin role.
     * @param status The required trade cycle status for the operation.
     */
    modifier onlyTradeCycle(Data.TradeCycleStatus status) {
        _checkTradeCycle(status);
        _;
    }

    modifier whenTradeClosed() {
        _checkTradeClosed();
        _;
    }

    modifier onlyDolomite() {
        _checkDolomite();
        _;
    }

    modifier onlyMorpho() {
        _checkMorpho();
        _;
    }

    function _checkTradeCycle(Data.TradeCycleStatus status) internal view {
        if (_tradeCycles[currentTradeCycleId].status != status) {
            revert Events.OperationFailed();
        }
    }

    function _checkTradeClosed() internal view {
        Data.TradeCycleStatus status = _tradeCycles[currentTradeCycleId].status;
        if (
            status != Data.TradeCycleStatus.INIT &&
            status != Data.TradeCycleStatus.CLOSED
        ) {
            revert Events.OperationFailed();
        }
    }

    function _checkDolomite() internal view {
        if (lendingProtocol != Data.LendingProtocol.DOLOMITE) revert Events.WrongLendingProtocol();
    }

    function _checkMorpho() internal view {
        if (lendingProtocol != Data.LendingProtocol.MORPHO) revert Events.WrongLendingProtocol();
    }

    /**
     * @notice Ends the current trade cycle.
     * @dev Marks the current cycle as ENDED, records the ending timestamp, increments the cycle ID, and emits a TradeCycleEnded event.
     */
    function initializeCycle()
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        whenNotPaused
    {
        Data.TradeCycleStatus currentStatus = _tradeCycles[currentTradeCycleId].status;
        if (currentStatus != Data.TradeCycleStatus.INIT && currentStatus != Data.TradeCycleStatus.CLOSED) {
            revert Events.CycleNotClosed();
        }
        currentTradeCycleId = 0;
        Data.TradeCycle storage tradeCycle = _tradeCycles[currentTradeCycleId];
        tradeCycle.status = Data.TradeCycleStatus.INIT;
        emit Events.TradeCycleInit(currentTradeCycleId);
    }

    /**
     * @notice Creates a new trade cycle.
     * @dev Callable only by the admin when the trade cycle is closed and the contract is not paused.
     * @param _duration The duration of the trade cycle in seconds.
     */
    function startTradeCycle(
        uint256 _duration
    ) external onlyRole(DEFAULT_ADMIN_ROLE) whenTradeClosed whenNotPaused {
        if (_duration < DiracConstants.MIN_TRADE_CYCLE_DURATION) revert Events.OperationFailed();
        currentTradeCycleId = currentTradeCycleId + 1;
        Data.TradeCycle storage tradeCycle = _tradeCycles[currentTradeCycleId];
        tradeCycle.AmountAvailable = assetDeposit.balanceOf(address(this));
        tradeCycle.status = Data.TradeCycleStatus.OPEN;
        tradeCycle.startedAt = uint40(block.timestamp);
        tradeCycle.endedAt = uint40(block.timestamp + _duration);

        emit Events.TradeCycleStarted(
            currentTradeCycleId,
            tradeCycle.AmountAvailable,
            tradeCycle.startedAt,
            tradeCycle.endedAt
        );
    }

    /**
     * @notice Updates the trade cycle duration.
     * @dev Callable only by the admin.
     * @param _newTradeCycleEndDate The new end date for the trade cycle.
     */
    function updateTradeCycleDuration(
        uint40 _newTradeCycleEndDate
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        Data.TradeCycle storage tradeCycle = _tradeCycles[currentTradeCycleId];
        if (uint40(block.timestamp) > _newTradeCycleEndDate) {
            revert Events.InvalidEndDate();
        }

        tradeCycle.endedAt = _newTradeCycleEndDate;
    }

    /**
     * @notice Requests to end the current trade cycle.
     * @dev Only callable by the admin when the trade cycle status is OPEN and the contract is not paused.
     */
    function requestToEndTradeCycle()
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.OPEN)
        whenNotPaused
    {
        Data.TradeCycle storage tradeCycle = _tradeCycles[currentTradeCycleId];
        tradeCycle.status = Data.TradeCycleStatus.PENDING;

        emit Events.TradeCyclePendingEnd(currentTradeCycleId);
    }

    /**
     * @notice Ends the current trade cycle.
     * @dev Only callable by the admin when the trade cycle status is PENDING and the contract is not paused.
     */

    function endTradeCycle()
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        onlyTradeCycle(Data.TradeCycleStatus.PENDING)
        whenNotPaused
    {
        Data.TradeCycle storage tradeCycle = _tradeCycles[currentTradeCycleId];
        tradeCycle.status = Data.TradeCycleStatus.CLOSED;
        tradeCycle.endedAt = uint40(block.timestamp);
        emit Events.TradeCycleEnded(currentTradeCycleId, tradeCycle.endedAt);
    }

    // ============ View Functions ============

    function tradeCycles(uint256 _cycleId) external view returns (Data.TradeCycle memory) {
        return _tradeCycles[_cycleId];
    }

    function getCyclePositions(uint256 _cycleId) external view returns (Data.Position[] memory) {
        return _tradeCycles[_cycleId].positions;
    }

    function getCyclePositionCount(uint256 _cycleId) external view returns (uint256) {
        return _tradeCycles[_cycleId].positions.length;
    }

    // ============ Internal Helpers ============

    function _isTradeClosed() internal view returns (bool) {
        Data.TradeCycleStatus status = _tradeCycles[currentTradeCycleId].status;
        return status == Data.TradeCycleStatus.INIT || status == Data.TradeCycleStatus.CLOSED;
    }

    function _recordPosition(Data.OperationType _type, uint256 _amount) internal {
        _tradeCycles[currentTradeCycleId].positions.push(Data.Position({
            operationType: _type,
            timestamp: block.timestamp,
            amount: _amount
        }));
        emit Events.PositionRecorded(currentTradeCycleId, uint8(_type), _amount);
    }

    function _buildMarketParams() internal view returns (MarketParams memory) {
        return MarketParams({
            loanToken: address(borrowAsset),
            collateralToken: address(collateralAsset),
            oracle: morphoOracle,
            irm: morphoIrm,
            lltv: morphoLltv
        });
    }

    function _buildMorphoContext() internal view returns (MorphoOpsLib.MorphoContext memory) {
        return MorphoOpsLib.MorphoContext({
            morpho: morpho,
            collateralAsset: collateralAsset,
            borrowAsset: borrowAsset,
            marketParams: _buildMarketParams(),
            interestBufferBps: interestBufferBps
        });
    }
}
