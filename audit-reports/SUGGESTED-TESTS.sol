// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// ============================================================================
// SUGGESTED TESTS for repo / Counter.sol
//
// This file contains Foundry test cases covering:
// 1. Vulnerability-specific regression tests for all findings (H-01..M-02)
// 2. Fuzz tests for critical arithmetic functions
// 3. Invariant tests for ownership and counter state integrity
//
// To run these tests (after applying the recommended fixes):
//   forge test --match-path test/CounterSecurity.t.sol -vvv
//   forge test --match-path test/CounterInvariant.t.sol -vvv
//
// NOTE: Some tests (e.g. access control tests) assume the FIXED version of
// Counter.sol has been applied. Tests marked [BEFORE FIX] verify the
// vulnerability exists in the original code. Tests marked [AFTER FIX]
// verify the fix is correctly implemented.
// ============================================================================

import "forge-std/Test.sol";

// ============================================================================
// Import the contract under test.
// Adjust the path to match your project structure.
// ============================================================================
// import "../src/Counter.sol"; // original (vulnerable)
// import "../src/CounterFixed.sol"; // fixed version

// ============================================================================
// SECTION 1: UNIT TESTS FOR VULNERABILITY FINDINGS
// ============================================================================

contract CounterVulnerabilityTests is Test {
    // Placeholder — replace with the actual Counter import path
    // Counter public counter;
    address public owner;
    address public attacker;

    function setUp() public {
        owner = address(this);
        attacker = address(0xBAD);
        // counter = new Counter();
    }

    // --------------------------------------------------------------------------
    // H-01: Unrestricted reset() [BEFORE FIX — verifies vulnerability exists]
    // --------------------------------------------------------------------------

    /// @dev H-01: Any caller can reset the counter (vulnerability verification)
    /// This test PASSES on the vulnerable contract, FAILS after the fix.
    function test_H01_AnyCallerCanReset_VulnerableVersion() public {
        // counter.increment();
        // counter.increment();
        // assertEq(counter.count(), 2);

        // vm.prank(attacker);
        // counter.reset(); // Should NOT be possible in fixed version

        // assertEq(counter.count(), 0); // Count destroyed by attacker
        vm.skip(true); // Remove this line and uncomment above after importing Counter
    }

    /// @dev H-01: reset() should revert for non-owner [AFTER FIX]
    function test_H01_ResetRevertsForNonOwner_FixedVersion() public {
        // counter.increment();
        // counter.increment();
        // assertEq(counter.count(), 2);

        // vm.prank(attacker);
        // vm.expectRevert("Counter: not owner");
        // counter.reset();

        // assertEq(counter.count(), 2); // Counter state preserved
        vm.skip(true);
    }

    // --------------------------------------------------------------------------
    // H-02: Unrestricted increment() [BEFORE FIX — verifies vulnerability]
    // --------------------------------------------------------------------------

    /// @dev H-02: Any caller can increment [BEFORE FIX]
    function test_H02_AnyCallerCanIncrement_VulnerableVersion() public {
        // vm.prank(attacker);
        // counter.increment(); // Should NOT be possible in fixed version
        // assertEq(counter.count(), 1); // Attacker inflated counter
        vm.skip(true);
    }

    /// @dev H-02: increment() should revert for non-owner [AFTER FIX]
    function test_H02_IncrementRevertsForNonOwner_FixedVersion() public {
        // vm.prank(attacker);
        // vm.expectRevert("Counter: not owner");
        // counter.increment();
        // assertEq(counter.count(), 0); // Counter unchanged
        vm.skip(true);
    }

    // --------------------------------------------------------------------------
    // H-03: Unrestricted decrement() [BEFORE FIX — verifies vulnerability]
    // --------------------------------------------------------------------------

    /// @dev H-03: Any caller can decrement [BEFORE FIX]
    function test_H03_AnyCallerCanDecrement_VulnerableVersion() public {
        // counter.increment(); // owner sets count to 1
        // assertEq(counter.count(), 1);

        // vm.prank(attacker);
        // counter.decrement(); // Attacker deflates counter
        // assertEq(counter.count(), 0);
        vm.skip(true);
    }

    /// @dev H-03: decrement() should revert for non-owner [AFTER FIX]
    function test_H03_DecrementRevertsForNonOwner_FixedVersion() public {
        // counter.increment();
        // vm.prank(attacker);
        // vm.expectRevert("Counter: not owner");
        // counter.decrement();
        // assertEq(counter.count(), 1); // Counter unchanged
        vm.skip(true);
    }

    // --------------------------------------------------------------------------
    // M-01: decrement() Panic when count == 0 [BEFORE FIX]
    // --------------------------------------------------------------------------

    /// @dev M-01: decrement() on count=0 triggers Panic(0x11) [BEFORE FIX]
    /// This verifies the opaque panic error exists in the original code.
    function test_M01_DecrementPanicsWhenCountIsZero_VulnerableVersion() public {
        // assertEq(counter.count(), 0);
        // vm.expectRevert(); // Generic revert — Panic(0x11)
        // counter.decrement();
        vm.skip(true);
    }

    /// @dev M-01: decrement() emits clear error when count=0 [AFTER FIX]
    function test_M01_DecrementClearErrorWhenCountIsZero_FixedVersion() public {
        // assertEq(counter.count(), 0);
        // vm.expectRevert("Counter: count is zero");
        // counter.decrement();
        vm.skip(true);
    }

    /// @dev M-01: decrement() DoS via reset() then decrement() [ATTACK SCENARIO]
    function test_M01_DecrementDoSViaReset_AttackScenario() public {
        // counter.increment();
        // counter.increment();
        // counter.increment();
        // assertEq(counter.count(), 3);

        // In vulnerable version: attacker can reset and DoS decrement
        // vm.prank(attacker);
        // counter.reset(); // Needs H-01 fix to prevent this

        // After reset by attacker:
        // vm.expectRevert();
        // counter.decrement(); // Panic when count=0
        vm.skip(true);
    }

    // --------------------------------------------------------------------------
    // M-02: setOwner(address(0)) bricking [BEFORE FIX]
    // --------------------------------------------------------------------------

    /// @dev M-02: setOwner(address(0)) permanently bricks the contract [BEFORE FIX]
    function test_M02_SetOwnerToZeroAddressBricksContract_VulnerableVersion() public {
        // counter.setOwner(address(0)); // No revert in vulnerable version
        // assertEq(counter.owner(), address(0));

        // Now no one can call setOwner again
        // vm.expectRevert("not owner"); // Even original owner can't reclaim
        // counter.setOwner(address(this));
        vm.skip(true);
    }

    /// @dev M-02: setOwner(address(0)) reverts with clear error [AFTER FIX]
    function test_M02_SetOwnerToZeroAddressReverts_FixedVersion() public {
        // vm.expectRevert("Counter: zero address");
        // counter.setOwner(address(0));
        // assertEq(counter.owner(), address(this)); // Owner unchanged
        vm.skip(true);
    }

    /// @dev M-02: Two-step ownership transfer — happy path [AFTER FIX with proposeOwner]
    function test_M02_TwoStepOwnershipTransfer_HappyPath() public {
        // address newOwner = address(0x1234);
        // counter.proposeOwner(newOwner);
        // assertEq(counter.pendingOwner(), newOwner);
        // assertEq(counter.owner(), address(this)); // Not transferred yet

        // vm.prank(newOwner);
        // counter.acceptOwnership();
        // assertEq(counter.owner(), newOwner);
        // assertEq(counter.pendingOwner(), address(0));
        vm.skip(true);
    }

    /// @dev M-02: acceptOwnership() reverts if caller is not pendingOwner
    function test_M02_AcceptOwnership_RevertsIfNotPendingOwner() public {
        // address newOwner = address(0x1234);
        // counter.proposeOwner(newOwner);

        // vm.prank(attacker);
        // vm.expectRevert("Counter: not pending owner");
        // counter.acceptOwnership();

        // assertEq(counter.owner(), address(this)); // Owner unchanged
        vm.skip(true);
    }
}

// ============================================================================
// SECTION 2: FUZZ TESTS FOR ARITHMETIC
// ============================================================================

contract CounterFuzzTests is Test {
    // Counter public counter;

    function setUp() public {
        // counter = new Counter();
    }

    /// @dev Fuzz: increment() never overflows for reasonable input counts
    /// @param incrementCount Number of times to call increment (bounded to prevent gas OOG)
    function testFuzz_IncrementNeverSilentlyOverflows(uint8 incrementCount) public {
        // Bound input to prevent gas OOG on large counts
        // uint256 startCount = counter.count();
        // for (uint256 i = 0; i < incrementCount; i++) {
        //     counter.increment();
        // }
        // assertEq(counter.count(), startCount + incrementCount);
        vm.skip(true);
    }

    /// @dev Fuzz: decrement() never underflows — count stays >= 0
    /// @param seed Fuzz seed; used to derive sequence of inc/dec operations
    function testFuzz_DecrementNeverUnderflows(uint256 seed) public {
        // Derive a random sequence: some increments, then decrements
        // uint256 incrementsFirst = (seed % 100) + 1; // 1-100 increments
        // for (uint256 i = 0; i < incrementsFirst; i++) {
        //     counter.increment();
        // }

        // Now decrement same number — count should return to 0
        // for (uint256 i = 0; i < incrementsFirst; i++) {
        //     counter.decrement();
        // }
        // assertEq(counter.count(), 0);

        // One more decrement must revert (not silently underflow)
        // vm.expectRevert("Counter: count is zero");
        // counter.decrement();
        vm.skip(true);
    }

    /// @dev Fuzz: count after N increments and M decrements equals N-M (when N >= M)
    /// @param n Number of increments (0-50)
    /// @param m Number of decrements (0-n)
    function testFuzz_CountArithmetic(uint8 n, uint8 m) public {
        // vm.assume(m <= n); // m <= n to prevent underflow
        // vm.assume(n <= 50); // bound to avoid OOG

        // for (uint256 i = 0; i < n; i++) counter.increment();
        // for (uint256 i = 0; i < m; i++) counter.decrement();
        // assertEq(counter.count(), uint256(n) - uint256(m));
        vm.skip(true);
    }

    /// @dev Fuzz: setOwner with valid address always succeeds
    /// @param newOwner The proposed new owner
    function testFuzz_SetOwnerWithValidAddress(address newOwner) public {
        // vm.assume(newOwner != address(0));
        // counter.setOwner(newOwner);
        // assertEq(counter.owner(), newOwner);
        vm.skip(true);
    }

    /// @dev Fuzz: setOwner with zero address always reverts [AFTER FIX]
    function testFuzz_SetOwnerWithZeroAddressAlwaysReverts(bytes32) public {
        // vm.expectRevert("Counter: zero address");
        // counter.setOwner(address(0));
        vm.skip(true);
    }
}

// ============================================================================
// SECTION 3: INVARIANT TESTS
// ============================================================================

/// @dev Handler contract for invariant testing
/// Wraps Counter functions to be called by Foundry's invariant fuzzer
contract CounterHandler is Test {
    // Counter public counter;
    address public owner;

    constructor(/*Counter _counter*/) {
        // counter = _counter;
        owner = address(this);
    }

    /// @dev Authorized increment
    function increment() external {
        // vm.prank(owner);
        // counter.increment();
    }

    /// @dev Authorized decrement (only if count > 0)
    function decrement() external {
        // if (counter.count() > 0) {
        //     vm.prank(owner);
        //     counter.decrement();
        // }
    }

    /// @dev Authorized reset
    function reset() external {
        // vm.prank(owner);
        // counter.reset();
    }

    /// @dev Attempt unauthorized reset — should always revert
    function unauthorizedReset(address caller) external {
        // vm.assume(caller != owner);
        // vm.prank(caller);
        // try counter.reset() {
        //     revert("unauthorized reset succeeded — invariant broken");
        // } catch {}
    }
}

contract CounterInvariantTests is Test {
    // Counter public counter;
    // CounterHandler public handler;

    function setUp() public {
        // counter = new Counter();
        // handler = new CounterHandler(counter);
        // targetContract(address(handler));
    }

    /// @dev Invariant 1: count is always >= 0 (guaranteed by uint256, but explicit check)
    function invariant_CountNeverNegative() public {
        // assertGe(counter.count(), 0);
        vm.skip(true);
    }

    /// @dev Invariant 2: owner is never the zero address [AFTER FIX]
    function invariant_OwnerNeverZeroAddress() public {
        // assertNotEq(counter.owner(), address(0));
        vm.skip(true);
    }

    /// @dev Invariant 3: owner address only changes via setOwner/acceptOwnership
    /// (tracked indirectly by the handler only calling owner-authorized operations)
    function invariant_OnlyOwnerCanChangeOwner() public {
        // The handler enforces ownership — any change via unauthorized path breaks this
        // assertEq(counter.owner(), handler.owner()); // Assuming handler is initial owner
        vm.skip(true);
    }
}

// ============================================================================
// SECTION 4: COMPLETE STANDALONE TEST CONTRACT
// (Copy this and update the import path for immediate use)
// ============================================================================

/*
// Save as test/CounterSecurityTest.t.sol and update the import:

// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import "forge-std/Test.sol";
import "../src/Counter.sol"; // <-- Update to CounterFixed.sol after applying fixes

contract CounterSecurityTest is Test {
    Counter public counter;
    address public attacker = address(0xBAD);

    function setUp() public {
        counter = new Counter();
    }

    // ---- Access Control Tests ----

    function test_IncrementRevertsForNonOwner() public {
        vm.prank(attacker);
        vm.expectRevert("Counter: not owner");
        counter.increment();
    }

    function test_DecrementRevertsForNonOwner() public {
        counter.increment(); // owner increments first
        vm.prank(attacker);
        vm.expectRevert("Counter: not owner");
        counter.decrement();
    }

    function test_ResetRevertsForNonOwner() public {
        counter.increment();
        vm.prank(attacker);
        vm.expectRevert("Counter: not owner");
        counter.reset();
    }

    // ---- Arithmetic Edge Case Tests ----

    function test_DecrementRevertsWhenCountIsZero() public {
        assertEq(counter.count(), 0);
        vm.expectRevert("Counter: count is zero");
        counter.decrement();
    }

    function test_DecrementDoesNotUnderflow() public {
        counter.increment();
        counter.decrement();
        assertEq(counter.count(), 0);
        // One more should revert cleanly, not wrap
        vm.expectRevert("Counter: count is zero");
        counter.decrement();
    }

    // ---- Ownership Tests ----

    function test_SetOwnerToZeroAddressReverts() public {
        vm.expectRevert("Counter: zero address");
        counter.setOwner(address(0));
        assertEq(counter.owner(), address(this));
    }

    function test_SetOwnerTransfersCorrectly() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    function test_PreviousOwnerCannotActAfterTransfer() public {
        address newOwner = address(0x1234);
        counter.setOwner(newOwner);

        // Original owner (this test contract) is no longer owner
        vm.expectRevert("Counter: not owner");
        counter.increment();
    }

    // ---- Fuzz Tests ----

    function testFuzz_IncrementNTimes(uint8 n) public {
        vm.assume(n > 0 && n <= 100);
        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(n));
    }

    function testFuzz_IncrementThenDecrementIsNeutral(uint8 n) public {
        vm.assume(n > 0 && n <= 50);
        for (uint256 i = 0; i < n; i++) counter.increment();
        for (uint256 i = 0; i < n; i++) counter.decrement();
        assertEq(counter.count(), 0);
    }

    function testFuzz_SetOwnerNonZeroAlwaysSucceeds(address newOwner) public {
        vm.assume(newOwner != address(0));
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    function testFuzz_NonOwnerCannotReset(address caller) public {
        vm.assume(caller != address(this));
        counter.increment();
        vm.prank(caller);
        vm.expectRevert("Counter: not owner");
        counter.reset();
        assertEq(counter.count(), 1); // State preserved
    }

    // ---- Invariant: owner never zero ----
    // (Run with `forge test --match-test invariant_`)

    function invariant_OwnerNeverZero() public view {
        assertNotEq(counter.owner(), address(0));
    }
}
*/
