// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {GranaryBase} from "../Base.sol";
import {SheafBasket} from "../../src/sheaf/SheafBasket.sol";
import {WeirdReturnToken} from "../mocks/Mocks.sol";

/// @notice Covers L-2: SheafBasket._tryTransfer must not assume bool
///         returndata. A non-standard constituent token (no return, false
///         return, malformed returndata, or reverting) must never break the
///         failure isolation of unbundle for the other constituents.
contract SheafTryTransferTest is GranaryBase {
    WeirdReturnToken internal weird;
    SheafBasket internal basket;
    uint256 internal userUnits;
    uint256 internal weirdPayout;
    uint256 internal stockBPayout;

    function setUp() public override {
        super.setUp();
        weird = new WeirdReturnToken();
        sheafFactory.setAllowlisted(address(weird), true);

        address[] memory tokens = new address[](2);
        tokens[0] = address(weird);
        tokens[1] = address(stockB);
        uint16[] memory weights = new uint16[](2);
        weights[0] = 5000;
        weights[1] = 5000;
        uint256[] memory unitAmounts = new uint256[](2);
        unitAmounts[0] = 1 ether;
        unitAmounts[1] = 2 ether;
        vm.prank(alice);
        basket = SheafBasket(sheafFactory.createBasket("Weird Basket", "WBASK", tokens, weights, unitAmounts));

        weird.mint(alice, 1_000_000 ether);
        uint256[] memory required = basket.previewBundle(100 ether);
        vm.startPrank(alice);
        weird.approve(address(basket), required[0]);
        stockB.approve(address(basket), required[1]);
        basket.bundle(100 ether);
        vm.stopPrank();

        userUnits = basket.balanceOf(alice);
        uint256[] memory payouts = basket.previewUnbundle(userUnits);
        weirdPayout = payouts[0];
        stockBPayout = payouts[1];
    }

    function _unbundleAll() internal {
        vm.prank(alice);
        basket.unbundle(userUnits);
    }

    function test_TryTransfer_NormalTrueSucceeds() public {
        uint256 weirdBefore = weird.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        _unbundleAll();
        assertEq(weird.balanceOf(alice), weirdBefore + weirdPayout);
        assertEq(stockB.balanceOf(alice), stockBBefore + stockBPayout);
        assertEq(basket.owed(alice, address(weird)), 0);
    }

    function test_TryTransfer_NoReturnSucceeds() public {
        weird.setMode(WeirdReturnToken.TransferMode.NoReturn);
        uint256 weirdBefore = weird.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        _unbundleAll();
        // USDT-style: funds moved, no returndata, payout counts as success.
        assertEq(weird.balanceOf(alice), weirdBefore + weirdPayout);
        assertEq(stockB.balanceOf(alice), stockBBefore + stockBPayout);
        assertEq(basket.owed(alice, address(weird)), 0);
    }

    function test_TryTransfer_FalseReturnIsolated() public {
        weird.setMode(WeirdReturnToken.TransferMode.FalseReturn);
        uint256 weirdBefore = weird.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        _unbundleAll();
        // The healthy constituent is still paid; the false return is owed.
        assertEq(stockB.balanceOf(alice), stockBBefore + stockBPayout);
        assertEq(weird.balanceOf(alice), weirdBefore);
        assertEq(basket.owed(alice, address(weird)), weirdPayout);
        // Once the token behaves, the owed balance is claimable.
        weird.setMode(WeirdReturnToken.TransferMode.Normal);
        vm.prank(alice);
        basket.claimOwed(address(weird));
        assertEq(weird.balanceOf(alice), weirdBefore + weirdPayout);
        assertEq(basket.owed(alice, address(weird)), 0);
    }

    function test_TryTransfer_MalformedReturndataIsolated() public {
        weird.setMode(WeirdReturnToken.TransferMode.Malformed);
        uint256 weirdBefore = weird.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        // Must not revert the whole unbundle (the pre-fix abi.decode did).
        _unbundleAll();
        assertEq(stockB.balanceOf(alice), stockBBefore + stockBPayout);
        assertEq(weird.balanceOf(alice), weirdBefore);
        assertEq(basket.owed(alice, address(weird)), weirdPayout);
        // Claiming while still malformed fails cleanly and keeps the owed balance.
        vm.prank(alice);
        vm.expectRevert(SheafBasket.ClaimFailed.selector);
        basket.claimOwed(address(weird));
        assertEq(basket.owed(alice, address(weird)), weirdPayout);
        weird.setMode(WeirdReturnToken.TransferMode.Normal);
        vm.prank(alice);
        basket.claimOwed(address(weird));
        assertEq(weird.balanceOf(alice), weirdBefore + weirdPayout);
        assertEq(basket.owed(alice, address(weird)), 0);
    }

    function test_TryTransfer_RevertingTokenIsolated() public {
        weird.setMode(WeirdReturnToken.TransferMode.Revert);
        uint256 weirdBefore = weird.balanceOf(alice);
        uint256 stockBBefore = stockB.balanceOf(alice);
        _unbundleAll();
        assertEq(stockB.balanceOf(alice), stockBBefore + stockBPayout);
        assertEq(weird.balanceOf(alice), weirdBefore);
        assertEq(basket.owed(alice, address(weird)), weirdPayout);
        weird.setMode(WeirdReturnToken.TransferMode.Normal);
        vm.prank(alice);
        basket.claimOwed(address(weird));
        assertEq(weird.balanceOf(alice), weirdBefore + weirdPayout);
        assertEq(basket.owed(alice, address(weird)), 0);
    }
}
