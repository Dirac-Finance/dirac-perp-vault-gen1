# Dirac Honeypot Perpetual Vault — Technical Overview

## What is Dirac Honeypot?

Dirac Honeypot is a **leveraged perpetual trading vault** deployed on **Berachain**. Users deposit USDC into an ERC4626-compliant vault and receive DHPV shares representing their proportional ownership. The vault operator executes a multi-protocol strategy to generate yield through leveraged perpetual trading.

---

## Strategy Flow

```
User deposits USDC
        |
        v
  [1] Swap USDC -> iBGT (via Kodiak DEX)
        |
        v
  [2] Supply iBGT as collateral (Dolomite Margin)
        |
        v
  [3] Borrow USDC against iBGT (Dolomite Margin)
        |
        v
  [4] Deploy borrowed USDC to perpetual trading (Orderly Protocol)
        |
        v
  [5] Collect trading PnL + staking rewards
        |
        v
  [6] Unwind: repay debt -> withdraw collateral -> swap back -> return USDC to vault
```

**Net effect**: Users gain exposure to leveraged perpetual trading returns while holding a single vault share token.

---

## Protocol Integrations

| Protocol | Role | Chain |
|----------|------|-------|
| **Dolomite Margin** | Lending/borrowing — iBGT collateral, USDC debt | Berachain |
| **Kodiak DEX** | Token swaps (USDC <-> iBGT) | Berachain |
| **Orderly Protocol** | Perpetual futures trading | Cross-chain (Berachain settlement) |
| **OpenZeppelin** | ERC4626, access control, upgradeable proxy | — |

---

## Architecture

```
DiracHoneyPotV1 (ERC4626 Vault)
├── Controller (Access Control + Trade Cycle Management)
│   ├── AccessControlUpgradeable (ADMIN, OPERATOR, MANAGER roles)
│   ├── PausableUpgradeable (Emergency pause)
│   └── ReentrancyGuardUpgradeable
├── ERC4626Upgradeable (Vault standard)
└── ERC1967Proxy (Upgradeable proxy pattern)
```

### Contract Structure

| Contract | Path | Purpose |
|----------|------|---------|
| `DiracHoneyPotV1` | `src/contracts/DiracHoneyPotV1.sol` | Core vault — deposits, withdrawals, Dolomite lending, Kodiak swaps, Orderly integration |
| `Controller` | `src/controls/Controller.sol` | Role-based access, trade cycle state machine, pause/unpause, configuration |
| `Data` | `src/data/Data.sol` | Shared structs and enums (TradeCycleStatus, PositionData) |
| `Events` | `src/events/Events.sol` | Event definitions and custom errors |
| `IDiracHoneyPotV1` | `src/interfaces/IDiracHoneyPotV1.sol` | Full vault interface |
| `IDolomite` | `src/interfaces/IDolomite.sol` | Dolomite Margin protocol interfaces |
| `IKXRouter` | `src/interfaces/IKXRouter.sol` | Kodiak DEX router interface |
| `IOrderly` | `src/interfaces/IOrderly.sol` | Orderly Protocol vault interface |

---

## Trade Cycle Lifecycle

The vault operates in discrete trade cycles managed by the operator:

```
INIT  -->  OPEN  -->  PENDING  -->  CLOSED
 ^                                    |
 |____________________________________|
```

| Status | Deposits | Withdrawals | Trading |
|--------|----------|-------------|---------|
| **INIT** | Yes | Yes | No |
| **OPEN** | No | No | Yes |
| **PENDING** | No | No | Unwinding |
| **CLOSED** | Yes | Yes | No |

- **INIT/CLOSED**: Users can deposit and withdraw freely
- **OPEN**: Operator executes strategy (swap, supply, borrow, trade)
- **PENDING**: Operator unwinds positions before closing

---

## Role-Based Access Control

| Role | Permissions |
|------|------------|
| **DEFAULT_ADMIN** | Grant/revoke roles, upgrade contract, set isolation proxy, withdraw ETH, emergency pause/unpause |
| **OPERATOR** | Execute trades: swap tokens, supply/withdraw collateral, borrow/repay, deposit to Orderly, manage trade cycles |
| **MANAGER** | Update configuration: interest buffer, Orderly asset tracking |

---

## Security Model

### On-Chain Protections
- **Reentrancy guards** on all state-changing functions
- **Pausable** — admin can freeze all operations instantly
- **Slippage protection** on all Kodiak swaps with minimum output enforcement
- **Hardcoded router approvals** — token approvals restricted to the Kodiak KXRouter, preventing operator from approving arbitrary contracts
- **Real-time Dolomite balance reads** — `totalAssets()` queries actual on-chain Dolomite positions rather than relying on manual state tracking, ensuring accuracy after liquidations or interest accrual
- **Interest buffer** — configurable buffer (default 5%) on debt repayment to cover accrued interest

### Upgradeability
- ERC1967 proxy pattern (OpenZeppelin)
- Implementation can be upgraded by admin
- Storage layout preserved across upgrades

### Key Constants (Berachain Mainnet)

| Constant | Address |
|----------|---------|
| Dolomite Margin | `0x003Ca23Fd5F0ca87D01F6eC6CD14A8AE60c2b97D` |
| Deposit/Withdrawal Router | `0xf8b2c637A68cF6A17b1DF9F8992EeBeFf63d2dFf` |
| Borrow Position Router | `0xF579b345cdA0860668b857De10ABD62442133D0F` |
| Generic Trader Router | `0x7b61CbA306CfdB02493b94757143132B1b72Bc6b` |
| Kodiak KXRouter | `0x43Dac637c4383f91B4368041E7A8687da3806Cae` |
| iBGT (collateral) | `0xac03CABA51e17c86c921E1f6CBFBdC91F8BB2E6b` |
| USDC (deposit/borrow) | `0x549943e04f40284185054145c6E4e9568C1D3241` |

---

## ERC4626 Vault Mechanics

- **Deposit asset**: USDC (6 decimals)
- **Share token**: DHPV (Dirac Honeypot Perpetual Vault)
- **Initial exchange rate**: 1:1 (1 USDC = 1 DHPV share)
- **NAV calculation**: `totalAssets() = vault USDC + Dolomite collateral (in USD) - Dolomite debt + Orderly assets`
- Share price adjusts automatically based on strategy PnL

### User Flow
```
deposit(1000 USDC)  -->  receive ~1000 DHPV shares
   ... trade cycle runs ...
redeem(1000 DHPV)   -->  receive USDC (more or less depending on PnL)
```

---

## Risk Factors

| Risk | Mitigation |
|------|-----------|
| **iBGT price drop** → liquidation on Dolomite | Conservative LTV ratios, real-time position monitoring |
| **Perpetual trading losses** on Orderly | Operator risk management, trade cycle duration limits |
| **Smart contract risk** | OpenZeppelin battle-tested libraries, upgradeable for patches |
| **Operator misbehavior** | Role separation (admin ≠ operator), hardcoded router approvals, pause capability |
| **Oracle manipulation** | Dolomite's own oracle system for price feeds |

---

## Tech Stack

- **Solidity** 0.8.28 (via-IR, Cancun EVM)
- **Foundry** (Forge for testing, Script for deployment)
- **OpenZeppelin** v5.3.0 (Contracts + Upgradeable)
- **Uniswap V3** periphery (TransferHelper)
- **Chain**: Berachain (Chain ID 80094)

---

## Test Suite

Tests run against a **forked Berachain mainnet** using real protocol state:

```bash
forge test -vv
```

Coverage includes:
- ERC4626 deposit/withdraw/redeem/mint
- Multi-user deposit scenarios
- Full leverage strategy flow (deposit → swap → supply → borrow → orderly)
- Dolomite integration (supply, borrow, leverage ratio)
- Kodiak swap execution with slippage protection
- Access control enforcement
- Fuzz testing on deposit amounts and user counts

---

## Deployment

```bash
# Deploy implementation + proxy
forge script script/DeployVault.s.sol --rpc-url $RPC_URL --broadcast

# Interact with deployed vault
forge script script/InteractVault.s.sol --sig "startTradeCycle(uint256)" 604800 --rpc-url $RPC_URL --broadcast
```

---

## Contact

For technical questions about the vault architecture, smart contract security, or integration details, reach out to the Dirac team.
