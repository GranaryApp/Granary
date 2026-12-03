# Slither Report — Granary Silos Contracts

- Project: Granary contracts (Foundry, solc 0.8.24)
- Scope: `src/` only (test/, script/, lib/ excluded via `--filter-paths`)
- Tool: Slither 0.11.6, 102 detectors, 43 contracts analyzed
- Date: 2026-12-02

## Summary

| Severity | Count |
|---|---|
| High | 0 |
| Medium | 35 |
| Low | 27 |
| Informational | 8 |
| Optimization | 2 |
| **Total** | **72** |

## Medium (35)

### M-1. `divide-before-multiply`

- Location: src/strategies/LiquidityStrategy.sol#37-64, src/strategies/LiquidityStrategy.sol#61, src/strategies/LiquidityStrategy.sol#62
- Confidence: Medium

```
TickMath.getSqrtRatioAtTick(int24) (src/strategies/LiquidityStrategy.sol#37-64) performs a multiplication on the result of a division:
	- ratio = (ratio * 0x48a170391f7dc42444e8fa2) >> 128 (src/strategies/LiquidityStrategy.sol#61)
	- ratio = type()(uint256).max / ratio (src/strategies/LiquidityStrategy.sol#62)
```

### M-2. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#566-570, src/strategies/LiquidityStrategy.sol#569
- Confidence: High

```
LiquidityStrategy._minimum(uint256) (src/strategies/LiquidityStrategy.sol#566-570) uses a dangerous strict equality:
	- minimum == 0 (src/strategies/LiquidityStrategy.sol#569)
```

### M-3. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#261-283, src/strategies/LiquidityStrategy.sol#271
- Confidence: High

```
LiquidityStrategy.deposit(address,uint256) (src/strategies/LiquidityStrategy.sol#261-283) uses a dangerous strict equality:
	- received == 0 (src/strategies/LiquidityStrategy.sol#271)
```

### M-4. `incorrect-equality`

- Location: src/strategies/LendingStrategy.sol#79-96, src/strategies/LendingStrategy.sol#87
- Confidence: High

```
LendingStrategy.deposit(address,uint256) (src/strategies/LendingStrategy.sol#79-96) uses a dangerous strict equality:
	- received == 0 (src/strategies/LendingStrategy.sol#87)
```

### M-5. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#411-429, src/strategies/LiquidityStrategy.sol#421
- Confidence: High

```
LiquidityStrategy._addLiquidity(address,uint256,uint256) (src/strategies/LiquidityStrategy.sol#411-429) uses a dangerous strict equality:
	- tokenIdPerSilo[silo] == 0 (src/strategies/LiquidityStrategy.sol#421)
```

### M-6. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#510-520, src/strategies/LiquidityStrategy.sol#512
- Confidence: High

```
LiquidityStrategy._estimateOut(address,uint256) (src/strategies/LiquidityStrategy.sol#510-520) uses a dangerous strict equality:
	- sqrtPriceX96 == 0 || amountIn == 0 (src/strategies/LiquidityStrategy.sol#512)
```

### M-7. `incorrect-equality`

- Location: src/YieldReserve.sol#96-105, src/YieldReserve.sol#103
- Confidence: High

```
YieldReserve.fund(address,uint256) (src/YieldReserve.sol#96-105) uses a dangerous strict equality:
	- received == 0 (src/YieldReserve.sol#103)
```

### M-8. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#566-570, src/strategies/LiquidityStrategy.sol#567
- Confidence: High

```
LiquidityStrategy._minimum(uint256) (src/strategies/LiquidityStrategy.sol#566-570) uses a dangerous strict equality:
	- expected == 0 (src/strategies/LiquidityStrategy.sol#567)
```

### M-9. `incorrect-equality`

- Location: src/strategies/AaveLendingStrategy.sol#101-118, src/strategies/AaveLendingStrategy.sol#109
- Confidence: High

```
AaveLendingStrategy.deposit(address,uint256) (src/strategies/AaveLendingStrategy.sol#101-118) uses a dangerous strict equality:
	- received == 0 (src/strategies/AaveLendingStrategy.sol#109)
```

### M-10. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#526-539, src/strategies/LiquidityStrategy.sol#527
- Confidence: High

```
LiquidityStrategy._amountsForLiquidity(uint128) (src/strategies/LiquidityStrategy.sol#526-539) uses a dangerous strict equality:
	- liquidity == 0 (src/strategies/LiquidityStrategy.sol#527)
```

### M-11. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#293-309, src/strategies/LiquidityStrategy.sol#297
- Confidence: High

```
LiquidityStrategy.withdraw(address,uint256) (src/strategies/LiquidityStrategy.sol#293-309) uses a dangerous strict equality:
	- totalValue == 0 (src/strategies/LiquidityStrategy.sol#297)
```

### M-12. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#293-309, src/strategies/LiquidityStrategy.sol#307
- Confidence: High

```
LiquidityStrategy.withdraw(address,uint256) (src/strategies/LiquidityStrategy.sol#293-309) uses a dangerous strict equality:
	- toRemove == 0 && liquidity > 0 (src/strategies/LiquidityStrategy.sol#307)
```

### M-13. `incorrect-equality`

- Location: src/strategies/LiquidityStrategy.sol#484-503, src/strategies/LiquidityStrategy.sol#486
- Confidence: High

```
LiquidityStrategy._swap(address,address,uint256) (src/strategies/LiquidityStrategy.sol#484-503) uses a dangerous strict equality:
	- minimum == 0 (src/strategies/LiquidityStrategy.sol#486)
```

### M-14. `incorrect-equality`

- Location: src/strategies/LendingStrategy.sol#127-131, src/strategies/LendingStrategy.sol#129
- Confidence: High

```
LendingStrategy.balanceOf(address) (src/strategies/LendingStrategy.sol#127-131) uses a dangerous strict equality:
	- shares == 0 (src/strategies/LendingStrategy.sol#129)
```

### M-15. `uninitialized-local`

- Location: src/strategies/LiquidityStrategy.sol#468
- Confidence: Medium

```
LiquidityStrategy._increasePosition(address,uint256,uint256).params (src/strategies/LiquidityStrategy.sol#468) is a local variable never initialized
```

### M-16. `uninitialized-local`

- Location: src/strategies/LiquidityStrategy.sol#441
- Confidence: Medium

```
LiquidityStrategy._mintPosition(address,uint256,uint256).params (src/strategies/LiquidityStrategy.sol#441) is a local variable never initialized
```

### M-17. `uninitialized-local`

- Location: src/sheaf/SheafFactory.sol#166
- Confidence: Medium

```
SheafFactory._initializeBasket(address,string,string,address[],uint16[],uint256[]).params (src/sheaf/SheafFactory.sol#166) is a local variable never initialized
```

### M-18. `unused-return`

- Location: src/strategies/LendingStrategy.sol#79-96, src/strategies/LendingStrategy.sol#90
- Confidence: Medium

```
LendingStrategy.deposit(address,uint256) (src/strategies/LendingStrategy.sol#79-96) ignores return value by vault.deposit(received,address(this)) (src/strategies/LendingStrategy.sol#90)
```

### M-19. `unused-return`

- Location: src/oracles/TwapOracle.sol#65-75, src/oracles/TwapOracle.sol#70
- Confidence: Medium

```
TwapOracle.isSpotWithinTwap(uint24) (src/oracles/TwapOracle.sol#65-75) ignores return value by (None,spotTick,None,None,None,None,None) = pool.slot0() (src/oracles/TwapOracle.sol#70)
```

### M-20. `unused-return`

- Location: src/strategies/AaveLendingStrategy.sol#168-177, src/strategies/AaveLendingStrategy.sol#172
- Confidence: Medium

```
AaveLendingStrategy._redeem(address,uint256) (src/strategies/AaveLendingStrategy.sol#168-177) ignores return value by pool.withdraw(assetToken,amount,silo) (src/strategies/AaveLendingStrategy.sol#172)
```

### M-21. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#526-539, src/strategies/LiquidityStrategy.sol#528
- Confidence: Medium

```
LiquidityStrategy._amountsForLiquidity(uint128) (src/strategies/LiquidityStrategy.sol#526-539) ignores return value by (sqrtPriceX96,None,None,None,None,None,None) = pool.slot0() (src/strategies/LiquidityStrategy.sol#528)
```

### M-22. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#437-456, src/strategies/LiquidityStrategy.sol#453
- Confidence: Medium

```
LiquidityStrategy._mintPosition(address,uint256,uint256) (src/strategies/LiquidityStrategy.sol#437-456) ignores return value by (newTokenId,None,amount0,amount1) = positionManager.mint(params) (src/strategies/LiquidityStrategy.sol#453)
```

### M-23. `unused-return`

- Location: src/oracles/TwapOracle.sol#34-53, src/oracles/TwapOracle.sol#38-52
- Confidence: Medium

```
TwapOracle.getTwapTick() (src/oracles/TwapOracle.sol#34-53) ignores return value by (tickCumulatives) = pool.observe(secondsAgos) (src/oracles/TwapOracle.sol#38-52)
```

### M-24. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#484-503, src/strategies/LiquidityStrategy.sol#490-500
- Confidence: Medium

```
LiquidityStrategy._swap(address,address,uint256) (src/strategies/LiquidityStrategy.sol#484-503) ignores return value by router.exactInputSingle(ISwapRouter02.ExactInputSingleParams({tokenIn:tokenIn,tokenOut:tokenOut,fee:fee,recipient:address(this),amountIn:amountIn,amountOutMinimum:minimum,sqrtPriceLimitX96:0})) (src/strategies/LiquidityStrategy.sol#490-500)
```

### M-25. `unused-return`

- Location: src/Silo.sol#415-446, src/Silo.sol#420
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) ignores return value by IStrategy(strategy).withdraw(address(this),amount) (src/Silo.sol#420)
```

### M-26. `unused-return`

- Location: src/oracles/TwapOracle.sol#57-59, src/oracles/TwapOracle.sol#58
- Confidence: Medium

```
TwapOracle.getSpotTick() (src/oracles/TwapOracle.sol#57-59) ignores return value by (None,tick,None,None,None,None,None) = pool.slot0() (src/oracles/TwapOracle.sol#58)
```

### M-27. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#351-403, src/strategies/LiquidityStrategy.sol#363-371
- Confidence: Medium

```
LiquidityStrategy._exit(address,uint128) (src/strategies/LiquidityStrategy.sol#351-403) ignores return value by positionManager.decreaseLiquidity(INonfungiblePositionManager.DecreaseLiquidityParams({tokenId:tokenId,liquidity:toRemove,amount0Min:_minimum(expected0),amount1Min:_minimum(expected1),deadline:block.timestamp + DEADLINE_WINDOW})) (src/strategies/LiquidityStrategy.sol#363-371)
```

### M-28. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#510-520, src/strategies/LiquidityStrategy.sol#511
- Confidence: Medium

```
LiquidityStrategy._estimateOut(address,uint256) (src/strategies/LiquidityStrategy.sol#510-520) ignores return value by (sqrtPriceX96,None,None,None,None,None,None) = pool.slot0() (src/strategies/LiquidityStrategy.sol#511)
```

### M-29. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#293-309, src/strategies/LiquidityStrategy.sol#304
- Confidence: Medium

```
LiquidityStrategy.withdraw(address,uint256) (src/strategies/LiquidityStrategy.sol#293-309) ignores return value by (None,None,None,None,None,None,None,liquidity,None,None,None,None) = positionManager.positions(tokenId) (src/strategies/LiquidityStrategy.sol#304)
```

### M-30. `unused-return`

- Location: src/Silo.sol#415-446, src/Silo.sol#418
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) ignores return value by IStrategy(strategy).withdrawAll(address(this)) (src/Silo.sol#418)
```

### M-31. `unused-return`

- Location: src/strategies/LendingStrategy.sol#137-144, src/strategies/LendingStrategy.sol#141
- Confidence: Medium

```
LendingStrategy._redeem(address,uint256) (src/strategies/LendingStrategy.sol#137-144) ignores return value by vault.redeem(shares,silo,address(this)) (src/strategies/LendingStrategy.sol#141)
```

### M-32. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#351-403, src/strategies/LiquidityStrategy.sol#373-380
- Confidence: Medium

```
LiquidityStrategy._exit(address,uint128) (src/strategies/LiquidityStrategy.sol#351-403) ignores return value by positionManager.collect(INonfungiblePositionManager.CollectParams({tokenId:tokenId,recipient:address(this),amount0Max:type()(uint128).max,amount1Max:type()(uint128).max})) (src/strategies/LiquidityStrategy.sol#373-380)
```

### M-33. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#351-403, src/strategies/LiquidityStrategy.sol#358
- Confidence: Medium

```
LiquidityStrategy._exit(address,uint128) (src/strategies/LiquidityStrategy.sol#351-403) ignores return value by (None,None,None,None,None,None,None,liquidity,None,None,None,None) = positionManager.positions(tokenId) (src/strategies/LiquidityStrategy.sol#358)
```

### M-34. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#464-477, src/strategies/LiquidityStrategy.sol#475
- Confidence: Medium

```
LiquidityStrategy._increasePosition(address,uint256,uint256) (src/strategies/LiquidityStrategy.sol#464-477) ignores return value by (None,amount0,amount1) = positionManager.increaseLiquidity(params) (src/strategies/LiquidityStrategy.sol#475)
```

### M-35. `unused-return`

- Location: src/strategies/LiquidityStrategy.sol#325-345, src/strategies/LiquidityStrategy.sol#333
- Confidence: Medium

```
LiquidityStrategy.balanceOf(address) (src/strategies/LiquidityStrategy.sol#325-345) ignores return value by (None,None,None,None,None,None,None,liquidity,None,None,owed0,owed1) = positionManager.positions(tokenId) (src/strategies/LiquidityStrategy.sol#333)
```

## Low (27)

### L-1. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#422
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: returned = IERC20(asset).balanceOf(address(this)) - balanceBefore (src/Silo.sol#422)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-2. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#420
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: IStrategy(strategy).withdraw(address(this),amount) (src/Silo.sol#420)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-3. `calls-loop`

- Location: src/sheaf/SheafBasket.sol#325-331, src/sheaf/SheafBasket.sol#326-327
- Confidence: Medium

```
SheafBasket._tryTransfer(address,address,uint256) (src/sheaf/SheafBasket.sol#325-331) has external calls inside a loop: (success,returndata) = token.call(abi.encodeWithSelector(IERC20.transfer.selector,to,amount)) (src/sheaf/SheafBasket.sol#326-327)
	Calls stack containing the loop:
		SheafBasket.unbundle(uint256)
```

### L-4. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#435
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: IGranaryFactory(factory).recordEarnings(asset,earnings) (src/Silo.sol#435)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-5. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#416
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: balanceBefore = IERC20(asset).balanceOf(address(this)) (src/Silo.sol#416)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-6. `calls-loop`

- Location: src/sheaf/SheafBasket.sol#189-207, src/sheaf/SheafBasket.sol#198
- Confidence: Medium

```
SheafBasket.bundle(uint256) (src/sheaf/SheafBasket.sol#189-207) has external calls inside a loop: received = token.balanceOf(address(this)) - balanceBefore (src/sheaf/SheafBasket.sol#198)
```

### L-7. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#441
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: IGranaryFactory(factory).recordWithdraw(asset,loss) (src/Silo.sol#441)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-8. `calls-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#418
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has external calls inside a loop: IStrategy(strategy).withdrawAll(address(this)) (src/Silo.sol#418)
	Calls stack containing the loop:
		Silo.recallAll()
```

### L-9. `calls-loop`

- Location: src/Silo.sol#314-323, src/Silo.sol#319
- Confidence: Medium

```
Silo.recallAll() (src/Silo.sol#314-323) has external calls inside a loop: deployedPerStrategy[strategy] > 0 || IStrategy(strategy).balanceOf(address(this)) > 0 (src/Silo.sol#319)
```

### L-10. `calls-loop`

- Location: src/sheaf/SheafBasket.sol#189-207, src/sheaf/SheafBasket.sol#195
- Confidence: Medium

```
SheafBasket.bundle(uint256) (src/sheaf/SheafBasket.sol#189-207) has external calls inside a loop: balanceBefore = token.balanceOf(address(this)) (src/sheaf/SheafBasket.sol#195)
```

### L-11. `reentrancy-benign`

- Location: src/strategies/AaveLendingStrategy.sol#101-118, src/strategies/AaveLendingStrategy.sol#107, src/strategies/AaveLendingStrategy.sol#111, src/strategies/AaveLendingStrategy.sol#112, src/strategies/AaveLendingStrategy.sol#113, src/strategies/AaveLendingStrategy.sol#115
- Confidence: Medium

```
Reentrancy in AaveLendingStrategy.deposit(address,uint256) (src/strategies/AaveLendingStrategy.sol#101-118):
	External calls:
	- token.safeTransferFrom(silo,address(this),amount) (src/strategies/AaveLendingStrategy.sol#107)
	- token.forceApprove(address(pool),received) (src/strategies/AaveLendingStrategy.sol#111)
	- pool.supply(assetToken,received,address(this),0) (src/strategies/AaveLendingStrategy.sol#112)
	- token.forceApprove(address(pool),0) (src/strategies/AaveLendingStrategy.sol#113)
	State variables written after the call(s):
	- scaledPerSilo[silo] += scaledReceived (src/strategies/AaveLendingStrategy.sol#115)
```

### L-12. `reentrancy-benign`

- Location: src/strategies/LiquidityStrategy.sol#437-456, src/strategies/LiquidityStrategy.sol#453, src/strategies/LiquidityStrategy.sol#454
- Confidence: Medium

```
Reentrancy in LiquidityStrategy._mintPosition(address,uint256,uint256) (src/strategies/LiquidityStrategy.sol#437-456):
	External calls:
	- (newTokenId,None,amount0,amount1) = positionManager.mint(params) (src/strategies/LiquidityStrategy.sol#453)
	State variables written after the call(s):
	- tokenIdPerSilo[silo] = newTokenId (src/strategies/LiquidityStrategy.sol#454)
```

### L-13. `reentrancy-benign`

- Location: src/sheaf/SheafBasket.sol#189-207, src/sheaf/SheafBasket.sol#197, src/sheaf/SheafBasket.sol#202, src/sheaf/SheafBasket.sol#350, src/sheaf/SheafBasket.sol#204, src/sheaf/SheafBasket.sol#349
- Confidence: Medium

```
Reentrancy in SheafBasket.bundle(uint256) (src/sheaf/SheafBasket.sol#189-207):
	External calls:
	- token.safeTransferFrom(msg.sender,address(this),required) (src/sheaf/SheafBasket.sol#197)
	State variables written after the call(s):
	- _mint(msg.sender,units - feeUnits) (src/sheaf/SheafBasket.sol#202)
		- balanceOf[to] += value (src/sheaf/SheafBasket.sol#350)
	- _mint(feeRecipient,feeUnits) (src/sheaf/SheafBasket.sol#204)
		- balanceOf[to] += value (src/sheaf/SheafBasket.sol#350)
	- _mint(msg.sender,units - feeUnits) (src/sheaf/SheafBasket.sol#202)
		- totalSupply += value (src/sheaf/SheafBasket.sol#349)
	- _mint(feeRecipient,feeUnits) (src/sheaf/SheafBasket.sol#204)
		- totalSupply += value (src/sheaf/SheafBasket.sol#349)
```

### L-14. `reentrancy-benign`

- Location: src/strategies/LendingStrategy.sol#79-96, src/strategies/LendingStrategy.sol#85, src/strategies/LendingStrategy.sol#89, src/strategies/LendingStrategy.sol#90, src/strategies/LendingStrategy.sol#91, src/strategies/LendingStrategy.sol#93
- Confidence: Medium

```
Reentrancy in LendingStrategy.deposit(address,uint256) (src/strategies/LendingStrategy.sol#79-96):
	External calls:
	- token.safeTransferFrom(silo,address(this),amount) (src/strategies/LendingStrategy.sol#85)
	- token.forceApprove(address(vault),received) (src/strategies/LendingStrategy.sol#89)
	- vault.deposit(received,address(this)) (src/strategies/LendingStrategy.sol#90)
	- token.forceApprove(address(vault),0) (src/strategies/LendingStrategy.sol#91)
	State variables written after the call(s):
	- sharesPerSilo[silo] += sharesReceived (src/strategies/LendingStrategy.sol#93)
```

### L-15. `reentrancy-benign`

- Location: src/Silo.sol#415-446, src/Silo.sol#418, src/Silo.sol#420, src/Silo.sol#430, src/Silo.sol#429, src/Silo.sol#434, src/Silo.sol#440
- Confidence: Medium

```
Reentrancy in Silo._recall(address,uint256,bool) (src/Silo.sol#415-446):
	External calls:
	- IStrategy(strategy).withdrawAll(address(this)) (src/Silo.sol#418)
	- IStrategy(strategy).withdraw(address(this),amount) (src/Silo.sol#420)
	State variables written after the call(s):
	- deployed -= settled (src/Silo.sol#430)
	- deployedPerStrategy[strategy] = deployedHere - settled (src/Silo.sol#429)
	- principal += earnings (src/Silo.sol#434)
	- principal -= loss (src/Silo.sol#440)
```

### L-16. `reentrancy-benign`

- Location: src/strategies/LiquidityStrategy.sol#351-403, src/strategies/LiquidityStrategy.sol#363-371, src/strategies/LiquidityStrategy.sol#373-380, src/strategies/LiquidityStrategy.sol#391, src/strategies/LiquidityStrategy.sol#394, src/strategies/LiquidityStrategy.sol#387, src/strategies/LiquidityStrategy.sol#597, src/strategies/LiquidityStrategy.sol#598, src/strategies/LiquidityStrategy.sol#601
- Confidence: Medium

```
Reentrancy in LiquidityStrategy._exit(address,uint128) (src/strategies/LiquidityStrategy.sol#351-403):
	External calls:
	- positionManager.decreaseLiquidity(INonfungiblePositionManager.DecreaseLiquidityParams({tokenId:tokenId,liquidity:toRemove,amount0Min:_minimum(expected0),amount1Min:_minimum(expected1),deadline:block.timestamp + DEADLINE_WINDOW})) (src/strategies/LiquidityStrategy.sol#363-371)
	- positionManager.collect(INonfungiblePositionManager.CollectParams({tokenId:tokenId,recipient:address(this),amount0Max:type()(uint128).max,amount1Max:type()(uint128).max})) (src/strategies/LiquidityStrategy.sol#373-380)
	State variables written after the call(s):
	- leftoverWethPerSilo[silo] = wethToSwap (src/strategies/LiquidityStrategy.sol#391)
	- leftoverWethPerSilo[silo] = wethToSwap (src/strategies/LiquidityStrategy.sol#394)
	- _tryConsumeVolume(wethToSwap) (src/strategies/LiquidityStrategy.sol#387)
		- windowStart = block.timestamp (src/strategies/LiquidityStrategy.sol#597)
	- _tryConsumeVolume(wethToSwap) (src/strategies/LiquidityStrategy.sol#387)
		- windowVolume = 0 (src/strategies/LiquidityStrategy.sol#598)
		- windowVolume += amount (src/strategies/LiquidityStrategy.sol#601)
```

### L-17. `reentrancy-benign`

- Location: src/strategies/AaveLendingStrategy.sol#168-177, src/strategies/AaveLendingStrategy.sol#172, src/strategies/AaveLendingStrategy.sol#174
- Confidence: Medium

```
Reentrancy in AaveLendingStrategy._redeem(address,uint256) (src/strategies/AaveLendingStrategy.sol#168-177):
	External calls:
	- pool.withdraw(assetToken,amount,silo) (src/strategies/AaveLendingStrategy.sol#172)
	State variables written after the call(s):
	- scaledPerSilo[silo] -= scaledBurned (src/strategies/AaveLendingStrategy.sol#174)
```

### L-18. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#566-570, src/strategies/LiquidityStrategy.sol#567, src/strategies/LiquidityStrategy.sol#569
- Confidence: Medium

```
LiquidityStrategy._minimum(uint256) (src/strategies/LiquidityStrategy.sol#566-570) uses timestamp for comparisons
	Dangerous comparisons:
	- expected == 0 (src/strategies/LiquidityStrategy.sol#567)
	- minimum == 0 (src/strategies/LiquidityStrategy.sol#569)
```

### L-19. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#325-345, src/strategies/LiquidityStrategy.sol#328, src/strategies/LiquidityStrategy.sol#339, src/strategies/LiquidityStrategy.sol#342
- Confidence: Medium

```
LiquidityStrategy.balanceOf(address) (src/strategies/LiquidityStrategy.sol#325-345) uses timestamp for comparisons
	Dangerous comparisons:
	- wethLeft > 0 (src/strategies/LiquidityStrategy.sol#328)
	- amount1 > 0 (src/strategies/LiquidityStrategy.sol#339)
	- amount0 > 0 (src/strategies/LiquidityStrategy.sol#342)
```

### L-20. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#526-539, src/strategies/LiquidityStrategy.sol#527
- Confidence: Medium

```
LiquidityStrategy._amountsForLiquidity(uint128) (src/strategies/LiquidityStrategy.sol#526-539) uses timestamp for comparisons
	Dangerous comparisons:
	- liquidity == 0 (src/strategies/LiquidityStrategy.sol#527)
```

### L-21. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#484-503, src/strategies/LiquidityStrategy.sol#486
- Confidence: Medium

```
LiquidityStrategy._swap(address,address,uint256) (src/strategies/LiquidityStrategy.sol#484-503) uses timestamp for comparisons
	Dangerous comparisons:
	- minimum == 0 (src/strategies/LiquidityStrategy.sol#486)
```

### L-22. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#510-520, src/strategies/LiquidityStrategy.sol#512
- Confidence: Medium

```
LiquidityStrategy._estimateOut(address,uint256) (src/strategies/LiquidityStrategy.sol#510-520) uses timestamp for comparisons
	Dangerous comparisons:
	- sqrtPriceX96 == 0 || amountIn == 0 (src/strategies/LiquidityStrategy.sol#512)
```

### L-23. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#595-603, src/strategies/LiquidityStrategy.sol#596, src/strategies/LiquidityStrategy.sol#600
- Confidence: Medium

```
LiquidityStrategy._tryConsumeVolume(uint256) (src/strategies/LiquidityStrategy.sol#595-603) uses timestamp for comparisons
	Dangerous comparisons:
	- block.timestamp >= windowStart + VOLUME_WINDOW (src/strategies/LiquidityStrategy.sol#596)
	- windowVolume + amount > volumeCapPerWindow (src/strategies/LiquidityStrategy.sol#600)
```

### L-24. `timestamp`

- Location: src/Silo.sol#338-356, src/Silo.sol#342, src/Silo.sol#343, src/Silo.sol#346
- Confidence: Medium

```
Silo.claimYield() (src/Silo.sol#338-356) uses timestamp for comparisons
	Dangerous comparisons:
	- lastClaimAt != 0 (src/Silo.sol#342)
	- claimSchedule == ClaimSchedule.Weekly && block.timestamp < lastClaimAt + 604800 (src/Silo.sol#343)
	- claimSchedule == ClaimSchedule.Monthly && block.timestamp < lastClaimAt + 2592000 (src/Silo.sol#346)
```

### L-25. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#411-429, src/strategies/LiquidityStrategy.sol#421
- Confidence: Medium

```
LiquidityStrategy._addLiquidity(address,uint256,uint256) (src/strategies/LiquidityStrategy.sol#411-429) uses timestamp for comparisons
	Dangerous comparisons:
	- tokenIdPerSilo[silo] == 0 (src/strategies/LiquidityStrategy.sol#421)
```

### L-26. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#293-309, src/strategies/LiquidityStrategy.sol#297, src/strategies/LiquidityStrategy.sol#298, src/strategies/LiquidityStrategy.sol#307
- Confidence: Medium

```
LiquidityStrategy.withdraw(address,uint256) (src/strategies/LiquidityStrategy.sol#293-309) uses timestamp for comparisons
	Dangerous comparisons:
	- totalValue == 0 (src/strategies/LiquidityStrategy.sol#297)
	- amount >= totalValue (src/strategies/LiquidityStrategy.sol#298)
	- toRemove == 0 && liquidity > 0 (src/strategies/LiquidityStrategy.sol#307)
```

### L-27. `timestamp`

- Location: src/strategies/LiquidityStrategy.sol#351-403, src/strategies/LiquidityStrategy.sol#357, src/strategies/LiquidityStrategy.sol#360, src/strategies/LiquidityStrategy.sol#386, src/strategies/LiquidityStrategy.sol#359
- Confidence: Medium

```
LiquidityStrategy._exit(address,uint128) (src/strategies/LiquidityStrategy.sol#351-403) uses timestamp for comparisons
	Dangerous comparisons:
	- tokenId != 0 (src/strategies/LiquidityStrategy.sol#357)
	- toRemove > 0 (src/strategies/LiquidityStrategy.sol#360)
	- wethToSwap > 0 && _twapFresh() (src/strategies/LiquidityStrategy.sol#386)
	- liquidityToRemove > liquidity (src/strategies/LiquidityStrategy.sol#359)
```

## Informational (8)

### I-1. `costly-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#440
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has costly operations inside a loop:
	- principal -= loss (src/Silo.sol#440)
	Calls stack containing the loop:
		Silo.recallAll()
```

### I-2. `costly-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#430
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has costly operations inside a loop:
	- deployed -= settled (src/Silo.sol#430)
	Calls stack containing the loop:
		Silo.recallAll()
```

### I-3. `costly-loop`

- Location: src/Silo.sol#415-446, src/Silo.sol#434
- Confidence: Medium

```
Silo._recall(address,uint256,bool) (src/Silo.sol#415-446) has costly operations inside a loop:
	- principal += earnings (src/Silo.sol#434)
	Calls stack containing the loop:
		Silo.recallAll()
```

### I-4. `cyclomatic-complexity`

- Location: src/strategies/LiquidityStrategy.sol#37-64
- Confidence: High

```
TickMath.getSqrtRatioAtTick(int24) (src/strategies/LiquidityStrategy.sol#37-64) has a high cyclomatic complexity (25).
```

### I-5. `low-level-calls`

- Location: src/sheaf/SheafBasket.sol#325-331, src/sheaf/SheafBasket.sol#326-327
- Confidence: High

```
Low level call in SheafBasket._tryTransfer(address,address,uint256) (src/sheaf/SheafBasket.sol#325-331):
	- (success,returndata) = token.call(abi.encodeWithSelector(IERC20.transfer.selector,to,amount)) (src/sheaf/SheafBasket.sol#326-327)
```

### I-6. `low-level-calls`

- Location: src/Silo.sol#261-268, src/Silo.sol#266
- Confidence: High

```
Low level call in Silo.withdrawETH(uint256) (src/Silo.sol#261-268):
	- (success,None) = owner.call{value: amount}() (src/Silo.sol#266)
```

### I-7. `naming-convention`

- Location: src/strategies/AaveLendingStrategy.sol#20
- Confidence: High

```
Function IAToken.UNDERLYING_ASSET_ADDRESS() (src/strategies/AaveLendingStrategy.sol#20) is not in mixedCase
```

### I-8. `too-many-digits`

- Location: src/strategies/LiquidityStrategy.sol#37-64, src/strategies/LiquidityStrategy.sol#42
- Confidence: Medium

```
TickMath.getSqrtRatioAtTick(int24) (src/strategies/LiquidityStrategy.sol#37-64) uses literals with too many digits:
	- ratio = 0x100000000000000000000000000000000 (src/strategies/LiquidityStrategy.sol#42)
```

## Optimization (2)

### O-1. `cache-array-length`

- Location: src/sheaf/SheafBasket.sol#247
- Confidence: High

```
Loop condition i < constituents.length (src/sheaf/SheafBasket.sol#247) should use cached array length instead of referencing `length` member of the storage array.
```

### O-2. `cache-array-length`

- Location: src/sheaf/SheafBasket.sol#257
- Confidence: High

```
Loop condition i < constituents.length (src/sheaf/SheafBasket.sol#257) should use cached array length instead of referencing `length` member of the storage array.
```
