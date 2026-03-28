// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {Script, console} from "forge-std/Script.sol";
import {DiracHoneyPotV1} from "../src/contracts/DiracHoneyPotV1.sol";
import {Data} from "../src/data/Data.sol";

contract InteractVault is Script {
    address public vaultAddr = vm.envOr("VAULT_ADDR", address(0));

    function setUp() public {
        if (vaultAddr == address(0)) {
            console.log(
                "WARNING: VAULT_ADDR environment variable not set. Use export VAULT_ADDR=... or set in .env"
            );
        }
    }

    function initializeCycle() external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).initializeCycle();
        vm.stopBroadcast();
        console.log("Trade cycle initialized.");
    }

    function startTradeCycle(uint256 duration) external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).startTradeCycle(duration);
        vm.stopBroadcast();
        console.log("Trade cycle started with duration:", duration);
    }

    function supplyCollateral(uint256 amount) external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).supplyCollateral(amount);
        vm.stopBroadcast();
        console.log("Supplied collateral to Dolomite:", amount);
    }

    function borrowAsset(uint256 amount) external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).borrow(amount);
        vm.stopBroadcast();
        console.log("Borrowed asset from Dolomite:", amount);
    }

    function swap(
        address tokenIn,
        uint256 amountIn,
        address tokenOut,
        uint256 minAmountOut,
        address router,
        bytes calldata data
    ) external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).swap(
            tokenIn,
            amountIn,
            tokenOut,
            minAmountOut,
            router,
            data
        );
        vm.stopBroadcast();
        console.log("Swap executed.");
    }

    function emergencyPause() external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).emergencyPause();
        vm.stopBroadcast();
        console.log("Vault paused.");
    }

    function emergencyUnpause() external {
        _startBroadcast();
        DiracHoneyPotV1(payable(vaultAddr)).emergencyUnpause();
        vm.stopBroadcast();
        console.log("Vault unpaused.");
    }

    function _startBroadcast() internal {
        uint256 deployerPrivateKey = vm.envOr("PRIVATE_KEY", uint256(0));
        require(deployerPrivateKey != 0, "PRIVATE_KEY not set");
        vm.startBroadcast(deployerPrivateKey);
    }
}
