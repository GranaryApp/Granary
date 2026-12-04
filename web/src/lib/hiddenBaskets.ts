// Indexes that exist on chain but should not be listed on the site.
// On-chain names cannot be changed (SheafBasket sets name and symbol once in initialize),
// and SheafFactory has no delist function, so hiding happens here in the UI.
// The basket still exists: anyone holding its units can always unbundle them in kind.
export const HIDDEN_BASKETS = new Set<string>([
  "0x80AE680481624c2e4f03C8b8A087141911F26332".toLowerCase(), // Granary Test Index (GTIDX)
]);

export function isListedBasket(address: string): boolean {
  return !HIDDEN_BASKETS.has(address.toLowerCase());
}
