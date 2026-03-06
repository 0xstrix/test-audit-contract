# Recommended Fixes: repo

**Date:** 2026-03-06
**Commit:** `7e589de1517fd758dfaad92118b510d747dc00b8`
**Reference:** FINAL-SECURITY-REPORT.md

This document provides concrete before/after code patches for all Critical and High findings, plus Medium findings where a code change is warranted.

---

## H-1: Add Zero-Address Guard to `setOwner`

**Finding:** `setOwner` accepts `address(0)` as a valid new owner, permanently destroying contract governance.
**File:** `src/Counter.sol:33–36`
**Severity:** High

### Before
```solidity
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Minimal Fix)
```solidity
/// @notice Transfers ownership to a new address. Cannot be set to the zero address.
/// @param newOwner The address of the new owner. Must not be address(0).
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "new owner is zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Recommended: Two-Step Ownership Transfer)
Two-step ownership prevents transferring ownership to an address the new owner does not control.

```solidity
address public pendingOwner;

/// @notice Proposes a new owner. The proposed owner must accept to complete the transfer.
/// @param newOwner The address being proposed as the new owner. Must not be address(0).
function transferOwnership(address newOwner) external onlyOwner {
    require(newOwner != address(0), "new owner is zero address");
    pendingOwner = newOwner;
    emit OwnershipTransferProposed(newOwner);
}

/// @notice Accepts ownership. Must be called by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    address previousOwner = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(previousOwner, owner);
}

event OwnershipTransferProposed(address indexed proposedOwner);
event OwnerChanged(address indexed previousOwner, address indexed newOwner);
```

---

## M-1: Add Access Control to `reset()`

**Finding:** `reset()` is callable by any external account, allowing griefing attacks.
**File:** `src/Counter.sol:38–42`
**Severity:** Medium

### Before
```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

### After (Option A — Owner-Only Reset)
Use this if the counter is intended to be managed by the owner only:
```solidity
/// @notice Resets the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

### After (Option B — Document Intentional Public Access)
Use this if unrestricted reset is intentional. The comment must be accurate, not a security warning:
```solidity
/// @notice Resets the counter to zero. This function is intentionally unrestricted
///         and may be called by any account. Do not rely on counter continuity.
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

---

## M-2: Fix Misleading `decrement()` Comment and Add Guard

**Finding:** Comment claims "underflow risk" but Solidity 0.8.x reverts instead of silently underflowing. No explicit guard or meaningful error message exists.
**File:** `src/Counter.sol:26–30`
**Severity:** Medium

### Before
```solidity
/// @notice Intentional underflow risk for auditor to catch
function decrement() external {
    count--;
    emit CountChanged(count);
}
```

### After
```solidity
/// @notice Decrements the counter by 1.
/// @dev Reverts if the counter is already at zero (Solidity 0.8.x checked arithmetic).
function decrement() external {
    require(count > 0, "counter is already at zero");
    count--;
    emit CountChanged(count);
}
```

---

## L-1: Update Solidity Pragma

**Finding:** `^0.8.19` includes compiler versions with known bugs.
**File:** `src/Counter.sol:2`
**Severity:** Low

### Before
```solidity
pragma solidity ^0.8.19;
```

### After
```solidity
pragma solidity ^0.8.20;
```
Or, to pin to a specific audited version:
```solidity
pragma solidity 0.8.28;
```

---

## L-2: Index the `OwnerChanged` Event Address

**Finding:** `OwnerChanged` event address parameter is not indexed, preventing efficient off-chain filtering.
**File:** `src/Counter.sol:10`
**Severity:** Low

### Before
```solidity
event OwnerChanged(address newOwner);
```

### After
```solidity
event OwnerChanged(address indexed previousOwner, address indexed newOwner);
```
Note: Also updating to include `previousOwner` (best practice) to allow full state reconstruction from events.

---

## Full Patched Contract

The following is the complete patched `Counter.sol` incorporating all Critical, High, and Medium fixes:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Counter - A minimal ownable counter contract
/// @dev Owner-controlled reset; increment and decrement are publicly callable.
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 indexed newCount);
    event OwnerChanged(address indexed previousOwner, address indexed newOwner);
    event OwnershipTransferProposed(address indexed proposedOwner);

    error NotOwner();
    error NotPendingOwner();
    error ZeroAddress();
    error CounterAtZero();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner();
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Increments the counter by 1. Callable by anyone.
    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by 1. Reverts if counter is already at zero.
    function decrement() external {
        if (count == 0) revert CounterAtZero();
        count--;
        emit CountChanged(count);
    }

    /// @notice Proposes a new owner. Must be accepted by the new owner to take effect.
    /// @param newOwner Address of the proposed new owner. Must not be address(0).
    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert ZeroAddress();
        pendingOwner = newOwner;
        emit OwnershipTransferProposed(newOwner);
    }

    /// @notice Accepts the ownership transfer. Must be called by the pending owner.
    function acceptOwnership() external {
        if (msg.sender != pendingOwner) revert NotPendingOwner();
        address previousOwner = owner;
        owner = pendingOwner;
        pendingOwner = address(0);
        emit OwnerChanged(previousOwner, owner);
    }

    /// @notice Resets the counter to zero. Only callable by the owner.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```

---

## Summary of Changes

| Finding | File:Line | Change |
|---------|-----------|--------|
| H-1 | src/Counter.sol:33 | Added zero-address check; two-step ownership pattern |
| M-1 | src/Counter.sol:39 | Added `onlyOwner` to `reset()` |
| M-2 | src/Counter.sol:26 | Fixed misleading comment; added explicit `require(count > 0)` guard |
| L-1 | src/Counter.sol:2 | Updated pragma to `^0.8.20` |
| L-2 | src/Counter.sol:10 | Indexed `OwnerChanged` event, added `previousOwner` |
| Style | src/Counter.sol:13 | Replaced `require`+strings with custom errors for gas efficiency |
