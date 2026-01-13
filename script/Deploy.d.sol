// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;


import {Script} from "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TransferHelper} from "@uniswap/v3-periphery/contracts/libraries/TransferHelper.sol";
import   "forge-std/Console.sol";
import {IVault, VaultTypes} from "../src/interfaces/IOrderly.sol";
import {IKXRouter} from "../src/interfaces/IKXRouter.sol";
import {DiracHoneypotUp} from "../src/contracts/DiracHoneypotUp.sol";
import { Upgrades } from "openzeppelin-foundry-upgrades/Upgrades.sol";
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

        //address vault =  0x153C9c329C2a2AEc9935c97A7AeFE6763eA5aF79; // 0x2769C9EC3D419CA02E6E79b1D697166DCC027760// 0xd019aE39AdC263054f2Ce39F948bD15beC05AB57;  //0xFdFC9F12336974A60ae0c0918ceB8AEC73BdA716; // 0xCC9B3887be1e52fF0E55D783E151DE5a40602BE1;
        address vault =  0x6Fd044954F915Aa18C1e80dF7b4f1948D51Fe0b1;
        //initialisation(vault);
        //deposit(vault, 22000000, 0xC9104F69637C03D2646bF8225fcBb796C148D543, 0x549943e04f40284185054145c6E4e9568C1D3241);
        /*
        bytes memory data_ =  hex"d46cadbc000000000000000000000000549943e04f40284185054145c6e4e9568c1d324100000000000000000000000000000000000000000000000000000000014fb180000000000000000000000000ac03caba51e17c86c921e1f6cbfbdc91f8bb2e6b000000000000000000000000000000000000000000000001dd9800ce8f88d316000000000000000000000000000000000000000000000001cf4415433e6dae0800000000000000000000000043dac637c4383f91b4368041e7a8687da3806cae000000000000000000000000000000000000000000000000000000000000012000000000000000000000000027f66ba3fda600239f48526bb26a1f8d5700ccf7000000000000000000000000000000000000000000000000000000000000000200000000000000000000000000000000000000000000000000000000000006f9ac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b010000000000000000000000000000000000000000000000000001dd9800ce8f88d31600000000000000000000000000000000000000000000000156edf7680e854000000000000000000000000000000000000000000000000001dcc4c5063a56600001549943e04f40284185054145c6E4e9568C1D324103b1100169fbaa80b560e425ff0ab0222335dc7f1eca7d900027F66bA3fDa600239F48526Bb26A1F8D5700ccf7004c1b0107b006b92995768cb80e20bb8e5cfd09155031600127F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff01b16ffd445d3c785476f87017b79423ec9057406b0127F66bA3fDa600239F48526Bb26A1F8D5700ccf70001FCBD14DC51f0A4d49d5E53C2E0950e0bC26d0Dce028000013400aa9d9e1561c49a53af34affb15e26cdab2b50027F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff013b9dba6dacf92eea27dff0a1f9c646e12d739df20027F66bA3fDa600239F48526Bb26A1F8D5700ccf700011cE0a25D13CE4d52071aE7e02Cf1F6606F4C79d301ffff09BE09E71BDc7b8a50A05F7291920590505e3C7744e416c064946112c1626d6700d1081a750b1b1dd7000200000000000000000008D77552D3849ab4D8C3b189A9582d0ba4C1F4f91227F66bA3fDa600239F48526Bb26A1F8D5700ccf7012F6F07CDcf3588944Bf4C42aC74ff24bF56e75900403160148e0d3beb7acb52e404ba5e48497ef93c369b6c90027F66bA3fDa600239F48526Bb26A1F8D5700ccf700031f012e4a5370ad987ce48c6b30b8c2b37c17aa5889e00127F66bA3fDa600239F48526Bb26A1F8D5700ccf700e06401d6481d35c3c370a08fb3d50ac0b0ca5f2b77cf060127F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff011b6387af470e5c66f6feb4f9656f28d3cc70069a0127F66bA3fDa600239F48526Bb26A1F8D5700ccf700010555E30da8f98308EdB960aa94C0Db47230d2B9c01ffff0171abcb5cf08c01f41d120595b76769a0857f60020127F66bA3fDa600239F48526Bb26A1F8D5700ccf7000169696969696969696969696969696969696969690a02aa0187cf335e8c4ff27de96cdbfcf5fb39836e1878bc0027F66bA3fDa600239F48526Bb26A1F8D5700ccf70063aa01fc3759616757dd94f0212798b024c0f088c7bc720027F66bA3fDa600239F48526Bb26A1F8D5700ccf7000469094Be03f781C497A489E3cB0287833452cA9B9E80B18be75be35a5fdb70e6a317de0f41fa98fa63d1000020000000000000000018a118D2cEeE9785eaf70C15Cd74CD84c9f8c3EeC9a27F66bA3fDa600239F48526Bb26A1F8D5700ccf7c124014c63cc98c121512d13767fdf00c78b17b9ebf5cb0127F66bA3fDa600239F48526Bb26A1F8D5700ccf700249101745307a463f757d59ce522aaf87c62be4e6226f10127F66bA3fDa600239F48526Bb26A1F8D5700ccf7006abd0105f8c238d14ecebd26b0c24e0e968f5cfbdc00a40127F66bA3fDa600239F48526Bb26A1F8D5700ccf7002493094Be03f781C497A489E3cB0287833452cA9B9E80B1207c619086a52edef4a4b7af881b5ddd367a919000200000000000000000006ac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b27F66bA3fDa600239F48526Bb26A1F8D5700ccf7800001ae066caf1d14e6384fa4bf5f2d2dfc9ca9d64a290127F66bA3fDa600239F48526Bb26A1F8D5700ccf700aaae01b2c821c25df441484afbce9f8a923bc132ea5a200127F66bA3fDa600239F48526Bb26A1F8D5700ccf700ffff0178462e7ea4f52a1c5a3f7c1c6e99d526950bcbe50127F66bA3fDa600239F48526Bb26A1F8D5700ccf7000169f1E971257419B1E9C405A553f252c64A29A30a01ffff1369f1E971257419B1E9C405A553f252c64A29A30a27F66bA3fDa600239F48526Bb26A1F8D5700ccf701118D2cEeE9785eaf70C15Cd74CD84c9f8c3EeC9a034835094Be03f781C497A489E3cB0287833452cA9B9E80B09d4683d680abf2ecd69f4d6bcbc006abfe9f6ad00020000000000000000018fD77552D3849ab4D8C3b189A9582d0ba4C1F4f91227F66bA3fDa600239F48526Bb26A1F8D5700ccf7b6db094Be03f781C497A489E3cB0287833452cA9B9E80B7185e6cb1fcaf5d9e67af065b5e0fd8503e68be2000200000000000000000198D77552D3849ab4D8C3b189A9582d0ba4C1F4f91227F66bA3fDa600239F48526Bb26A1F8D5700ccf7ffff094Be03f781C497A489E3cB0287833452cA9B9E80Be9b91292fc29753a723ded3574f3ad8ec77d08dc00020000000000000000019aD77552D3849ab4D8C3b189A9582d0ba4C1F4f91227F66bA3fDa600239F48526Bb26A1F8D5700ccf701D77552D3849ab4D8C3b189A9582d0ba4C1F4f91201ffff01b186949793248abf961ee8cff59c6a0dd314fbbc0027F66bA3fDa600239F48526Bb26A1F8D5700ccf70000000000000000";
        IKXRouter.SwapData memory swapData = IKXRouter.SwapData({
                 router : address(0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7) , //address(0x52BeBb970697476313AE2B3383F40d4aFD4aD9D3),
                 data : data_
        });
        IKXRouter.FeeData memory feeData = IKXRouter.FeeData({
            feeQuote : 36577460432221133919,
            surplusFeeBps : 0,
            refCode : 0,
            referrerFeeBps : 0
        });
        swap(vault,0x549943e04f40284185054145c6E4e9568C1D3241  ,false, 22000000,0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b,false,21984250, swapData, feeData, address(0x43Dac637c4383f91B4368041E7A8687da3806Cae));
        */
        //setOperators(vault);
        //supplyCollateralToDolomite(vault,1 ether);
        //borrowAssetFromDolomite(vault, 245000);
        //repayDebtToDolomite(vault, 11116657);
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

        claimRewardsFromDolomite(vault, isonlate2);
        //repayDebtToDolomite(vault, 13206432);
        //getDebtAccountBalanceFromDolomite(vault);
        //withdrawCollateralFromDolomite(vault,36 ether);
        //withdraw(vault, 22000000);

    }


    function deploy() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        address proxy = Upgrades.deployTransparentProxy(
            "DiracHoneyPotV1.sol",
            msg.sender,
            abi.encodeCall(
                DiracHoneypotUp.initialize,
                (
                 _ivault,
                        _collateralAsset,
                     _borrowAsset,
                    _assetDeposit
                )
            )
        );

        console.log("Proxy: ");
        console.logAddress(proxy);

        vm.stopBroadcast();
    }

    function getVault(address vault) internal pure returns (DiracHoneyPotV1) {
        return DiracHoneyPotV1(payable(vault));
    }

    function upgrade(address proxyAddress) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        Upgrades.upgradeProxy(
            proxyAddress,
            "DiracHoneypotUp.sol",
            ""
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

    function swap(address contractAddress,address tokenIn, bool wrapIn, uint256 amountIn, address tokenOut, bool unwrapOut, uint256 minAmountOut, IKXRouter.SwapData memory swapDatas, IKXRouter.FeeData memory feeDatas, address _spender) public{

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(contractAddress).swapKodiak(tokenIn, wrapIn, amountIn, tokenOut, unwrapOut, minAmountOut, swapDatas, feeDatas, _spender);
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
        vm.stopBroadcast();
    }

     function withdrawCollateralFromDolomite(address vault, uint256 _amount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).withdrawCollateralFromDolomite(_amount);
        vm.stopBroadcast();
    }

   function claimRewardsFromDolomite(address vault,address _add) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).claimRewardsFromDolomite(_add);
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
