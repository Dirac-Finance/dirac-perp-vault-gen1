// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import "forge-std/Test.sol";
import {DiracHoneyPotV1} from "../src/contracts/DiracHoneyPotV1.sol";

contract DebugWithdraw is Test {
    DiracHoneyPotV1 vault;
    address deployer;

    function setUp() public {
        vm.createSelectFork(vm.envString("RPC_URL"));
        vault = DiracHoneyPotV1(payable(0x18911Ea60B532888b9F9cfe8F65b61C051f3D0b2));
        deployer = vm.addr(vm.envUint("DEPLOYER_PRIVATE_KEY"));
    }

    function test_debugWithdraw() public {
        // Check balances
        (uint256 mainCol, uint256 mainBorrow) = vault.getPosition(true);
        console.log("Main collateral:", mainCol);
        console.log("Main borrow:", mainBorrow);

        (uint256 debtCol, uint256 debtBorrow) = vault.getPosition(false);
        console.log("Debt collateral:", debtCol);
        console.log("Debt borrow:", debtBorrow);

        (uint256 totalCol, uint256 totalBor) = vault.getPosition(true);
        console.log("totalCollateralDeposited:", totalCol);
        console.log("totalAssetBorrowed:", totalBor);

        // Try withdraw as deployer
        vm.prank(deployer);
        vault.withdrawCollateral(uint256(mainCol));
    }

    function test_withdrawSmall() public {
        // Try with 1 wei
        vm.prank(deployer);
        vault.withdrawCollateral(1);
    }
}
