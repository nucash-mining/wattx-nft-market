// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title WattxNFTMarket — a non-custodial NFT marketplace for the WATTx EVM.
///
/// Supports any ERC-721 (QRC-721) collection. Sellers keep custody until sale
/// (approval-based). Fixed-price listings + collection-wide and per-token WTX
/// offers. Marketplace fee in basis points, capped, plus optional per-sale
/// creator royalty (EIP-2981 when the collection implements it, else a
/// marketplace-registered fallback).
///
/// ⚠ WATTx EVM UNIT NOTE: msg.value here is denominated in SATOSHIS
/// (1 WTX = 1e8 satoshi), NOT wei. All prices/offers/values in this contract
/// are satoshi amounts. Do NOT use `ether`/1e18 constants.
contract WattxNFTMarket is ReentrancyGuard, Ownable {
    uint96 public constant SAT = 1e8; // 1 WTX
    uint16 public constant MAX_FEE_BPS = 1000; // 10% hard cap
    bytes4 private constant _ERC2981 = 0x2a55205a;

    uint16 public feeBps = 200; // 2% default
    address public feeRecipient;
    uint256 public accruedFees;

    struct Listing {
        address seller;
        uint256 price; // satoshis
        bool active;
    }

    struct Offer {
        address buyer;
        uint256 price; // satoshis, held in escrow
    }

    // collection => tokenId => listing
    mapping(address => mapping(uint256 => Listing)) public listings;
    // collection => tokenId => best offer (escrowed)
    mapping(address => mapping(uint256 => Offer)) public offers;
    // fallback royalty for collections without EIP-2981: collection => (receiver, bps)
    mapping(address => address) public royaltyReceiver;
    mapping(address => uint16) public royaltyBps;

    event Listed(address indexed collection, uint256 indexed tokenId, address indexed seller, uint256 price);
    event Delisted(address indexed collection, uint256 indexed tokenId);
    event Sold(address indexed collection, uint256 indexed tokenId, address seller, address buyer, uint256 price);
    event OfferMade(address indexed collection, uint256 indexed tokenId, address indexed buyer, uint256 price);
    event OfferWithdrawn(address indexed collection, uint256 indexed tokenId, address indexed buyer);
    event OfferAccepted(address indexed collection, uint256 indexed tokenId, address seller, address buyer, uint256 price);
    event FeeChanged(uint16 bps, address recipient);
    event RoyaltySet(address indexed collection, address receiver, uint16 bps);

    constructor() {
        feeRecipient = msg.sender;
    }

    // ---------------- admin ----------------

    function setFee(uint16 bps, address recipient) external onlyOwner {
        require(bps <= MAX_FEE_BPS, "Market: fee too high");
        require(recipient != address(0), "Market: zero recipient");
        feeBps = bps;
        feeRecipient = recipient;
        emit FeeChanged(bps, recipient);
    }

    /// Fallback royalty for collections that don't implement EIP-2981.
    function setFallbackRoyalty(address collection, address receiver, uint16 bps) external onlyOwner {
        require(bps <= 1000, "Market: royalty too high");
        royaltyReceiver[collection] = receiver;
        royaltyBps[collection] = bps;
        emit RoyaltySet(collection, receiver, bps);
    }

    function withdrawFees() external {
        uint256 amt = accruedFees;
        accruedFees = 0;
        _pay(feeRecipient, amt);
    }

    // ---------------- listings ----------------

    function list(address collection, uint256 tokenId, uint256 priceSat) external {
        require(priceSat > 0, "Market: zero price");
        IERC721 nft = IERC721(collection);
        require(nft.ownerOf(tokenId) == msg.sender, "Market: not owner");
        require(
            nft.getApproved(tokenId) == address(this) || nft.isApprovedForAll(msg.sender, address(this)),
            "Market: not approved"
        );
        listings[collection][tokenId] = Listing(msg.sender, priceSat, true);
        emit Listed(collection, tokenId, msg.sender, priceSat);
    }

    function delist(address collection, uint256 tokenId) external {
        require(listings[collection][tokenId].seller == msg.sender, "Market: not seller");
        delete listings[collection][tokenId];
        emit Delisted(collection, tokenId);
    }

    /// Buy a listed NFT. msg.value is in SATOSHIS and must equal the price.
    function buy(address collection, uint256 tokenId) external payable nonReentrant {
        Listing memory l = listings[collection][tokenId];
        require(l.active, "Market: not listed");
        require(msg.value == l.price, "Market: wrong value");
        delete listings[collection][tokenId];

        // still owned & approved?
        IERC721 nft = IERC721(collection);
        require(nft.ownerOf(tokenId) == l.seller, "Market: seller moved NFT");

        _settle(collection, tokenId, l.seller, msg.sender, l.price);
        nft.safeTransferFrom(l.seller, msg.sender, tokenId);
        emit Sold(collection, tokenId, l.seller, msg.sender, l.price);
    }

    // ---------------- offers (escrowed WTX) ----------------

    /// Make/raise an offer on any token (listed or not). WTX is escrowed here.
    /// A higher offer refunds the previous offerer.
    function makeOffer(address collection, uint256 tokenId) external payable nonReentrant {
        require(msg.value > 0, "Market: zero offer");
        Offer memory prev = offers[collection][tokenId];
        require(msg.value > prev.price, "Market: offer too low");
        if (prev.buyer != address(0)) _pay(prev.buyer, prev.price); // refund outbid
        offers[collection][tokenId] = Offer(msg.sender, msg.value);
        emit OfferMade(collection, tokenId, msg.sender, msg.value);
    }

    function withdrawOffer(address collection, uint256 tokenId) external nonReentrant {
        Offer memory o = offers[collection][tokenId];
        require(o.buyer == msg.sender, "Market: not offerer");
        delete offers[collection][tokenId];
        _pay(o.buyer, o.price);
        emit OfferWithdrawn(collection, tokenId, msg.sender);
    }

    /// The current NFT owner accepts the standing offer.
    function acceptOffer(address collection, uint256 tokenId) external nonReentrant {
        Offer memory o = offers[collection][tokenId];
        require(o.buyer != address(0), "Market: no offer");
        IERC721 nft = IERC721(collection);
        require(nft.ownerOf(tokenId) == msg.sender, "Market: not owner");
        require(
            nft.getApproved(tokenId) == address(this) || nft.isApprovedForAll(msg.sender, address(this)),
            "Market: not approved"
        );
        delete offers[collection][tokenId];
        delete listings[collection][tokenId];

        _settle(collection, tokenId, msg.sender, o.buyer, o.price);
        nft.safeTransferFrom(msg.sender, o.buyer, tokenId);
        emit OfferAccepted(collection, tokenId, msg.sender, o.buyer, o.price);
    }

    // ---------------- settlement ----------------

    function _settle(address collection, uint256 tokenId, address seller, address, uint256 price) internal {
        uint256 fee = (price * feeBps) / 10000;
        accruedFees += fee;
        uint256 remaining = price - fee;

        (address royReceiver, uint256 royAmt) = _royalty(collection, tokenId, price);
        if (royReceiver != address(0) && royAmt > 0 && royAmt <= remaining) {
            remaining -= royAmt;
            _pay(royReceiver, royAmt);
        }
        _pay(seller, remaining);
    }

    function _royalty(address collection, uint256 tokenId, uint256 price)
        internal
        view
        returns (address receiver, uint256 amount)
    {
        // EIP-2981 first
        try IERC165(collection).supportsInterface(_ERC2981) returns (bool ok) {
            if (ok) {
                (bool s, bytes memory d) =
                    collection.staticcall(abi.encodeWithSelector(_ERC2981, tokenId, price));
                if (s && d.length >= 64) {
                    (receiver, amount) = abi.decode(d, (address, uint256));
                    return (receiver, amount);
                }
            }
        } catch {}
        // marketplace fallback
        if (royaltyReceiver[collection] != address(0)) {
            receiver = royaltyReceiver[collection];
            amount = (price * royaltyBps[collection]) / 10000;
        }
    }

    function _pay(address to, uint256 amount) internal {
        if (amount == 0) return;
        (bool ok,) = payable(to).call{value: amount}("");
        require(ok, "Market: transfer failed");
    }
}
