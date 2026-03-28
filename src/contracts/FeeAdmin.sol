// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {Ownable2Step, Ownable} from "@openzeppelin/contracts/access/Ownable2Step.sol";
import {Events} from "../events/Events.sol";
import {DiracConstants} from "../libraries/DiracConstants.sol";

contract FeeAdmin is Ownable2Step {
    struct FeeConfig {
        uint256 performanceFeeBps;
        uint256 managementFeeBps;
        address feeRecipient;
        uint256 rebalancingThresholdBps;
        int256 fundingFilterBps;
    }

    mapping(address => FeeConfig) public vaultFees;

    constructor(address _owner) Ownable(_owner) {}

    function setFeeConfig(address vault, FeeConfig calldata config) external onlyOwner {
        _validateConfig(config);
        vaultFees[vault] = config;
        emit Events.PerformanceFeeUpdated(vault, config.performanceFeeBps);
        emit Events.ManagementFeeUpdated(vault, config.managementFeeBps);
        emit Events.FeeRecipientUpdated(vault, config.feeRecipient);
        emit Events.RebalancingThresholdUpdated(vault, config.rebalancingThresholdBps);
        emit Events.FundingFilterUpdated(vault, config.fundingFilterBps);
    }

    function setPerformanceFeeBps(address vault, uint256 _bps) external onlyOwner {
        if (_bps > DiracConstants.BPS_SCALE / 2) revert Events.InvalidFeeBps();
        vaultFees[vault].performanceFeeBps = _bps;
        emit Events.PerformanceFeeUpdated(vault, _bps);
    }

    function setManagementFeeBps(address vault, uint256 _bps) external onlyOwner {
        if (_bps > DiracConstants.BPS_SCALE / 2) revert Events.InvalidFeeBps();
        vaultFees[vault].managementFeeBps = _bps;
        emit Events.ManagementFeeUpdated(vault, _bps);
    }

    function setFeeRecipient(address vault, address _recipient) external onlyOwner {
        if (_recipient == address(0)) revert Events.ZeroAddress();
        vaultFees[vault].feeRecipient = _recipient;
        emit Events.FeeRecipientUpdated(vault, _recipient);
    }

    function setRebalancingThresholdBps(address vault, uint256 _bps) external onlyOwner {
        if (_bps > DiracConstants.BPS_SCALE) revert Events.InvalidFeeBps();
        vaultFees[vault].rebalancingThresholdBps = _bps;
        emit Events.RebalancingThresholdUpdated(vault, _bps);
    }

    function setFundingFilterBps(address vault, int256 _bps) external onlyOwner {
        vaultFees[vault].fundingFilterBps = _bps;
        emit Events.FundingFilterUpdated(vault, _bps);
    }

    function getFeeConfig(address vault) external view returns (FeeConfig memory) {
        return vaultFees[vault];
    }

    function _validateConfig(FeeConfig calldata config) internal pure {
        if (config.performanceFeeBps > DiracConstants.BPS_SCALE / 2) revert Events.InvalidFeeBps();
        if (config.managementFeeBps > DiracConstants.BPS_SCALE / 2) revert Events.InvalidFeeBps();
        if (config.rebalancingThresholdBps > DiracConstants.BPS_SCALE) revert Events.InvalidFeeBps();
        if ((config.performanceFeeBps > 0 || config.managementFeeBps > 0) && config.feeRecipient == address(0)) {
            revert Events.ZeroAddress();
        }
    }
}
