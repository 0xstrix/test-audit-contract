// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/Counter.sol";

contract CounterTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    function test_InitialCount() public view {
        assertEq(counter.count(), 0);
    }

    function test_Increment() public {
        counter.increment();
        assertEq(counter.count(), 1);
    }

    function test_Decrement() public {
        counter.increment();
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    function test_SetOwner() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    function test_RevertSetOwnerNotOwner() public {
        vm.prank(address(0xdead));
        vm.expectRevert("not owner");
        counter.setOwner(address(0x1234));
    }

    function test_Reset() public {
        counter.increment();
        counter.increment();
        counter.reset();
        assertEq(counter.count(), 0);
    }
}
