// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC4626} from "@openzeppelin/contracts/interfaces/IERC4626.sol";
import {VaultTypes} from "./IOrderly.sol";
import {IKXRouter} from "./IKXRouter.sol";
import {Data} from "../data/Data.sol";
import {IDolomiteMargin, IDepositWithdrawalRouter, IBorrowPositionRouter, IGenericTraderRouter} from "./IDolomite.sol";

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

    function swapKodiak(
        address tokenIn, bool wrapIn, uint256 amountIn,
        address tokenOut, bool unwrapOut, uint256 minAmountOut,
        IKXRouter.SwapData calldata swapDatas, IKXRouter.FeeData calldata feeDatas
    ) external;

    // ============================================
    // Orderly Functions
    // ============================================

    function delegateSigner(VaultTypes.VaultDelegate calldata data) external;
    function depositToOrderly(VaultTypes.VaultDepositFE calldata data, uint256 fee) external;

    // ============================================
    // Dolomite Functions (Isolate Mode)
    // ============================================

    function supplyCollateralToDolomite(uint256 _amount) external;
    function borrowAssetFromDolomite(uint256 _borrowAmount) external;
    function repayDebtToDolomite(uint256 _amount) external;
    function repayDebtWithCollateral(uint256 minAmountOut, uint256 expectedAmountOut, bytes calldata pathDefinition) external;
    function withdrawCollateralFromDolomite(uint256 _amount) external;
    function claimRewardsFromDolomite() external;

    // ============================================
    // Setters
    // ============================================

    function setInterestBufferBps(uint256 _bps) external;
    function setTotalAssetsInOrderly(uint256 _amount) external;
    function setDolomiteIsolationProxy(address _proxy) external;
    function setUnwrapperTrader(address _trader) external;
    function setOogaAdapter(address _adapter) external;
    function setOogaExecutor(address _executor) external;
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
    // View Functions - Dolomite Positions
    // ============================================

    function getDebtAccountBalanceFromDolomite() external view returns (int256 collateralBalance, int256 borrowBalance);
    function getMainAccountBalanceFromDolomite() external view returns (int256 collateralBalance, int256 borrowBalance);
    function getDolomitePosition() external view returns (uint256 collateral, uint256 borrowed);
    function getContractBalances() external view returns (uint256, uint256, uint256);
    function getCyclePositions(uint256 _cycleId) external view returns (Data.Position[] memory positions);
    function getCyclePositionCount(uint256 _cycleId) external view returns (uint256 count);
    function getLeverageRatio() external view returns (uint256);

    // ============================================
    // View Functions - State Variables
    // ============================================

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

    // ============================================
    // Constants
    // ============================================

    function MAIN_ACCOUNT() external view returns (uint256);
    function BORROW_ACCOUNT() external view returns (uint256);
    function OPERATOR_ROLE() external view returns (bytes32);
    function DEFAULT_ADMIN_ROLE() external view returns (bytes32);
}
