// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

interface IHyperliquidBridge {
    struct Signature {
        uint256 r;
        uint256 s;
        uint8 v;
    }

    struct DepositWithPermit {
        address destination;
        uint64 amount;
        uint64 deadline;
        Signature sig;
    }

    /// @notice Batch deposit USDC to Hyperliquid L1 via EIP-2612 permit or pre-approval.
    /// @dev If caller is a contract that cannot produce a permit signature, pre-approve
    ///      USDC to this bridge and pass zeroed signature fields — the bridge's internal
    ///      try/catch on permit will fail silently and fall through to transferFrom.
    /// @param deposits Array of deposit structs (destination, amount, deadline, signature)
    function batchedDepositWithPermit(DepositWithPermit[] calldata deposits) external;

    /// @notice Returns the USDC token address used by the bridge
    function usdcToken() external view returns (address);
}