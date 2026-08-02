// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {WattxNFT} from "./WattxNFT.sol";

/// @title WattxNFTFactory — anyone can launch their own NFT collection on WATTx.
/// Deploys a WattxNFT collection owned by the caller, with their chosen name,
/// symbol, and royalty. Emits a discoverable event so the marketplace can list
/// new collections without a backend.
contract WattxNFTFactory {
    address[] public collections;
    mapping(address => address[]) public collectionsOf; // creator => their collections

    event CollectionCreated(
        address indexed collection,
        address indexed creator,
        string name,
        string symbol,
        uint96 royaltyBps,
        bool openMint
    );

    function createCollection(
        string calldata name_,
        string calldata symbol_,
        uint96 royaltyBps,
        bool openMint_
    ) external returns (address collection) {
        WattxNFT nft = new WattxNFT(name_, symbol_, msg.sender, royaltyBps, openMint_);
        collection = address(nft);
        collections.push(collection);
        collectionsOf[msg.sender].push(collection);
        emit CollectionCreated(collection, msg.sender, name_, symbol_, royaltyBps, openMint_);
    }

    function totalCollections() external view returns (uint256) {
        return collections.length;
    }

    function collectionsCountOf(address creator) external view returns (uint256) {
        return collectionsOf[creator].length;
    }
}
