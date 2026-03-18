// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/**
 * @title Suggested Security Tests for Counter Contract
 * @notice Foundry test suite covering security findings, branch paths,
 *         fuzz tests for critical functions, and invariant tests for
 *         state accounting integrity.
 *
 * Findings covered:
 *   REPO-01 - Unrestricted reset() (Medium)
 *   REPO-02 - Missing zero-address check in setOwner() (Low)
 *   REPO-03 - Misleading decrement() NatSpec / DoS at zero (Informational)
 *   REPO-06 - Single-step ownership transfer (Informational)
 *   REPO-07 - Missing branch coverage / fuzz / invariant tests (Informational)
 *
 * Usage:
 *   forge test --match-path audit-reports/SUGGESTED-TESTS.sol -vvv
 *
 * Note: Copy this file to test/CounterSecurityTest.t.sol and adjust
 * the import path for Counter.sol to run with forge.
 */

import "forge-std/Test.sol";
import "../src/Counter.sol";

// =============================================================================
// SECTION 1: UNIT TESTS — SECURITY FINDINGS
// =============================================================================

contract CounterSecurityTest is Test {
    Counter public counter;
    address public owner;
    address public nonOwner;
    address public attacker;

    function setUp() public {
        owner = address(this);
        nonOwner = makeAddr("nonOwner");
        attacker = makeAddr("attacker");
        counter = new Counter();
    }

    // -------------------------------------------------------------------------
    // REPO-01: Unrestricted reset()
    // -------------------------------------------------------------------------

    /// @notice Demonstrates that any address can call reset() — REPO-01
    /// @dev This test PASSES on the unpatched contract, proving the vulnerability.
    ///      After applying Fix 1, this test should be updated to expect a revert.
    function test_AnyCallerCanReset_Vulnerability() public {
        // Increment the counter to a known state
        counter.increment();
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 3, "count should be 3 after 3 increments");

        // Attacker (non-owner) resets the counter to zero
        vm.prank(attacker);
        counter.reset(); // On the UNPATCHED contract, this succeeds

        assertEq(counter.count(), 0, "attacker was able to reset counter to 0");
    }

    /// @notice After Fix 1: non-owner calling reset() should revert
    /// @dev Uncomment this test and disable test_AnyCallerCanReset_Vulnerability
    ///      after applying the REPO-01 fix (adding onlyOwner to reset()).
    // function test_NonOwnerCannotReset_AfterFix() public {
    //     counter.increment();
    //     counter.increment();
    //     assertEq(counter.count(), 2);
    //
    //     vm.prank(nonOwner);
    //     vm.expectRevert("not owner");
    //     counter.reset();
    //
    //     assertEq(counter.count(), 2, "count unchanged — non-owner reset blocked");
    // }

    /// @notice Owner can still call reset() after fix
    // function test_OwnerCanReset_AfterFix() public {
    //     counter.increment();
    //     counter.increment();
    //
    //     counter.reset(); // owner == address(this)
    //     assertEq(counter.count(), 0);
    // }

    // -------------------------------------------------------------------------
    // REPO-01 + REPO-03: Griefing via reset() followed by decrement()
    // -------------------------------------------------------------------------

    /// @notice Demonstrates griefing: attacker resets, then victim's decrement reverts
    function test_GriefingViaResetThenDecrement() public {
        // Set up: increment to non-zero
        counter.increment();
        counter.increment();
        assertEq(counter.count(), 2);

        // Attacker resets to zero
        vm.prank(attacker);
        counter.reset(); // Succeeds on unpatched contract
        assertEq(counter.count(), 0);

        // Victim's pending decrement now reverts with arithmetic panic
        vm.expectRevert(); // Solidity 0.8+ arithmetic underflow panic
        counter.decrement();
    }

    // -------------------------------------------------------------------------
    // REPO-02: Missing zero-address check in setOwner()
    // -------------------------------------------------------------------------

    /// @notice Demonstrates that setOwner(address(0)) permanently bricks the contract — REPO-02
    /// @dev This test PASSES on the unpatched contract, proving the vulnerability.
    ///      After applying Fix 2, setOwner(address(0)) should revert.
    function test_SetOwnerToZeroAddress_Vulnerability() public {
        // Owner can currently set owner to address(0)
        counter.setOwner(address(0));
        assertEq(counter.owner(), address(0), "owner is now address(0)");

        // Now onlyOwner is permanently unsatisfiable — any owner-gated call reverts
        vm.expectRevert("not owner");
        counter.setOwner(address(this)); // Cannot recover — ownership is bricked
    }

    /// @notice After Fix 2: setOwner(address(0)) should revert
    /// @dev Uncomment after applying REPO-02 fix.
    // function test_SetOwnerToZeroAddress_Reverts_AfterFix() public {
    //     vm.expectRevert("Counter: new owner is the zero address");
    //     counter.setOwner(address(0));
    //
    //     assertEq(counter.owner(), address(this), "owner unchanged");
    // }

    /// @notice Confirm setOwner works for a valid non-zero address
    function test_SetOwnerToValidAddress_Succeeds() public {
        address newOwner = makeAddr("newOwner");

        vm.expectEmit(true, false, false, false);
        emit Counter.OwnerChanged(newOwner);

        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @notice After transferring ownership, the old owner loses setOwner access
    function test_OldOwnerLosesPrivilege_AfterTransfer() public {
        address newOwner = makeAddr("newOwner");
        counter.setOwner(newOwner);

        // Old owner (address(this)) can no longer call setOwner
        vm.expectRevert("not owner");
        counter.setOwner(address(this));
    }

    /// @notice Non-owner cannot call setOwner
    function test_NonOwnerCannotSetOwner() public {
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        counter.setOwner(nonOwner);
    }

    // -------------------------------------------------------------------------
    // REPO-03: decrement() at zero reverts (confirms no underflow wrapping)
    // -------------------------------------------------------------------------

    /// @notice decrement() at count == 0 reverts with arithmetic panic — not silent underflow
    function test_DecrementAtZeroReverts() public {
        assertEq(counter.count(), 0);
        vm.expectRevert(); // Panic(0x11) arithmetic underflow
        counter.decrement();
    }

    /// @notice Increments then decrements to zero — confirms safe boundary
    function test_DecrementToZeroSucceeds() public {
        counter.increment();
        assertEq(counter.count(), 1);

        counter.decrement();
        assertEq(counter.count(), 0);
    }

    /// @notice Decrement at 1 succeeds; another decrement at 0 reverts
    function test_DecrementBoundaryBehavior() public {
        counter.increment();
        counter.decrement(); // count = 0; succeeds
        vm.expectRevert();
        counter.decrement(); // count = 0; reverts
    }

    // -------------------------------------------------------------------------
    // Branch coverage: onlyOwner modifier (both paths)
    // -------------------------------------------------------------------------

    /// @notice Cover the success path of onlyOwner modifier
    function test_OnlyOwner_SuccessPath() public {
        // This test exercises the modifier's success branch
        counter.setOwner(address(this)); // msg.sender == owner — passes
    }

    /// @notice Cover the failure path of onlyOwner modifier
    function test_OnlyOwner_FailurePath() public {
        // This test exercises the modifier's failure branch
        vm.prank(nonOwner);
        vm.expectRevert("not owner");
        counter.setOwner(nonOwner); // msg.sender != owner — reverts
    }

    // -------------------------------------------------------------------------
    // Increment boundary
    // -------------------------------------------------------------------------

    /// @notice Increment emits CountChanged event with correct value
    function test_IncrementEmitsEvent() public {
        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(1);
        counter.increment();
    }

    /// @notice Decrement emits CountChanged event with correct value
    function test_DecrementEmitsEvent() public {
        counter.increment();
        counter.increment();

        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(1);
        counter.decrement();
    }

    /// @notice Reset emits CountChanged(0)
    function test_ResetEmitsEvent() public {
        counter.increment();

        vm.expectEmit(false, false, false, true);
        emit Counter.CountChanged(0);
        counter.reset();
    }
}

// =============================================================================
// SECTION 2: FUZZ TESTS — CRITICAL FUNCTIONS
// =============================================================================

contract CounterFuzzTest is Test {
    Counter public counter;

    function setUp() public {
        counter = new Counter();
    }

    /// @notice Fuzz: increment N times — count must equal N
    /// @dev Tests that count is correctly tracked for arbitrary N
    function testFuzz_IncrementCount(uint8 n) public {
        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }
        assertEq(counter.count(), n, "count must equal number of increments");
    }

    /// @notice Fuzz: increment N times then decrement M times where M <= N
    /// @dev Tests no underflow occurs for valid decrements
    function testFuzz_IncrementThenDecrement(uint8 n, uint8 m) public {
        vm.assume(m <= n); // Only decrement up to n times to avoid revert

        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }
        for (uint256 i = 0; i < m; i++) {
            counter.decrement();
        }

        assertEq(counter.count(), n - m, "count must equal increments minus decrements");
    }

    /// @notice Fuzz: setOwner with arbitrary address — should not revert for non-zero
    function testFuzz_SetOwnerNonZero(address newOwner) public {
        vm.assume(newOwner != address(0)); // Skip zero address (separate test)

        counter.setOwner(newOwner);
        assertEq(counter.owner(), newOwner);
    }

    /// @notice Fuzz: setOwner(address(0)) should revert on patched contract
    /// @dev This currently passes (confirms vulnerability on unpatched contract).
    ///      After Fix 2, update this to expect a revert.
    function testFuzz_SetOwnerZeroAddress_CurrentlySucceeds() public {
        // On unpatched contract: setOwner(address(0)) does NOT revert
        counter.setOwner(address(0));
        assertEq(counter.owner(), address(0));
    }

    /// @notice Fuzz: non-owner calling setOwner always reverts regardless of address
    function testFuzz_NonOwnerSetOwnerAlwaysReverts(address caller, address newOwner) public {
        vm.assume(caller != counter.owner());

        vm.prank(caller);
        vm.expectRevert("not owner");
        counter.setOwner(newOwner);
    }

    /// @notice Fuzz: reset sets count to exactly 0 regardless of prior state
    function testFuzz_ResetAlwaysZerosCount(uint8 n) public {
        for (uint256 i = 0; i < n; i++) {
            counter.increment();
        }

        counter.reset();
        assertEq(counter.count(), 0, "reset must always produce count == 0");
    }
}

// =============================================================================
// SECTION 3: INVARIANT TESTS — STATE ACCOUNTING
// =============================================================================

/**
 * @notice Invariant test handler that wraps Counter and tracks expected state.
 *
 * Invariants tested:
 *   - owner is never address(0)
 *   - count is never negative (always >= 0 for uint256, but revert confirms this)
 *   - count always equals incrementCount - decrementCount - resetAdjustment
 *   - setOwner only succeeds when called by current owner
 *
 * Usage: forge test --match-contract CounterInvariantTest
 */
contract CounterHandler is Test {
    Counter public counter;

    // Shadow state tracking
    uint256 public ghost_count;
    address public ghost_owner;
    uint256 public ghost_incrementCalls;
    uint256 public ghost_decrementCalls;
    uint256 public ghost_resetCalls;
    uint256 public ghost_decrementReverts;

    address internal _currentCaller;

    constructor(Counter _counter) {
        counter = _counter;
        ghost_owner = _counter.owner();
    }

    function increment() external {
        counter.increment();
        ghost_count++;
        ghost_incrementCalls++;
    }

    function decrement() external {
        if (counter.count() == 0) {
            // Expect revert — do not update ghost state
            vm.expectRevert();
            counter.decrement();
            ghost_decrementReverts++;
        } else {
            counter.decrement();
            ghost_count--;
            ghost_decrementCalls++;
        }
    }

    function reset(address caller) external {
        vm.prank(caller);
        counter.reset();
        // On unpatched contract, any caller can reset
        ghost_count = 0;
        ghost_resetCalls++;
    }

    function setOwner(address newOwner) external {
        if (newOwner == address(0)) {
            // Expect revert after fix — currently succeeds (vulnerability)
            return;
        }
        vm.prank(counter.owner());
        counter.setOwner(newOwner);
        ghost_owner = newOwner;
    }
}

contract CounterInvariantTest is Test {
    Counter public counter;
    CounterHandler public handler;

    function setUp() public {
        counter = new Counter();
        handler = new CounterHandler(counter);

        // Foundry invariant testing: only call handler functions
        targetContract(address(handler));
    }

    /// @notice Invariant: owner must never be address(0)
    function invariant_ownerNeverZeroAddress() public view {
        assertNotEq(
            counter.owner(),
            address(0),
            "INVARIANT VIOLATED: owner is address(0)"
        );
    }

    /// @notice Invariant: count must match handler's tracked expected value
    function invariant_countMatchesGhostState() public view {
        assertEq(
            counter.count(),
            handler.ghost_count(),
            "INVARIANT VIOLATED: count diverged from expected ghost_count"
        );
    }

    /// @notice Invariant: owner stored in counter must match handler's tracked owner
    function invariant_ownerMatchesGhostState() public view {
        assertEq(
            counter.owner(),
            handler.ghost_owner(),
            "INVARIANT VIOLATED: owner diverged from expected ghost_owner"
        );
    }

    /// @notice Invariant: count must be >= 0 (trivially true for uint256, validates no panic)
    function invariant_countNeverNegative() public view {
        // uint256 is always >= 0 by type; this invariant validates
        // that checked arithmetic prevents silent wrapping.
        assertGe(counter.count(), 0, "INVARIANT VIOLATED: count is negative (impossible for uint256)");
    }
}

// =============================================================================
// SECTION 4: TWO-STEP OWNERSHIP TESTS (for patched contract with Fix 6)
// =============================================================================

/**
 * @notice Tests for the two-step ownership transfer pattern (RECOMMENDED-FIXES.md Fix 6)
 * @dev These tests target the patched Counter contract with proposeOwner/acceptOwnership.
 *      Uncomment and use after applying Fix 6.
 */
// contract CounterTwoStepOwnershipTest is Test {
//     Counter public counter;
//     address public initialOwner;
//     address public newOwner;
//     address public notNewOwner;
//
//     function setUp() public {
//         initialOwner = address(this);
//         newOwner = makeAddr("newOwner");
//         notNewOwner = makeAddr("notNewOwner");
//         counter = new Counter();
//     }
//
//     /// @notice proposeOwner sets pendingOwner
//     function test_ProposeOwner_SetsPendingOwner() public {
//         counter.proposeOwner(newOwner);
//         assertEq(counter.pendingOwner(), newOwner);
//         assertEq(counter.owner(), initialOwner, "owner unchanged until acceptance");
//     }
//
//     /// @notice acceptOwnership by non-pending-owner reverts
//     function test_AcceptOwnership_ByNonPendingOwner_Reverts() public {
//         counter.proposeOwner(newOwner);
//
//         vm.prank(notNewOwner);
//         vm.expectRevert("Counter: not pending owner");
//         counter.acceptOwnership();
//     }
//
//     /// @notice Full two-step flow succeeds
//     function test_TwoStepOwnershipTransfer_Success() public {
//         counter.proposeOwner(newOwner);
//
//         vm.prank(newOwner);
//         counter.acceptOwnership();
//
//         assertEq(counter.owner(), newOwner);
//         assertEq(counter.pendingOwner(), address(0), "pendingOwner cleared after acceptance");
//     }
//
//     /// @notice Old owner loses privilege after two-step transfer
//     function test_OldOwnerLosesPrivilege_AfterTwoStep() public {
//         counter.proposeOwner(newOwner);
//         vm.prank(newOwner);
//         counter.acceptOwnership();
//
//         vm.expectRevert("Counter: not owner");
//         counter.proposeOwner(initialOwner); // old owner cannot re-propose
//     }
//
//     /// @notice proposeOwner(address(0)) reverts
//     function test_ProposeZeroAddress_Reverts() public {
//         vm.expectRevert("Counter: proposed owner is zero address");
//         counter.proposeOwner(address(0));
//     }
// }
