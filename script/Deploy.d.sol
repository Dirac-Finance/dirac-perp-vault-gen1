// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;


import {Script} from "forge-std/Script.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {TransferHelper} from "@uniswap/v3-periphery/contracts/libraries/TransferHelper.sol";
import   "forge-std/Console.sol";
import {IVault, VaultTypes} from "../src/interfaces/IOrderly.sol";
import { Upgrades } from "openzeppelin-foundry-upgrades/Upgrades.sol";
import { Options } from "openzeppelin-foundry-upgrades/Options.sol";
import { TransparentUpgradeableProxy, ITransparentUpgradeableProxy } from "@openzeppelin/contracts/proxy/transparent/TransparentUpgradeableProxy.sol";
import { ProxyAdmin } from "@openzeppelin/contracts/proxy/transparent/ProxyAdmin.sol";
import {DiracHoneyPotV1} from "../src/contracts/DiracHoneyPotV1.sol";
import {DiracDeltaNeutral} from "../src/contracts/DiracDeltaNeutral.sol";
import {DiracVaultFactory} from "../src/contracts/DiracVaultFactory.sol";
import {FeeAdmin} from "../src/contracts/FeeAdmin.sol";
import {DiracUp} from "../src/contracts/DiracUp.sol";

import {IDolomiteMargin} from "../src/interfaces/IDolomite.sol";
import {IMorphoOracle} from "../src/interfaces/IMorpho.sol";
import {Data} from "../src/data/Data.sol";

contract DeployDirac is Script{

    function _chainPrefix() internal view returns (string memory) {
        return vm.envString("DEPLOY_CHAIN");
    }

    function _envKey(string memory suffix) internal view returns (string memory) {
        return string.concat(_chainPrefix(), "_", suffix);
    }

    function _loadChainConfig() internal view returns (Data.VaultConfig memory) {
        return Data.VaultConfig({
            name:                    vm.envString(_envKey("VAULT_NAME")),
            symbol:                  vm.envString(_envKey("VAULT_SYMBOL")),
            assetDeposit:            vm.envAddress(_envKey("ASSET_DEPOSIT")),
            collateralAsset:         vm.envAddress(_envKey("COLLATERAL_ASSET")),
            borrowAsset:             vm.envAddress(_envKey("BORROW_ASSET")),
            dolomiteMargin:          vm.envOr(_envKey("DOLOMITE_MARGIN"), address(0)),
            depositWithdrawalRouter: vm.envOr(_envKey("DEPOSIT_WITHDRAWAL_ROUTER"), address(0)),
            borrowPositionRouter:    vm.envOr(_envKey("BORROW_POSITION_ROUTER"), address(0)),
            genericTraderRouter:     vm.envOr(_envKey("GENERIC_TRADER_ROUTER"), address(0)),
            kxRouter:                vm.envOr(_envKey("KX_ROUTER"), address(0)),
            collateralMarketId:      vm.envOr(_envKey("COLLATERAL_MARKET_ID"), uint256(0)),
            borrowMarketId:          vm.envOr(_envKey("BORROW_MARKET_ID"), uint256(0)),
            pricingMarketId:         vm.envOr(_envKey("PRICING_MARKET_ID"), uint256(0)),
            isIsolationMode:         vm.envOr(_envKey("IS_ISOLATION_MODE"), false),
            isolationMarketId:       vm.envOr(_envKey("ISOLATION_MARKET_ID"), uint256(0)),
            orderlyVault:            vm.envOr(_envKey("ORDERLY_VAULT"), address(0)),
            lendingProtocol:         Data.LendingProtocol(vm.envOr(_envKey("LENDING_PROTOCOL"), uint256(0))),
            morpho:                  vm.envOr(_envKey("MORPHO"), address(0)),
            morphoOracle:            vm.envOr(_envKey("MORPHO_ORACLE"), address(0)),
            morphoIrm:               vm.envOr(_envKey("MORPHO_IRM"), address(0)),
            morphoLltv:              vm.envOr(_envKey("MORPHO_LLTV"), uint256(0)),
            dolomiteSwapRouter:      Data.DolomiteSwapRouter(vm.envOr(_envKey("DOLOMITE_SWAP_ROUTER"), uint256(0))),
            performanceFeeBps:       vm.envOr(_envKey("PERFORMANCE_FEE_BPS"), uint256(0)),
            managementFeeBps:        vm.envOr(_envKey("MANAGEMENT_FEE_BPS"), uint256(0)),
            feeRecipient:            vm.envOr(_envKey("FEE_RECIPIENT"), address(0)),
            rebalancingThresholdBps: vm.envOr(_envKey("REBALANCING_THRESHOLD_BPS"), uint256(0)),
            fundingFilterBps:        vm.envOr(_envKey("FUNDING_FILTER_BPS"), int256(0))
        });
    }

    function _getVaultAddress() internal view returns (address) {
        return vm.envAddress(_envKey("VAULT_ADDR"));
    }

    function _getFactoryAddress() internal view returns (address) {
        return vm.envAddress(_envKey("FACTORY_ADDR"));
    }

    function _getFeeAdminAddress() internal view returns (address) {
        return vm.envAddress(_envKey("FEE_ADMIN_ADDR"));
    }

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address vaultAddress = _getVaultAddress();
        DiracHoneyPotV1 vault = DiracHoneyPotV1(payable(vaultAddress));

        uint256 amount = IERC20(vault.assetDeposit()).balanceOf(vaultAddress);
        bytes32 accountId = 0xe4a7d7b0b0f32f07135fd813ec31287e61fb2c677ec0b074c6003d3a7ebd8325;
        bytes32 brokerHash = keccak256("honeypot");
        bytes32 tokenHash = keccak256("USDC");

        VaultTypes.VaultDepositFE memory data = VaultTypes.VaultDepositFE({
            accountId: accountId,
            brokerHash: brokerHash,
            tokenHash: tokenHash,
            tokenAmount: uint128(amount)
        });

        vm.startBroadcast(deployerPrivateKey);
        vault.depositToOrderly(data);
        vm.stopBroadcast();

        console.log("Deposited to Orderly:", amount);
    }

    function upgradeImplAndDeployVault() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy new implementation
        DiracHoneyPotV1 implementation = new DiracHoneyPotV1();
        console.log("New Implementation:");
        console.logAddress(address(implementation));

        // 2. Update existing factory
        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        factory.setImplementation(address(implementation));
        console.log("Factory updated:");
        console.logAddress(address(factory));

        // 3. Create vault
        Data.VaultConfig memory config = _loadChainConfig();
        address vault = factory.createVault(config);
        console.log("Vault:");
        console.logAddress(vault);

        vm.stopBroadcast();
    }

    function deployFactoryAndVault() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 implementation = new DiracHoneyPotV1();
        console.log("Implementation:");
        console.logAddress(address(implementation));

        FeeAdmin feeAdmin = new FeeAdmin(vm.addr(deployerPrivateKey));
        console.log("FeeAdmin:");
        console.logAddress(address(feeAdmin));

        DiracVaultFactory factory = new DiracVaultFactory(address(implementation));
        console.log("Factory:");
        console.logAddress(address(factory));

        Data.VaultConfig memory config = _loadChainConfig();
        address vault = factory.createVault(config);
        console.log("Vault:");
        console.logAddress(vault);

        feeAdmin.setFeeConfig(vault, FeeAdmin.FeeConfig({
            performanceFeeBps: config.performanceFeeBps,
            managementFeeBps: config.managementFeeBps,
            feeRecipient: config.feeRecipient,
            rebalancingThresholdBps: config.rebalancingThresholdBps,
            fundingFilterBps: config.fundingFilterBps
        }));

        vm.stopBroadcast();
    }

    function deployFactory() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 implementation = new DiracHoneyPotV1();
        console.log("Implementation:");
        console.logAddress(address(implementation));

        FeeAdmin feeAdmin = new FeeAdmin(vm.addr(deployerPrivateKey));
        console.log("FeeAdmin:");
        console.logAddress(address(feeAdmin));

        DiracVaultFactory factory = new DiracVaultFactory(address(implementation));
        console.log("Factory:");
        console.logAddress(address(factory));

        vm.stopBroadcast();
    }

    function deploy() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        FeeAdmin feeAdmin = FeeAdmin(_getFeeAdminAddress());
        Data.VaultConfig memory config = _loadChainConfig();
        address vault = factory.createVault(config);

        console.log("Vault created via factory:");
        console.logAddress(vault);

        feeAdmin.setFeeConfig(vault, FeeAdmin.FeeConfig({
            performanceFeeBps: config.performanceFeeBps,
            managementFeeBps: config.managementFeeBps,
            feeRecipient: config.feeRecipient,
            rebalancingThresholdBps: config.rebalancingThresholdBps,
            fundingFilterBps: config.fundingFilterBps
        }));

        vm.stopBroadcast();
    }

    function upgradeVault(address vaultAddress) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 newImpl = new DiracHoneyPotV1();
        console.log("New implementation:");
        console.logAddress(address(newImpl));

        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        factory.setImplementation(address(newImpl));
        factory.upgradeVault(vaultAddress);
        console.log("Vault upgraded");

        vm.stopBroadcast();
    }

    function upgradeAllVaults() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 newImpl = new DiracHoneyPotV1();
        console.log("New implementation:");
        console.logAddress(address(newImpl));

        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        factory.setImplementation(address(newImpl));

        uint256 count = factory.getVaultCount();
        console.log("Upgrading vaults:", count);
        for (uint256 i = 0; i < count; i++) {
            address vault = factory.deployedVaults(i);
            factory.upgradeVault(vault);
            console.log("Upgraded:");
            console.logAddress(vault);
        }

        vm.stopBroadcast();
    }

    function getVault(address vault) internal pure returns (DiracHoneyPotV1) {
        return DiracHoneyPotV1(payable(vault));
    }

    function upgradeAndFixMorpho(address vaultAddress) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy new implementation
        DiracHoneyPotV1 newImpl = new DiracHoneyPotV1();
        console.log("New implementation:");
        console.logAddress(address(newImpl));

        // 2. Upgrade via factory
        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        factory.setImplementation(address(newImpl));
        factory.upgradeVault(vaultAddress);
        console.log("Vault upgraded via factory");

        // 3. Fix Morpho params
        Data.VaultConfig memory cfg = _loadChainConfig();
        DiracHoneyPotV1 v = getVault(vaultAddress);
        v.setMorphoParams(cfg.morpho, cfg.morphoOracle, cfg.morphoIrm, cfg.morphoLltv);
        console.log("Morpho params updated:");
        console.log("  Morpho:", cfg.morpho);
        console.log("  Oracle:", cfg.morphoOracle);
        console.log("  IRM:", cfg.morphoIrm);
        console.log("  LLTV:", cfg.morphoLltv);

        vm.stopBroadcast();
    }

    function upgrade(address proxyAddress) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        Options memory opts;
        opts.unsafeSkipAllChecks = true;

        Upgrades.upgradeProxy(
            proxyAddress,
            "DiracUp.sol",
            "",
            opts
        );
        vm.stopBroadcast();
    }
    function revertUpgrade(address proxyAddress, address proxyAdminAddress, address oldImplementation) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        ProxyAdmin(proxyAdminAddress).upgradeAndCall(
            ITransparentUpgradeableProxy(proxyAddress),
            oldImplementation,
            ""
        );

        vm.stopBroadcast();
        console.log("Reverted to old implementation:");
        console.logAddress(oldImplementation);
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

// ============= Vault Initialization =============

    function initializeVault(address vault) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracHoneyPotV1 v = getVault(vault);

        // 1. Initialize cycle
        v.initializeCycle();
        console.log("Cycle initialized");

        // 2. Start trade cycle (30 days)
        v.startTradeCycle(30 days);
        console.log("Trade cycle started (30 days)");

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

    function swap(address contractAddress, address tokenIn, uint256 amountIn, address tokenOut, uint256 minAmountOut, address router, bytes memory data) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(contractAddress).swap(tokenIn, amountIn, tokenOut, minAmountOut, router, data);
        vm.stopBroadcast();
    }

    function delegate(address  vault ,VaultTypes.VaultDelegate memory data) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).delegateSigner(data);
        vm.stopBroadcast();
    }

    function delegateNewSigner() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        address vault = 0x93aC38F6585eac2813906Ff9676e90Ea16aEb529;
        VaultTypes.VaultDelegate memory data = VaultTypes.VaultDelegate({
            brokerHash: keccak256("honeypot"),
            delegateSigner: 0x389EFAC55622958cD6Fb5a38D3272dA05Ec55492
        });

        getVault(vault).delegateSigner(data);
        console.log("Delegate signer set:");
        console.logAddress(data.delegateSigner);

        vm.stopBroadcast();
    }

    function depositToOrderly(address vault, VaultTypes.VaultDepositFE memory data) public{
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
            getVault(vault).depositToOrderly(data);
        vm.stopBroadcast();
    }

    function supplyCollateral(address vault,uint256 _amount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).supplyCollateral(_amount);
        vm.stopBroadcast();
    }

    function borrow(address vault,uint256 _borrowAmount) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).borrow(_borrowAmount);
        vm.stopBroadcast();
    }

    function repayDebt(address vault, uint256 _amount) public {
        DiracHoneyPotV1 v = getVault(vault);

        if (v.lendingProtocol() == Data.LendingProtocol.MORPHO) {
            (uint256 collateral, uint256 debt) = v.getPosition(true);
            uint256 borrowBalance = IERC20(address(v.borrowAsset())).balanceOf(vault);
            console.log("=== Repay Debt (Morpho) ===");
            console.log("Collateral deposited:", collateral);
            console.log("Debt (assets):", debt);
            console.log("Borrow asset in vault:", borrowBalance);
        } else {
            (uint256 debtCol, uint256 debtBorrow) = v.getPosition(false);
            uint256 borrowBalance = IERC20(address(v.borrowAsset())).balanceOf(vault);
            console.log("=== Repay Debt (Dolomite) ===");
            console.log("Debt account collateral:", debtCol);
            console.log("Debt account borrow:", debtBorrow);
            console.log("Borrow asset in vault:", borrowBalance);
        }

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        v.repayDebt(_amount);
        vm.stopBroadcast();

        console.log("Debt repaid successfully!");
    }

     function withdrawCollateral(address vault, uint256 _amount) public {
        DiracHoneyPotV1 v = getVault(vault);

        if (v.lendingProtocol() == Data.LendingProtocol.MORPHO) {
            (uint256 collateral, uint256 debt) = v.getPosition(true);
            console.log("=== Withdraw Collateral (Morpho) ===");
            console.log("Collateral deposited:", collateral);
            console.log("Debt (assets):", debt);
            console.log("Withdraw amount:", _amount == 0 ? collateral : _amount);
        } else {
            (uint256 mainCol, uint256 mainBorrow) = v.getPosition(true);
            console.log("=== Withdraw Collateral (Dolomite) ===");
            console.log("Main account collateral:", mainCol);
            console.log("Main account borrow:", mainBorrow);
            console.log("Withdraw amount:", _amount == 0 ? mainCol : _amount);
        }

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        v.withdrawCollateral(_amount);
        vm.stopBroadcast();

        console.log("Collateral withdrawn successfully!");
    }




    function setDolomiteIsolationProxy(address vault, address proxy) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setDolomiteAddresses(address(0), address(0), address(0), address(0), proxy);
        vm.stopBroadcast();
    }

    function setRewardToken(address vault, address token) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setRewardToken(token);
        vm.stopBroadcast();
    }

    function setAllowedTrader(address vault, address trader, bool allowed) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).setAllowedTrader(trader, allowed);
        vm.stopBroadcast();
    }

    /**
     * @dev Env vars needed:
     *   MIN_AMOUNT_OUT  — slippage protection
     *   SWAP_ROUTER     — (Morpho only) DEX router address
     *   SWAP_DATA       — hex encoded swap calldata
     *     - MORPHO: raw swap calldata (will be abi.encoded with SWAP_ROUTER)
     *     - DOLOMITE + ODOS: raw odosOrderData
     *     - DOLOMITE + OOGA: abi.encode(uint256 expectedAmountOut, bytes pathDefinition)
     */
    function repayDebtWithCollateral(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);
        uint256 minAmountOut = vm.envUint("MIN_AMOUNT_OUT") * 95 / 100; // 5% slippage tolerance
        bytes memory swapData = vm.envBytes("SWAP_DATA");

        bytes memory data;

        if (v.lendingProtocol() == Data.LendingProtocol.MORPHO) {
            (uint256 collateral, uint256 debt) = v.getPosition(true);
            address swapRouter = vm.envAddress("SWAP_ROUTER");
            data = abi.encode(swapRouter, swapData);

            console.log("=== Repay Debt With Collateral (Morpho) ===");
            console.log("Collateral:", collateral);
            console.log("Debt:", debt);
            console.log("Swap Router:");
            console.logAddress(swapRouter);
            console.log("MinAmountOut:", minAmountOut);
        } else {
            data = swapData;
            (uint256 col, uint256 borrow) = v.getPosition(!v.isIsolationMode());
            uint8 router = uint8(v.dolomiteSwapRouter());

            console.log("=== Repay Debt With Collateral (Dolomite) ===");
            console.log("Collateral:", col);
            console.log("Borrow:", borrow);
            console.log("Swap router (0=OOGA, 1=ODOS):", router);
            console.log("MinAmountOut:", minAmountOut);
        }

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        v.repayDebtWithCollateral(minAmountOut, data);
        vm.stopBroadcast();

        console.log("Debt repaid with collateral successfully!");
    }

    /// @notice Prints all info needed to build an Odos quote for repayDebtWithCollateral
    function previewRepayWithCollateral(address vault) public view {
        DiracHoneyPotV1 v = getVault(vault);

        address collateralToken = address(v.collateralAsset());
        address borrowToken = address(v.borrowAsset());

        console.log("=== Preview Repay With Collateral ===");
        console.log("Vault:");
        console.logAddress(vault);
        console.log("TokenIn (collateral):");
        console.logAddress(collateralToken);
        console.log("TokenOut (borrow):");
        console.logAddress(borrowToken);

        if (v.lendingProtocol() == Data.LendingProtocol.MORPHO) {
            (uint256 collateral, uint256 debt) = v.getPosition(true);
            uint256 oraclePrice = IMorphoOracle(v.morphoOracle()).price();
            // Portion to withdraw: debt * 1e36 / oraclePrice * 1.1
            uint256 collateralForDebt = (debt * 1e36) / oraclePrice;
            uint256 collateralToWithdraw = (collateralForDebt * 11_000) / 10_000;
            if (collateralToWithdraw > collateral) {
                collateralToWithdraw = collateral;
            }

            console.log("Protocol: MORPHO");
            console.log("Total collateral:", collateral);
            console.log("Debt:", debt);
            console.log("Oracle price (1e36):", oraclePrice);
            console.log("Collateral to swap (amountIn for Odos):", collateralToWithdraw);
            console.log("Expected output (debt):", debt);
            console.log("Sender & Receiver: vault address above");
        } else {
            (uint256 col, uint256 borrow) = v.getPosition(!v.isIsolationMode());

            console.log("Protocol: DOLOMITE");
            console.log("Collateral:", col);
            console.log("Borrow:", borrow);
        }
        console.log("=====================================");
    }

    function _readImplConstants() internal view {
        // Read from implementation directly to avoid proxy selector collision
        address impl = 0x588A81bC3fd7D2af47bbaB67A70903aEd3de869E;
        (bool ok1, bytes memory d1) = impl.staticcall(abi.encodeWithSignature("DOLOMITE_OOGA_ADAPTER()"));
        (bool ok2, bytes memory d2) = impl.staticcall(abi.encodeWithSignature("OOGABOOGA_EXECUTOR()"));
        console.log("DOLOMITE_OOGA_ADAPTER:");
        if (ok1) console.logAddress(abi.decode(d1, (address)));
        else console.log("FAILED (selector collision)");
        console.log("OOGABOOGA_EXECUTOR:");
        if (ok2) console.logAddress(abi.decode(d2, (address)));
        else console.log("FAILED (selector collision)");
    }

    function readAllVariables(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);

        console.log("============================================");
        console.log("=== ALL STATE VARIABLES ON-CHAIN ===");
        console.log("============================================");

        // === ERC20/ERC4626 ===
        console.log("\n--- ERC20 / ERC4626 ---");
        console.log("name:", v.name());
        console.log("symbol:", v.symbol());
        console.log("decimals:", v.decimals());
        console.log("totalSupply:", v.totalSupply());
        console.log("totalAssets:", v.totalAssets());
        console.log("asset (underlying):");
        console.logAddress(v.asset());

        // === Core State (Controller) ===
        console.log("\n--- Core State ---");
        console.log("assetDeposit:");
        console.logAddress(address(v.assetDeposit()));
        console.log("ivault:");
        console.logAddress(v.ivault());
        console.log("totalUsers:", v.totalUsers());
        console.log("currentTradeCycleId:", v.currentTradeCycleId());
        console.log("totalTVL:", v.totalTVL());
        console.log("paused:", v.paused());

        // === Dolomite State ===
        console.log("\n--- Dolomite State ---");
        console.log("collateralAsset (iBGT):");
        console.logAddress(address(v.collateralAsset()));
        console.log("borrowAsset (USDC):");
        console.logAddress(address(v.borrowAsset()));
        console.log("totalCollateralDeposited:", v.totalCollateralDeposited());
        console.log("totalAssetBorrowed:", v.totalAssetBorrowed());
        console.log("dolomiteIsolationProxy:");
        console.logAddress(v.dolomiteIsolationProxy());
        console.log("interestBufferBps:", v.interestBufferBps());
        console.log("isBorrowPositionOpen:", v.isBorrowPositionOpen());

        // === Orderly State ===
        console.log("\n--- Orderly State ---");
        console.log("totalAssetsInOrderly:", v.totalAssetsInOrderly());
        console.log("accumulatedOrderlyPerte:", v.accumulatedOrderlyPerte());

        // === Misc ===
        console.log("\n--- Misc ---");
        console.log("totalReceived (BERA):", v.totalReceived());
        console.log("rewardToken:");
        console.logAddress(address(v.rewardToken()));

        // === Dolomite Config (storage) ===
        console.log("\n--- Dolomite Config ---");
        console.log("dolomiteMargin:");
        console.logAddress(address(v.dolomiteMargin()));
        console.log("isIsolationMode:", v.isIsolationMode());
        console.log("collateralMarketId:", v.collateralMarketId());
        console.log("borrowMarketId:", v.borrowMarketId());
        console.log("pricingMarketId:", v.pricingMarketId());
        console.log("isolationMarketId:", v.isolationMarketId());

        // === Dolomite Live Balances ===
        console.log("\n--- Dolomite Live Balances ---");
        (uint256 mainCol, uint256 mainUSDC) = v.getPosition(true);
        console.log("Main Account - diBGT:", mainCol);
        console.log("Main Account - USDC:", mainUSDC);

        (uint256 debtCol, uint256 debtUSDC) = v.getPosition(false);
        console.log("Debt Account - diBGT:", debtCol);
        console.log("Debt Account - USDC:", debtUSDC);

        // === Contract Token Balances ===
        console.log("\n--- Contract Token Balances ---");
        console.log("Collateral balance:", IERC20(address(v.collateralAsset())).balanceOf(vault));
        console.log("Borrow balance:", IERC20(address(v.borrowAsset())).balanceOf(vault));
        console.log("Deposit asset balance:", IERC20(address(v.assetDeposit())).balanceOf(vault));
        console.log("BERA balance:", address(vault).balance);

        // === Roles ===
        console.log("\n--- Roles ---");
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        console.log("Deployer:");
        console.logAddress(deployer);
        console.log("isAdmin:", v.hasRole(0x00, deployer));
        console.log("isOperator:", v.hasRole(keccak256("OPERATOR_ROLE"), deployer));

        // === Trade Cycle Info ===
        console.log("\n--- Current Trade Cycle ---");
        uint256 cycleId = v.currentTradeCycleId();
        Data.TradeCycle memory cycle = v.tradeCycles(cycleId);
        console.log("Cycle status (0=INIT,1=OPEN,2=PENDING,3=CLOSED):", uint8(cycle.status));
        console.log("Cycle startedAt:", cycle.startedAt);
        console.log("Cycle endedAt:", cycle.endedAt);
        console.log("Cycle AmountAvailable:", cycle.AmountAvailable);

        // === Allowed Traders ===
        console.log("\n--- Allowed Traders ---");
        console.log("0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7:", v.allowedTraders(0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7));

        // === Expected Values (local) ===
        console.log("\n============================================");
        console.log("=== EXPECTED VALUES (LOCAL) ===");
        console.log("============================================");
        console.log("ivault expected: 0x816f722424B49Cf1275cc86DA9840Fbd5a6167e9");
        console.log("assetDeposit expected: 0x549943e04f40284185054145c6E4e9568C1D3241");
        console.log("collateralAsset expected: 0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b");
        console.log("borrowAsset expected: 0x549943e04f40284185054145c6E4e9568C1D3241");
        console.log("dolomiteIsolationProxy expected: see VAULT_ADDR env var");
        console.log("interestBufferBps expected: 500");
        console.log("============================================");
    }

    function borrowHalfCollateral(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);
        uint256 borrowAmount;

        if (v.lendingProtocol() == Data.LendingProtocol.MORPHO) {
            // Morpho: use oracle price (scaled 1e36)
            uint256 collateral = v.totalCollateralDeposited();
            if (collateral == 0) {
                console.log("No collateral to borrow against");
                return;
            }
            uint256 oraclePrice = IMorphoOracle(v.morphoOracle()).price();
            // 40% of collateral value in loan token
            borrowAmount = (collateral * oraclePrice * 40) / (100 * 1e36);

            console.log("=== Borrow Half Collateral (Morpho) ===");
            console.log("Oracle price (1e36):", oraclePrice);
            console.log("Collateral amount:", collateral);
            console.log("Borrow amount:", borrowAmount);
        } else {
            // Dolomite: use market prices
            IDolomiteMargin dolomite = v.dolomiteMargin();
            (uint256 collateral, ) = v.getPosition(true);
            if (collateral == 0) {
                console.log("No collateral to borrow against");
                return;
            }
            uint256 collateralMktId = v.isIsolationMode() ? v.isolationMarketId() : v.collateralMarketId();
            uint256 borrowMktId = v.borrowMarketId();
            uint256 collateralPrice = dolomite.getMarketPrice(collateralMktId).value;
            uint256 borrowPrice = dolomite.getMarketPrice(borrowMktId).value;
            borrowAmount = (collateral * collateralPrice * 40) / (100 * borrowPrice);

            console.log("=== Borrow Half Collateral (Dolomite) ===");
            console.log("Collateral price:", collateralPrice);
            console.log("Borrow price:", borrowPrice);
            console.log("Collateral amount:", collateral);
            console.log("Borrow amount:", borrowAmount);
        }

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).borrow(borrowAmount);
        vm.stopBroadcast();

        console.log("Borrowed successfully!");
    }

    function withdrawAllFromDolomite(address vault) public {
        // 1. Log current position
        getDebtAccountBalanceFromDolomite(vault);

        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 2. Check if debt exists
        (, uint256 borrowBalance) = getVault(vault).getPosition(false);

        if (borrowBalance > 0) {
            // Has debt: repay all (also withdraws collateral + excess USDC)
            console.log("Repaying debt and withdrawing all...");
            getVault(vault).repayDebt(0);
        } else {
            // No debt: just withdraw collateral
            (uint256 mainCollateral, ) = getVault(vault).getPosition(true);
            if (mainCollateral > 0) {
                console.log("No debt, withdrawing collateral:", mainCollateral);
                getVault(vault).withdrawCollateral(0);
            } else {
                console.log("Nothing to withdraw - position is empty");
            }
        }

        vm.stopBroadcast();
    }

    function inspectVault(address vault) public view {
        DiracHoneyPotV1 v = getVault(vault);

        console.log("========================================");
        console.log("       VAULT CONFIGURATION");
        console.log("========================================");
        console.log("Vault address:");
        console.logAddress(vault);

        // --- ERC4626 / ERC20 ---
        console.log("\n--- ERC4626 / Token ---");
        console.log("Name:", v.name());
        console.log("Symbol:", v.symbol());
        console.log("Asset (deposit token):");
        console.logAddress(address(v.assetDeposit()));
        console.log("Total Supply:", v.totalSupply());
        (bool okTA, bytes memory taData) = vault.staticcall(abi.encodeWithSignature("totalAssets()"));
        if (okTA && taData.length >= 32) {
            console.log("Total Assets:", abi.decode(taData, (uint256)));
        } else {
            console.log("Total Assets: (call reverted)");
        }
        console.log("Total TVL:", v.totalTVL());
        console.log("Total Users:", v.totalUsers());

        // --- Lending Protocol ---
        console.log("\n--- Lending Protocol ---");
        uint8 lp = uint8(v.lendingProtocol());
        console.log("Lending Protocol (0=DOLOMITE, 1=MORPHO):", lp);

        console.log("Collateral Asset:");
        console.logAddress(address(v.collateralAsset()));
        console.log("Borrow Asset:");
        console.logAddress(address(v.borrowAsset()));
        console.log("Interest Buffer BPS:", v.interestBufferBps());

        if (lp == 1) {
            // Morpho
            console.log("\n--- Morpho Config ---");
            console.log("Morpho:");
            console.logAddress(address(v.morpho()));
            console.log("Oracle:");
            console.logAddress(v.morphoOracle());
            console.log("IRM:");
            console.logAddress(v.morphoIrm());
            console.log("LLTV:", v.morphoLltv());
        } else {
            // Dolomite
            console.log("\n--- Dolomite Config ---");
            console.log("DolomiteMargin:");
            console.logAddress(address(v.dolomiteMargin()));
            console.log("DepositWithdrawalRouter:");
            console.logAddress(address(v.depositWithdrawalRouter()));
            console.log("BorrowPositionRouter:");
            console.logAddress(address(v.borrowPositionRouter()));
            console.log("GenericTraderRouter:");
            console.logAddress(address(v.genericTraderRouter()));
            console.log("Isolation Mode:", v.isIsolationMode());
            console.log("Isolation Market ID:", v.isolationMarketId());
            console.log("Collateral Market ID:", v.collateralMarketId());
            console.log("Borrow Market ID:", v.borrowMarketId());
            console.log("Pricing Market ID:", v.pricingMarketId());
            console.log("Swap Router (0=OOGA, 1=ODOS):", uint8(v.dolomiteSwapRouter()));
            console.log("Isolation Proxy:");
            console.logAddress(v.dolomiteIsolationProxy());
        }

        // --- Position ---
        console.log("\n--- Position ---");
        (bool okPos, bytes memory posData) = vault.staticcall(abi.encodeWithSignature("getPosition(bool)", true));
        if (okPos && posData.length >= 64) {
            (uint256 collateral, uint256 borrowed) = abi.decode(posData, (uint256, uint256));
            console.log("Collateral Deposited:", collateral);
            console.log("Asset Borrowed:", borrowed);
        } else {
            console.log("Collateral Deposited:", v.totalCollateralDeposited());
            console.log("Asset Borrowed:", v.totalAssetBorrowed());
        }
        console.log("Assets in Orderly:", v.totalAssetsInOrderly());

        // --- Trade Cycle ---
        console.log("\n--- Trade Cycle ---");
        uint256 cycleId = v.currentTradeCycleId();
        console.log("Current Cycle ID:", cycleId);
        (bool ok, bytes memory data) = vault.staticcall(abi.encodeWithSignature("tradeCycles(uint256)", cycleId));
        if (ok && data.length >= 32) {
            uint8 status = uint8(uint256(bytes32(data)));
            console.log("Status (0=INIT, 1=OPEN, 2=PENDING, 3=CLOSED):", status);
        }

        // --- Balances ---
        console.log("\n--- Contract Balances ---");
        console.log("Collateral:", IERC20(address(v.collateralAsset())).balanceOf(vault));
        console.log("Borrow:", IERC20(address(v.borrowAsset())).balanceOf(vault));
        console.log("Deposit Asset:", IERC20(v.asset()).balanceOf(vault));
        console.log("ETH:", vault.balance);

        // --- Roles ---
        console.log("\n--- Roles ---");
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        console.log("Deployer:");
        console.logAddress(deployer);
        console.log("Is Admin:", v.hasRole(0x00, deployer));
        console.log("Is Operator:", v.hasRole(keccak256("OPERATOR_ROLE"), deployer));

        // --- State ---
        console.log("\n--- State ---");
        console.log("Paused:", v.paused());
        console.log("Orderly Vault:");
        console.logAddress(v.ivault());

        address rewardTkn = address(v.rewardToken());
        if (rewardTkn != address(0)) {
            console.log("Reward Token:");
            console.logAddress(rewardTkn);
        }

        console.log("========================================");
    }

    function debugVaultState(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);

        // Check trade cycle status
        uint256 cycleId = v.currentTradeCycleId();
        console.log("=== Vault Debug ===");
        console.log("Current cycle ID:", cycleId);

        // Check trade cycle status via raw call (avoid Position[] decode issue)
        (bool ok, bytes memory data) = vault.staticcall(abi.encodeWithSignature("tradeCycles(uint256)", cycleId));
        if (ok && data.length >= 32) {
            uint8 status = uint8(uint256(bytes32(data)));
            console.log("Cycle status (0=INIT,1=OPEN,2=PENDING,3=CLOSED):", status);
        }

        // Check internal counters
        (uint256 collateral, uint256 borrowed) = v.getPosition(true);
        console.log("totalCollateralDeposited:", collateral);
        console.log("totalAssetBorrowed:", borrowed);

        // Check roles
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        bool isOperator = v.hasRole(keccak256("OPERATOR_ROLE"), deployer);
        bool isAdmin = v.hasRole(0x00, deployer);
        console.log("Deployer is operator:", isOperator);
        console.log("Deployer is admin:", isAdmin);

        // Check isolation proxy
        address proxy = v.dolomiteIsolationProxy();
        console.log("Isolation proxy:");
        console.logAddress(proxy);

        // Check paused
        bool paused = v.paused();
        console.log("Paused:", paused);

        // Check Dolomite balance (view)
        (uint256 mainCol, ) = v.getPosition(true);
        console.log("Dolomite main balance (view):", mainCol);

        // Check balance via broadcast context + try withdraw
        uint256 pk = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(pk);
        (uint256 mainCol2, ) = v.getPosition(true);
        console.log("Dolomite main balance (broadcast):", mainCol2);

        if (mainCol2 > 0) {
            console.log("Attempting withdraw of:", mainCol2);
            try v.withdrawCollateral(mainCol2) {
                console.log("Withdraw SUCCESS");
            } catch Error(string memory reason) {
                console.log("Withdraw FAILED (reason):", reason);
            } catch (bytes memory lowLevelData) {
                console.log("Withdraw FAILED (low-level):");
                console.logBytes(lowLevelData);
            }
        }
        vm.stopBroadcast();
    }

    function getMainAccountBalanceFromDolomite(address vault) public {
        (uint256 collateralBalance, uint256 borrowBalance) = getVault(vault).getPosition(true);
        console.log("=== Main Account ===");
        console.log("Collateral (diBGT):", collateralBalance);
        console.log("Borrow (USDC):", borrowBalance);
    }

    function getDebtAccountBalanceFromDolomite(address vault) public {
        (uint256 collateralBalance, uint256 borrowBalance) = getVault(vault).getPosition(false);
        console.log("=== Debt Account ===");
        console.log("Collateral (diBGT):", collateralBalance);
        console.log("Borrow (USDC):", borrowBalance);
    }

    function checkAllowedTrader(address vault, address trader) public {
        bool allowed = getVault(vault).allowedTraders(trader);
        console.log("=== Allowed Trader ===");
        console.logAddress(trader);
        console.log("Allowed:", allowed);
    }

    function rescueToken(address vault, address token, address to) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getVault(vault).rescueToken(token, to);
        vm.stopBroadcast();
    }

    function getCycleHistory(address vault, uint256 cycleId) public {
        DiracHoneyPotV1 v = getVault(vault);
        Data.Position[] memory positions = v.getCyclePositions(cycleId);

        string[8] memory opNames = [
            "SWAP",
            "SUPPLY_COLLATERAL",
            "BORROW_ASSET",
            "DEPOSIT_ORDERLY",
            "WITHDRAW_ORDERLY",
            "REPAY_DEBT",
            "REPAY_DEBT_WITH_COLLATERAL",
            "WITHDRAW_COLLATERAL"
        ];

        console.log("=== Cycle", cycleId, "History ===");
        console.log("Total operations:", positions.length);

        for (uint256 i = 0; i < positions.length; i++) {
            console.log("---");
            console.log("Op #", i);
            console.log("  Type:", opNames[uint8(positions[i].operationType)]);
            console.log("  Amount:", positions[i].amount);
            console.log("  Timestamp:", positions[i].timestamp);
        }
    }

    function getAllowedTraders(address vault) public {
        DiracHoneyPotV1 v = getVault(vault);
        console.log("=== Allowed Traders Check ===");

        address[5] memory traders = [
            0xFd88aD4849BA0F729D6fF4bC27Ff948Ab1Ac3dE7,
            0x34E08961BFF5FE27b44F814A470970dB6e90108A,
            0x27F66bA3fDa600239F48526Bb26A1F8D5700ccf7,
            0x2d4507003Ec7fCB2Bb8CC8f81E61740e249d417A,
            0xBDfa234cD3e53E0c1e898D5C26de3a5f5e559e49
        ];

        for (uint256 i = 0; i < traders.length; i++) {
            bool allowed = v.allowedTraders(traders[i]);
            console.logAddress(traders[i]);
            console.log("  Allowed:", allowed);
        }
    }

// ============= DiracDeltaNeutral Deployment =============

    function _getDeltaNeutralFactoryAddress() internal view returns (address) {
        return vm.envAddress(_envKey("DN_FACTORY_ADDR"));
    }

    /// @notice Deploy DiracDeltaNeutral implementation, factory, FeeAdmin, and create a vault
    /// @dev Set HYPERLIQUID_BRIDGE env var + standard chain config. config.orderlyVault = Hyperliquid bridge
    function deployDeltaNeutralFactoryAndVault() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracDeltaNeutral implementation = new DiracDeltaNeutral();
        console.log("DeltaNeutral Implementation:");
        console.logAddress(address(implementation));

        FeeAdmin feeAdmin = new FeeAdmin(vm.addr(deployerPrivateKey));
        console.log("FeeAdmin:");
        console.logAddress(address(feeAdmin));

        DiracVaultFactory factory = new DiracVaultFactory(address(implementation));
        console.log("Factory:");
        console.logAddress(address(factory));

        Data.VaultConfig memory config = _loadChainConfig();
        address vault = factory.createVault(config);
        console.log("DeltaNeutral Vault:");
        console.logAddress(vault);

        feeAdmin.setFeeConfig(vault, FeeAdmin.FeeConfig({
            performanceFeeBps: config.performanceFeeBps,
            managementFeeBps: config.managementFeeBps,
            feeRecipient: config.feeRecipient,
            rebalancingThresholdBps: config.rebalancingThresholdBps,
            fundingFilterBps: config.fundingFilterBps
        }));

        vm.stopBroadcast();
    }

    /// @notice Deploy a DeltaNeutral vault using the existing factory
    /// @dev Uses FACTORY_ADDR. config.orderlyVault = Hyperliquid bridge address
    function deployDeltaNeutralVault() public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        DiracVaultFactory factory = DiracVaultFactory(_getFactoryAddress());
        FeeAdmin feeAdmin = FeeAdmin(_getFeeAdminAddress());
        Data.VaultConfig memory config = _loadChainConfig();

        // Update impl to DiracDeltaNeutral
        DiracDeltaNeutral impl = new DiracDeltaNeutral();
        factory.setImplementation(address(impl));
        console.log("DeltaNeutral Implementation:");
        console.logAddress(address(impl));

        address vault = factory.createVault(config);
        console.log("DeltaNeutral Vault:");
        console.logAddress(vault);

        feeAdmin.setFeeConfig(vault, FeeAdmin.FeeConfig({
            performanceFeeBps: config.performanceFeeBps,
            managementFeeBps: config.managementFeeBps,
            feeRecipient: config.feeRecipient,
            rebalancingThresholdBps: config.rebalancingThresholdBps,
            fundingFilterBps: config.fundingFilterBps
        }));

        vm.stopBroadcast();
    }

    function getDeltaNeutralVault(address vault) internal pure returns (DiracDeltaNeutral) {
        return DiracDeltaNeutral(payable(vault));
    }

    function depositToHyperliquid(address vault, uint64 amount, address destination) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getDeltaNeutralVault(vault).depositToHyperliquid(amount, destination);
        vm.stopBroadcast();
        console.log("Deposited to Hyperliquid:", amount);
    }

    function withdrawFromHyperliquid(address vault, uint256 amountReceived) public {
        uint256 deployerPrivateKey = vm.envUint("DEPLOYER_PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        getDeltaNeutralVault(vault).withdrawFromHyperliquid(amountReceived);
        vm.stopBroadcast();
        console.log("Withdrawn from Hyperliquid:", amountReceived);
    }

}
