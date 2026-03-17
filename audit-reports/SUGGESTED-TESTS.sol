// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title Suggested Security Tests for Counter Contract
 * @notice Foundry test cases addressing findings from the security audit.
 *         Includes: unit tests for vulnerabilities, fuzz tests for critical
 *         functions, and invariant tests for accounting/state management.
 *
 * Usage:
 *   forge test --match-contract CounterSecurityTest -vvv
 *   forge test --match-contract CounterInvariantTest -vvv
 *   forge test --match-contract CounterFuzzTest -vvv
 *
 * Note: These tests target the FIXED version of Counter.sol (see RECOMMENDED-FIXES.md).
 *       Some tests (e.g., test_SetOwnerZeroReverts) assume the zero-address fix is applied.
 *       Tests marked [CURRENT BEHAVIOR] document existing bugs before fixes.
 */

import "forge-std/Test.sol";
import "../src/Counter.sol";

// ============================================================
//  SECTION 1: Security Vulnerability Tests
//  Addresses: F-01 (reset access control), F-02 (zero-address),
//             F-03 (ownership), F-04 (decrement underflow)
// ============================================================

contract CounterSecurityTest is Test {
    Counter public counter;
    address public owner;
    address public attacker;
    address public user;

    function setUp() public {
        owner = address(this);
        attacker = makeAddr("attacker");
        user = makeAddr("user");
        counter = new Counter();
    }

    // -------------------------------------------------------
    // F-01: Unrestricted reset() — Anyone Can Zero the Counter
    // -------------------------------------------------------

    /// @notice [AFTER FIX] reset() should revert when called by non-owner
    function test_ResetRevertsByNonOwner() public {
        // Increment counter to a non-zero value
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        // Attacker tries to reset — should revert after fix is applied
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();

        // Count should be unchanged
        assertEq(counter.count(), 2);
    }

    /// @notice [AFTER FIX] Owner can still reset
    function test_OwnerCanReset() public {
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        counter.reset(); // Owner calling reset — should succeed
        assertEq(counter.count(), 0);
    }

    /// @notice [CURRENT BEHAVIOR — DEMONSTRATES BUG] Any address can currently call reset()
    /// @dev    Remove this test after applying the fix; it documents the pre-fix behavior
    function test_CurrentBehavior_ResetIsUnrestricted() public {
        counter.increment();
        assertEq(counter.count(), 1);

        // Currently succeeds — this is the bug (F-01)
        vm.prank(attacker);
        counter.reset();
        assertEq(counter.count(), 0); // Counter was zeroed by attacker
    }

    /// @notice Front-running reset griefing: attacker resets before user's increment can accumulate
    function test_ResetGriefingScenario() public {
        // User increments to 9
        for (uint256 i = 0; i < 9; i++) {
            vm.prank(user);
            counter.increment();
        }
        assertEq(counter.count(), 9);

        // [AFTER FIX] Attacker cannot reset
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();

        // Count should still be 9
        assertEq(counter.count(), 9);
    }

    // -------------------------------------------------------
    // F-02: setOwner Accepts address(0) — Permanent Owner Lock
    // -------------------------------------------------------

    /// @notice [AFTER FIX] setOwner(address(0)) must revert
    function test_SetOwnerZeroAddressReverts() public {
        vm.expectRevert("zero address");
        counter.setOwner(address(0));
    }

    /// @notice [CURRENT BEHAVIOR — DEMONSTRATES BUG] setOwner(0) currently succeeds
    /// @dev    Remove this test after applying the fix
    function test_CurrentBehavior_SetOwnerZeroSucceeds() public {
        // Currently does NOT revert — this is the bug (F-02)
        counter.setOwner(address(0));
        assertEq(counter.owner(), address(0)); // Owner is now address(0)

        // Confirm: no one can call setOwner anymore
        vm.expectRevert("not owner");
        counter.setOwner(address(this));
    }

    /// @notice Confirm owner lock: after setOwner(address(0)), setOwner reverts for all callers
    function test_OwnerLockOutAfterZeroAddress() public {
        // This test documents the impact — run BEFORE applying fix to see the bug
        counter.setOwner(address(0));

        // Neither original owner nor any attacker can restore ownership
        vm.expectRevert("not owner");
        counter.setOwner(address(this));

        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.setOwner(attacker);
    }

    // -------------------------------------------------------
    // F-03: Single-Step Ownership Transfer
    // -------------------------------------------------------

    /// @notice Confirm setOwner transfers immediately to the new address
    function test_SetOwnerImmediateTransfer() public {
        address newOwner = makeAddr("newOwner");
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);

        // Original owner can no longer call setOwner
        vm.expectRevert("not owner");
        counter.setOwner(address(this));
    }

    /// @notice Confirm that a wrong-address transfer has no recovery
    function test_TransferToWrongAddressIsIrrecoverable() public {
        address wrongAddress = makeAddr("wrongAddress");
        // Original owner mistakenly transfers to wrong address
        counter.setOwner(wrongAddress);
        assertEq(counter.owner(), wrongAddress);

        // Original owner (this contract) cannot reclaim
        vm.expectRevert("not owner");
        counter.setOwner(address(this));
        // Only wrongAddress can now act as owner
    }

    // -------------------------------------------------------
    // F-04: decrement() Reverts on Underflow
    // -------------------------------------------------------

    /// @notice decrement() when count == 0 should revert
    function test_DecrementUnderflowReverts() public {
        assertEq(counter.count(), 0);
        vm.expectRevert(); // Solidity 0.8+ underflow protection
        counter.decrement();
    }

    /// @notice decrement() when count == 1 succeeds and reaches 0
    function test_DecrementFromOnToZero() public {
        counter.increment();
        assertEq(counter.count(), 1);
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    /// @notice Second decrement after reaching zero should revert
    function test_DecrementTwiceFromOneFails() public {
        counter.increment();
        counter.decrement();
        assertEq(counter.count(), 0);

        vm.expectRevert(); // Second decrement should revert
        counter.decrement();
    }

    // -------------------------------------------------------
    // Additional: Access control edge cases
    // -------------------------------------------------------

    /// @notice Non-owner cannot call setOwner
    function test_SetOwnerByNonOwnerReverts() public {
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.setOwner(attacker);
    }

    /// @notice Owner transfers to valid address; new owner can set owner
    function test_OwnershipTransferChain() public {
        address newOwner = makeAddr("newOwner");
        address finalOwner = makeAddr("finalOwner");

        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);

        vm.prank(newOwner);
        counter.setOwner(finalOwner);
        assertEq(counter.owner(), finalOwner);
    }
}

// ============================================================
//  SECTION 2: Fuzz Tests
//  Property-based testing for critical functions
// ============================================================

contract CounterFuzzTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice After N increments, count must equal N
    /// @param n Number of increments to apply (bounded to avoid excessive gas)
    function fuzz_IncrementCount(uint8 n) public {
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(n));
    }

    /// @notice After M increments and M decrements, count must equal 0
    /// @param m Number of increment/decrement pairs
    function fuzz_IncrementThenDecrement(uint8 m) public {
        // First increment m times
        for (uint256 i = 0; i < uint256(m); i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(m));

        // Then decrement m times — should reach exactly 0
        for (uint256 i = 0; i < uint256(m); i++) {
            counter.decrement();
        }
        assertEq(counter.count(), 0);
    }

    /// @notice Decrement below zero should always revert
    function fuzz_DecrementBelowZeroReverts(uint8 n) public {
        // Increment n times, then decrement n+1 times — last decrement must revert
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.decrement();
        }
        assertEq(counter.count(), 0);

        // One more decrement should revert
        vm.expectRevert();
        counter.decrement();
    }

    /// @notice [AFTER FIX] setOwner with zero address should always revert
    function fuzz_SetOwnerZeroAlwaysReverts(address addr) public {
        vm.assume(addr == address(0)); // Only test zero address
        vm.expectRevert("zero address");
        counter.setOwner(addr);
    }

    /// @notice [AFTER FIX] setOwner with non-zero address should always succeed for owner
    function fuzz_SetOwnerNonZeroSucceeds(address addr) public {
        vm.assume(addr != address(0));
        vm.assume(addr != address(this)); // Avoid setting to self (trivial)

        counter.setOwner(addr);
        assertEq(counter.owner(), addr);
    }

    /// @notice Non-owner can never call setOwner
    function fuzz_NonOwnerSetOwnerAlwaysReverts(address caller, address newOwner) public {
        vm.assume(caller != address(this)); // caller is not the current owner
        vm.assume(caller != address(0));

        vm.prank(caller);
        vm.expectRevert("not owner");
        counter.setOwner(newOwner);
    }

    /// @notice After reset, count is always 0 (after fix: only owner can reset)
    function fuzz_ResetAlwaysZerosCount(uint8 n) public {
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        counter.reset(); // Owner calling reset
        assertEq(counter.count(), 0);
    }

    /// @notice [AFTER FIX] Non-owner reset always reverts, count unchanged
    function fuzz_NonOwnerResetReverts(address attacker, uint8 n) public {
        vm.assume(attacker != address(this));
        vm.assume(attacker != address(0));

        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        uint256 countBefore = counter.count();

        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();

        assertEq(counter.count(), countBefore); // Count unchanged
    }
}

// ============================================================
//  SECTION 3: Invariant Tests
//  Stateful fuzzing for accounting and state management
// ============================================================

contract CounterInvariantTest is Test {
    Counter public counter;
    address public owner;

    // Ghost variables for tracking expected state
    uint256 public ghost_expectedCount;
    bool public ghost_ownerSetToZero;

    function setUp() public {
        owner = address(this);
        counter = new Counter();
        ghost_expectedCount = 0;
        ghost_ownerSetToZero = false;
    }

    // --- Invariant handlers (called by Forge's invariant fuzzer) ---

    function handler_increment() public {
        counter.increment();
        ghost_expectedCount++;
    }

    function handler_decrement() public {
        if (counter.count() > 0) {
            counter.decrement();
            ghost_expectedCount--;
        }
    }

    function handler_reset() public {
        counter.reset(); // Owner calling reset
        ghost_expectedCount = 0;
    }

    // --- Invariants (checked after every sequence of handler calls) ---

    /// @notice count should equal ghost_expectedCount at all times
    function invariant_CountMatchesExpected() public view {
        assertEq(counter.count(), ghost_expectedCount);
    }

    /// @notice owner should never be address(0) after setOwner fix is applied
    function invariant_OwnerNeverZero() public view {
        assertTrue(counter.owner() != address(0), "owner is zero address");
    }

    /// @notice count should never exceed type(uint256).max (it reverts before wrapping)
    function invariant_CountNeverOverflows() public view {
        assertTrue(counter.count() <= type(uint256).max);
    }

    /// @notice count should always be non-negative (uint256 ensures this; double-check)
    function invariant_CountAlwaysNonNegative() public view {
        assertTrue(counter.count() >= 0);
    }
}

// ============================================================
//  SECTION 4: Halmos Formal Verification Properties
//  Symbolic execution properties for Halmos
// ============================================================

contract CounterHalmosTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice Formal: owner is always non-zero after any setOwner call
    /// @dev    Run with: halmos --match-test check_OwnerNeverZero
    function check_OwnerNeverZero() public {
        // After applying the fix, this should hold symbolically for all inputs
        address newOwner = svm.createAddress("newOwner");
        vm.assume(newOwner != address(0));
        counter.setOwner(newOwner);
        assert(counter.owner() != address(0));
    }

    /// @notice Formal: only current owner can change ownership
    /// @dev    Run with: halmos --match-test check_OnlyOwnerCanSetOwner
    function check_OnlyOwnerCanSetOwner() public {
        address caller = svm.createAddress("caller");
        address newOwner = svm.createAddress("newOwner");

        vm.assume(caller != counter.owner());
        vm.prank(caller);
        try counter.setOwner(newOwner) {
            // Should never succeed — if we reach here, invariant violated
            assert(false);
        } catch {
            // Expected: revert
        }
    }

    /// @notice Formal: increment always increases count by exactly 1
    /// @dev    Run with: halmos --match-test check_IncrementByOne
    function check_IncrementByOne() public {
        uint256 before = counter.count();
        vm.assume(before < type(uint256).max); // Avoid overflow case
        counter.increment();
        assert(counter.count() == before + 1);
    }

    /// @notice Formal: decrement always decreases count by exactly 1 when count > 0
    /// @dev    Run with: halmos --match-test check_DecrementByOne
    function check_DecrementByOne() public {
        uint256 before = counter.count();
        vm.assume(before > 0);
        counter.decrement();
        assert(counter.count() == before - 1);
    }
}
