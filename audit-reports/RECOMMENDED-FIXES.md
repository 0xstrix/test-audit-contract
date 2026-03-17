# Recommended Fixes: repo (Counter)

**Date**: 2026-03-17
**Covers**: All Critical and High severity findings from FINAL-SECURITY-REPORT.md

---

## Fix 1: Unrestricted `reset()` — Add Access Control (F-01, MEDIUM)

**Finding**: Any address can call `reset()` and zero the counter. No access control exists.

### Before
```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

### After
```solidity
/// @notice Resets the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

**Notes**:
- Adds the existing `onlyOwner` modifier — no new code required beyond the modifier keyword
- If multiple roles need reset capability in the future, consider `AccessControl` from OpenZeppelin
- This is a one-line change that eliminates the unrestricted griefing vector

---

## Fix 2: Missing Zero-Address Check in `setOwner` (F-02, MEDIUM)

**Finding**: `setOwner(address(0))` succeeds, permanently locking ownership. Slither `missing-zero-check` (Low).

### Before
```solidity
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After
```solidity
/// @notice Transfers ownership to a new address. Cannot transfer to the zero address.
/// @param newOwner The address of the new owner. Must be non-zero.
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

**Notes**:
- The `require` is placed before the state change (checks-effects-interactions pattern)
- Error message `"zero address"` is explicit and concise
- This fix also resolves the Slither `missing-zero-check` Low finding

---

## Fix 3: Upgrade Solidity Pragma (F-05, INFORMATIONAL)

**Finding**: Slither `solc-version` — `^0.8.19` has 3 known compiler bugs.

### Before
```solidity
pragma solidity ^0.8.19;
```

### After
```solidity
pragma solidity ^0.8.24;
```

**Notes**:
- Solidity 0.8.24 resolves `VerbatimInvalidDeduplication`, `FullInlinerNonExpressionSplitArgumentEvaluationOrder`, and `MissingSideEffectsOnSelectorAccess`
- None of the bug patterns appear in this specific contract, but pinning to a known-clean version is best practice
- Verify Foundry's `foundry.toml` `solc_version` is updated to match if pinned: `solc_version = "0.8.24"`

---

## Fix 4: Index `OwnerChanged` Event Address (F-06, INFORMATIONAL)

**Finding**: Slither `unindexed-event-address` — `OwnerChanged(address)` has no indexed parameters.

### Before
```solidity
event OwnerChanged(address newOwner);
```

### After
```solidity
event OwnerChanged(address indexed newOwner);
```

**Notes**:
- `indexed` allows off-chain tools (The Graph, Etherscan, event listeners) to filter by `newOwner` value efficiently
- No gas change for emitting the event (same cost); `indexed` parameters are stored in log topics rather than data

---

## Fix 5: Emit `OwnerChanged` in Constructor (F-07, INFORMATIONAL)

**Finding**: The initial `owner` assignment in the constructor does not emit `OwnerChanged`, creating an incomplete audit trail.

### Before
```solidity
constructor() {
    owner = msg.sender;
}
```

### After
```solidity
constructor() {
    owner = msg.sender;
    emit OwnerChanged(msg.sender);
}
```

**Notes**:
- Ensures event-based indexers capture the genesis ownership state
- Consistent with the pattern of emitting events on every state change

---

## Fix 6 (Recommended): Two-Step Ownership Transfer (F-03, LOW)

**Finding**: `setOwner` changes owner in one step. Accidental transfer to wrong address is irreversible.

### Before
```solidity
address public owner;

modifier onlyOwner() {
    require(msg.sender == owner, "not owner");
    _;
}

function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Two-Step Pattern)
```solidity
address public owner;
address public pendingOwner;

event OwnerProposed(address indexed proposed);
event OwnerChanged(address indexed newOwner);

modifier onlyOwner() {
    require(msg.sender == owner, "not owner");
    _;
}

/// @notice Proposes a new owner. The new owner must accept via acceptOwnership().
/// @param newOwner The proposed new owner address. Must be non-zero.
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    pendingOwner = newOwner;
    emit OwnerProposed(newOwner);
}

/// @notice Accepts ownership. Must be called by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    address previous = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(owner);
}
```

**Notes**:
- The new owner must explicitly call `acceptOwnership()`, confirming they control the address
- If the proposed address is wrong, the current owner can call `proposeOwner` again with the correct address before it's accepted
- Eliminates accidental one-step transfer to an uncontrolled address
- Alternatively, import `Ownable2Step` from OpenZeppelin for the same behavior with battle-tested code

---

## Complete Fixed Contract

The following is the complete `Counter.sol` with all Critical, Medium, Low, and recommended fixes applied:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title Counter - A minimal counter contract with owner-based access control
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);
    event OwnerProposed(address indexed proposed);

    modifier onlyOwner() {
        _onlyOwner();
        _;
    }

    function _onlyOwner() internal view {
        require(msg.sender == owner, "not owner");
    }

    constructor() {
        owner = msg.sender;
        emit OwnerChanged(msg.sender);
    }

    /// @notice Increments the counter by 1.
    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by 1. Reverts if count is zero.
    function decrement() external {
        require(count > 0, "count is zero");
        count--;
        emit CountChanged(count);
    }

    /// @notice Proposes a new owner. New owner must call acceptOwnership() to confirm.
    /// @param newOwner The address to propose as the new owner. Must be non-zero.
    function proposeOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "zero address");
        pendingOwner = newOwner;
        emit OwnerProposed(newOwner);
    }

    /// @notice Accepts ownership. Only callable by the pending owner.
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "not pending owner");
        owner = pendingOwner;
        pendingOwner = address(0);
        emit OwnerChanged(owner);
    }

    /// @notice Resets the counter to zero. Only callable by the owner.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```

**Summary of changes from original**:
| Change | Addresses |
|--------|-----------|
| `pragma ^0.8.19` → `^0.8.24` | F-05 |
| `event OwnerChanged(address indexed newOwner)` | F-06 |
| Added `event OwnerProposed` | F-03 |
| Added `pendingOwner` state variable | F-03 |
| Constructor emits `OwnerChanged` | F-07 |
| `decrement()` adds explicit `require(count > 0)` | F-04 |
| `setOwner` replaced with `proposeOwner` + `acceptOwnership` | F-02, F-03 |
| `reset()` adds `onlyOwner` | F-01 |
| `onlyOwner` modifier delegates to `_onlyOwner()` | F-10 |
