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
        (int256 mainCol, int256 mainBorrow) = vault.getMainAccountBalanceFromDolomite();
        console.log("Main collateral:", uint256(mainCol));
        console.log("Main borrow:", mainBorrow);

        (int256 debtCol, int256 debtBorrow) = vault.getDebtAccountBalanceFromDolomite();
        console.log("Debt collateral:", uint256(debtCol));
        console.log("Debt borrow:", debtBorrow);

        (uint256 totalCol, uint256 totalBor) = vault.getDolomitePosition();
        console.log("totalCollateralDeposited:", totalCol);
        console.log("totalAssetBorrowed:", totalBor);

        // Try withdraw as deployer
        vm.prank(deployer);
        vault.withdrawCollateralFromDolomite(uint256(mainCol));
    }

    function test_withdrawSmall() public {
        // Try with 1 wei
        vm.prank(deployer);
        vault.withdrawCollateralFromDolomite(1);
    }
}
