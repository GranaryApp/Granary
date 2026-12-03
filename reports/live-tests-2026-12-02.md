# Live Mainnet Test Report: Granary

- Date: 2026-12-02
- Network: Robinhood Chain mainnet (chain ID 4663)
- Factory: `0xa807Ef740F2c578947473619a49d243EbE2D1cA2`
- Factory owner: 2-of-3 Safe `0xf128e7c11ac38a718b5f404803ae0f937824bc4d`

These tests were run on mainnet with small amounts against the deployed
contracts. They are operational checks, not a formal audit.

## 1. Guardian pause test

The factory guardian is the Safe. The pause was executed through a Safe
transaction signed by two owners.

| Step | Transaction |
| --- | --- |
| `setDepositsPaused(true)` | `0x65488678e0eda289d7f897a6e4019c066cf780e5eb6402e813b06958a68953f0` |
| `setDepositsPaused(false)` | `0x2ead07bf736b5cf233c7abb1c5ce58cb3d6ab766f55343f20926bf61fcfcd08e` |

Verified while paused:

- `depositsPaused` read `true`.
- A deposit attempt reverted.
- Withdrawals still worked while deposits were paused.
- After unpausing, `depositsPaused` read `false` and a deposit at the
  0.005 ETH minimum simulated successfully.

Known behavior, by design: creating an empty vault (`createSilo`) is not
blocked by the deposit pause. No funds move on vault creation; deposits into
the vault are what the pause blocks.

## 2. Multi-wallet isolation test

A second wallet created its own vault and deposited independently of the
first wallet's vaults.

| Step | Transaction |
| --- | --- |
| Vault creation (Balanced profile) | `0x5263e6ff8491e6b6fd64135d73ee1af05534baf5ec764629356fb3d348f4ef06` |
| Deposit 0.005 ETH | `0x0d7710887bba635a9a38a71ede8d0efb0ddb668644590e4123b25cc2c8378135` |
| Owner withdraw | `0x077eb91d6adbbc82e85c8416436864a9239cdeff39f48cb9c686511333a8f540` |

Verified:

- Each wallet's vault list (`silosOf`) stays separate.
- A withdraw simulated from a non-owner wallet reverted; the owner's
  withdraw succeeded.
- Test funds were withdrawn in full after the test. WETH-vault withdrawals
  pay out WETH.
- The empty test vault remains on-chain, so the factory reports 3 vaults.

## 3. Strategy deployment checks

- Per-profile deployment cap reads 2000 bps (20%) on-chain for every profile
  and for both live vaults.
- Live vaults at test time: ETH vault
  `0xFF75C3aC98B801C789Bb9C52A4F54f1247eD56aC` (0.01 ETH principal, 0.002 ETH
  deployed) and USDG vault `0x22FC7F8F2a8356685c952536872f51CF0A404e42`
  (10 USDG principal, 2 USDG deployed).

## Notes

- Amounts in these tests were deliberately small.
- Passing these checks does not make the protocol risk-free. Granary has not
  had a formal third-party audit; see `reports/slither.md` for the static
  analysis summary.
