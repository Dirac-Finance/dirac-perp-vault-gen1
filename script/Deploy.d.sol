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
import { ERC1967Proxy } from "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import {DiracHoneyPotV1} from "../src/contracts/DiracHoneyPotV1.sol";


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

        address vault =  0xA5daA3c24B8e04A97f7981a952a97Fa40a32f9Ce;
        //address vault =  0x6Fd044954F915Aa18C1e80dF7b4f1948D51Fe0b1;
        //initialisation(vault);
        //deposit(vault, 500000, 0xC9104F69637C03D2646bF8225fcBb796C148D543, 0x549943e04f40284185054145c6E4e9568C1D3241);
        //setAllowedTrader(vault, 0x43Dac637c4383f91B4368041E7A8687da3806Cae, true);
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
        repayDebtToDolomite(vault, 0);
        //withdrawCollateralFromDolomite(vault, 34 ether);
        //claimRewardsFromDolomite(vault, proxy)
        /*
        bytes32  brokerHash_ = keccak256(abi.encodePacked("honeypot"));
        console.log("brokerHash: ");
        console.logBytes32(brokerHash_);

        VaultTypes.VaultDelegate memory  data = VaultTypes.VaultDelegate({
            brokerHash: brokerHash_,
            delegateSigner: address(0xacD8B8DF59BA4b7c8d69617400c0EA61e3704cFa)
        });

        delegate(vault, data);
        */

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
        //startTradeCycle(vault, 30 days );

        //requestToEndTradeCycle(vault);
        //endTradeCycle(vault);

        //claimRewardsFromDolomite(vault);
        //repayDebtToDolomite(vault, 13206432);
        //getDebtAccountBalanceFromDolomite(vault);
        //withdrawCollateralFromDolomite(vault,36 ether);
        //withdraw(vault, 22000000);

    }


    function deploy() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 implementation = new DiracHoneyPotV1();
        console.log("Implementation:");
        console.logAddress(address(implementation));

        bytes memory initData = abi.encodeCall(
            DiracHoneyPotV1.initialize,
            (
                _ivault,
                _collateralAsset,
                _borrowAsset,
                _assetDeposit
            )
        );

        ERC1967Proxy proxy = new ERC1967Proxy(
            address(implementation),
            initData
        );

        console.log("Proxy:");
        console.logAddress(address(proxy));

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
            "DiracHoneyPotV1.sol",
            "",
            opts
        );
        vm.stopBroadcast();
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

    function setAllowedTrader(address vault, address trader, bool allowed) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setAllowedTrader(trader, allowed);
        vm.stopBroadcast();
    }

    function getDebtAccountBalanceFromDolomite(address vault) public{
       // uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
       // vm.startBroadcast(deployerPrivateKey);
        (int256 collateralBalance, int256 borrowBalance) = getVault(vault).getDebtAccountBalanceFromDolomite();
        console.log(collateralBalance);
        console.log(borrowBalance);
        //vm.stopBroadcast();
    }

    

}
