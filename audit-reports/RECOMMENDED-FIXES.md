# Recommended Fixes

**Project**: repo (`Counter.sol`)
**Date**: 2026-03-25
**Covers**: All Critical and High severity findings from FINAL-SECURITY-REPORT.md

---

## F-01: Add Access Control to `reset()`

**Finding**: `reset()` is callable by any address — no access control.
**Severity**: High
**File**: `src/Counter.sol:L39`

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

**Explanation**: Adding `onlyOwner` ensures only the contract owner can reset the counter, preventing griefing and state manipulation by arbitrary callers.

---

## F-02: Add Zero-Address Check to `setOwner`

**Finding**: `setOwner(address(0))` succeeds, permanently burning ownership.
**Severity**: High
**File**: `src/Counter.sol:L33-36`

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
/// @notice Transfers ownership to a new address. Cannot be set to the zero address.
/// @param newOwner The address of the new owner. Must not be the zero address.
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

**Explanation**: The `require` guard prevents the owner from accidentally (or maliciously) setting the owner to `address(0)`, which would permanently brick the `onlyOwner`-protected functions.

---

## F-03 (Medium): Implement Two-Step Ownership Transfer

**Finding**: Single-step ownership transfer risks accidental permanent loss of control.
**Severity**: Medium
**File**: `src/Counter.sol:L33-36`

### Before

```solidity
address public owner;

function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After

```solidity
address public owner;
address public pendingOwner;

event OwnershipProposed(address indexed proposedOwner);
event OwnerChanged(address indexed newOwner);

/// @notice Proposes a new owner. The proposed owner must call acceptOwnership() to complete the transfer.
/// @param newOwner The address being proposed as the new owner.
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    pendingOwner = newOwner;
    emit OwnershipProposed(newOwner);
}

/// @notice Accepts ownership. Must be called by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "Counter: not pending owner");
    emit OwnerChanged(pendingOwner);
    owner = pendingOwner;
    pendingOwner = address(0);
}
```

**Explanation**: The two-step pattern requires the proposed new owner to confirm by calling `acceptOwnership()`. This prevents irreversible transfers to wrong addresses due to typos or copy-paste errors.

---

## F-04 (Low): Pin Solidity Version

**Finding**: Floating pragma `^0.8.19` allows compilation with buggy compiler versions.
**Severity**: Low
**File**: `src/Counter.sol:L2`

### Before

```solidity
pragma solidity ^0.8.19;
```

### After

```solidity
pragma solidity 0.8.25;
```

**Explanation**: Pinning to 0.8.25 avoids the three known bugs in 0.8.19 (`VerbatimInvalidDeduplication`, `FullInlinerNonExpressionSplitArgumentEvaluationOrder`, `MissingSideEffectsOnSelectorAccess`) and ensures reproducible builds.

---

## F-05 (Info): Index `OwnerChanged` Event Address

**Finding**: `OwnerChanged(address)` event address not indexed.
**Severity**: Informational
**File**: `src/Counter.sol:L10`

### Before

```solidity
event OwnerChanged(address newOwner);
```

### After

```solidity
event OwnerChanged(address indexed newOwner);
```

**Explanation**: Indexed event parameters are stored in transaction log topics, enabling efficient off-chain filtering (e.g., "find all transactions that transferred ownership to address X").

---

## Complete Fixed Contract

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

/// @title Counter - A simple counter contract with owner-controlled administration
/// @notice Provides increment, decrement, and reset operations. Reset is restricted to owner.
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);
    event OwnershipProposed(address indexed proposedOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "Counter: not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Increments the counter by one.
    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by one. Reverts if count is zero.
    function decrement() external {
        count--;
        emit CountChanged(count);
    }

    /// @notice Resets the counter to zero. Only callable by the owner.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }

    /// @notice Proposes a new owner. The proposed owner must call acceptOwnership() to complete transfer.
    /// @param newOwner The address being proposed as the new owner. Must not be the zero address.
    function proposeOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Counter: zero address");
        pendingOwner = newOwner;
        emit OwnershipProposed(newOwner);
    }

    /// @notice Accepts ownership. Must be called by the pending owner.
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "Counter: not pending owner");
        emit OwnerChanged(pendingOwner);
        owner = pendingOwner;
        pendingOwner = address(0);
    }
}
```
