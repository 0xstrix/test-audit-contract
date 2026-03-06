# Entry Point Analysis: repo (Counter)

**Analyzed**: 2026-03-06
**Scope**: Full codebase (`src/`)
**Languages**: Solidity ^0.8.19
**Focus**: State-changing functions only (view/pure excluded)

> Tool basis: Slither function-summary printer output cross-referenced with manual source analysis of `src/Counter.sol`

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

State-changing functions callable by anyone — highest priority for attack surface analysis.

| Function | File | Notes |
|----------|------|-------|
| `increment()` | `src/Counter.sol:L21` | Increments `count` by 1; anyone can call; emits `CountChanged` |
| `decrement()` | `src/Counter.sol:L27` | Decrements `count` by 1; **reverts at count==0** (Solidity ^0.8 overflow protection); anyone can call; intentional underflow risk noted in NatSpec |
| `reset()` | `src/Counter.sol:L39` | Sets `count = 0`; completely unrestricted; anyone can grief state; noted as "Unrestricted" in NatSpec |

---

## Role-Restricted Entry Points

### Owner

| Function | File | Restriction |
|----------|------|-------------|
| `setOwner(address)` | `src/Counter.sol:L33` | `onlyOwner` modifier — `require(msg.sender == owner, "not owner")` |

**Note on setOwner**: The `onlyOwner` modifier is correctly implemented inline. However, the function **does not validate** that `newOwner != address(0)`, meaning the owner can permanently self-destruct admin access by setting `owner = address(0)`.

---

## Restricted (Review Required)

None.

---

## Contract-Only (Internal Integration Points)

None. No callbacks, flash loan receivers, or cross-contract hooks present.

---

## Security Observations

1. **Griefing surface**: `reset()` is callable by any address. An attacker can continuously reset the counter, denying any legitimate use that depends on a non-zero or accumulated count value.

2. **Denial of service via decrement**: Calling `decrement()` when `count == 0` causes a revert. This is not exploitable for state damage but means an attacker can force revert on observers expecting `decrement` to succeed.

3. **Ownership takeover via zero address**: `setOwner(address(0))` will succeed, locking the contract to a permanently zero owner address where `onlyOwner` functions can never be called again.

4. **No re-entrancy surface**: No external calls or ETH transfers. No reentrancy risk.

5. **No fallback/receive**: Contract is not payable; ETH cannot be sent.

---

## Files Analyzed

- `src/Counter.sol` — 4 state-changing entry points (1 owner-only, 3 unrestricted)
