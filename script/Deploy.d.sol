// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;


import {Script} from "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TransferHelper} from "@uniswap/v3-periphery/contracts/libraries/TransferHelper.sol";
import   "forge-std/Console.sol";
import {IVault, VaultTypes} from "../src/interfaces/IOrderly.sol";
import {IKXRouter} from "../src/interfaces/IKXRouter.sol";
import { Upgrades } from "openzeppelin-foundry-upgrades/Upgrades.sol";
import { Options } from "openzeppelin-foundry-upgrades/Options.sol";
import { TransparentUpgradeableProxy, ITransparentUpgradeableProxy } from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import { ProxyAdmin } from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {DiracHoneyPotV1} from "../src/contracts/DiracHoneyPotV1.sol";
import {DiracUp} from "../src/contracts/DiracUp.sol";

import {IDolomiteMargin} from "../src/interfaces/IDolomite.sol";
import {Data} from "../src/data/Data.sol";

contract DeployDirac is Script{

    address internal _ivault= 0x816f722424B49Cf1275cc86DA9840Fbd5a6167e9;
    IERC20 internal _assetDeposit= IERC20(0x549943e04f40284185054145c6E4e9568C1D3241);
    address internal _collateralAsset = 0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b;
    address internal _borrowAsset = 0x549943e04f40284185054145c6E4e9568C1D3241;
    address internal isolate = 0x37CC1a9E5a7d37e8EC15e0031F37DbA2Ca7928f8;
    address internal isonlate2 = 0x3b971ce21fBf2Ce97f9B5a158e7de688f7E344d8;

    constructor(){

    }

    function run() public {
        //deploy(); // 0x153C9c329C2a2AEc9935c97A7AeFE6763eA5aF79

        //address vault =  0x18911Ea60B532888b9F9cfe8F65b61C051f3D0b2;
        //address vault = 0x5F1b421f0aa32855bfA19B1ebC295F727D66ec12;
        address vault = 0x2585DD5a8fC0F868a2a1458B3520FE7B66E244A9;

        //revertUpgrade(vault, 0x1642584e29f4fd794ADC93D37c9565cdA68913E8);
        // Step 1: Withdraw collateral from main account
        //withdrawCollateralFromDolomite(vault, 0);
        //getAllowedTraders(vault);
        //setAllowedTrader(vault, 0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7, true);
        //startTradeCycle(vault, 100 days);
        //upgrade(vault);
        /*
        bytes memory data_ =  hex"73fc4457000000000000000000000000000000000000000000000000000000000000002000000000000000000000000000000000000000000000000000000000000003f1037a01a0eb109d3935ea00b90b6ebe56e4606a1cdacf0b98549943e04f40284185054145c6e4e9568c1d3241ac03caba51e17c86c921e1f6cbfbdc91f8bb2e6be000d4c000d9f800e2e800e4a6166863f7388040bff91632e947937cdf71f123ca41bdd62513ddbffc5699cf5646fc5f7083f432e48a2f1288adddeaccd9931d8c159a60852ff1217fd9a3341c0000e069a07cc4c00b0e7366092771c3f800e807a120060300e3128acb08f80100000000000000000000000000000000000000000000000000000001000276a400000000000000000000000000000000000000000000000000000000000000a00000000000000000000000000000000000000000000000000000000000000014549943e04f40284185054145c6e4e9568c1d32410000000000000000000000000100eb060300ef0300e30400f10080b16ffd445d3c785476f87017b79423ec9057406b00070a000000000000000000000000000000000000000000000000000000000000030194050020000000000000000000000000fffd8963efd1fc6a506488495d951d5263988d2500000000000000000000000000000000000000000000000000000000000000a00000000000000000000000000000000000000000000000000000000000000014fcbd14dc51f0a4d49d5e53c2e0950e0bc26d0dce0000000000000000000000000100eb0603008a0500400401bb0080901c19842e400c6a0c214dc0960f84fcfd4ee3d003019405006000000000000000000000000000000000000000000000000000000001000276a400000000000000000000000000000000000000000000000000000000000000a0000000000000000000000000000000000000000000000000000000000000001469696969696969696969696969696969696969690000000000000000000000000100eb060300ef0500a0040264008005f8c238d14ecebd26b0c24e0e968f5cfbdc00a40301940500e0020070000206070706000000000000000000000000000000000000000000000000000000c00b2b0a8b44b8a6a103031005012003033100020a0b0000000000000000000000000000000000000000000000000000000000030343050140030331eda49bce2f38d284f839be1f4f2e23e6c7cc7dbd02007002036d05016000050607080700000000000000000000000000000000000000000000000000000003038a05014003033105012002007002004805018002000000e700eb000000004001710180018007002001b501bb0000000040023b024a024a070020025e0264000000004002e402f302f30700200307030d0000060020030d03100000080020033a034300000700200364036d00000300000381038a000008002003ab03b7000003000003b703c00000000000000000000000000000000000";
        IKXRouter.SwapData memory swapData = IKXRouter.SwapData({
                 router : address(0x52BeBb970697476313AE2B3383F40d4aFD4aD9D3),
                 data : data_
        });
        IKXRouter.FeeData memory feeData = IKXRouter.FeeData({
            feeQuote : 800643225710996657,
            surplusFeeBps : 0,
            refCode : 0,
            referrerFeeBps : 0
        });
        */
        //swap(vault,0x549943e04f40284185054145c6E4e9568C1D3241  ,false, 500000,0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b,false,796701066168594884, swapData, feeData);

        //setOperators(vault);
        //startTradeCycle(vault, 30 days);
        //supplyCollateralToDolomite(vault, 801928163243476143);
        //borrowAssetFromDolomite(vault, 250596);
        //setDolomiteIsolationProxy(vault, 0xFB7BEDF2b7d9D93F892C7142409e5b33E17ca560);
        //repayDebtToDolomite(vault, 0);
        //withdrawCollateralFromDolomite(vault, 34 ether);
        //claimRewardsFromDolomite(vault, proxy)
        //addOperator(vault, 0x22F739E78BC67A5dc3222e97b7f01062e3e5869f);

        //upgrade(vault);

        //transfersToDelegator(vault,0x194534c6690e83A12CEE569B5E2E0115c1F8e4a5,3000000);
        //updateVariable(vault, _ivault, address(_assetDeposit));
        //getBrokerHash("KodiakFi");

        /*
        bytes32  brokerHash_ = keccak256(abi.encodePacked("honeypot"));
        bytes32 tokenHash_ = 0xd6aca1be9729c13d677335161321649cccae6a591554772516700f986f942eaa;
        bytes32 accountId_ = 0x9b185cadabb9f6b8375d4396d5577d5558958e40c6a6178ab3f25119e76f2b72; 

        VaultTypes.VaultDepositFE memory depositData = VaultTypes.VaultDepositFE({
                        accountId : accountId_,
                        brokerHash : brokerHash_,
                        tokenHash : tokenHash_,
                        tokenAmount : 10000000
        });

        depositToOrderly(vault,depositData, 0.1 ether);
        */
        
        /*
        VaultTypes.VaultWithdraw2Contract memory withdraw = VaultTypes.VaultWithdraw2Contract({

            vaultType : VaultTypes.VaultEnum.UserVault,
            accountId : accountId_,
            brokerHash : hash_,
            tokenHash : tokenHash_,
            tokenAmount : 1000000,
             fee : 0.1 ether,
             sender : 0xacD8B8DF59BA4b7c8d69617400c0EA61e3704cFa,
             receiver :0xFdFC9F12336974A60ae0c0918ceB8AEC73BdA716,
             withdrawNonce :1,
             clientId :0
    });

        withdrawToContract(vault, withdraw);

        */
        //startTradeCycle(vault, 1000 days );
        setDolomiteIsolationProxy(vault, 0x59f89075F2eFFe734e2e28890b1d7Bfb16b3Eb70);

        //requestToEndTradeCycle(vault);
        //endTradeCycle(vault);

        //claimRewardsFromDolomite(vault);
        //repayDebtToDolomite(vault, 13206432);
        //getDebtAccountBalanceFromDolomite(vault);
        //withdrawCollateralFromDolomite(vault,36 ether);
        //withdraw(vault, 22000000);

        // TODO: replace pathDefinition with actual OogaBooga /v1/swap API response
        bytes memory pathDefinition_ = hex"549943e04f40284185054145c6E4e9568C1D32410000000000000000000000000000000000000000000000000000000000000001151e3f0000000000000000000000000000000000000000000000000000000000bbb4a4000000000000000000000000000000000000000000000000000000000114b7d601ac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b01ffff018fef9a691fd602a5c751e241aa96dded1aad06cb0027F66bA3fDa600239F48526Bb26A1F8D5700ccf700019b6761bf2397Bb5a6624a856cC84A3A14Dcd3fe502eeee01fcb24b3b7e87e3810b150d25d5964c566d9a2b6f0027F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff01f41770d8f5504c5b00e761fe7d73df4b386cccef0027F66bA3fDa600239F48526Bb26A1F8D5700ccf70001696969696969696969696969696969696969696902f776014866dd95a3bc4eb40dd1b659489e3410dae3287f0027F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff00ACFBaA2Dd79818c32804c5d79ec63079D1291E830127F66bA3fDa600239F48526Bb26A1F8D5700ccf7000bb801FCBD14DC51f0A4d49d5E53C2E0950e0bC26d0Dce01ffff01d667467e27cd3ff1845f08c2d9e638b57ddc75c30027F66bA3fDa600239F48526Bb26A1F8D5700ccf700";
        uint256 minAmountOut_ = 17797990; // TODO: set slippage protection
        uint256 expectedAmountOut_ = 18161215; // TODO: set expected output from OogaBooga quote
        //repayDebtWithCollateral(vault, minAmountOut_, expectedAmountOut_, pathDefinition_);
        //withdraw(vault, 18892410);

        //requestToEndTradeCycle(vault);
        //endTradeCycle(vault);
        //withdraw(vault, 13000000);
        //startTradeCycle(vault, 100 days);
        //upgrade(vault);
        //getDebtAccountBalanceFromDolomite(vault);
        //getMainAccountBalanceFromDolomite(vault);

        //deploy();
        //addOperator(vault, 0x22F739E78BC67A5dc3222e97b7f01062e3e5869f);

        //initialisation(vault);
        //deposit(vault, 20000000, 0xC9104F69637C03D2646bF8225fcBb796C148D543, address(_assetDeposit));
        //setAllowedTrader(vault, 0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7, true);
        //setDolomiteIsolationProxy(vault, 0x53C1AC6226c780807bcEDcb12bb38fB93892417d);

    }


    function deploy() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 implementation = new DiracHoneyPotV1();
        console.log("Implementation:");
        console.logAddress(address(implementation));

        // Berachain isolate mode config (legacy)
        Data.VaultConfig memory config = Data.VaultConfig({
            name: "Dirac Honeypot Perpetual Vault",
            symbol: "DHPV",
            assetDeposit: address(_assetDeposit),
            collateralAsset: _collateralAsset,
            borrowAsset: _borrowAsset,
            dolomiteMargin: 0x003Ca23Fd5F0ca87D01F6eC6CD14A8AE60c2b97D,
            depositWithdrawalRouter: 0xf8b2c637A68cF6A17b1DF9F8992EeBeFf63d2dFf,
            borrowPositionRouter: 0xF579b345cdA0860668b857De10ABD62442133D0F,
            genericTraderRouter: 0x7b61CbA306CfdB02493b94757143132B1b72Bc6b,
            kxRouter: 0x43Dac637c4383f91B4368041E7A8687da3806Cae,
            collateralMarketId: 38,
            borrowMarketId: 2,
            pricingMarketId: 34,
            isIsolationMode: true,
            isolationMarketId: 38,
            orderlyVault: _ivault
        });

        bytes memory initData = abi.encodeCall(
            DiracHoneyPotV1.initialize,
            (config)
        );

        TransparentUpgradeableProxy proxy = new TransparentUpgradeableProxy(
            address(implementation),
            deployer,
            initData
        );

        console.log("Proxy:");
        console.logAddress(address(proxy));

        // ProxyAdmin auto-deployed by OZ TransparentUpgradeableProxy
        bytes32 ADMIN_SLOT = 0xb53127684a568b3173ae13b9f8a6016e243e63b6e8ee1178d6a717850b5d6103;
        address proxyAdmin = address(uint160(uint256(vm.load(address(proxy), ADMIN_SLOT))));
        console.log("ProxyAdmin:");
        console.logAddress(proxyAdmin);

        vm.stopBroadcast();
    }

    function getVault(address vault) internal pure returns (DiracHoneyPotV1) {
        return DiracHoneyPotV1(payable(vault));
    }

    function upgrade(address proxyAddress) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        Options memory opts;
        opts.unsafeSkipAllChecks = true;

        Upgrades.upgradeProxy(
            proxyAddress,
            "DiracUp.sol",
            "",
            opts
        );
        vm.stopBroadcast();
    }
    function revertUpgrade(address proxyAddress, address proxyAdminAddress, address oldImplementation) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        ProxyAdmin(proxyAdminAddress).upgradeAndCall(
            ITransparentUpgradeableProxy(proxyAddress),
            oldImplementation,
            ""
        );

        vm.stopBroadcast();
        console.log("Reverted to old implementation:");
        console.logAddress(oldImplementation);
    }

    function transferOwnership(address vault, address newOwner) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);


        getVault(vault).grantRole(0x00, newOwner);
        getVault(vault).grantRole(keccak256("OPERATOR_ROLE"), newOwner);
        //instance.renounceRole(0x00, msg.sender);

        vm.stopBroadcast();
    }

    function initialisation(address vault) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        getVault(vault).initializeCycle();
        vm.stopBroadcast();
    }
    function addOperator(address vault, address newOperator) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).grantRole(keccak256("OPERATOR_ROLE"), newOperator);
        vm.stopBroadcast();
    }

    function removeOperator(address vault, address operator) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        getVault(vault).revokeRole(keccak256("OPERATOR_ROLE"), operator);

        vm.stopBroadcast();
    }

// ============= Trade Cycle Management =============

    function startTradeCycle(address vault, uint256 duration) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        getVault(vault).startTradeCycle(duration);
        vm.stopBroadcast();
    }

    function requestToEndTradeCycle(address vault) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).requestToEndTradeCycle();
        vm.stopBroadcast();
    }

    function endTradeCycle(address vault) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        getVault(vault).endTradeCycle();

        vm.stopBroadcast();
    }

    function deposit(address vault, uint256 amount, address user, address token) public {
        uint256 userPrivateKey = vm.envUint("USER_PRIVATE_KEY");

        vm.startBroadcast(userPrivateKey);

        TransferHelper.safeApprove(address(token), vault, amount);
        getVault(vault).deposit(amount,user);
        vm.stopBroadcast();
    }


    function withdraw(address vault, uint256 amount) public {
        uint256 userPrivateKey = vm.envUint("USER_PRIVATE_KEY");
        address user = vm.addr(userPrivateKey);
        vm.startBroadcast(userPrivateKey);


        getVault(vault).withdraw(amount, user, user);
        vm.stopBroadcast();
    }

    function swap(address contractAddress,address tokenIn, bool wrapIn, uint256 amountIn, address tokenOut, bool unwrapOut, uint256 minAmountOut, IKXRouter.SwapData memory swapDatas, IKXRouter.FeeData memory feeDatas) public{

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(contractAddress).swapKodiak(tokenIn, wrapIn, amountIn, tokenOut, unwrapOut, minAmountOut, swapDatas, feeDatas);
        vm.stopBroadcast();
    }

    function delegate(address  vault ,VaultTypes.VaultDelegate memory data) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).delegateSigner(data);
        vm.stopBroadcast();
    }

    function depositToOrderly(address  vault, VaultTypes.VaultDepositFE memory data, uint256  fee) public{
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
            getVault(vault).depositToOrderly(data, fee);
        vm.stopBroadcast();
    }

    function supplyCollateralToDolomite(address vault,uint256 _amount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).supplyCollateralToDolomite(_amount);
        vm.stopBroadcast();
    }

    function borrowAssetFromDolomite(address vault,uint256 _borrowAmount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).borrowAssetFromDolomite(_borrowAmount);
        vm.stopBroadcast();
    }

    function repayDebtToDolomite(address vault, uint256 _amount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).repayDebtToDolomite(_amount);
        vm.stopBroadcast();
    }

     function withdrawCollateralFromDolomite(address vault, uint256 _amount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).withdrawCollateralFromDolomite(_amount);
        vm.stopBroadcast();
    }

   function claimRewardsFromDolomite(address vault) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).claimRewardsFromDolomite();
        vm.stopBroadcast();
    }

    function setDolomiteIsolationProxy(address vault, address proxy) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setDolomiteIsolationProxy(proxy);
        vm.stopBroadcast();
    }

    function setRewardToken(address vault, address token) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setRewardToken(token);
        vm.stopBroadcast();
    }

    function setAllowedTrader(address vault, address trader, bool allowed) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setAllowedTrader(trader, allowed);
        vm.stopBroadcast();
    }

    function repayDebtWithCollateral(
        address vault,
        uint256 minAmountOut,
        uint256 expectedAmountOut,
        bytes memory pathDefinition
    ) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).repayDebtWithCollateral(minAmountOut, expectedAmountOut, pathDefinition);
        vm.stopBroadcast();
    }

    function _readImplConstants() internal view {
        // Read from implementation directly to avoid proxy selector collision
        address impl = 0x588A81bC3fd7D2af47bbaB67A70903aEd3de869E;
        (bool ok1, bytes memory d1) = impl.staticcall(abi.encodeWithSignature("DOLOMITE_OOGA_ADAPTER()"));
        (bool ok2, bytes memory d2) = impl.staticcall(abi.encodeWithSignature("OOGABOOGA_EXECUTOR()"));
        console.log("DOLOMITE_OOGA_ADAPTER:");
        if (ok1) console.logAddress(abi.decode(d1, (address)));
        else console.log("FAILED (selector collision)");
        console.log("OOGABOOGA_EXECUTOR:");
        if (ok2) console.logAddress(abi.decode(d2, (address)));
        else console.log("FAILED (selector collision)");
    }

    function readAllVariables(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);

        console.log("============================================");
        console.log("=== ALL STATE VARIABLES ON-CHAIN ===");
        console.log("============================================");

        // === ERC20/ERC4626 ===
        console.log("\n--- ERC20 / ERC4626 ---");
        console.log("name:", v.name());
        console.log("symbol:", v.symbol());
        console.log("decimals:", v.decimals());
        console.log("totalSupply:", v.totalSupply());
        console.log("totalAssets:", v.totalAssets());
        console.log("asset (underlying):");
        console.logAddress(v.asset());

        // === Core State (Controller) ===
        console.log("\n--- Core State ---");
        console.log("assetDeposit:");
        console.logAddress(address(v.assetDeposit()));
        console.log("ivault:");
        console.logAddress(v.ivault());
        console.log("totalUsers:", v.totalUsers());
        console.log("currentTradeCycleId:", v.currentTradeCycleId());
        console.log("totalTVL:", v.totalTVL());
        console.log("paused:", v.paused());

        // === Dolomite State ===
        console.log("\n--- Dolomite State ---");
        console.log("collateralAsset (iBGT):");
        console.logAddress(address(v.collateralAsset()));
        console.log("borrowAsset (USDC):");
        console.logAddress(address(v.borrowAsset()));
        console.log("totalCollateralDeposited:", v.totalCollateralDeposited());
        console.log("totalAssetBorrowed:", v.totalAssetBorrowed());
        console.log("dolomiteIsolationProxy:");
        console.logAddress(v.dolomiteIsolationProxy());
        console.log("interestBufferBps:", v.interestBufferBps());
        console.log("isBorrowPositionOpen:", v.isBorrowPositionOpen());

        // === Orderly State ===
        console.log("\n--- Orderly State ---");
        console.log("totalAssetsInOrderly:", v.totalAssetsInOrderly());
        console.log("accumulatedOrderlyPerte:", v.accumulatedOrderlyPerte());

        // === Misc ===
        console.log("\n--- Misc ---");
        console.log("totalReceived (BERA):", v.totalReceived());
        console.log("rewardToken:");
        console.logAddress(address(v.rewardToken()));

        // === Dolomite Config (storage) ===
        console.log("\n--- Dolomite Config ---");
        console.log("dolomiteMargin:");
        console.logAddress(address(v.dolomiteMargin()));
        console.log("isIsolationMode:", v.isIsolationMode());
        console.log("collateralMarketId:", v.collateralMarketId());
        console.log("borrowMarketId:", v.borrowMarketId());
        console.log("pricingMarketId:", v.pricingMarketId());
        console.log("isolationMarketId:", v.isolationMarketId());

        // === Dolomite Live Balances ===
        console.log("\n--- Dolomite Live Balances ---");
        (int256 mainCol, int256 mainUSDC) = v.getMainAccountBalanceFromDolomite();
        console.log("Main Account - diBGT:");
        console.logInt(mainCol);
        console.log("Main Account - USDC:");
        console.logInt(mainUSDC);

        (int256 debtCol, int256 debtUSDC) = v.getDebtAccountBalanceFromDolomite();
        console.log("Debt Account - diBGT:");
        console.logInt(debtCol);
        console.log("Debt Account - USDC:");
        console.logInt(debtUSDC);

        // === Contract Token Balances ===
        console.log("\n--- Contract Token Balances ---");
        (uint256 iBGTBal, uint256 usdcBal, uint256 depositBal) = v.getContractBalances();
        console.log("iBGT balance:", iBGTBal);
        console.log("USDC balance:", usdcBal);
        console.log("Deposit asset balance:", depositBal);
        console.log("BERA balance:", address(vault).balance);

        // === Roles ===
        console.log("\n--- Roles ---");
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        console.log("Deployer:");
        console.logAddress(deployer);
        console.log("isAdmin:", v.hasRole(0x00, deployer));
        console.log("isOperator:", v.hasRole(keccak256("OPERATOR_ROLE"), deployer));

        // === Trade Cycle Info ===
        console.log("\n--- Current Trade Cycle ---");
        uint256 cycleId = v.currentTradeCycleId();
        Data.TradeCycle memory cycle = v.tradeCycles(cycleId);
        console.log("Cycle status (0=INIT,1=OPEN,2=PENDING,3=CLOSED):", uint8(cycle.status));
        console.log("Cycle startedAt:", cycle.startedAt);
        console.log("Cycle endedAt:", cycle.endedAt);
        console.log("Cycle AmountAvailable:", cycle.AmountAvailable);

        // === Allowed Traders ===
        console.log("\n--- Allowed Traders ---");
        console.log("0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7:", v.allowedTraders(0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7));

        // === Expected Values (local) ===
        console.log("\n============================================");
        console.log("=== EXPECTED VALUES (LOCAL) ===");
        console.log("============================================");
        console.log("ivault expected: 0x816f722424B49Cf1275cc86DA9840Fbd5a6167e9");
        console.log("assetDeposit expected: 0x549943e04f40284185054145c6E4e9568C1D3241");
        console.log("collateralAsset expected: 0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b");
        console.log("borrowAsset expected: 0x549943e04f40284185054145c6E4e9568C1D3241");
        console.log("dolomiteIsolationProxy expected: see isolate/isonlate2 in script");
        console.log("interestBufferBps expected: 500");
        console.log("============================================");
    }

    function borrowHalfCollateral(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);
        IDolomiteMargin dolomite = v.dolomiteMargin();

        // Get collateral amount
        (int256 collateral, ) = v.getMainAccountBalanceFromDolomite();
        if (collateral <= 0) {
            console.log("No collateral to borrow against");
            return;
        }

        uint256 collateralMktId = v.isIsolationMode() ? v.isolationMarketId() : v.collateralMarketId();
        uint256 borrowMktId = v.borrowMarketId();

        uint256 collateralPrice = dolomite.getMarketPrice(collateralMktId).value;
        uint256 borrowPrice = dolomite.getMarketPrice(borrowMktId).value;

        // 40% of collateral value
        uint256 borrowUSDC = (uint256(collateral) * collateralPrice * 40) / (100 * borrowPrice);

        console.log("=== Borrow Half Collateral ===");
        console.log("Collateral price:", collateralPrice);
        console.log("Borrow price:", borrowPrice);
        console.log("Collateral amount:", uint256(collateral));
        console.log("Borrow amount:", borrowUSDC);

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).borrowAssetFromDolomite(borrowUSDC);
        vm.stopBroadcast();

        console.log("Borrowed successfully!");
    }

    function withdrawAllFromDolomite(address vault) public {
        // 1. Log current position
        getDebtAccountBalanceFromDolomite(vault);

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 2. Check if debt exists
        (, int256 borrowBalance) = getVault(vault).getDebtAccountBalanceFromDolomite();

        if (borrowBalance < 0) {
            // Has debt: repay all (also withdraws collateral + excess USDC)
            console.log("Repaying debt and withdrawing all...");
            getVault(vault).repayDebtToDolomite(0);
        } else {
            // No debt: just withdraw collateral
            (int256 mainCollateral, ) = getVault(vault).getMainAccountBalanceFromDolomite();
            if (mainCollateral > 0) {
                console.log("No debt, withdrawing collateral:", uint256(mainCollateral));
                getVault(vault).withdrawCollateralFromDolomite(0);
            } else {
                console.log("Nothing to withdraw - position is empty");
            }
        }

        vm.stopBroadcast();
    }

    function debugVaultState(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);

        // Check trade cycle status
        uint256 cycleId = v.currentTradeCycleId();
        console.log("=== Vault Debug ===");
        console.log("Current cycle ID:", cycleId);

        // Check trade cycle status via raw call (avoid Position[] decode issue)
        (bool ok, bytes memory data) = vault.staticcall(abi.encodeWithSignature("tradeCycles(uint256)", cycleId));
        if (ok && data.length >= 32) {
            uint8 status = uint8(uint256(bytes32(data)));
            console.log("Cycle status (0=INIT,1=OPEN,2=PENDING,3=CLOSED):", status);
        }

        // Check internal counters
        (uint256 collateral, uint256 borrowed) = v.getDolomitePosition();
        console.log("totalCollateralDeposited:", collateral);
        console.log("totalAssetBorrowed:", borrowed);

        // Check roles
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        bool isOperator = v.hasRole(keccak256("OPERATOR_ROLE"), deployer);
        bool isAdmin = v.hasRole(0x00, deployer);
        console.log("Deployer is operator:", isOperator);
        console.log("Deployer is admin:", isAdmin);

        // Check isolation proxy
        address proxy = v.dolomiteIsolationProxy();
        console.log("Isolation proxy:");
        console.logAddress(proxy);

        // Check paused
        bool paused = v.paused();
        console.log("Paused:", paused);

        // Check Dolomite balance (view)
        (int256 mainCol, ) = v.getMainAccountBalanceFromDolomite();
        console.log("Dolomite main balance (view):");
        console.logInt(mainCol);

        // Check balance via broadcast context + try withdraw
        uint256 pk = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(pk);
        (int256 mainCol2, ) = v.getMainAccountBalanceFromDolomite();
        console.log("Dolomite main balance (broadcast):");
        console.logInt(mainCol2);

        if (mainCol2 > 0) {
            console.log("Attempting withdraw of:", uint256(mainCol2));
            try v.withdrawCollateralFromDolomite(uint256(mainCol2)) {
                console.log("Withdraw SUCCESS");
            } catch Error(string memory reason) {
                console.log("Withdraw FAILED (reason):", reason);
            } catch (bytes memory lowLevelData) {
                console.log("Withdraw FAILED (low-level):");
                console.logBytes(lowLevelData);
            }
        }
        vm.stopBroadcast();
    }

    function getMainAccountBalanceFromDolomite(address vault) public {
        (int256 collateralBalance, int256 borrowBalance) = getVault(vault).getMainAccountBalanceFromDolomite();
        console.log("=== Main Account ===");
        console.log("Collateral (diBGT):");
        console.logInt(collateralBalance);
        console.log("Borrow (USDC):");
        console.logInt(borrowBalance);
    }

    function getDebtAccountBalanceFromDolomite(address vault) public{
       // uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
       // vm.startBroadcast(deployerPrivateKey);
        (int256 collateralBalance, int256 borrowBalance) = getVault(vault).getDebtAccountBalanceFromDolomite();
        console.log("=== Debt Account ===");
        console.log("Collateral (diBGT):");
        console.logInt(collateralBalance);
        console.log("Borrow (USDC):");
        console.logInt(borrowBalance);
        //vm.stopBroadcast();
    }

    function checkAllowedTrader(address vault, address trader) public {
        bool allowed = getVault(vault).allowedTraders(trader);
        console.log("=== Allowed Trader ===");
        console.logAddress(trader);
        console.log("Allowed:", allowed);
    }

    function rescueToken(address vault, address token, address to) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).rescueToken(token, to);
        vm.stopBroadcast();
    }

    function getCycleHistory(address vault, uint256 cycleId) public {
        DiracHoneyPotV1 v = getVault(vault);
        Data.Position[] memory positions = v.getCyclePositions(cycleId);

        string[8] memory opNames = [
            "SWAP",
            "SUPPLY_COLLATERAL",
            "BORROW_ASSET",
            "DEPOSIT_ORDERLY",
            "WITHDRAW_ORDERLY",
            "REPAY_DEBT",
            "REPAY_DEBT_WITH_COLLATERAL",
            "WITHDRAW_COLLATERAL"
        ];

        console.log("=== Cycle", cycleId, "History ===");
        console.log("Total operations:", positions.length);

        for (uint256 i = 0; i < positions.length; i++) {
            console.log("---");
            console.log("Op #", i);
            console.log("  Type:", opNames[uint8(positions[i].operationType)]);
            console.log("  Amount:", positions[i].amount);
            console.log("  Timestamp:", positions[i].timestamp);
        }
    }

    function getAllowedTraders(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);
        console.log("=== Allowed Traders Check ===");

        address[5] memory traders = [
            0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7,
            0x34E08961BFF5FE27b44F814A470970dB6e90108A,
            0x27F66bA3fDa600239F48526Bb26A1F8D5700ccf7,
            0x2d4507003Ec7fCB2Bb8CC8f81E61740e249d417A,
            0xBDfa234cD3e53E0c1e898D5C26de3a5f5e559e49
        ];

        for (uint256 i = 0; i < traders.length; i++) {
            bool allowed = v.allowedTraders(traders[i]);
            console.logAddress(traders[i]);
            console.log("  Allowed:", allowed);
        }
    }

}
