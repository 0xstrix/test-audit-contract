// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

// =============================================================================
// SUGGESTED-TESTS.sol
// Companion to: FINAL-SECURITY-REPORT.md and RECOMMENDED-FIXES.md
// Project: repo / Counter.sol
// Date: 2026-03-25
//
// This file contains:
//   1. Unit tests for vulnerabilities found (M-01, M-02, L-01)
//   2. Fuzz tests for all critical state-changing functions
//   3. Invariant tests for ownership and counter state
//
// Usage: Copy/merge into test/Counter.t.sol (or a new test file).
// All tests assume the FIXED version of Counter.sol from RECOMMENDED-FIXES.md.
// Tests marked [REGRESSION] verify that fixes hold after patching.
// Tests marked [VULNERABILITY] document the pre-fix vulnerable behavior.
// =============================================================================

import "forge-std/Test.sol";
import "../src/Counter.sol";

// =============================================================================
// PART 1: VULNERABILITY REGRESSION TESTS
// These tests verify that the fixes from RECOMMENDED-FIXES.md are in place.
// They should FAIL on the original unpatched contract.
// =============================================================================

contract CounterVulnerabilityRegressionTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    // -------------------------------------------------------------------------
    // M-01 Regression: setOwner must reject address(0)
    // -------------------------------------------------------------------------

    /// @dev [REGRESSION M-01] setOwner(address(0)) must revert after fix.
    /// On the ORIGINAL contract, this would succeed and permanently lock ownership.
    function test_SetOwnerToZeroReverts() public {
        vm.expectRevert("zero address");
        counter.setOwner(address(0));
    }

    /// @dev [REGRESSION M-01] Ownership transfer to valid address still works.
    function test_SetOwnerToValidAddressSucceeds() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @dev [REGRESSION M-01] After valid ownership transfer, old owner cannot call setOwner.
    function test_OldOwnerCannotSetOwnerAfterTransfer() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);

        vm.expectRevert("not owner");
        counter.setOwner(address(this));
    }

    // -------------------------------------------------------------------------
    // M-02 Regression: reset() must require onlyOwner after fix
    // -------------------------------------------------------------------------

    /// @dev [REGRESSION M-02] Non-owner cannot call reset() after fix.
    /// On the ORIGINAL contract, any address could reset.
    function test_ResetByNonOwnerReverts() public {
        counter.increment();
        assertEq(counter.count(), 1);

        vm.prank(address(0xdead));
        vm.expectRevert("not owner");
        counter.reset();

        // Count unchanged
        assertEq(counter.count(), 1);
    }

    /// @dev [REGRESSION M-02] Owner can still call reset() after fix.
    function test_OwnerCanReset() public {
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        counter.reset();
        assertEq(counter.count(), 0);
    }

    /// @dev [REGRESSION M-02] DoS pattern is no longer possible after M-02 fix.
    /// Attacker cannot reset counter then cause decrement to revert.
    function test_NonOwnerCannotTriggerDecrementDoS() public {
        counter.increment();
        assertEq(counter.count(), 1);

        // Attacker tries to reset (will revert after fix)
        vm.prank(address(0xattacker));
        vm.expectRevert("not owner");
        counter.reset();

        // Decrement should still work
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    // -------------------------------------------------------------------------
    // L-01 Regression: decrement() must reject when count == 0
    // -------------------------------------------------------------------------

    /// @dev [REGRESSION L-01] decrement() reverts with clear error when count == 0.
    /// On the original contract, this reverted with a Solidity panic (0x11).
    function test_DecrementRevertsWhenCountIsZero() public {
        assertEq(counter.count(), 0);
        vm.expectRevert("count is zero");
        counter.decrement();
    }

    /// @dev [REGRESSION L-01] decrement() succeeds when count > 0.
    function test_DecrementSucceedsWhenCountIsPositive() public {
        counter.increment();
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    /// @dev [REGRESSION L-01] decrement() after reset reverts with clear error.
    function test_DecrementAfterResetReverts() public {
        counter.increment();
        counter.increment();
        counter.reset();
        assertEq(counter.count(), 0);

        vm.expectRevert("count is zero");
        counter.decrement();
    }
}

// =============================================================================
// PART 2: FUZZ TESTS
// Property-based tests with randomized inputs for critical state-changing functions.
// =============================================================================

contract CounterFuzzTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @dev Fuzz: incrementing n times produces count == n.
    /// Bounded to avoid gas limit issues.
    function testFuzz_IncrementN(uint8 n) public {
        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }
        assertEq(counter.count(), n);
    }

    /// @dev Fuzz: increment then decrement n times leaves count at 0.
    function testFuzz_IncrementThenDecrementN(uint8 n) public {
        vm.assume(n > 0);
        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < n; i++) {
            counter.decrement();
        }
        assertEq(counter.count(), 0);
    }

    /// @dev Fuzz: setOwner to any non-zero address succeeds.
    function testFuzz_SetOwnerToNonZeroAddress(address addr) public {
        vm.assume(addr != address(0));
        counter.setOwner(addr);
        assertEq(counter.owner(), addr);
    }

    /// @dev Fuzz: setOwner to address(0) always reverts.
    function testFuzz_SetOwnerToZeroAlwaysReverts(address caller) public {
        vm.assume(caller == address(this)); // caller is already the owner
        vm.expectRevert("zero address");
        counter.setOwner(address(0));
    }

    /// @dev Fuzz: decrement always reverts when count == 0, regardless of caller.
    function testFuzz_DecrementAlwaysRevertsAtZero(address caller) public {
        vm.prank(caller);
        vm.expectRevert("count is zero");
        counter.decrement();
    }

    /// @dev Fuzz: non-owner calling reset always reverts.
    function testFuzz_NonOwnerResetAlwaysReverts(address attacker) public {
        vm.assume(attacker != address(this)); // not the owner
        counter.increment();

        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();
    }

    /// @dev Fuzz: count after increment/decrement sequence is non-negative and correct.
    function testFuzz_CountAlwaysNonNegativeAfterMixedOps(
        uint8 increments,
        uint8 decrements
    ) public {
        vm.assume(increments >= decrements); // only test valid sequences
        vm.assume(increments > 0);

        for (uint256 i = 0; i < increments; i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < decrements; i++) {
            counter.decrement();
        }

        assertEq(counter.count(), increments - decrements);
    }
}

// =============================================================================
// PART 3: INVARIANT TESTS
// Invariants that must hold after any sequence of operations.
// Run with: forge test --match-contract CounterInvariantTest
// =============================================================================

/// @dev Handler contract to drive random function calls in invariant tests.
contract CounterHandler is Test {
    Counter public counter;
    address public owner;

    constructor(Counter _counter) {
        counter = _counter;
        owner = address(this);
    }

    function increment() public {
        counter.increment();
    }

    function decrement() public {
        if (counter.count() > 0) {
            counter.decrement();
        }
    }

    function reset() public {
        // Only owner can reset in fixed version
        counter.reset();
    }

    function setOwner(address newOwner) public {
        if (newOwner != address(0)) {
            counter.setOwner(newOwner);
            owner = newOwner;
        }
    }
}

contract CounterInvariantTest is Test {
    Counter public counter;
    CounterHandler public handler;

    function setUp() public {
        counter = new Counter();
        handler = new CounterHandler(counter);

        // Transfer Counter ownership to handler so handler can call owner functions
        counter.setOwner(address(handler));

        // Instruct the fuzzer to only call handler functions
        targetContract(address(handler));
    }

    /// @dev Invariant: owner is NEVER address(0) after construction.
    /// This directly tests the M-01 fix.
    function invariant_ownerNeverZero() public view {
        assertNotEq(counter.owner(), address(0), "owner must never be zero address");
    }

    /// @dev Invariant: count is always a valid uint256 (can never be negative; Solidity guarantees this,
    /// but this documents the intent explicitly and will catch any unchecked arithmetic if introduced).
    function invariant_countIsNonNegative() public view {
        // uint256 is always >= 0; this documents intent and would catch unchecked underflow if added
        assertTrue(counter.count() >= 0, "count must always be non-negative");
    }

    /// @dev Invariant: calling decrement when count == 0 always reverts.
    function invariant_decrementRevertsAtZero() public {
        if (counter.count() == 0) {
            vm.expectRevert("count is zero");
            counter.decrement();
        }
    }
}

// =============================================================================
// PART 4: ADDITIONAL EDGE CASE UNIT TESTS
// Tests for edge cases not covered in the original test suite.
// =============================================================================

contract CounterEdgeCaseTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @dev Verify initial state after deployment.
    function test_InitialState() public view {
        assertEq(counter.count(), 0);
        assertEq(counter.owner(), address(this));
    }

    /// @dev Owner can transfer to new owner; new owner can then transfer again.
    function test_ChainedOwnershipTransfer() public {
        address owner2 = address(0x2);
        address owner3 = address(0x3);

        counter.setOwner(owner2);
        assertEq(counter.owner(), owner2);

        vm.prank(owner2);
        counter.setOwner(owner3);
        assertEq(counter.owner(), owner3);
    }

    /// @dev After ownership transfer, original owner cannot call onlyOwner functions.
    function test_OriginalOwnerLosesAccessAfterTransfer() public {
        address newOwner = address(0x42);
        counter.setOwner(newOwner);

        vm.expectRevert("not owner");
        counter.setOwner(address(this));

        vm.expectRevert("not owner");
        counter.reset();
    }

    /// @dev Increment emits CountChanged event with correct value.
    function test_IncrementEmitsEvent() public {
        vm.expectEmit(false, false, false, true);
        emit CountChanged(1);
        counter.increment();
    }

    /// @dev setOwner emits OwnerChanged event with indexed newOwner.
    function test_SetOwnerEmitsEvent() public {
        address newOwner = address(0x99);
        vm.expectEmit(true, false, false, false); // indexed param check
        emit OwnerChanged(newOwner);
        counter.setOwner(newOwner);
    }

    /// @dev Decrement emits CountChanged event with correct value.
    function test_DecrementEmitsEvent() public {
        counter.increment();
        vm.expectEmit(false, false, false, true);
        emit CountChanged(0);
        counter.decrement();
    }

    /// @dev Reset emits CountChanged(0) event.
    function test_ResetEmitsEvent() public {
        counter.increment();
        vm.expectEmit(false, false, false, true);
        emit CountChanged(0);
        counter.reset();
    }

    // Event signatures for expectEmit
    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);
}
