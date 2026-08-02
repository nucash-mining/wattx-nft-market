// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {ERC2981} from "@openzeppelin/contracts/token/common/ERC2981.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title WattxNFT — a mintable NFT collection (QRC-721) for the WATTx chain.
/// Per-token metadata URIs (ERC721URIStorage) so each NFT carries its own
/// name/image, and EIP-2981 royalties so creators keep earning on secondary
/// sales through the WATTx marketplace. `open` collections let anyone mint;
/// closed ones restrict minting to the owner.
contract WattxNFT is ERC721URIStorage, ERC2981, Ownable {
    uint256 public nextId = 1;
    bool public openMint; // true = anyone can mint into this collection

    event Minted(uint256 indexed tokenId, address indexed to, string uri);

    constructor(
        string memory name_,
        string memory symbol_,
        address creator,
        uint96 royaltyBps,
        bool openMint_
    ) ERC721(name_, symbol_) {
        openMint = openMint_;
        if (royaltyBps > 0) _setDefaultRoyalty(creator, royaltyBps);
        _transferOwnership(creator);
    }

    /// Mint an NFT with its metadata URI (data: URI or ipfs/https JSON).
    /// Anyone may mint when openMint; otherwise owner only.
    function mint(address to, string calldata uri) external returns (uint256 id) {
        require(openMint || msg.sender == owner(), "WattxNFT: mint not open");
        id = nextId++;
        _safeMint(to, id);
        _setTokenURI(id, uri);
        emit Minted(id, to, uri);
    }

    /// Optional per-token royalty override (else the collection default applies).
    function setTokenRoyalty(uint256 id, address receiver, uint96 bps) external {
        require(msg.sender == owner(), "WattxNFT: not owner");
        _setTokenRoyalty(id, receiver, bps);
    }

    function supportsInterface(bytes4 iid) public view override(ERC721URIStorage, ERC2981) returns (bool) {
        return super.supportsInterface(iid);
    }

    function _burn(uint256 id) internal override(ERC721URIStorage) {
        super._burn(id);
        _resetTokenRoyalty(id);
    }
}
