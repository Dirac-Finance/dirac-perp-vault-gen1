// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {VaultTypes} from "./IOrderly.sol";
import {IKXRouter} from "./IKXRouter.sol";
import {Data} from "../data/Data.sol";
import {IDolomiteMargin, IDepositWithdrawalRouter, IBorrowPositionRouter, IGenericTraderRouter} from "./IDolomite.sol";
import {IMorpho} from "./IMorpho.sol";

interface IDiracHoneyPotV1 is IERC4626 {

    // ============================================
    // Initialization
    // ============================================

    function initialize(Data.VaultConfig calldata config) external;

    // ============================================
    // ERC4626 Vault Functions (Overridden)
    // ============================================

    function deposit(uint256 _assets, address _receiver) external returns (uint256 shares);
    function mint(uint256 _shares, address _receiver) external returns (uint256 assets);
    function withdraw(uint256 _assets, address _receiver, address _owner) external returns (uint256 shares);
    function redeem(uint256 _shares, address _receiver, address _owner) external returns (uint256 assets);

    // ============================================
    // Swap Functions
    // ============================================

    function swap(
        address tokenIn, uint256 amountIn,
        address tokenOut, uint256 minAmountOut,
        address router, bytes calldata data
    ) external;

    // ============================================
    // Orderly Functions
    // ============================================

    function delegateSigner(VaultTypes.VaultDelegate calldata data) external;
    function depositToOrderly(VaultTypes.VaultDepositFE calldata data, uint256 fee) external;

    // ============================================
    // Unified Lending Functions
    // ============================================

    function supplyCollateral(uint256 _amount) external;
    function borrow(uint256 _borrowAmount) external;
    function repayDebt(uint256 _amount) external;
    function withdrawCollateral(uint256 _amount) external;

    // ============================================
    // Repay Debt With Collateral (Unified)
    // ============================================

    function repayDebtWithCollateral(uint256 minAmountOut, bytes calldata data) external;

    // ============================================
    // Dolomite-Only Functions
    // ============================================

    function claimRewardsFromDolomite() external;

    // ============================================
    // Setters
    // ============================================

    function setInterestBufferBps(uint256 _bps) external;
    function setTotalAssetsInOrderly(uint256 _amount) external;
    function setDolomiteAddresses(address _unwrapperTrader, address _oogaAdapter, address _oogaExecutor, address _odosTrader, address _isolationProxy) external;
    function setMorphoParams(address _morpho, address _oracle, address _irm, uint256 _lltv) external;
    function setDolomiteSwapRouter(Data.DolomiteSwapRouter _router) external;
    function withdrawETH(address payable _to, uint256 _amount) external;
    function setAllowedTrader(address _trader, bool _allowed) external;
    function setRewardToken(address _token) external;
    function rescueToken(address _token, address _to) external;

    // ============================================
    // Trade Cycle Control Functions
    // ============================================

    function initializeCycle() external;
    function startTradeCycle(uint256 _duration) external;
    function updateTradeCycleDuration(uint40 _newTradeCycleEndDate) external;
    function requestToEndTradeCycle() external;
    function endTradeCycle() external;

    // ============================================
    // Emergency Functions
    // ============================================

    function emergencyPause() external;
    function emergencyUnpause() external;

    // ============================================
    // View Functions - Positions
    // ============================================

function getPosition(bool main) external view returns (uint256 collateral, uint256 borrowed);
function getCyclePositions(uint256 _cycleId) external view returns (Data.Position[] memory positions);
    function getCyclePositionCount(uint256 _cycleId) external view returns (uint256 count);
    function getLeverageRatio() external view returns (uint256);

    // ============================================
    // View Functions - State Variables
    // ============================================

    function lendingProtocol() external view returns (Data.LendingProtocol);
    function totalReceived() external view returns (uint256);
    function collateralAsset() external view returns (IERC20);
    function borrowAsset() external view returns (IERC20);
    function totalCollateralDeposited() external view returns (uint256);
    function totalAssetBorrowed() external view returns (uint256);
    function interestBufferBps() external view returns (uint256);
    function totalAssetsInOrderly() external view returns (uint256);
    function userDeposits(address user) external view returns (uint256);
    function totalUsers() external view returns (uint256);
    function totalTVL() external view returns (uint256);
    function allowedTraders(address trader) external view returns (bool);
    function ivault() external view returns (address);
    function assetDeposit() external view returns (IERC20);
    function rewardToken() external view returns (IERC20);
    function tradeCycles(uint256 tradeCycleId) external view returns (Data.TradeCycle memory);
    function currentTradeCycleId() external view returns (uint256);

    // ============================================
    // Protocol Config (Storage)
    // ============================================

    function dolomiteMargin() external view returns (IDolomiteMargin);
    function depositWithdrawalRouter() external view returns (IDepositWithdrawalRouter);
    function borrowPositionRouter() external view returns (IBorrowPositionRouter);
    function genericTraderRouter() external view returns (IGenericTraderRouter);
    function kxRouter() external view returns (IKXRouter);
    function collateralMarketId() external view returns (uint256);
    function borrowMarketId() external view returns (uint256);
    function pricingMarketId() external view returns (uint256);
    function isIsolationMode() external view returns (bool);
    function isolationMarketId() external view returns (uint256);
    function morpho() external view returns (IMorpho);
    function morphoOracle() external view returns (address);
    function morphoIrm() external view returns (address);
    function morphoLltv() external view returns (uint256);
    function dolomiteSwapRouter() external view returns (Data.DolomiteSwapRouter);

    // ============================================
    // Constants
    // ============================================

    function MAIN_ACCOUNT() external view returns (uint256);
    function BORROW_ACCOUNT() external view returns (uint256);
    function OPERATOR_ROLE() external view returns (bytes32);
    function DEFAULT_ADMIN_ROLE() external view returns (bytes32);
}
