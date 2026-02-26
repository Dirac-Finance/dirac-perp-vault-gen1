// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IKXRouter} from "../interfaces/IKXRouter.sol";
import {TransferHelper} from "@uniswap/v3-periphery/contracts/libraries/TransferHelper.sol";
import {Events} from "../events/Events.sol";

/// @title SwapLib
/// @notice Encapsulates Kodiak DEX swap execution with approve-swap-revoke pattern
library SwapLib {
    /// @notice Executes a swap via the Kodiak router with slippage protection
    /// @param router The KXRouter instance
    /// @param tokenIn Input token address
    /// @param wrapIn Whether to wrap input token
    /// @param amountIn Amount of input token
    /// @param tokenOut Output token address
    /// @param unwrapOut Whether to unwrap output token
    /// @param minAmountOut Minimum output amount (slippage protection)
    /// @param swapData Kodiak swap data
    /// @param feeData Kodiak fee data
    function executeSwap(
        IKXRouter router,
        address tokenIn,
        bool wrapIn,
        uint256 amountIn,
        address tokenOut,
        bool unwrapOut,
        uint256 minAmountOut,
        IKXRouter.SwapData calldata swapData,
        IKXRouter.FeeData calldata feeData
    ) internal {
        if (minAmountOut == 0) revert Events.SlippageTooHigh();

        uint256 balanceBefore = IERC20(tokenOut).balanceOf(address(this));

        IKXRouter.InputAmount memory input = IKXRouter.InputAmount({
            token: tokenIn,
            wrap: wrapIn,
            amount: amountIn
        });

        IKXRouter.OutputAmount memory output = IKXRouter.OutputAmount({
            token: tokenOut,
            unwrap: unwrapOut,
            minAmountOut: minAmountOut,
            receiver: address(this)
        });

        // Approve-swap-revoke pattern
        TransferHelper.safeApprove(tokenIn, address(router), amountIn);
        router.swap(input, output, swapData, feeData);
        TransferHelper.safeApprove(tokenIn, address(router), 0);

        uint256 received = IERC20(tokenOut).balanceOf(address(this)) - balanceBefore;
        if (received < minAmountOut) revert Events.SlippageTooHigh();
    }
}
