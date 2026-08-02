# WATTx NFT Marketplace

Non-custodial NFT marketplace for the WATTx EVM. Any ERC-721 (QRC-721)
collection: fixed-price listings, escrowed WTX offers (collection-wide or
per-token), marketplace fee (bps, 10% cap), and creator royalties (EIP-2981
with a marketplace-registered fallback).

**⚠ WATTx unit note:** `msg.value` on the WATTx EVM is in **satoshis**
(1 WTX = 1e8), not wei. All prices/offers are satoshi amounts.

## Deployed (WATTx mainnet, chain 22356)
- `WattxNFTMarket`: `0xecaa2cd631fe0611c09ef6fc58573faad0f31dd2`

## Test
```
forge test    # 9 tests
```

## Flow
- **Sell**: `approve` the market on your NFT, then `list(collection, tokenId, priceSat)`.
- **Buy**: `buy{value: priceSat}(collection, tokenId)`.
- **Offer**: `makeOffer{value: sat}(collection, tokenId)` (WTX escrowed; outbid auto-refunds);
  owner calls `acceptOffer`.
