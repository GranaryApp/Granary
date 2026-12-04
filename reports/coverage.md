# Test coverage (next-version tree)

Re-measured 2026-12-04 with Foundry (`forge coverage`, solc 0.8.24) after adding branch-coverage tests (`test/unit/BranchCoverage.t.sol`, `test/unit/BranchCoverageStrategies.t.sol`). Full suite: 241 tests, all passing (unit, fuzz, invariant, fork). Previous measurement (same day, 166 tests): branches 56.67% (119/210).

## Per-file coverage (src/)

| File | % Lines | % Statements | % Branches | % Funcs |
|---|---|---|---|---|
| src/GranaryFactory.sol | 100.00% (79/79) | 100.00% (96/96) | 100.00% (18/18) | 100.00% (16/16) |
| src/Silo.sol | 98.85% (172/174) | 99.57% (234/235) | 100.00% (49/49) | 96.30% (26/27) |
| src/YieldReserve.sol | 100.00% (40/40) | 98.25% (56/57) | 92.86% (13/14) | 100.00% (7/7) |
| src/oracles/TwapOracle.sol | 100.00% (28/28) | 100.00% (31/31) | 100.00% (6/6) | 100.00% (4/4) |
| src/sheaf/SheafBasket.sol | 100.00% (107/107) | 100.00% (131/131) | 100.00% (21/21) | 100.00% (18/18) |
| src/sheaf/SheafFactory.sol | 100.00% (55/55) | 100.00% (77/77) | 100.00% (12/12) | 100.00% (8/8) |
| src/strategies/AaveLendingStrategy.sol | 100.00% (57/57) | 100.00% (85/85) | 100.00% (11/11) | 100.00% (9/9) |
| src/strategies/LendingStrategy.sol | 98.08% (51/52) | 98.67% (74/75) | 100.00% (12/12) | 100.00% (8/8) |
| src/strategies/LiquidityStrategy.sol | 98.33% (236/240) | 98.11% (363/370) | 95.52% (64/67) | 100.00% (23/23) |
| **Total (src/)** | **99.16% (825/832)** | **99.14% (1147/1157)** | **98.10% (206/210)** | **99.17% (119/120)** |

## Unreachable branches (4 of 210)

These branches cannot be taken through any public call path and are documented instead of forced:

- `YieldReserve` constructor, `if (initialOwner == address(0)) revert ZeroAddress()` — shadowed by the `Ownable` base constructor, which reverts with `OwnableInvalidOwner` first (proven by `test_Reserve_ConstructorZeroOwnerRevertsInOwnable`). The same shadowing applies to the `initialOwner` operand in the `GranaryFactory` and `SheafFactory` constructor checks, but those lines are still counted as covered because the revert is taken via the other operands.
- `LiquidityStrategy` TickMath `TickOutOfRange` revert — `getSqrtRatioAtTick` is only ever called with `tickLower`/`tickUpper`, which the constructor validates against `MAX_TICK`. No public path passes an out-of-range tick.
- `LiquidityStrategy` `_amount0ForLiquidity` / `_amount1ForLiquidity` argument-order swaps (`if (sqrtA > sqrtB)`) — the only caller, `_amountsForLiquidity`, always passes ordered bounds (`sqrtLower <= sqrtPrice <= sqrtUpper` by construction of its three range branches). Defensive library code.

Two further branches are covered only by tests that step outside the factory's normal configuration, and are unreachable in the deployed configuration:

- `Silo.deploy` `ExceedsFree` check — under `GranaryFactory` the deploy cap is the constant 2000 bps, so the cap check always binds first. Covered by initializing a Silo clone directly with a 20,000 bps cap (`test_Silo_DeployExceedsFreeWithOversizedCap`).
- `Silo.claimYield` `ReserveNotSet` check — credited yield can only exist when the reserve is set (`creditYield` requires it) and the factory can never unset it. Covered by writing `creditedYield` directly in storage (`test_Silo_ClaimYieldReserveNotSetReverts`).

## Method (read this before quoting the numbers)

Coverage was measured in two runs and merged per file, because a single `forge coverage` run over the whole tree exceeds the memory of the machine it was run on:

- Run A: whole tree, optimizer off (Foundry coverage default). `LiquidityStrategy.sol` does not compile in that mode (stack too deep), so in the throwaway measurement copy it was replaced by an interface stub and its dedicated test files were held out; one attack test that needs the real TWAP revert (`test_Attack_TwapManipulationBlocksLiquidityDeploy`) was skipped in the throwaway copy only. All other files were measured against the real code with the remaining suite (193 tests passed, 1 skipped).
- Run B: real `LiquidityStrategy.sol` and `LendingStrategy.sol` measured with `--ir-minimum` (viaIR) running their dedicated test files (`Strategies.t.sol`, `LiquidityVolumeCap.t.sol`, `BranchCoverageStrategies.t.sol`; 47 tests).

Per-file rows above come from whichever run measured the real file; totals are the sum over src/. The throwaway measurement copies were deleted after the run; the real tree was not modified for measurement.
