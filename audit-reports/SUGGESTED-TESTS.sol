// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// ============================================================
// SUGGESTED-TESTS.sol
// Security-focused Foundry test cases for Counter.sol
//
// Covers:
//  1. Vulnerability-specific tests (for findings F-01 through F-03)
//  2. Fuzz tests for all state-changing functions
//  3. Invariant tests for accounting and access control
//
// To run:
//   forge test --match-path audit-reports/SUGGESTED-TESTS.sol -vvv
//
// Note: Copy relevant tests into test/ for integration with the
//       project test suite, or reference as a separate file.
// ============================================================

import "forge-std/Test.sol";
import "../src/Counter.sol";

// ============================================================
// Section 1: Vulnerability Tests
// Tests that directly verify each reported finding.
// ============================================================

contract CounterVulnerabilityTests is Test {
    Counter public counter;
    address public owner;
    address public attacker;

    function setUp() public {
        owner = address(this);
        attacker = makeAddr("attacker");
        counter = new Counter();
    }

    // --------------------------------------------------------
    // F-01: Missing zero-address check in setOwner
    // --------------------------------------------------------

    /// @notice Demonstrates that setOwner(address(0)) succeeds and bricks ownership.
    /// This test PASSES on the UNFIXED contract (demonstrating the vulnerability).
    /// After the fix is applied, this test should be replaced by test_SetOwnerToZeroReverts.
    function test_SetOwnerToZero_VulnerabilityDemonstration() public {
        // Act: call setOwner with zero address — this should NOT succeed
        // On unfixed contract, this succeeds and bricks ownership
        counter.setOwner(address(0));

        // Verify: owner is now address(0) — bricked
        assertEq(counter.owner(), address(0), "owner should be bricked to address(0)");

        // Verify: no one can call setOwner anymore — any call reverts
        vm.expectRevert("not owner");
        counter.setOwner(owner); // even the original owner cannot recover
    }

    /// @notice After applying Fix 1, this test should pass.
    function test_SetOwnerToZeroReverts_AfterFix() public {
        vm.expectRevert("new owner is zero address");
        counter.setOwner(address(0));

        // Owner should be unchanged
        assertEq(counter.owner(), owner);
    }

    /// @notice Verify legitimate owner transfer still works after fix.
    function test_SetOwnerToValidAddress() public {
        address newOwner = makeAddr("newOwner");
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @notice Non-owner cannot call setOwner.
    function test_SetOwnerRevertNonOwner() public {
        address newOwner = makeAddr("newOwner");
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.setOwner(newOwner);
    }

    // --------------------------------------------------------
    // F-02: Unrestricted reset()
    // --------------------------------------------------------

    /// @notice Demonstrates that any address can call reset() and zero the counter.
    /// This test PASSES on the UNFIXED contract (demonstrating the vulnerability).
    function test_AnyoneCanReset_VulnerabilityDemonstration() public {
        // Setup: increment counter to 10
        for (uint256 i = 0; i < 10; i++) {
            counter.increment();
        }
        assertEq(counter.count(), 10);

        // Attacker resets the counter
        vm.prank(attacker);
        counter.reset(); // should revert on fixed contract

        // Counter is now zeroed by attacker
        assertEq(counter.count(), 0, "attacker successfully zeroed the counter");
    }

    /// @notice After applying Fix 2, attacker cannot reset.
    function test_ResetRevertsForNonOwner_AfterFix() public {
        for (uint256 i = 0; i < 5; i++) {
            counter.increment();
        }

        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();

        // Counter unchanged
        assertEq(counter.count(), 5);
    }

    /// @notice Owner can reset after fix.
    function test_OwnerCanReset_AfterFix() public {
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        counter.reset();
        assertEq(counter.count(), 0);
    }

    // --------------------------------------------------------
    // F-03: decrement() DoS when count == 0
    // --------------------------------------------------------

    /// @notice Demonstrates that decrement() reverts when count == 0.
    function test_DecrementRevertsOnZero() public {
        assertEq(counter.count(), 0);

        // Should revert — Solidity 0.8 Panic(0x11) on unfixed, require on fixed
        vm.expectRevert();
        counter.decrement();
    }

    /// @notice After Fix 3, the revert message should be explicit.
    function test_DecrementRevertsOnZero_ExplicitMessage_AfterFix() public {
        assertEq(counter.count(), 0);

        vm.expectRevert("count is zero");
        counter.decrement();
    }

    /// @notice Decrement works correctly when count > 0.
    function test_DecrementFromPositive() public {
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        counter.decrement();
        assertEq(counter.count(), 1);

        counter.decrement();
        assertEq(counter.count(), 0);
    }
}

// ============================================================
// Section 2: Fuzz Tests
// Property-based tests for state-changing functions.
// ============================================================

contract CounterFuzzTests is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice After n increments, count == n (starting from 0).
    function testFuzz_IncrementNTimes(uint8 n) public {
        // Bound to avoid excessive gas consumption
        uint256 times = bound(uint256(n), 0, 100);

        for (uint256 i = 0; i < times; i++) {
            counter.increment();
        }

        assertEq(counter.count(), times, "count should equal number of increments");
    }

    /// @notice After n increments then n decrements, count == 0.
    function testFuzz_IncrementThenDecrement(uint8 n) public {
        uint256 times = bound(uint256(n), 1, 100);

        for (uint256 i = 0; i < times; i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < times; i++) {
            counter.decrement();
        }

        assertEq(counter.count(), 0, "count should be 0 after equal increments/decrements");
    }

    /// @notice decrement() always reverts when count == 0, regardless of caller.
    function testFuzz_DecrementRevertsOnZero(address caller) public {
        vm.assume(caller != address(0));
        assertEq(counter.count(), 0);

        vm.prank(caller);
        vm.expectRevert();
        counter.decrement();
    }

    /// @notice setOwner always reverts for non-owner callers, regardless of address.
    function testFuzz_SetOwnerOnlyOwner(address caller, address newOwner) public {
        vm.assume(caller != counter.owner());
        vm.assume(caller != address(0));
        vm.assume(newOwner != address(0));

        vm.prank(caller);
        vm.expectRevert("not owner");
        counter.setOwner(newOwner);
    }

    /// @notice setOwner always succeeds for current owner (with valid newOwner after fix).
    function testFuzz_SetOwnerByOwnerSucceeds(address newOwner) public {
        vm.assume(newOwner != address(0));

        address currentOwner = counter.owner();
        vm.prank(currentOwner);
        counter.setOwner(newOwner);

        assertEq(counter.owner(), newOwner);
    }

    /// @notice After reset, count is always 0 regardless of previous state.
    function testFuzz_ResetAlwaysZeros(uint8 preIncrements) public {
        uint256 times = bound(uint256(preIncrements), 0, 100);

        for (uint256 i = 0; i < times; i++) {
            counter.increment();
        }

        counter.reset();
        assertEq(counter.count(), 0, "count should always be 0 after reset");
    }

    /// @notice increment() never decreases count.
    function testFuzz_IncrementNeverDecreases(uint8 n) public {
        uint256 times = bound(uint256(n), 1, 50);

        for (uint256 i = 0; i < times; i++) {
            uint256 before = counter.count();
            counter.increment();
            assertGt(counter.count(), before, "increment should always increase count");
        }
    }
}

// ============================================================
// Section 3: Invariant Tests
// Stateful fuzzing — the fuzzer will call functions randomly
// and check that invariants hold after every call sequence.
// ============================================================

/// @notice Handler contract used by the invariant test suite.
///         Wraps Counter calls with bounded/valid inputs.
contract CounterHandler is Test {
    Counter public counter;
    address public owner;

    // Track ghost variables for cross-checking
    uint256 public ghost_incrementCount;
    uint256 public ghost_decrementCount;
    uint256 public ghost_resetCount;

    constructor(Counter _counter) {
        counter = _counter;
        owner = _counter.owner();
    }

    function increment() external {
        counter.increment();
        ghost_incrementCount++;
    }

    function decrement() external {
        if (counter.count() > 0) {
            counter.decrement();
            ghost_decrementCount++;
        }
    }

    function reset() external {
        vm.prank(owner);
        counter.reset();
        ghost_resetCount++;
        ghost_incrementCount = 0;
        ghost_decrementCount = 0;
    }

    function setOwner(address newOwner) external {
        vm.assume(newOwner != address(0));
        vm.prank(counter.owner());
        counter.setOwner(newOwner);
        owner = newOwner;
    }
}

contract CounterInvariantTests is Test {
    Counter public counter;
    CounterHandler public handler;

    function setUp() public {
        counter = new Counter();
        handler = new CounterHandler(counter);

        // Target handler for fuzzing
        targetContract(address(handler));
    }

    /// @notice INVARIANT: owner is never address(0) after any sequence of calls.
    /// This will FAIL on the unfixed contract if setOwner(address(0)) is called.
    function invariant_ownerNeverZero() public view {
        assertNotEq(counter.owner(), address(0), "owner must never be address(0)");
    }

    /// @notice INVARIANT: count is always >= 0 (trivially true for uint256,
    ///         but verifies no underflow occurs via the handler guards).
    function invariant_countNonNegative() public view {
        // For uint256, this is always true, but this assertion documents the property
        assertGe(counter.count(), 0, "count must never underflow");
    }

    /// @notice INVARIANT: After reset(), count must be 0.
    ///         The handler resets ghost counters on reset, so we check
    ///         that after any reset the count is consistent.
    function invariant_resetConsistency() public view {
        // If ghost_incrementCount == 0 and ghost_decrementCount == 0, the last
        // operation was reset (or no operations), so count should be 0.
        // (This is a simplified invariant; more complex state tracking is possible.)
        if (handler.ghost_incrementCount() == 0 && handler.ghost_decrementCount() == 0) {
            assertEq(counter.count(), 0, "after reset with no increments, count must be 0");
        }
    }

    /// @notice INVARIANT: count can never exceed the number of net increments.
    function invariant_countBoundedByIncrements() public view {
        uint256 netExpected = handler.ghost_incrementCount() > handler.ghost_decrementCount()
            ? handler.ghost_incrementCount() - handler.ghost_decrementCount()
            : 0;
        assertEq(counter.count(), netExpected, "count must equal net increments minus decrements");
    }
}

// ============================================================
// Section 4: Access Control Tests
// Systematic coverage of all access control paths.
// ============================================================

contract CounterAccessControlTests is Test {
    Counter public counter;
    address public owner;
    address public alice;
    address public bob;

    function setUp() public {
        owner = address(this);
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        counter = new Counter();
    }

    // --- setOwner access control ---

    function test_OnlyOwnerCanSetOwner() public {
        // Owner succeeds
        counter.setOwner(alice);
        assertEq(counter.owner(), alice);

        // alice (new owner) can set again
        vm.prank(alice);
        counter.setOwner(bob);
        assertEq(counter.owner(), bob);

        // Original owner (this contract) can no longer set owner
        vm.expectRevert("not owner");
        counter.setOwner(owner);
    }

    function test_OwnerCannotBeSetToZero_AfterFix() public {
        vm.expectRevert("new owner is zero address");
        counter.setOwner(address(0));
    }

    function test_SetOwnerEmitsEvent() public {
        vm.expectEmit(true, false, false, true);
        emit Counter.OwnerChanged(alice);
        counter.setOwner(alice);
    }

    // --- reset access control (after Fix 2) ---

    function test_OnlyOwnerCanReset_AfterFix() public {
        counter.increment();
        counter.increment();

        // Non-owner cannot reset
        vm.prank(alice);
        vm.expectRevert("not owner");
        counter.reset();

        // Owner can reset
        counter.reset();
        assertEq(counter.count(), 0);
    }

    // --- Public functions accessible by all ---

    function test_AnyoneCanIncrement() public {
        vm.prank(alice);
        counter.increment();

        vm.prank(bob);
        counter.increment();

        assertEq(counter.count(), 2);
    }

    function test_AnyoneCanDecrement() public {
        counter.increment();
        counter.increment();

        vm.prank(alice);
        counter.decrement();

        vm.prank(bob);
        counter.decrement();

        assertEq(counter.count(), 0);
    }
}

// ============================================================
// Section 5: Edge Case Tests
// Boundary and edge condition coverage.
// ============================================================

contract CounterEdgeCaseTests is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice Initial state: count == 0, owner == deployer.
    function test_InitialState() public view {
        assertEq(counter.count(), 0);
        assertEq(counter.owner(), address(this));
    }

    /// @notice increment() increments by exactly 1.
    function test_IncrementByOne() public {
        counter.increment();
        assertEq(counter.count(), 1);
    }

    /// @notice decrement() decrements by exactly 1.
    function test_DecrementByOne() public {
        counter.increment();
        counter.increment();
        counter.decrement();
        assertEq(counter.count(), 1);
    }

    /// @notice decrement() reverts at zero — boundary condition.
    function test_DecrementAtZeroBoundary() public {
        counter.increment(); // count = 1
        counter.decrement(); // count = 0

        vm.expectRevert(); // next decrement should revert
        counter.decrement();
    }

    /// @notice increment() emits CountChanged with updated value.
    function test_IncrementEmitsEvent() public {
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(1);
        counter.increment();
    }

    /// @notice decrement() emits CountChanged with updated value.
    function test_DecrementEmitsEvent() public {
        counter.increment();
        counter.increment(); // count = 2

        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(1);
        counter.decrement();
    }

    /// @notice reset() emits CountChanged(0).
    function test_ResetEmitsEvent() public {
        counter.increment();

        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(0);
        counter.reset();
    }

    /// @notice setOwner to same address (self-transfer) is valid.
    function test_SetOwnerToSelf() public {
        address currentOwner = counter.owner();
        counter.setOwner(currentOwner); // should not revert
        assertEq(counter.owner(), currentOwner);
    }

    /// @notice Multiple increments accumulate correctly.
    function test_MultipleIncrements() public {
        for (uint256 i = 1; i <= 10; i++) {
            counter.increment();
            assertEq(counter.count(), i);
        }
    }

    /// @notice count returns to 0 after reset regardless of accumulated value.
    function test_ResetFromHighValue() public {
        for (uint256 i = 0; i < 50; i++) {
            counter.increment();
        }
        assertEq(counter.count(), 50);

        counter.reset();
        assertEq(counter.count(), 0);
    }
}
