# Entry Point Analysis: repo

**Analyzed**: 2026-03-06
**Scope**: src/ (full codebase)
**Languages**: Solidity (^0.8.19)
**Focus**: State-changing functions only (view/pure excluded)

---

## Summary

| Category | Count |
|----------|-------|
| Public (Unrestricted) | 3 |
| Role-Restricted (Owner) | 1 |
| Restricted (Review Required) | 0 |
| Contract-Only | 0 |
| **Total** | **4** |

---

## Public Entry Points (Unrestricted)

State-changing functions callable by anyone—prioritize for attack surface analysis.

| Function | File | Notes |
|----------|------|-------|
| `increment()` | `src/Counter.sol:L21` | Increments `count` by 1; no caller restriction |
| `decrement()` | `src/Counter.sol:L27` | Decrements `count` by 1; reverts via Solidity 0.8 panic if `count == 0` (DoS vector) |
| `reset()` | `src/Counter.sol:L39` | Sets `count = 0`; completely unrestricted; comment notes "anyone can reset" |

**Risk note**: All three functions modify the critical `count` state variable without any access control. `reset()` in particular is a high-impact griefing vector: any address can zero the counter at will, regardless of accumulated state.

---

## Role-Restricted Entry Points

### Owner

| Function | File | Restriction |
|----------|------|-------------|
| `setOwner(address)` | `src/Counter.sol:L33` | `onlyOwner` modifier (`require(msg.sender == owner, "not owner")`) |

**Risk note**: `setOwner` lacks a zero-address check. If `setOwner(address(0))` is called, `owner` is permanently set to `address(0)`, bricking all future owner-only operations with no recovery path.

---

## Constructor

| Function | File | Notes |
|----------|------|-------|
| `constructor()` | `src/Counter.sol:L17` | Sets `owner = msg.sender`; one-time deployment call |

---

## Files Analyzed

- `src/Counter.sol` (4 state-changing entry points: `increment`, `decrement`, `setOwner`, `reset`)

---

## Attack Surface Summary

The Counter contract exposes a minimal but notably under-restricted attack surface:

1. **`reset()` — Unrestricted state wipe**: Any actor can zero `count` at any time. This is the highest-impact public entry point.
2. **`decrement()` — DoS on zero**: When `count == 0`, any call to `decrement()` will panic-revert (Solidity 0.8 built-in check), potentially causing issues if external contracts rely on this call succeeding.
3. **`setOwner()` — Ownership bricking**: Owner can transfer to `address(0)`, permanently losing admin control.
4. **`increment()`**: Low risk; can be spammed but has no harmful state effect beyond incrementing a counter.
