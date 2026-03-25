# Recommended Fixes: repo / Counter.sol

_Companion to: FINAL-SECURITY-REPORT.md_
_Date: 2026-03-25_

All Critical and High findings are addressed below with before/after Solidity patches.

---

## Fix M-01: Add Zero-Address Check to `setOwner`

**Finding**: M-01 — `setOwner` accepts `address(0)`, permanently locking contract ownership.
**Severity**: Medium
**File**: `src/Counter.sol:33–36`

### Before (Vulnerable)

```solidity
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Fixed)

```solidity
/// @notice Transfers ownership to `newOwner`. Reverts if `newOwner` is the zero address.
/// @param newOwner The address of the new owner. Must not be address(0).
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### Alternative: Two-Step Ownership Transfer (Recommended for Production)

A two-step pattern prevents accidental transfers to wrong addresses:

```solidity
address public pendingOwner;

event OwnershipTransferProposed(address indexed previousOwner, address indexed newOwner);
event OwnerChanged(address indexed newOwner);

/// @notice Proposes `newOwner` as the next owner. Requires acceptance to take effect.
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    pendingOwner = newOwner;
    emit OwnershipTransferProposed(owner, newOwner);
}

/// @notice Accepts pending ownership. Must be called by the proposed new owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    address previous = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(owner);
}
```

---

## Fix M-02: Restrict `reset()` to Owner

**Finding**: M-02 — `reset()` is unrestricted; any caller can zero the counter and trigger DoS on `decrement`.
**Severity**: Medium
**File**: `src/Counter.sol:39–42`

### Before (Vulnerable)

```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

### After (Fixed — Owner-Only)

```solidity
/// @notice Resets the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

### Alternative: If Unrestricted Reset Is Intentional

If the design requires unrestricted reset (e.g., the counter is a public tally), protect `decrement` instead:

```solidity
/// @notice Decrements the counter by 1. Reverts if count is already zero.
function decrement() external {
    require(count > 0, "count is zero");
    count--;
    emit CountChanged(count);
}
```

---

## Fix L-01: Explicit Guard in `decrement`

**Finding**: L-01 — `decrement()` reverts with opaque Solidity panic when `count == 0`.
**Severity**: Low
**File**: `src/Counter.sol:27–30`

### Before

```solidity
/// @notice Intentional underflow risk for auditor to catch
function decrement() external {
    count--;
    emit CountChanged(count);
}
```

### After (Fixed — Clear Error Message)

```solidity
/// @notice Decrements the counter by 1. Reverts if count is already zero.
function decrement() external {
    require(count > 0, "count is zero");
    count--;
    emit CountChanged(count);
}
```

---

## Fix L-02: Pin Solidity Version

**Finding**: L-02 — Floating pragma `^0.8.19` allows compilation with known-buggy compiler versions.
**Severity**: Low
**File**: `src/Counter.sol:2`

### Before

```solidity
pragma solidity ^0.8.19;
```

### After (Fixed)

```solidity
pragma solidity 0.8.25;
```

0.8.25 is the latest stable release as of early 2026 and resolves the bugs flagged by Slither in 0.8.19.

---

## Fix I-01: Index the `OwnerChanged` Event Address

**Finding**: I-01 — `OwnerChanged` event address parameter not indexed.
**Severity**: Informational
**File**: `src/Counter.sol:10`

### Before

```solidity
event OwnerChanged(address newOwner);
```

### After (Fixed)

```solidity
event OwnerChanged(address indexed newOwner);
```

---

## Fix I-02: Wrap Modifier Logic in Internal Function

**Finding**: I-02 — Modifier logic not extracted to internal function (forge lint: `unwrapped-modifier-logic`).
**Severity**: Informational
**File**: `src/Counter.sol:12–15`

### Before

```solidity
modifier onlyOwner() {
    require(msg.sender == owner, "not owner");
    _;
}
```

### After (Fixed)

```solidity
modifier onlyOwner() {
    _onlyOwner();
    _;
}

function _onlyOwner() internal view {
    require(msg.sender == owner, "not owner");
}
```

---

## Complete Fixed Contract

The following is the fully patched `Counter.sol` incorporating all fixes (M-01 through I-02):

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

/// @title Counter - A minimal counter contract with owner administration
/// @notice Maintains a uint256 counter. Only the owner can reset or transfer ownership.
contract Counter {
    uint256 public count;
    address public owner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);  // I-01: indexed

    modifier onlyOwner() {
        _onlyOwner();  // I-02: wrapped
        _;
    }

    // I-02: internal function for modifier logic
    function _onlyOwner() internal view {
        require(msg.sender == owner, "not owner");
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Increments the counter by 1.
    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by 1. Reverts if count is already zero.
    function decrement() external {
        require(count > 0, "count is zero");  // L-01: explicit guard
        count--;
        emit CountChanged(count);
    }

    /// @notice Transfers ownership to `newOwner`. Only callable by current owner.
    /// @param newOwner The address of the new owner. Must not be address(0).
    function setOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "zero address");  // M-01: zero-address check
        owner = newOwner;
        emit OwnerChanged(newOwner);
    }

    /// @notice Resets the counter to zero. Only callable by the owner.
    function reset() external onlyOwner {  // M-02: access control
        count = 0;
        emit CountChanged(0);
    }
}
```
