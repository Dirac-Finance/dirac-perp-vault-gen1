// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

import {TransparentUpgradeableProxy, ITransparentUpgradeableProxy} from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import {ProxyAdmin} from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {DiracHoneyPotV1} from "./DiracHoneyPotV1.sol";
import {Data} from "../data/Data.sol";
import {Events} from "../events/Events.sol";

contract DiracVaultFactory {
    address public implementation;
    address public owner;
    address[] public deployedVaults;
    mapping(address => bool) public curators;
    mapping(address => address[]) public curatorVaults;
    mapping(address => address) public vaultProxyAdmin;

    event CuratorAdded(address indexed curator);
    event CuratorRemoved(address indexed curator);
    event ImplementationUpdated(address indexed newImpl);

    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    modifier onlyCurator() {
        require(curators[msg.sender], "Not curator");
        _;
    }

    constructor(address _implementation) {
        require(_implementation != address(0), "Zero impl");
        implementation = _implementation;
        owner = msg.sender;
        curators[msg.sender] = true;
    }

    function addCurator(address curator) external onlyOwner {
        require(curator != address(0), "Zero address");
        curators[curator] = true;
        emit CuratorAdded(curator);
    }

    function removeCurator(address curator) external onlyOwner {
        curators[curator] = false;
        emit CuratorRemoved(curator);
    }

    function setImplementation(address newImpl) external onlyOwner {
        require(newImpl != address(0), "Zero impl");
        implementation = newImpl;
        emit ImplementationUpdated(newImpl);
    }

    function createVault(Data.VaultConfig calldata config) external onlyCurator returns (address) {
        bytes memory initData = abi.encodeCall(
            DiracHoneyPotV1.initialize,
            (config)
        );

        TransparentUpgradeableProxy proxy = new TransparentUpgradeableProxy(
            implementation,
            address(this),
            initData
        );

        address vault = address(proxy);

        // ProxyAdmin is deployed via CREATE inside the proxy constructor (nonce = 1)
        vaultProxyAdmin[vault] = address(uint160(uint256(keccak256(abi.encodePacked(
            bytes1(0xd6), bytes1(0x94), vault, bytes1(0x01)
        )))));

        // Grant DEFAULT_ADMIN_ROLE to curator
        DiracHoneyPotV1 v = DiracHoneyPotV1(payable(vault));
        // initialize() already grants admin to msg.sender (factory), so we grant to curator
        // Note: the factory is the msg.sender during initialize(), so factory gets admin.
        // We need to grant admin to the curator and then renounce factory's admin.
        v.grantRole(v.DEFAULT_ADMIN_ROLE(), msg.sender);
        v.grantRole(v.OPERATOR_ROLE(), msg.sender);
        v.renounceRole(v.DEFAULT_ADMIN_ROLE(), address(this));
        v.renounceRole(v.OPERATOR_ROLE(), address(this));

        deployedVaults.push(vault);
        curatorVaults[msg.sender].push(vault);

        emit Events.VaultCreated(
            vault,
            msg.sender,
            _toBytes32(config.name),
            _toBytes32(config.symbol),
            config.assetDeposit,
            config.collateralAsset,
            config.borrowAsset,
            config.lendingProtocol,
            config.performanceFeeBps,
            config.managementFeeBps,
            config.feeRecipient,
            config.rebalancingThresholdBps,
            config.fundingFilterBps < 0 ? uint256(-config.fundingFilterBps) : uint256(config.fundingFilterBps),
            config.fundingFilterBps < 0
        );

        return vault;
    }

    function upgradeVault(address vault) external onlyOwner {
        address proxyAdmin = vaultProxyAdmin[vault];
        require(proxyAdmin != address(0), "Unknown vault");
        ProxyAdmin(proxyAdmin).upgradeAndCall(
            ITransparentUpgradeableProxy(vault),
            implementation,
            ""
        );
    }

    function getVaultCount() external view returns (uint256) {
        return deployedVaults.length;
    }

    function getCuratorVaults(address curator) external view returns (address[] memory) {
        return curatorVaults[curator];
    }

    function _toBytes32(string memory s) internal pure returns (bytes32 result) {
        bytes memory b = bytes(s);
        assembly {
            result := mload(add(b, 32))
        }
    }
}
