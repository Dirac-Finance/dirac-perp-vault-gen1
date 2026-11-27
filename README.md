> **Gen 1 · Perp Vault: historical.** First generation of the Dirac vault framework (Nov 2025 – Apr 2026): a leveraged ERC-4626 vault combining lending, DEX swaps and perpetual hedging (Orderly), first on Berachain, then Arbitrum. It was superseded by the Dirac Curator Framework (Gen 2, then Gen 3 on Morpho Vault V2). **Not maintained:** do not deploy it or deposit into it. More: [Dirac Finance on GitHub](https://github.com/Dirac-Finance).

# Dirac Honeypot Perpetual Vault

An ERC-4626 leveraged vault on **Berachain** that combines Dolomite lending, Kodiak DEX swaps, and Orderly perpetuals trading into a single managed strategy.

## Strategy Flow

```
Users deposit USDC
       |
       v
  [1] Swap USDC -> iBGT  (Kodiak DEX)
       |
       v
  [2] Supply iBGT to Dolomite as collateral
       |
       v
  [3] Borrow USDC against collateral (Dolomite)
       |
       v
  [4] Deploy borrowed USDC to Orderly for perps trading
       |
       v
  [5] Unwind: repay debt -> withdraw collateral -> swap back -> return USDC to users
```

## Architecture

```
src/
  contracts/
    DiracHoneyPotV1.sol   # Main vault — ERC-4626, swaps, Dolomite ops, Orderly deposits
  controls/
    Controller.sol        # Access control, trade cycle state machine, Dolomite constants
  data/
    Data.sol              # Shared structs and enums (TradeCycle, PositionData)
  events/
    Events.sol            # All events and custom errors
  interfaces/
    IDiracHoneyPotV1.sol  # Full vault interface
    IDolomite.sol         # Dolomite Margin, routers, isolation mode proxy
    IKXRouter.sol         # Kodiak DEX router
    IOrderly.sol          # Orderly vault deposit types

script/
    Deploy.d.sol          # On-chain deployment + interaction helpers
    DeployVault.s.sol     # Proxy deployment script
    InteractVault.s.sol   # Operator interaction script (swap, supply, borrow)

test/
    DiracHoneyPotV1.t.sol # Fork tests against Berachain mainnet
```

## Key Components

### DiracHoneyPotV1

The main vault contract inheriting ERC-4626 and Controller. Manages the full lifecycle:

- **Deposits/Withdrawals** — gated by trade cycle status (`INIT`/`CLOSED` only)
- **Kodiak Swaps** — USDC <-> iBGT via hardcoded KXRouter with slippage protection
- **Dolomite Integration** — supply collateral, open borrow positions, repay debt, withdraw collateral, claim rewards
- **Orderly** — deposit borrowed USDC for perpetuals trading
- **totalAssets()** — reads live Dolomite balances (both main and borrow accounts) to reflect real collateral value and debt, accounting for liquidations and interest accrual

### Controller

Manages access control (Admin, Operator, Manager roles), trade cycle state machine (`INIT -> OPEN -> PENDING -> CLOSED`), pausability, and reentrancy protection. Stores all Dolomite constants and router addresses.

### Trade Cycle

| Status    | Allowed Operations                       |
|-----------|------------------------------------------|
| `INIT`    | Deposits, withdrawals, redemptions       |
| `OPEN`    | Swaps, Dolomite ops, Orderly deposits    |
| `PENDING` | Transition state (admin requests end)    |
| `CLOSED`  | Deposits, withdrawals, redemptions       |

## External Protocols

| Protocol   | Purpose                          | Mainnet Address                              |
|------------|----------------------------------|----------------------------------------------|
| Dolomite   | Collateral/borrow margin engine  | `0x003Ca23Fd5F0ca87D01F6eC6CD14A8AE60c2b97D` |
| Kodiak     | DEX swaps (USDC <-> iBGT)       | `0x43Dac637c4383f91B4368041E7A8687da3806Cae`  |
| Orderly    | Perpetuals trading venue         | Configurable at initialization                |

### Dolomite Market IDs

| Market | ID  |
|--------|-----|
| diBGT  | 38  |
| iBGT   | 34  |
| USDC   | 2   |

## Build & Test

Requires [Foundry](https://book.getfoundry.sh/).

```bash
# Install dependencies
forge install

# Build
forge build

# Run tests (forks Berachain mainnet)
forge test -vv

# Run a single test
forge test --mt test_UnwindPosition -vvv
```

Tests run against a Berachain mainnet fork (default RPC: `https://rpc.berachain.com/`). Override with `BERA_RPC_URL` env var.

## Test Coverage

23 tests covering:

- ERC-4626 deposit/withdraw/redeem (single and multi-user)
- Full leverage strategy flow (deposit -> swap -> supply -> borrow -> orderly)
- Dolomite integration (supply, borrow, repay with isolation proxy, withdraw)
- Position unwind with trade cycle close and user redemption
- Kodiak swap simulations (both directions, slippage protection)
- Access control (operator-only, admin-only)
- Edge cases (zero amounts, debt-exists guards)
- Fuzz tests (deposit amounts, multi-user deposits, swap amounts)

## Roles

| Role              | Permissions                                                  |
|-------------------|--------------------------------------------------------------|
| `DEFAULT_ADMIN`   | Start/end trade cycles, set isolation proxy, pause, set buffer |
| `OPERATOR_ROLE`   | Execute swaps, Dolomite ops, Orderly deposits, set Orderly assets |
| `MANAGER_ROLE`    | Reserved for future use                                      |

## Security Notes

- Kodiak swap approvals are hardcoded to the KXRouter address (no user-supplied spender)
- Borrow position uses isolation mode via Dolomite's `IsolationModeUpgradeableProxy`
- `totalAssets()` reads live on-chain Dolomite balances rather than relying solely on internal accounting
- Collateral withdrawal is blocked while debt exists
- Interest buffer (default 5%, max 50%) is configurable for debt repayment overpayment
