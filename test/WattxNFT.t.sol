// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {WattxNFT} from "../src/WattxNFT.sol";
import {WattxNFTFactory} from "../src/WattxNFTFactory.sol";
import {WattxNFTMarket} from "../src/WattxNFTMarket.sol";

contract WattxNFTTest is Test {
    WattxNFTFactory factory;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        factory = new WattxNFTFactory();
    }

    function test_openCollection_anyoneMints() public {
        vm.prank(alice);
        address col = factory.createCollection("WATTx NFTs", "WNFT", 500, true);
        WattxNFT nft = WattxNFT(col);

        vm.prank(bob);
        uint256 id = nft.mint(bob, "data:application/json,{\"name\":\"Bolt\"}");
        assertEq(nft.ownerOf(id), bob);
        assertEq(nft.tokenURI(id), "data:application/json,{\"name\":\"Bolt\"}");
        // royalty 5% to creator alice
        (address r, uint256 amt) = nft.royaltyInfo(id, 10000);
        assertEq(r, alice);
        assertEq(amt, 500);
    }

    function test_closedCollection_ownerOnly() public {
        vm.prank(alice);
        address col = factory.createCollection("Alice Art", "ALC", 0, false);
        WattxNFT nft = WattxNFT(col);

        vm.prank(bob);
        vm.expectRevert("WattxNFT: mint not open");
        nft.mint(bob, "uri");

        vm.prank(alice);
        uint256 id = nft.mint(alice, "uri");
        assertEq(nft.ownerOf(id), alice);
    }

    function test_factory_tracksCollections() public {
        vm.startPrank(alice);
        factory.createCollection("A", "A", 0, true);
        factory.createCollection("B", "B", 0, true);
        vm.stopPrank();
        assertEq(factory.totalCollections(), 2);
        assertEq(factory.collectionsCountOf(alice), 2);
    }

    /// mint → list → buy: the full lifecycle a creator needs.
    function test_mint_then_list_and_sell() public {
        WattxNFTMarket market = new WattxNFTMarket();
        vm.prank(alice);
        address col = factory.createCollection("WATTx NFTs", "WNFT", 500, true);
        WattxNFT nft = WattxNFT(col);

        vm.startPrank(alice);
        uint256 id = nft.mint(alice, "data:application/json,{}");
        nft.approve(address(market), id);
        market.list(col, id, 100 * 1e8); // 100 WTX (satoshi units)
        vm.stopPrank();

        vm.deal(bob, 200 * 1e8);
        uint256 aliceBefore = alice.balance;
        vm.prank(bob);
        market.buy{value: 100 * 1e8}(col, id);

        assertEq(nft.ownerOf(id), bob);
        // alice = seller AND royalty receiver: gets price - 2% fee (royalty to self nets out)
        // fee 2% = 2 WTX; royalty 5% = 5 WTX back to alice; seller gets 93; +5 royalty = 98
        assertEq(alice.balance - aliceBefore, 98 * 1e8);
    }
}
