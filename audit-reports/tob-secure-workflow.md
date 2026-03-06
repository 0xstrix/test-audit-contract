# Trail of Bits Secure Workflow Guide — Counter Contract

**Date**: 2026-03-06
**Project**: repo (src/Counter.sol)
**Solidity Version**: ^0.8.19

---

## Step 1: Known Security Issues (Slither)

Slither ran with 101 detectors. Results:

| Detector | Severity | Confidence | Location |
|---|---|---|---|
| missing-zero-check | Low | Medium | src/Counter.sol#33 — `setOwner` parameter `newOwner` not checked for address(0) |
| solc-version | Informational | High | src/Counter.sol#2 — ^0.8.19 has known compiler bugs |
| unindexed-event-address | Informational | High | src/Counter.sol#10 — `OwnerChanged` event address not indexed |

**Triage**:
- `missing-zero-check`: TRUE POSITIVE — `setOwner(address(0))` would permanently brick ownership; no recovery path.
- `solc-version`: TRUE POSITIVE — Recommend upgrading to ^0.8.25 or locking to a patched version.
- `unindexed-event-address`: TRUE POSITIVE — Filtering by `newOwner` in event logs will fail off-chain.

**Additional manual findings not caught by Slither**:
- `decrement()` has no underflow guard beyond Solidity 0.8 panic revert — calling it when `count == 0` causes a revert (DoS vector).
- `reset()` is completely unrestricted — any address can zero the counter at any time.
- `increment()` and `decrement()` have no access control.

---

## Step 2: Special Feature Checks

**Upgradeability**: Not applicable — no proxy pattern detected.

**ERC conformance**: Not applicable — Counter does not implement any token standard.

**Token integration**: Not applicable — no token transfers or balances.

**Security properties (manual)**:
- The `onlyOwner` modifier is applied only to `setOwner`. `increment`, `decrement`, and `reset` are fully open.
- No payable functions; no ETH handling.

---

## Step 3: Visual Security Inspection

**Inheritance graph**: Counter has no inheritance (`Inheritance:: []`). No shadowing risks.

**Function summary**:
```
constructor — public, writes: owner
increment   — external, no modifier, writes: count
decrement   — external, no modifier, writes: count
setOwner    — external, onlyOwner modifier, writes: owner
reset       — external, no modifier, writes: count
```

**Authorization analysis**:
- `count` can be written by ANY address (increment, decrement, reset)
- `owner` can be written by deployer (constructor) and current owner (setOwner)
- Missing: zero-address guard on setOwner

---

## Step 4: Security Properties

**Invariants to document and fuzz**:
1. `owner != address(0)` — should always hold after construction.
2. `count` should only decrease to 0 at minimum (no underflow in 0.8+, but DOS from revert).
3. Only the current owner can change ownership.
4. After `reset()`, `count == 0`.

**Recommended fuzzing setup (Echidna)**:
```solidity
// Invariant: owner is never zero
function echidna_owner_never_zero() public view returns (bool) {
    return counter.owner() != address(0);
}
```

---

## Step 5: Manual Review Areas

**Privacy**: No on-chain secrets. N/A.

**Front-running**: `setOwner` could be front-run. An attacker watching the mempool could front-run a pending `setOwner(legitimateAddress)` with their own address — but only if they are already the owner (so not exploitable by arbitrary actors).

**Cryptography**: No cryptographic operations. N/A.

**DeFi interactions**: No oracle, flash loan, or price feed usage. N/A.

**Access control gap**: `reset()` is unrestricted. Any EOA or contract can zero the counter. If the counter represents a meaningful value (e.g., votes, scores), this is a critical griefing vector.

---

## Action Plan

| Priority | Issue | Fix |
|---|---|---|
| HIGH | Missing zero-address check in `setOwner` | Add `require(newOwner != address(0), "zero address")` |
| HIGH | Unrestricted `reset()` | Add `onlyOwner` modifier |
| MEDIUM | Compiler version with known bugs | Pin to ^0.8.25 or later |
| LOW | Unindexed event address | Add `indexed` to `OwnerChanged` parameter |
| INFO | Branch coverage 0% | Add fuzz/property tests for branch conditions |
