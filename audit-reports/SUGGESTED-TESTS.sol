// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

/**
 * @title SUGGESTED-TESTS.sol
 * @notice Comprehensive Foundry test suite for Counter.sol
 *         Covers all findings from FINAL-SECURITY-REPORT.md
 *
 * Tests included:
 *   - Vulnerability regression tests (F-01 through F-05)
 *   - Fuzz tests for critical functions
 *   - Invariant tests for ownership and count
 *   - Edge case and boundary tests
 *   - Access control matrix tests
 *
 * Usage: Copy to test/ directory and run with `forge test -vvv`
 *        For fuzz: `forge test --fuzz-runs 10000`
 *        For invariant: `forge test --match-test invariant`
 */

import "forge-std/Test.sol";
import "../src/Counter.sol";

// ============================================================
//  UNIT TESTS — Regression for all report findings
// ============================================================

contract CounterSecurityTest is Test {
    Counter public counter;
    address public owner;
    address public attacker;
    address public alice;

    function setUp() public {
        owner = address(this);
        attacker = makeAddr("attacker");
        alice = makeAddr("alice");
        counter = new Counter();
    }

    // -------------------------------------------------------
    // F-01: Unrestricted reset() — REGRESSION TEST
    // This test FAILS on the unfixed contract (demonstrating the bug)
    // and PASSES after applying RECOMMENDED-FIXES.md F-01 patch
    // -------------------------------------------------------

    /// @notice Demonstrates F-01: any address can reset the counter
    /// @dev Remove this test after applying the fix; replace with
    ///      test_ResetRevertsForNonOwner below
    function test_F01_ResetUnrestricted_VULNERABILITY() public {
        // Setup: owner increments counter
        counter.increment();
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 3, "count should be 3 before attack");

        // Attack: attacker resets the counter with no authorization
        vm.prank(attacker);
        counter.reset(); // BUG: this succeeds — it should revert

        assertEq(counter.count(), 0, "attacker was able to reset counter");
        // If we reach here, the vulnerability is confirmed
    }

    /// @notice Post-fix: reset() should revert for non-owners
    function test_F01_Fixed_ResetRevertsForNonOwner() public {
        counter.increment();
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.reset();
        assertEq(counter.count(), 1, "count unchanged after failed reset");
    }

    // -------------------------------------------------------
    // F-02: setOwner(address(0)) ownership lockout — REGRESSION TEST
    // -------------------------------------------------------

    /// @notice Demonstrates F-02: setOwner(address(0)) permanently locks contract
    /// @dev Remove this test after applying the fix
    function test_F02_SetOwnerZeroAddress_VULNERABILITY() public {
        // Owner accidentally sets owner to address(0)
        counter.setOwner(address(0));
        assertEq(counter.owner(), address(0), "owner set to zero address");

        // Now ALL owner operations are permanently blocked
        // Even the owner cannot fix this — msg.sender can never be address(0)
        vm.expectRevert("not owner");
        counter.setOwner(address(this)); // Cannot recover ownership
    }

    /// @notice Post-fix: setOwner(address(0)) must revert
    function test_F02_Fixed_SetOwnerZeroAddressReverts() public {
        vm.expectRevert("new owner is zero address");
        counter.setOwner(address(0));
        // Ownership unchanged
        assertEq(counter.owner(), address(this));
    }

    /// @notice setOwner to valid address still works after fix
    function test_F02_Fixed_SetOwnerToValidAddress() public {
        counter.setOwner(alice);
        assertEq(counter.owner(), alice);
    }

    // -------------------------------------------------------
    // F-03: Unrestricted decrement() griefing — REGRESSION TEST
    // -------------------------------------------------------

    /// @notice Demonstrates F-03: attacker can decrement without authorization
    function test_F03_DecrementUnrestricted_VULNERABILITY() public {
        counter.increment(); // count = 1
        vm.prank(attacker);
        counter.decrement(); // BUG: attacker can decrement
        assertEq(counter.count(), 0, "attacker decremented owner's counter");
    }

    /// @notice Post-fix: decrement() should revert for non-owners
    function test_F03_Fixed_DecrementRevertsForNonOwner() public {
        counter.increment();
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.decrement();
        assertEq(counter.count(), 1, "count unchanged after failed decrement");
    }

    // -------------------------------------------------------
    // F-05: Decrement at count=0 reverts (boundary test)
    // -------------------------------------------------------

    /// @notice Decrement at count=0 should revert (arithmetic underflow)
    function test_F05_DecrementAtZeroReverts() public {
        assertEq(counter.count(), 0);
        vm.expectRevert(); // Panic(0x11) on unfixed contract
        counter.decrement();
    }

    /// @notice Post-fix: decrement at count=0 gives descriptive error
    function test_F05_Fixed_DecrementAtZeroRevertsWithMessage() public {
        assertEq(counter.count(), 0);
        vm.expectRevert("count is zero");
        counter.decrement();
    }

    // -------------------------------------------------------
    // Access Control Matrix — comprehensive coverage
    // -------------------------------------------------------

    /// @notice Only owner can call setOwner
    function test_AC_SetOwnerOnlyOwner() public {
        vm.prank(attacker);
        vm.expectRevert("not owner");
        counter.setOwner(attacker);
    }

    /// @notice Owner can successfully transfer ownership
    function test_AC_OwnerCanTransferOwnership() public {
        counter.setOwner(alice);
        assertEq(counter.owner(), alice);
    }

    /// @notice New owner can use owner privileges after transfer
    function test_AC_NewOwnerHasPrivileges() public {
        counter.setOwner(alice);
        vm.prank(alice);
        counter.setOwner(attacker); // alice is now owner, can transfer again
        assertEq(counter.owner(), attacker);
    }

    /// @notice Previous owner loses privileges after transfer
    function test_AC_PreviousOwnerLosesPrivileges() public {
        address originalOwner = address(this);
        counter.setOwner(alice);
        vm.prank(originalOwner);
        vm.expectRevert("not owner");
        counter.setOwner(originalOwner); // old owner can no longer call setOwner
    }

    // -------------------------------------------------------
    // Event emission tests
    // -------------------------------------------------------

    /// @notice Increment emits CountChanged with correct value
    function test_Event_IncrementEmitsCountChanged() public {
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(1);
        counter.increment();
    }

    /// @notice Decrement emits CountChanged with correct value
    function test_Event_DecrementEmitsCountChanged() public {
        counter.increment(); // count = 1
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(0);
        counter.decrement();
    }

    /// @notice Reset emits CountChanged(0)
    function test_Event_ResetEmitsCountChanged() public {
        counter.increment();
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(0);
        counter.reset();
    }

    /// @notice SetOwner emits OwnerChanged with new owner address
    function test_Event_SetOwnerEmitsOwnerChanged() public {
        vm.expectEmit(true, false, false, true); // indexed first param
        emit Counter.OwnerChanged(alice);
        counter.setOwner(alice);
    }

    // -------------------------------------------------------
    // Constructor tests
    // -------------------------------------------------------

    /// @notice Constructor sets owner to deployer
    function test_Constructor_OwnerIsDeployer() public view {
        assertEq(counter.owner(), address(this));
    }

    /// @notice Constructor sets count to 0
    function test_Constructor_InitialCountIsZero() public view {
        assertEq(counter.count(), 0);
    }

    /// @notice Deployer can immediately call owner functions
    function test_Constructor_DeployerCanUseOwnerFunctions() public {
        counter.setOwner(alice); // should not revert
        assertEq(counter.owner(), alice);
    }
}

// ============================================================
//  FUZZ TESTS — property-based testing for critical functions
// ============================================================

contract CounterFuzzTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice Fuzz: count after n increments equals n
    /// @param n Number of increments (bounded to prevent gas exhaustion)
    function testFuzz_IncrementNTimes(uint8 n) public {
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        assertEq(counter.count(), uint256(n));
    }

    /// @notice Fuzz: increment then decrement n times returns to original
    /// @param n Number of increment/decrement cycles
    function testFuzz_IncrementThenDecrement(uint8 n) public {
        vm.assume(n > 0);
        uint256 initial = counter.count();
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.decrement();
        }
        assertEq(counter.count(), initial, "count should return to initial after balanced inc/dec");
    }

    /// @notice Fuzz: count is always non-negative (trivially true for uint256)
    function testFuzz_CountAlwaysNonNegative(uint8 incrementCount, uint8 decrementCount) public {
        vm.assume(decrementCount <= incrementCount); // ensure no underflow
        for (uint256 i = 0; i < uint256(incrementCount); i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < uint256(decrementCount); i++) {
            counter.decrement();
        }
        // uint256 is always >= 0 by definition, but this documents the invariant
        assertGe(counter.count(), 0);
    }

    /// @notice Fuzz: decrement reverts when count is 0
    function testFuzz_DecrementRevertsAtZero(uint8 incrementCount) public {
        for (uint256 i = 0; i < uint256(incrementCount); i++) {
            counter.increment();
        }
        // decrement back to 0
        for (uint256 i = 0; i < uint256(incrementCount); i++) {
            counter.decrement();
        }
        assertEq(counter.count(), 0);
        // one more decrement should revert
        vm.expectRevert();
        counter.decrement();
    }

    /// @notice Fuzz: non-owner cannot call setOwner (any address)
    function testFuzz_NonOwnerCannotSetOwner(address caller, address newOwner) public {
        vm.assume(caller != address(this)); // caller is not the current owner
        vm.prank(caller);
        vm.expectRevert("not owner");
        counter.setOwner(newOwner);
    }

    /// @notice Fuzz: reset always produces count=0
    function testFuzz_ResetAlwaysProducesZero(uint8 n) public {
        for (uint256 i = 0; i < uint256(n); i++) {
            counter.increment();
        }
        counter.reset();
        assertEq(counter.count(), 0, "reset must always produce count=0");
    }

    /// @notice Fuzz: after setOwner(validAddress), new address is owner
    function testFuzz_SetOwnerUpdatesOwner(address newOwner) public {
        vm.assume(newOwner != address(0));
        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @notice Fuzz: setOwner(address(0)) must revert (post-fix only)
    function testFuzz_SetOwnerZeroAddressAlwaysReverts(address caller) public {
        vm.assume(caller == address(this)); // must be owner to reach zero-check
        // This test documents that address(0) must always be rejected
        // On unfixed contract: vm.expectRevert will FAIL (call succeeds — that's the bug)
        // On fixed contract: vm.expectRevert will PASS
        vm.expectRevert("new owner is zero address");
        counter.setOwner(address(0));
    }
}

// ============================================================
//  INVARIANT TESTS — state invariants that must always hold
// ============================================================

contract CounterInvariantTest is Test {
    Counter public counter;
    CounterHandler public handler;

    function setUp() public {
        counter = new Counter();
        handler = new CounterHandler(counter);
        // Expose only handler functions to the fuzzer
        targetContract(address(handler));
    }

    /// @notice INVARIANT: owner is never address(0)
    /// @dev This invariant catches F-02: setOwner(address(0)) permanent lockout
    ///      On unfixed contract: FAILS when handler calls setOwner(address(0))
    ///      On fixed contract: PASSES
    function invariant_ownerNeverZero() public view {
        assertNotEq(counter.owner(), address(0), "INVARIANT BROKEN: owner is address(0)");
    }

    /// @notice INVARIANT: count is always a valid uint256 (never "negative")
    /// @dev Trivially true for uint256, but documents the non-negativity requirement
    function invariant_countNonNegative() public view {
        assertGe(counter.count(), 0, "INVARIANT BROKEN: count is negative");
    }

    /// @notice INVARIANT: owner variable is always a valid address
    function invariant_ownerIsValidAddress() public view {
        assertTrue(counter.owner() != address(0), "owner must never be zero address");
    }

    /// @notice INVARIANT: after any sequence of operations, count reflects net increments
    function invariant_countMatchesHandlerTracking() public view {
        assertEq(counter.count(), handler.expectedCount(), "count diverged from tracked value");
    }
}

/// @notice Handler contract for invariant tests — wraps Counter calls and tracks state
contract CounterHandler is Test {
    Counter public counter;
    uint256 public expectedCount;
    address[] public owners;

    constructor(Counter _counter) {
        counter = _counter;
        owners.push(address(this));
    }

    /// @notice Fuzzer calls this to increment
    function increment() external {
        counter.increment();
        expectedCount++;
    }

    /// @notice Fuzzer calls this to decrement (only if count > 0)
    function decrement() external {
        if (counter.count() > 0) {
            counter.decrement();
            expectedCount--;
        }
    }

    /// @notice Fuzzer calls this to reset
    function reset() external {
        counter.reset();
        expectedCount = 0;
    }

    /// @notice Fuzzer calls this with various addresses — should never succeed with address(0)
    function setOwner(address newOwner) external {
        if (newOwner == address(0)) {
            // On unfixed contract: this succeeds (demonstrates invariant_ownerNeverZero failure)
            // On fixed contract: this reverts (invariant holds)
            try counter.setOwner(newOwner) {
                // If we get here on unfixed contract, the invariant will catch it
            } catch {
                // Expected on fixed contract
            }
        } else {
            counter.setOwner(newOwner);
        }
    }
}

// ============================================================
//  GRIEFING SCENARIO TESTS — demonstrate attack vectors
// ============================================================

contract CounterGriefingTest is Test {
    Counter public counter;
    address public griefingAttacker;

    function setUp() public {
        counter = new Counter();
        griefingAttacker = makeAddr("griefingAttacker");
    }

    /// @notice Demonstrates the reset() griefing attack (F-01)
    /// An attacker can persistently prevent count accumulation
    function test_Griefing_ResetFrontRun() public {
        // Owner increments
        counter.increment(); // count = 1

        // Attacker immediately resets (simulating front-run or back-run)
        vm.prank(griefingAttacker);
        counter.reset(); // count = 0 (griefing succeeds on unfixed contract)

        // Owner increments again
        counter.increment(); // count = 1

        // Attacker resets again
        vm.prank(griefingAttacker);
        counter.reset(); // count = 0 again

        // The attacker has successfully kept count at 0 indefinitely
        assertEq(counter.count(), 0, "griefing via reset succeeded");
    }

    /// @notice Demonstrates the decrement griefing attack (F-03)
    function test_Griefing_DecrementFrontRun() public {
        counter.increment(); // count = 1
        counter.increment(); // count = 2

        // Attacker decrements without authorization
        vm.prank(griefingAttacker);
        counter.decrement(); // count = 1 (griefing succeeds on unfixed contract)

        vm.prank(griefingAttacker);
        counter.decrement(); // count = 0

        assertEq(counter.count(), 0, "griefing via decrement succeeded");
    }

    /// @notice Demonstrates ownership lockout attack (F-02)
    function test_Griefing_OwnershipLockout() public {
        // Owner accidentally (or maliciously) calls setOwner(address(0))
        counter.setOwner(address(0)); // succeeds on unfixed contract

        // Now owner is locked out permanently
        address currentOwner = counter.owner();
        assertEq(currentOwner, address(0), "owner is now address(0)");

        // No address can ever become owner again (msg.sender != address(0) on live EVM)
        vm.expectRevert("not owner");
        counter.setOwner(address(this)); // even this address can no longer call setOwner
    }
}
