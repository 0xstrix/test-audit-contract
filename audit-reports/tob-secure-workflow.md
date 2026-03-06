# Trail of Bits Secure Workflow Guide — Counter

Generated: 2026-03-06 | Analyst: Claude (Trail of Bits Secure Workflow Skill)

---

## Step 1: Known Security Issues (Slither)

Slither ran successfully with 101 detectors. 3 findings reported:

| ID | Detector | Severity | Confidence | Location |
|----|----------|----------|------------|----------|
| 1 | `missing-zero-check` | Low | Medium | `src/Counter.sol#L33` — `setOwner` parameter `newOwner` |
| 2 | `solc-version` | Informational | High | `src/Counter.sol#L2` — pragma `^0.8.19` |
| 3 | `unindexed-event-address` | Informational | High | `src/Counter.sol#L10` — `OwnerChanged(address)` |

### Finding Detail: missing-zero-check
`setOwner(address)` allows the owner to be set to `address(0)`, permanently locking privileged access. No zero-address validation on the `newOwner` parameter.

**Fix**: Add `require(newOwner != address(0), "zero address");` before assignment.

### Finding Detail: solc-version
`^0.8.19` is affected by three known compiler bugs:
- `VerbatimInvalidDeduplication`
- `FullInlinerNonExpressionSplitArgumentEvaluationOrder`
- `MissingSideEffectsOnSelectorAccess`

**Fix**: Pin to `pragma solidity 0.8.25;` or latest patch release.

### Finding Detail: unindexed-event-address
`OwnerChanged(address newOwner)` lacks `indexed` on the address parameter, making off-chain filtering by address impossible.

**Fix**: `event OwnerChanged(address indexed newOwner);`

---

## Step 2: Special Features

| Feature | Applicable | Result |
|---------|-----------|--------|
| Upgradeability | No | No proxy pattern detected |
| ERC conformance | No | No ERC inheritance or interface |
| Token integration | No | No token transfers or balances |
| Security properties (ERC20) | No | Not a token |

No special feature checks required.

---

## Step 3: Visual Security Inspection

### Inheritance Graph
Single contract, no inheritance. No shadowing or C3 linearization risks.

### Function Summary (from Slither vars-auth printer)

| Function | Visibility | Modifiers | Writes | msg.sender check |
|----------|------------|-----------|--------|-----------------|
| constructor | public | — | `owner` | implicit (deployer) |
| increment | external | — | `count` | none |
| decrement | external | — | `count` | none |
| setOwner | external | onlyOwner | `owner` | `require(msg.sender == owner)` |
| reset | external | — | `count` | none |

**Security Concern**: `increment`, `decrement`, and `reset` are all unrestricted — any address can call them. The `decrement` function is annotated as an intentional underflow risk (comment in code).

### Authorization Map

- `count`: Writable by **anyone** (increment, decrement, reset)
- `owner`: Writable by **owner only** (setOwner) and deployer (constructor)

---

## Step 4: Security Properties to Document

### Invariants
1. `owner != address(0)` — Should always hold after construction (currently NOT enforced in setOwner)
2. `count >= 0` — Always true due to uint256 (wraps on underflow in Solidity ≥0.8 → reverts)
3. Only `owner` can change `owner`

### Arithmetic Constraints
- `count` is `uint256`: underflow via `count--` in `decrement()` will **revert** in Solidity ^0.8.x (overflow protection built-in). However, this is still a DoS risk at `count == 0`.
- Increment can overflow at `type(uint256).max` → reverts (safe).

### Access Control Requirements
- `setOwner` MUST only be callable by current owner ✓
- `reset`, `increment`, `decrement` are intentionally unrestricted (by design; see comments)

### Suggested Echidna Properties
```solidity
function echidna_owner_not_zero() public view returns (bool) {
    return owner != address(0);
}
function echidna_count_not_wraps() public view returns (bool) {
    return count <= type(uint256).max; // always true, validates no silent wrap
}
```

---

## Step 5: Manual Review Areas

### Privacy
- `count` and `owner` are `public` — no on-chain secrets. No issues.

### Front-running
- `reset()` is unrestricted: an attacker can front-run any legitimate `increment` sequence with a `reset`, griefing the user. No MEV protection.
- No slippage or ordering-sensitive operations beyond griefing.

### Cryptography
- No signatures, hashes, or randomness. No cryptographic concerns.

### DeFi Interactions
- No external calls, no oracles, no flash loans, no price feeds. No DeFi risk surface.

---

## Action Plan

| Priority | Item | Effort |
|----------|------|--------|
| Medium | Add zero-address check in `setOwner` | Minutes |
| Medium | Add access control to `reset()` if griefing is a concern | Minutes |
| Low | Upgrade compiler pragma to 0.8.25+ | Minutes |
| Low | Index `newOwner` in `OwnerChanged` event | Minutes |
| Low | Add branch coverage tests (currently 0% branch coverage) | Hours |
| Info | Document whether `decrement` at zero is intended revert behavior | Minutes |

---

## Workflow Checklist

- [x] Step 1: Clean Slither report reviewed (3 findings triaged)
- [x] Step 2: Special features validated (none applicable)
- [x] Step 3: Visual inspection complete
- [x] Step 4: Security properties documented
- [x] Step 5: Manual review complete
