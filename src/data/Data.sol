// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.10;

library Data {

    // The trade cycle status
    enum TradeCycleStatus {
        INIT,
        OPEN,
        PENDING,
        CLOSED
    }

    enum OperationType {
        SWAP,
        SUPPLY_COLLATERAL,
        BORROW_ASSET,
        DEPOSIT_ORDERLY,
        WITHDRAW_ORDERLY,
        REPAY_DEBT,
        REPAY_DEBT_WITH_COLLATERAL,
        WITHDRAW_COLLATERAL
    }

    enum LendingProtocol {
        DOLOMITE,
        MORPHO
    }

    enum DolomiteSwapRouter {
        OOGA_BOOGA,
        ODOS
    }

    struct Position {
        OperationType operationType;
        uint256 timestamp;
        uint256 amount;
    }

    struct TradeCycle {
        TradeCycleStatus status; // The status of the trade cycle
        uint256 startedAt; // The time when the trade cycle started
        uint256 endedAt; // The time when the trade cycle ended
        uint256 AmountAvailable;
        Position[] positions; // History of all operations this cycle
    }

    struct VaultConfig {
        string name;
        string symbol;
        address assetDeposit;
        address collateralAsset;
        address borrowAsset;
        // Dolomite
        address dolomiteMargin;
        address depositWithdrawalRouter;
        address borrowPositionRouter;    // address(0) if non-isolate
        address genericTraderRouter;     // address(0) if not used
        address kxRouter;
        // Market IDs
        uint256 collateralMarketId;
        uint256 borrowMarketId;
        uint256 pricingMarketId;
        // Mode
        bool isIsolationMode;
        uint256 isolationMarketId;       // 0 if non-isolate
        // Orderly (optional)
        address orderlyVault;            // address(0) if not used
        // Lending protocol selection
        LendingProtocol lendingProtocol; // DOLOMITE or MORPHO
        // Morpho Blue (only used when lendingProtocol == MORPHO)
        address morpho;
        address morphoOracle;
        address morphoIrm;
        uint256 morphoLltv;
        // Dolomite swap router selection (only used when lendingProtocol == DOLOMITE)
        DolomiteSwapRouter dolomiteSwapRouter;
        // Fees & Risk Parameters
        uint256 performanceFeeBps;        // ex: 100 = 1%
        uint256 managementFeeBps;         // ex: 100 = 1%
        address feeRecipient;
        uint256 rebalancingThresholdBps;  // ex: 4200 = 42%
        int256  fundingFilterBps;         // ex: -25 = -2.5 bps
    }
}
