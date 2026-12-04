# FAQ

**Is my deposit locked?**
No. You can withdraw free funds at any time, and recall deployed funds whenever you want. There are no lockups or queues.

**How much of my deposit is put to work?**
At most 20% of your principal, enforced by the contracts. The rest stays idle in your vault.

**Can the Granary team take my funds?**
No. There is no admin withdrawal function. The owner timelock can change strategy approvals and caps, and only after a public 48-hour delay; the executor can move funds only between your vault and approved strategies. Neither can send your funds to a wallet.

**What yield will I earn?**
Whatever the underlying markets pay — lending rates on Morpho/LayerBank and trading fees on Uniswap. Granary does not promise an APY. Earnings are added to your principal when funds are recalled.

**Why did my withdrawal revert?**
Probably the 20% rule: the withdrawal would have left more than 20% of your remaining principal deployed. Recall some deployed funds first, then withdraw.

**What assets can I deposit?**
ETH (deposited natively, wrapped inside the vault) and USDG.

**What is an index?**
A tokenized basket of stock tokens (AAPL, TSLA, NVDA, SPY). One index token = a fixed bundle of the underlying tokens. Bundle to mint, unbundle to get the underlying back. See [Indexes](indexes.md).

**What are the fees?**
No deposit, withdrawal, or performance fees on vaults. Index bundling may carry a small fee shown before you confirm (the live index charges 0.30%). You pay network gas for your own transactions.

**Which chain and wallet do I need?**
Robinhood Chain (4663). Any EVM wallet works — connect through the app, including via WalletConnect QR.

**How are the contracts verified?**
The contracts are open source, verified on Sourcify with exact-match source, covered by 129 automated tests, and exercised live on mainnet with real funds.

**Where do I get help?**
Email usegranary@gmail.com.
