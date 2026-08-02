// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {WattxNFTMarket} from "../src/WattxNFTMarket.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";

contract MockNFT is ERC721 {
    constructor() ERC721("Mock", "MOCK") {}
    function mint(address to, uint256 id) external { _mint(to, id); }
}

contract WattxNFTMarketTest is Test {
    WattxNFTMarket market;
    MockNFT nft;
    address seller = makeAddr("seller");
    address buyer = makeAddr("buyer");
    address other = makeAddr("other");

    // WATTx satoshi units: 1 WTX = 1e8
    uint256 constant PRICE = 100 * 1e8; // 100 WTX

    function setUp() public {
        market = new WattxNFTMarket();
        nft = new MockNFT();
        nft.mint(seller, 1);
        vm.deal(buyer, 1000 * 1e8);
        vm.deal(other, 1000 * 1e8);
    }

    function _list() internal {
        vm.startPrank(seller);
        nft.approve(address(market), 1);
        market.list(address(nft), 1, PRICE);
        vm.stopPrank();
    }

    function test_listAndBuy_feeSplit() public {
        _list();
        uint256 sBefore = seller.balance;
        vm.prank(buyer);
        market.buy{value: PRICE}(address(nft), 1);

        assertEq(nft.ownerOf(1), buyer);
        // 2% fee
        assertEq(market.accruedFees(), (PRICE * 200) / 10000);
        assertEq(seller.balance - sBefore, PRICE - (PRICE * 200) / 10000);
    }

    function test_buy_wrongValueReverts() public {
        _list();
        vm.prank(buyer);
        vm.expectRevert("Market: wrong value");
        market.buy{value: PRICE - 1}(address(nft), 1);
    }

    function test_delist() public {
        _list();
        vm.prank(seller);
        market.delist(address(nft), 1);
        vm.prank(buyer);
        vm.expectRevert("Market: not listed");
        market.buy{value: PRICE}(address(nft), 1);
    }

    function test_offer_escrow_accept() public {
        vm.prank(buyer);
        market.makeOffer{value: PRICE}(address(nft), 1);
        assertEq(address(market).balance, PRICE); // escrowed

        vm.startPrank(seller);
        nft.approve(address(market), 1);
        uint256 sBefore = seller.balance;
        market.acceptOffer(address(nft), 1);
        vm.stopPrank();

        assertEq(nft.ownerOf(1), buyer);
        assertEq(seller.balance - sBefore, PRICE - (PRICE * 200) / 10000);
    }

    function test_offer_outbidRefunds() public {
        vm.prank(buyer);
        market.makeOffer{value: PRICE}(address(nft), 1);
        uint256 buyerBal = buyer.balance;

        vm.prank(other);
        market.makeOffer{value: PRICE * 2}(address(nft), 1);

        assertEq(buyer.balance, buyerBal + PRICE); // refunded
        (address b, uint256 p) = market.offers(address(nft), 1);
        assertEq(b, other);
        assertEq(p, PRICE * 2);
    }

    function test_withdrawOffer() public {
        vm.prank(buyer);
        market.makeOffer{value: PRICE}(address(nft), 1);
        uint256 bal = buyer.balance;
        vm.prank(buyer);
        market.withdrawOffer(address(nft), 1);
        assertEq(buyer.balance, bal + PRICE);
    }

    function test_fallbackRoyalty() public {
        market.setFallbackRoyalty(address(nft), other, 500); // 5%
        _list();
        uint256 royBefore = other.balance;
        uint256 sBefore = seller.balance;
        vm.prank(buyer);
        market.buy{value: PRICE}(address(nft), 1);

        assertEq(other.balance - royBefore, (PRICE * 500) / 10000); // 5% royalty
        // seller gets price - 2% fee - 5% royalty
        assertEq(seller.balance - sBefore, PRICE - (PRICE * 200) / 10000 - (PRICE * 500) / 10000);
    }

    function test_feeCap() public {
        vm.expectRevert("Market: fee too high");
        market.setFee(1001, address(this));
    }

    function test_withdrawFees() public {
        _list();
        vm.prank(buyer);
        market.buy{value: PRICE}(address(nft), 1);
        uint256 fee = (PRICE * 200) / 10000;
        uint256 before = address(this).balance;
        market.withdrawFees();
        assertEq(address(this).balance - before, fee);
    }

    receive() external payable {}
}
