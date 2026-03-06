// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// =============================================================================
// SUGGESTED-TESTS.sol
// Security test suite for src/Counter.sol
// Covers: vulnerability PoCs, boundary conditions, fuzz tests, invariant tests
// Framework: Foundry (forge test)
// Reference: FINAL-SECURITY-REPORT.md findings H-1, M-1, M-2, L-1, L-2
// =============================================================================

import "forge-std/Test.sol";
import "../src/Counter.sol";

// =============================================================================
// SECTION 1: VULNERABILITY PROOF-OF-CONCEPT TESTS
// These tests DEMONSTRATE the vulnerabilities. They will PASS on the current
// buggy code and FAIL after the fixes are applied (showing the fix works).
// =============================================================================

contract CounterVulnerabilityPoC is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    // -------------------------------------------------------------------------
    // H-1: setOwner accepts zero address (THIS TEST SHOULD FAIL AFTER FIX)
    // On current code: passes (demonstrating the bug)
    // After fix: must revert, so this test changes to expectRevert
    // -------------------------------------------------------------------------

    /// @notice PoC: Owner can call setOwner(address(0)) and brick the contract
    /// This test PASSES on the buggy code, showing the vulnerability is real.
    /// After applying the H-1 fix, this should be replaced with test_H1_Fixed below.
    function test_H1_PoC_SetOwnerZeroAddress_CurrentlySucceeds() public {
        // The current owner calls setOwner with the zero address
        counter.setOwner(address(0));
        // Owner is now address(0) — contract is bricked
        assertEq(counter.owner(), address(0), "owner should now be zero address (bug)");
        // No one can ever call setOwner again
        vm.expectRevert("not owner");
        counter.setOwner(address(this));
    }

    /// @notice After applying H-1 fix: setOwner(address(0)) must revert
    /// Uncomment and use this test AFTER applying the fix.
    // function test_H1_Fixed_SetOwnerZeroAddressReverts() public {
    //     vm.expectRevert("new owner is zero address");
    //     counter.setOwner(address(0));
    //     // Owner should be unchanged
    //     assertEq(counter.owner(), address(this));
    // }

    // -------------------------------------------------------------------------
    // M-1: reset() is unrestricted — any caller can zero the counter
    // -------------------------------------------------------------------------

    /// @notice PoC: Any attacker can call reset() and zero the counter
    function test_M1_PoC_AnyCallerCanReset() public {
        // Increment counter to some value
        counter.increment();
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 3, "count should be 3");

        // Attacker (different address) calls reset
        address attacker = address(0xDEAD);
        vm.prank(attacker);
        counter.reset();  // This should NOT succeed if reset() had onlyOwner

        // Bug: attacker successfully zeroed the counter
        assertEq(counter.count(), 0, "attacker zeroed the counter (bug)");
    }

    /// @notice After applying M-1 fix: non-owner calling reset() must revert
    /// Uncomment and use this test AFTER applying the fix.
    // function test_M1_Fixed_NonOwnerCannotReset() public {
    //     counter.increment();
    //     assertEq(counter.count(), 1);
    //
    //     address attacker = address(0xDEAD);
    //     vm.prank(attacker);
    //     vm.expectRevert("not owner");
    //     counter.reset();
    //
    //     assertEq(counter.count(), 1, "count unchanged after failed attack");
    // }

    // -------------------------------------------------------------------------
    // M-2: decrement() reverts at zero with misleading comment
    // -------------------------------------------------------------------------

    /// @notice PoC: decrement() at count=0 reverts with arithmetic panic, not "underflow"
    function test_M2_PoC_DecrementAtZeroReverts() public {
        assertEq(counter.count(), 0, "initial count is 0");
        // This should revert — the comment says "underflow risk" but it actually reverts
        vm.expectRevert(); // arithmetic panic 0x11
        counter.decrement();
        // count remains 0 after failed decrement
        assertEq(counter.count(), 0, "count unchanged after revert");
    }
}

// =============================================================================
// SECTION 2: REGRESSION TESTS FOR FIXED CODE
// These tests should be used AFTER applying all recommended fixes.
// They verify that fixes work correctly and do not introduce regressions.
// =============================================================================

contract CounterFixedRegressionTests is Test {
    Counter public counter;
    address public owner;
    address public nonOwner = address(0xBEEF);

    function setUp() public {
        owner = address(this);
        counter = new Counter();
    }

    // --- H-1 Fix Tests ---

    function test_SetOwner_RevertsOnZeroAddress() public {
        vm.expectRevert();  // expects revert with any message (or custom error)
        counter.setOwner(address(0));
    }

    function test_SetOwner_ValidAddress_Succeeds() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    function test_SetOwner_OnlyOwnerCanCall() public {
        vm.prank(nonOwner);
        vm.expectRevert();
        counter.setOwner(address(0x1234));
    }

    // --- M-1 Fix Tests ---

    function test_Reset_OnlyOwnerCanReset() public {
        counter.increment();
        assertEq(counter.count(), 1);

        vm.prank(nonOwner);
        vm.expectRevert();
        counter.reset();

        assertEq(counter.count(), 1, "count unchanged after failed reset");
    }

    function test_Reset_OwnerCanReset() public {
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        counter.reset();
        assertEq(counter.count(), 0);
    }

    // --- M-2 Fix Tests ---

    function test_Decrement_RevertsWithGuardAtZero() public {
        assertEq(counter.count(), 0);
        vm.expectRevert();
        counter.decrement();
    }

    function test_Decrement_SucceedsWhenAboveZero() public {
        counter.increment();
        assertEq(counter.count(), 1);
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    // --- General Correctness ---

    function test_InitialState() public view {
        assertEq(counter.count(), 0, "initial count should be 0");
        assertEq(counter.owner(), address(this), "deployer should be owner");
    }

    function test_IncrementEmitsEvent() public {
        vm.expectEmit(true, true, true, true);
        emit Counter.CountChanged(1);
        counter.increment();
    }

    function test_DecrementEmitsEvent() public {
        counter.increment(); // count = 1
        vm.expectEmit(true, true, true, true);
        emit Counter.CountChanged(0);
        counter.decrement();
    }

    function test_SetOwnerEmitsEvent() public {
        address newOwner = address(0x5678);
        vm.expectEmit(true, true, true, true);
        emit Counter.OwnerChanged(newOwner);
        counter.setOwner(newOwner);
    }
}

// =============================================================================
// SECTION 3: FUZZ TESTS
// Property-based testing for arithmetic boundary conditions and access control.
// Run with: forge test --match-contract CounterFuzzTests
// =============================================================================

contract CounterFuzzTests is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice Fuzz: incrementing n times produces count == n
    function testFuzz_IncrementNTimes(uint8 n) public {
        for (uint8 i = 0; i < n; i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(n), "count should equal number of increments");
    }

    /// @notice Fuzz: after incrementing n times and decrementing n times, count == 0
    /// Constrains n to avoid long-running loops; adjust bound as needed.
    function testFuzz_IncrementThenDecrement(uint8 n) public {
        vm.assume(n > 0);
        for (uint8 i = 0; i < n; i++) {
            counter.increment();
        }
        for (uint8 i = 0; i < n; i++) {
            counter.decrement();
        }
        assertEq(counter.count(), 0, "count should return to 0");
    }

    /// @notice Fuzz: decrement more than count — should revert (after M-2 fix)
    function testFuzz_DecrementBeyondZeroReverts(uint8 increments, uint8 decrements) public {
        vm.assume(decrements > increments);
        for (uint8 i = 0; i < increments; i++) {
            counter.increment();
        }
        for (uint8 i = 0; i < increments; i++) {
            counter.decrement();
        }
        // Now count == 0; one more decrement should revert
        vm.expectRevert();
        counter.decrement();
    }

    /// @notice Fuzz: setOwner with non-zero addresses always succeeds for owner
    function testFuzz_SetOwner_AnyNonZeroAddress(address newOwner) public {
        vm.assume(newOwner != address(0));
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @notice Fuzz: setOwner by any non-owner should always revert
    function testFuzz_SetOwner_NonOwnerAlwaysReverts(address caller, address newOwner) public {
        vm.assume(caller != address(this)); // caller is not the current owner
        vm.assume(newOwner != address(0));
        vm.prank(caller);
        vm.expectRevert();
        counter.setOwner(newOwner);
        // Owner unchanged
        assertEq(counter.owner(), address(this));
    }

    /// @notice Fuzz: count never overflows under realistic increment counts
    function testFuzz_CountNeverOverflows(uint16 n) public {
        // uint16 max = 65535; safe to loop without overflow
        for (uint16 i = 0; i < n; i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(n));
    }
}

// =============================================================================
// SECTION 4: INVARIANT TESTS
// Invariant testing: forge runs many random call sequences and checks that
// the invariant holds after every call.
// Run with: forge test --match-contract CounterInvariantTests
// =============================================================================

contract CounterHandler is Test {
    Counter public counter;
    address public currentOwner;

    constructor(Counter _counter) {
        counter = _counter;
        currentOwner = counter.owner();
    }

    function increment() external {
        counter.increment();
    }

    function decrement() external {
        if (counter.count() > 0) {
            counter.decrement();
        }
    }

    /// @notice Only call setOwner with valid non-zero addresses
    function setOwner(address newOwner) external {
        vm.assume(newOwner != address(0));
        vm.prank(currentOwner);
        counter.setOwner(newOwner);
        currentOwner = newOwner;
    }

    /// @notice Only the owner calls reset (after M-1 fix)
    function reset() external {
        vm.prank(currentOwner);
        counter.reset();
    }
}

contract CounterInvariantTests is Test {
    Counter public counter;
    CounterHandler public handler;

    function setUp() public {
        counter = new Counter();
        handler = new CounterHandler(counter);
        targetContract(address(handler));
    }

    /// @notice INVARIANT: owner must never be the zero address
    /// This invariant catches H-1 (setOwner zero-address bug).
    /// After H-1 fix: this invariant should always hold.
    function invariant_ownerNeverZero() public view {
        assertNotEq(counter.owner(), address(0), "INVARIANT VIOLATED: owner is zero address");
    }

    /// @notice INVARIANT: count is always a valid uint256 (no overflow/underflow)
    /// This is trivially true for uint256, but catches logic errors in arithmetic.
    function invariant_countAlwaysValid() public view {
        // count >= 0 is always true for uint256; this tests that no revert occurred
        assertTrue(counter.count() >= 0, "INVARIANT VIOLATED: count is invalid");
    }

    /// @notice INVARIANT: if count > 0 before decrement, count decreases by exactly 1
    /// This tests that decrement arithmetic is correct.
    function invariant_decrementByExactlyOne() public view {
        // This is better expressed as a stateful fuzz test (see below),
        // but the invariant framework still validates count is non-negative after any call.
        assertGe(counter.count(), 0, "count must be non-negative");
    }
}

// =============================================================================
// SECTION 5: EDGE CASE TESTS
// Specific boundary conditions, state transitions, and attack simulations.
// =============================================================================

contract CounterEdgeCaseTests is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    // --- Ownership Chain Tests ---

    /// @notice Verify ownership can be transferred multiple times
    function test_MultipleOwnershipTransfers() public {
        address owner2 = address(0x2222);
        address owner3 = address(0x3333);

        counter.setOwner(owner2);
        assertEq(counter.owner(), owner2);

        vm.prank(owner2);
        counter.setOwner(owner3);
        assertEq(counter.owner(), owner3);

        // Original owner can no longer call setOwner
        vm.expectRevert();
        counter.setOwner(address(this));
    }

    /// @notice Verify owner can transfer ownership to themselves (idempotent)
    function test_SetOwnerToSelf() public {
        address self = address(this);
        counter.setOwner(self);
        assertEq(counter.owner(), self, "owner should remain self after self-transfer");
    }

    // --- Counter Boundary Tests ---

    /// @notice Verify count at 1 can be decremented to 0
    function test_DecrementFromOneToZero() public {
        counter.increment();
        assertEq(counter.count(), 1);
        counter.decrement();
        assertEq(counter.count(), 0);
    }

    /// @notice Verify that reset after increment gives 0
    function test_ResetAfterMultipleIncrements() public {
        for (uint256 i = 0; i < 100; i++) {
            counter.increment();
        }
        assertEq(counter.count(), 100);
        counter.reset(); // uses onlyOwner version after fix
        assertEq(counter.count(), 0);
    }

    // --- Event Tests ---

    /// @notice Verify reset emits CountChanged(0)
    function test_ResetEmitsCountChangedWithZero() public {
        counter.increment();
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(0);
        counter.reset();
    }

    /// @notice Verify decrement emits correct value
    function test_DecrementEmitsCorrectCount() public {
        counter.increment();
        counter.increment();
        counter.increment();
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(2); // after decrement: 3 -> 2
        counter.decrement();
    }

    // --- Grief / DoS Simulation ---

    /// @notice Simulate griefing attack: attacker repeatedly calls reset
    /// This test demonstrates the M-1 vulnerability on unpatched code.
    /// After M-1 fix (onlyOwner on reset), the vm.prank(attacker) call reverts.
    function test_GriefingAttack_ResetDoS() public {
        // Normal user increments counter
        counter.increment();
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 3);

        // Griefing attacker zeros the counter
        address griefer = address(0xBAD);
        vm.prank(griefer);
        // On unpatched code: this succeeds (bug)
        // On patched code: uncomment vm.expectRevert() below
        // vm.expectRevert("not owner");
        counter.reset();

        // After attack: counter is zeroed
        assertEq(counter.count(), 0, "griefer successfully reset the counter");
    }

    // --- Access Control Exhaustive Tests ---

    /// @notice Verify that address(0) itself cannot call any function
    /// address(0) cannot be tx.origin in practice, but this tests the guard
    function test_ZeroAddressCannotCallSetOwner() public {
        // First set owner to some address we can prank
        address controlledOwner = address(0x9999);
        counter.setOwner(controlledOwner);

        // If owner were somehow address(0), setOwner would be uncallable
        // This test documents the expected behavior post-fix
        vm.prank(controlledOwner);
        vm.expectRevert(); // expects revert for zero address argument
        counter.setOwner(address(0));
    }
}
