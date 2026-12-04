# Test coverage (next-version tree)

Measured 2026-12-04 with Foundry (`forge coverage`, solc 0.8.24). Full suite: 166 tests, all passing (unit, fuzz, invariant, fork).

## Per-file coverage (src/)

| File | % Lines | % Statements | % Branches | % Funcs |
|---|---|---|---|---|
| src/GranaryFactory.sol | 97.47% (77/79) | 92.71% (89/96) | 61.11% (11/18) | 100.00% (16/16) |
| src/Silo.sol | 98.28% (171/174) | 95.32% (224/235) | 79.59% (39/49) | 96.30% (26/27) |
| src/YieldReserve.sol | 100.00% (40/40) | 89.47% (51/57) | 57.14% (8/14) | 100.00% (7/7) |
| src/oracles/TwapOracle.sol | 96.43% (27/28) | 90.32% (28/31) | 50.00% (3/6) | 100.00% (4/4) |
| src/sheaf/SheafBasket.sol | 98.13% (105/107) | 92.37% (121/131) | 52.38% (11/21) | 100.00% (18/18) |
| src/sheaf/SheafFactory.sol | 98.18% (54/55) | 92.21% (71/77) | 50.00% (6/12) | 100.00% (8/8) |
| src/strategies/AaveLendingStrategy.sol | 100.00% (57/57) | 90.59% (77/85) | 27.27% (3/11) | 100.00% (9/9) |
| src/strategies/LendingStrategy.sol | 98.08% (51/52) | 86.67% (65/75) | 25.00% (3/12) | 100.00% (8/8) |
| src/strategies/LiquidityStrategy.sol | 95.00% (228/240) | 89.46% (331/370) | 52.24% (35/67) | 100.00% (23/23) |
| **Total (src/)** | **97.36% (810/832)** | **91.36% (1057/1157)** | **56.67% (119/210)** | **99.17% (119/120)** |

## Method (read this before quoting the numbers)

Coverage was measured in two runs and merged per file, because a single `forge coverage` run over the whole tree exceeds the memory of the machine it was run on:

- Run A: whole tree, optimizer off (Foundry coverage default). `LiquidityStrategy.sol` does not compile in that mode (stack too deep), so in the throwaway measurement copy it was replaced by an interface stub and its two dedicated test files were held out. All other files were measured against the real code with the full remaining suite (145 tests).
- Run B: real `LiquidityStrategy.sol` and `LendingStrategy.sol` measured with `--ir-minimum` (viaIR) running their dedicated test files (`Strategies.t.sol`, `LiquidityVolumeCap.t.sol`).

Per-file rows above come from whichever run measured the real file; totals are the sum over src/. Branch coverage is the weakest number and is reported as-is: many branches are defensive reverts (zero-address, cap, pause checks) that tests cover by expecting the revert at the call site rather than by hitting both sides of every condition.
