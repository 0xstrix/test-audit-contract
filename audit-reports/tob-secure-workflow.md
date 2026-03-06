# Trail of Bits Secure Workflow Report — Counter

**Project**: repo (Counter.sol)
**Date**: 2026-03-06
**Workflow**: Trail of Bits 5-Step Secure Development Workflow

---

## Step 1: Known Security Issues (Slither)

Slither ran 101 detectors against 1 contract (30 SLOC). Results:

| Severity      | Count | Findings |
|---------------|-------|----------|
| High          | 0     | —        |
| Medium        | 0     | —        |
| Low           | 1     | missing-zero-check in setOwner |
| Informational | 2     | solc-version (^0.8.19 known bugs), unindexed-event-address |

### Finding 1 — Low: Missing Zero-Address Check (src/Counter.sol#33)
`setOwner(address newOwner)` assigns `owner = newOwner` without checking `newOwner != address(0)`. Calling `setOwner(address(0))` permanently locks the contract (no owner can ever call `setOwner` again because `onlyOwner` will always revert — `msg.sender` can never equal `address(0)` on a live network).

### Finding 2 — Informational: Solidity Version with Known Bugs (src/Counter.sol#2)
`pragma solidity ^0.8.19` includes compiler versions with known severe issues:
- VerbatimInvalidDeduplication
- FullInlinerNonExpressionSplitArgumentEvaluationOrder
- MissingSideEffectsOnSelectorAccess

Recommend locking to `^0.8.20` or higher.

### Finding 3 — Informational: Unindexed Event Address (src/Counter.sol#10)
`event OwnerChanged(address newOwner)` — the `newOwner` parameter should be `indexed` for efficient off-chain filtering.

**Goal**: 2 informational items need minor fixes; 1 low-severity item needs a zero-address guard.

---

## Step 2: Special Features Check

**Upgradeability**: Not present. No proxy pattern, no `delegatecall`, no storage slots for implementation address. N/A.

**ERC Conformance**: Not applicable. Counter does not implement any ERC standard (no ERC20, ERC721, ERC1155, etc.).

**Token Integration**: Not applicable. No external token interactions.

**Security Properties (slither-prop)**: Not applicable — no ERC20 token logic.

---

## Step 3: Visual Security Inspection

### Inheritance Graph
Counter has no inheritance. Flat contract with no parent contracts. No shadowing risk, no C3 linearization issues.

### Function Summary (from slither-function-summary.txt)
| Function      | Visibility | Modifiers  | Writes         | Auth Check              |
|---------------|------------|------------|----------------|-------------------------|
| constructor() | public     | none       | owner          | none (deployer sets it) |
| increment()   | external   | none       | count          | **NONE**                |
| decrement()   | external   | none       | count          | **NONE**                |
| setOwner()    | external   | onlyOwner  | owner          | msg.sender == owner     |
| reset()       | external   | none       | count          | **NONE**                |

**Security Concern**: `increment`, `decrement`, and `reset` are callable by ANY address with no access control. The `reset` function in particular can destroy accumulated state by any caller — this may be intentional for a demo but is a critical design decision for production use.

### Variables and Authorization (from slither-vars-auth.txt)
- `count`: Written by `increment`, `decrement`, `reset` — all unrestricted
- `owner`: Written by `constructor` (unrestricted at deploy time), `setOwner` (onlyOwner) — appropriately protected after deployment

---

## Step 4: Security Properties to Document

### Critical Security Properties

1. **Owner Invariant**: `owner != address(0)` must always hold after construction
   - Currently VIOLATED: `setOwner(address(0))` is allowed

2. **Counter Monotonicity** (if intended): `count` should never underflow below 0
   - Currently VULNERABLE: `decrement()` on count=0 will underflow (despite Solidity 0.8+ auto-revert, this is a DoS vector via revert rather than silent wrap, but the revert still locks the counter at 0)

3. **Reset Authorization** (if intended): Only authorized parties should reset the counter
   - Currently NOT ENFORCED: anyone can call `reset()`

### Suggested Echidna Properties
```solidity
function echidna_owner_never_zero() public view returns (bool) {
    return owner != address(0);
}

function echidna_count_bounded() public view returns (bool) {
    return count <= type(uint256).max; // trivially true but documents intent
}
```

### Suggested Invariant Tests (Foundry)
```solidity
invariant_ownerNeverZero()
invariant_countNeverUnderflows()
```

---

## Step 5: Manual Review Areas

### Privacy
- No on-chain secrets. `count` and `owner` are public. No commit-reveal patterns needed.

### Front-Running
- No front-running risk for a counter contract. No economic value in ordering of increment/decrement calls beyond normal race conditions.
- `setOwner` could theoretically be front-run if an owner is trying to transfer ownership, but the impact is low (owner would just need to retry).

### Cryptography
- No cryptographic operations. No signatures, hashing, or randomness.

### DeFi Interactions
- No DeFi interactions. No oracle, no flash loans, no token transfers, no external calls.

---

## Action Plan

### Critical / High Priority
1. **Add zero-address check in `setOwner`** — prevents permanent ownership lockout
2. **Add access control to `reset()`** — anyone can reset the counter; likely unintended for production

### Medium Priority
3. **Add access control to `decrement()`** — anyone can repeatedly call decrement; calling at count=0 causes revert but also prevents increments from being meaningful if adversarial resets keep count at 0
4. **Update Solidity pragma** — lock to `^0.8.20` or specific stable version

### Low Priority
5. **Index event parameters** — add `indexed` to `OwnerChanged(address indexed newOwner)`
6. **Wrap modifier logic** — forge lint suggests extracting `onlyOwner` body to `_onlyOwner()` for code size

### Workflow Checklist
- [x] Slither scan complete (1 low, 2 informational)
- [x] Special features checked (none applicable)
- [x] Visual diagrams reviewed
- [x] Security properties documented
- [x] Manual review complete
