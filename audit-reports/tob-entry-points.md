# Entry Point Analysis: repo (Counter)

**Analyzed**: 2026-03-06
**Scope**: src/ (full codebase)
**Languages**: Solidity ^0.8.19
**Focus**: State-changing functions only (view/pure excluded)

## Summary

| Category | Count |
|----------|-------|
| Public (Unrestricted) | 3 |
| Role-Restricted | 1 |
| Restricted (Review Required) | 0 |
| Contract-Only | 0 |
| **Total** | **4** |

---

## Public Entry Points (Unrestricted)

State-changing functions callable by **anyone** — primary attack surface.

| Function | File | Notes |
|----------|------|-------|
| `increment()` | `src/Counter.sol:L21` | No access control. Any EOA or contract can increment. |
| `decrement()` | `src/Counter.sol:L27` | No access control. Reverts on underflow (count=0). Any caller can trigger revert. |
| `reset()` | `src/Counter.sol:L39` | No access control. Any EOA or contract can reset count to 0. **High-impact**: destroys accumulated state. |

**Security Notes**:
- `reset()` is the most dangerous unrestricted function — any adversarial actor can immediately zero out the counter regardless of its current value. Unless this is intentional (e.g., a public demo counter), this should be restricted.
- `decrement()` at `count == 0` reverts with an arithmetic underflow (Solidity 0.8+ built-in check). Any caller calling this when `count == 0` wastes gas. An adversary could grief the counter by front-running legitimate increments with a decrement to keep the counter at 0 or near 0.
- `increment()` is benign in isolation (no upper-bound overflow risk on `uint256`), but paired with unrestricted `decrement` and `reset`, the counter state is unprotected.

---

## Role-Restricted Entry Points

### Owner

| Function | File | Restriction |
|----------|------|-------------|
| `setOwner(address)` | `src/Counter.sol:L33` | `onlyOwner` modifier: `require(msg.sender == owner, "not owner")` |

**Security Notes**:
- The `onlyOwner` modifier correctly guards `setOwner`. However:
  - **Missing zero-address check**: `setOwner(address(0))` is accepted, which permanently disables ownership (no one can call `onlyOwner`-protected functions again).
  - **No two-step transfer**: There is no pending-owner pattern. Ownership is transferred immediately to the provided address, risking accidental loss if the wrong address is provided.
  - **No event filtering**: `OwnerChanged(address)` is not indexed, making off-chain monitoring harder.

---

## Restricted (Review Required)

None identified.

---

## Contract-Only (Internal Integration Points)

None identified. No callbacks, no interface implementations, no contract-caller checks.

---

## Files Analyzed

- `src/Counter.sol` — 4 state-changing entry points (constructor excluded as deployment-only)

## Constructor Analysis

| Function | Notes |
|----------|-------|
| `constructor()` | Sets `owner = msg.sender`. Runs once at deployment. No parameters. No risk beyond the deployer being the initial owner. |

---

## Access Control Matrix

| Function     | EOA | Owner | Any Contract | Notes |
|--------------|-----|-------|--------------|-------|
| increment()  | YES | YES   | YES          | Unrestricted |
| decrement()  | YES | YES   | YES          | Unrestricted; reverts at count=0 |
| setOwner()   | NO  | YES   | NO           | onlyOwner guard |
| reset()      | YES | YES   | YES          | Unrestricted; critical impact |

---

## Key Findings

1. **3 out of 4 entry points are completely unrestricted** — any address in the world can modify the contract's `count` state variable.
2. **`reset()` is the highest-risk unrestricted function** — it can instantly zero any accumulated state.
3. **`setOwner()` is correctly protected** but lacks zero-address validation, creating a permanent lockout risk.
4. **No emergency pause, no upgrade mechanism, no role hierarchy** — the access control surface is minimal (one role: owner).
