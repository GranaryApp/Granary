# Granary Web

Frontend for Granary, a non-custodial yield and stock-basket protocol on Robinhood Chain (4663).

- **Silos**: per-user isolated vaults for ETH and USDG, with capped strategy deployments.
- **Sheaves**: fully backed baskets of allow-listed Robinhood Stock Tokens, mintable and redeemable in kind.

## Run locally

```bash
cp .env.example .env.local   # fill in contract addresses
npm install --legacy-peer-deps
npm run dev
```

## Build

```bash
npm run build
```

## Configuration

All contract addresses come from `NEXT_PUBLIC_*` environment variables; see `.env.example`.
The app targets Robinhood Chain mainnet (4663) when `NEXT_PUBLIC_NETWORK=mainnet`.

Granary contracts have not been formally audited. Yield is variable and is not guaranteed.
