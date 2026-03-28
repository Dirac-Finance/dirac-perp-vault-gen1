// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Events} from "../events/Events.sol";

/// @title SwapLib
/// @notice Encapsulates generic DEX swap execution with approve-swap-revoke pattern
library SwapLib {
    using SafeERC20 for IERC20;

    /// @notice Executes a swap via any DEX router with slippage protection
    /// @param tokenIn Input token address
    /// @param amountIn Amount of input token
    /// @param tokenOut Output token address
    /// @param minAmountOut Minimum output amount (slippage protection)
    /// @param router The DEX router address
    /// @param data Encoded swap calldata (built off-chain)
    function executeSwap(
        address tokenIn,
        uint256 amountIn,
        address tokenOut,
        uint256 minAmountOut,
        address router,
        bytes calldata data
    ) public {
        if (minAmountOut == 0) revert Events.SlippageTooHigh();

        uint256 balanceBefore = IERC20(tokenOut).balanceOf(address(this));

        // Approve-swap-revoke pattern
        IERC20(tokenIn).safeIncreaseAllowance(router, amountIn);
        (bool success, ) = router.call(data);
        if (!success) revert Events.SwapFailed();
        IERC20(tokenIn).forceApprove(router, 0);

        uint256 received = IERC20(tokenOut).balanceOf(address(this)) - balanceBefore;
        if (received < minAmountOut) revert Events.SlippageTooHigh();
    }
}
