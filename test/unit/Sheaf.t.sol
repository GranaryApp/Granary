// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";
import {SheafFactory} from "../../src/sheaf/SheafFactory.sol";

contract SheafTest is GranaryBase {
    SheafBasket internal basket;

    function setUp() public override {
        super.setUp();
        basket = _createBasket(alice);
    }

    function _bundle(address user, uint256 units) internal {
        uint256[] memory required = basket.previewBundle(units);
        vm.startPrank(user);
        stockA.approve(address(basket), required[0]);
        stockB.approve(address(basket), required[1]);
        basket.bundle(units);
        vm.stopPrank();
    }

    function test_CreateBasket_Registers() public view {
        assertTrue(sheafFactory.isBasket(address(basket)));
        assertEq(sheafFactory.basketCount(), 1);
        assertEq(basket.constituentCount(), 2);
        (address token, uint16 weight, uint256 unitAmount) = basket.constituentAt(0);
        assertEq(token, address(stockA));
        assertEq(weight, 6000);
        assertEq(unitAmount, 3 ether);
        assertEq(basket.mintFeeBps(), 30);
    }

    function test_CreateBasket_Validation() public {
        address[] memory oneToken = new address[](1);
        oneToken[0] = address(stockA);
        uint16[] memory oneWeight = new uint16[](1);
        oneWeight[0] = 10_000;
        uint256[] memory oneAmount = new uint256[](1);
        oneAmount[0] = 1 ether;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("X", "X", oneToken, oneWeight, oneAmount);

        address[] memory dupTokens = new address[](2);
        dupTokens[0] = address(stockA);
        dupTokens[1] = address(stockA);
        uint16[] memory weights = new uint16[](2);
        weights[0] = 5000;
        weights[1] = 5000;
        uint256[] memory amounts = new uint256[](2);
        amounts[0] = 1 ether;
        amounts[1] = 1 ether;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("X", "X", dupTokens, weights, amounts);

        address[] memory tokens = new address[](2);
        tokens[0] = address(stockA);
        tokens[1] = address(stockB);
        uint16[] memory badWeights = new uint16[](2);
        badWeights[0] = 5000;
        badWeights[1] = 4000;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("X", "X", tokens, badWeights, amounts);

        address[] memory unlisted = new address[](2);
        unlisted[0] = address(stockA);
        unlisted[1] = address(usdg);
        uint16[] memory goodWeights = new uint16[](2);
        goodWeights[0] = 5000;
        goodWeights[1] = 5000;
        vm.expectRevert(SheafFactory.InvalidBasket.selector);
        sheafFactory.createBasket("X", "X", unlisted, goodWeights, amounts);
    }

    function test_Bundle_MintsWithFeeAndBacking() public {
        _bundle(alice, 100 ether);
        uint256 feeUnits = (100 ether * 30) / 10_000;
        assertEq(basket.balanceOf(alice), 100 ether - feeUnits);
        assertEq(basket.balanceOf(feeRecipient), feeUnits);
        assertEq(basket.totalSupply(), 100 ether);
        assertEq(stockA.balanceOf(address(basket)), 300 ether);
        assertEq(stockB.balanceOf(address(basket)), 200 ether);
    }

    function test_Bundle_RoundsUp() public {
        uint256[] memory required = basket.previewBundle(1);
        assertEq(required[0], 3);
        assertEq(required[1], 2);
        _bundle(alice, 1);
        assertEq(stockA.balanceOf(address(basket)), 3);
        assertEq(stockB.balanceOf(address(basket)), 2);
    }

    function test_Unbundle_PaysInKindFree() public {
        _bundle(alice, 100 ether);
        uint256 userUnits = basket.balanceOf(alice);
        uint256 stockABefore = stockA.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        uint256[] memory payouts = basket.previewUnbundle(userUnits);
        vm.prank(alice);
        basket.unbundle(userUnits);
        assertEq(stockA.balanceOf(alice), stockABefore + payouts[0]);
        assertEq(stockB.balanceOf(alice), stockBBefore + payouts[1]);
        assertEq(basket.balanceOf(alice), 0);
    }

    function test_Unbundle_MoreThanHeldReverts() public {
        vm.prank(alice);
        vm.expectRevert(SheafBasket.InsufficientUnits.selector);
        basket.unbundle(1);
    }

    function test_Unbundle_PausedTokenRecordsOwed() public {
        _bundle(alice, 100 ether);
        uint256 userUnits = basket.balanceOf(alice);
        uint256[] memory payouts = basket.previewUnbundle(userUnits);
        stockA.setPaused(true);
        uint256 stockBBefore = stockB.balanceOf(alice);
        vm.prank(alice);
        basket.unbundle(userUnits);
        assertEq(stockB.balanceOf(alice), stockBBefore + payouts[1]);
        assertEq(basket.owed(alice, address(stockA)), payouts[0]);
        vm.prank(alice);
        vm.expectRevert(SheafBasket.ClaimFailed.selector);
        basket.claimOwed(address(stockA));
        stockA.setPaused(false);
        uint256 stockABefore = stockA.balanceOf(alice);
        vm.prank(alice);
        basket.claimOwed(address(stockA));
        assertEq(stockA.balanceOf(alice), stockABefore + payouts[0]);
        assertEq(basket.owed(alice, address(stockA)), 0);
    }

    function test_Unbundle_BlockedAddressRecordsOwed() public {
        _bundle(alice, 100 ether);
        uint256 userUnits = basket.balanceOf(alice);
        uint256[] memory payouts = basket.previewUnbundle(userUnits);
        stockB.setBlocked(alice, true);
        vm.prank(alice);
        basket.unbundle(userUnits);
        assertEq(basket.owed(alice, address(stockB)), payouts[1]);
        stockB.setBlocked(alice, false);
        vm.prank(alice);
        basket.claimOwed(address(stockB));
        assertEq(basket.owed(alice, address(stockB)), 0);
    }

    function test_ClaimOwed_NoBalanceReverts() public {
        vm.prank(alice);
        vm.expectRevert(SheafBasket.NoOwedBalance.selector);
        basket.claimOwed(address(stockA));
    }

    function test_Erc20_TransferApproveTransferFrom() public {
        _bundle(alice, 10 ether);
        uint256 units = basket.balanceOf(alice);
        vm.prank(alice);
        assertTrue(basket.transfer(bob, 1 ether));
        assertEq(basket.balanceOf(bob), 1 ether);
        vm.prank(alice);
        basket.approve(bob, 2 ether);
        vm.prank(bob);
        assertTrue(basket.transferFrom(alice, bob, 2 ether));
        assertEq(basket.balanceOf(bob), 3 ether);
        assertEq(basket.balanceOf(alice), units - 3 ether);
        vm.prank(bob);
        vm.expectRevert(SheafBasket.InsufficientUnits.selector);
        // forge-lint: disable-next-line(erc20-unchecked-transfer)
        basket.transferFrom(alice, bob, 1 ether);
    }

    function test_BackingInvariant_HoldsAfterFlows() public {
        _bundle(alice, 100 ether);
        _bundle(bob, 50 ether);
        vm.prank(alice);
        basket.unbundle(40 ether);
        uint256 supply = basket.totalSupply();
        assertTrue(stockA.balanceOf(address(basket)) >= (supply * 3 ether) / 1e18);
        assertTrue(stockB.balanceOf(address(basket)) >= (supply * 2 ether) / 1e18);
    }

    function test_Factory_FeeCapAndAdmin() public {
        vm.expectRevert(SheafFactory.FeeAboveCap.selector);
        sheafFactory.setMintFeeBps(51);
        sheafFactory.setMintFeeBps(50);
        assertEq(sheafFactory.mintFeeBps(), 50);
        vm.prank(attacker);
        vm.expectRevert();
        sheafFactory.setAllowlisted(address(usdg), true);
        sheafFactory.setAllowlisted(address(usdg), true);
        assertTrue(sheafFactory.isAllowlisted(address(usdg)));
    }

    function test_Factory_SetFeeRecipient() public {
        sheafFactory.setFeeRecipient(bob);
        assertEq(sheafFactory.feeRecipient(), bob);
        vm.expectRevert(SheafFactory.ZeroAddress.selector);
        sheafFactory.setFeeRecipient(address(0));
    }

    function test_Versions() public view {
        assertEq(basket.VERSION(), 1);
        assertEq(sheafFactory.VERSION(), 1);
    }
}
