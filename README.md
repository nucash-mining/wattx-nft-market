# WATTx NFT Marketplace

Non-custodial NFT marketplace for the WATTx EVM. Any ERC-721 (QRC-721)
collection: fixed-price listings, escrowed WTX offers (collection-wide or
per-token), marketplace fee (bps, 10% cap), and creator royalties (EIP-2981
with a marketplace-registered fallback).

**⚠ WATTx unit note:** `msg.value` on the WATTx EVM is in **satoshis**
(1 WTX = 1e8), not wei. All prices/offers are satoshi amounts.

## Deployed (WATTx mainnet, chain 22356)
- `WattxNFTMarket`: `0xecaa2cd631fe0611c09ef6fc58573faad0f31dd2`


## Minting (deployed on WATTx)
- `WattxNFTFactory`: `0x62e724c418aab09942c333097a9320cfe4925c83` — anyone deploys their own collection
- `WattxNFT` "WATTx NFTs" (shared, open-mint, 2.5% royalty): `0xa647fc9e0531d7bb8757fca19048b2fc9442b1da`

Mint into the shared collection or `factory.createCollection(name,symbol,royaltyBps,openMint)` for your own.
NFT metadata is written on-chain as a `data:` URI (no external hosting needed).

## Test
```
forge test    # 9 tests
```

## Flow
- **Sell**: `approve` the market on your NFT, then `list(collection, tokenId, priceSat)`.
- **Buy**: `buy{value: priceSat}(collection, tokenId)`.
- **Offer**: `makeOffer{value: sat}(collection, tokenId)` (WTX escrowed; outbid auto-refunds);
  owner calls `acceptOffer`.
