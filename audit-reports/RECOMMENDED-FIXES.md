# Recommended Fixes — test-audit-contract

**Source**: FINAL-SECURITY-REPORT.md  
**Date**: 2026-04-13  
**Scope**: Critical and High severity findings (M-01, M-02); Low severity patches also provided

---

## Fix 1 — M-01: Add Zero-Address Validation to `setOwner`

**File**: `src/Counter.sol`  
**Lines affected**: 33–36  
**Severity**: Medium  
**Confidence**: High

### Option A — Minimal Fix (Zero-Address Guard)

```solidity
// BEFORE
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}

// AFTER
/// @notice Transfers ownership to `newOwner`. Reverts if `newOwner` is the zero address.
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### Option B — Two-Step Ownership Transfer (Recommended for Production)

A two-step transfer prevents both fat-finger mistakes and phishing attacks where an attacker tricks the owner into signing a `setOwner` call to an attacker-controlled address.

```solidity
// Add to state variables
address public pendingOwner;

// New event (add to event declarations)
event OwnershipTransferProposed(address indexed currentOwner, address indexed proposedOwner);

// Replace setOwner
/// @notice Proposes a new owner. The new owner must call `acceptOwnership` to complete the transfer.
/// @param newOwner The address to propose as the new owner.
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    pendingOwner = newOwner;
    emit OwnershipTransferProposed(owner, newOwner);
}

/// @notice Accepts the pending ownership proposal. Must be called by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "Counter: not pending owner");
    emit OwnerChanged(pendingOwner);
    owner = pendingOwner;
    pendingOwner = address(0);
}
```

---

## Fix 2 — M-02: Restrict `reset()` to Owner

**File**: `src/Counter.sol`  
**Lines affected**: 38–42  
**Severity**: Medium  
**Confidence**: High

```solidity
// BEFORE
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}

// AFTER
/// @notice Resets the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

---

## Fix 3 — L-01: Restrict `decrement()` and Add Bounds Check

**File**: `src/Counter.sol`  
**Lines affected**: 27–30  
**Severity**: Low

```solidity
// BEFORE
/// @notice Intentional underflow risk for auditor to catch
function decrement() external {
    count--;
    emit CountChanged(count);
}

// AFTER
/// @notice Decrements the counter by one. Reverts if counter is already zero.
function decrement() external onlyOwner {
    require(count > 0, "Counter: already zero");
    count--;
    emit CountChanged(count);
}
```

> **Note**: The `require(count > 0)` check is technically redundant with Solidity 0.8's built-in underflow protection, but it provides a human-readable revert message and documents intent.

---

## Fix 4 — L-02: Optionally Restrict `increment()`

**File**: `src/Counter.sol`  
**Lines affected**: 21–24  
**Severity**: Low  
**Note**: Only apply if unrestricted increment is unintentional.

```solidity
// BEFORE
function increment() external {
    count++;
    emit CountChanged(count);
}

// AFTER (if access control is desired)
/// @notice Increments the counter by one. Only callable by the owner.
function increment() external onlyOwner {
    count++;
    emit CountChanged(count);
}
```

---

## Fix 5 — I-01: Pin Solidity Version

**File**: `src/Counter.sol`  
**Line affected**: 2  
**Severity**: Informational

```solidity
// BEFORE
pragma solidity ^0.8.19;

// AFTER
pragma solidity 0.8.28;
```

> Update `foundry.toml` to match:
> ```toml
> [profile.default]
> solc = "0.8.28"
> ```

---

## Fix 6 — I-02: Index `OwnerChanged` Event Address

**File**: `src/Counter.sol`  
**Line affected**: 10  
**Severity**: Informational

```solidity
// BEFORE
event OwnerChanged(address newOwner);

// AFTER
event OwnerChanged(address indexed newOwner);
```

---

## Complete Patched Contract

The following is the full `Counter.sol` after applying all Critical, Medium, and Low fixes (Options: two-step ownership, restricted counter operations, pinned pragma, indexed event):

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title Counter - A minimal counter contract with owner-gated operations
/// @author rdoria1
contract Counter {
    /// @notice The current counter value.
    uint256 public count;

    /// @notice The current owner of the contract.
    address public owner;

    /// @notice The address proposed as the next owner (zero if no proposal is active).
    address public pendingOwner;

    /// @notice Emitted when the counter value changes.
    /// @param newCount The updated counter value.
    event CountChanged(uint256 newCount);

    /// @notice Emitted when ownership is transferred.
    /// @param newOwner The address that has become the new owner.
    event OwnerChanged(address indexed newOwner);

    /// @notice Emitted when a new ownership transfer is proposed.
    /// @param currentOwner The current owner proposing the transfer.
    /// @param proposedOwner The address proposed as the new owner.
    event OwnershipTransferProposed(address indexed currentOwner, address indexed proposedOwner);

    /// @notice Restricts access to the current owner.
    modifier onlyOwner() {
        require(msg.sender == owner, "Counter: not owner");
        _;
    }

    /// @notice Initializes the contract, setting the deployer as the owner.
    constructor() {
        owner = msg.sender;
    }

    /// @notice Increments the counter by one. Only callable by the owner.
    function increment() external onlyOwner {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by one. Reverts if counter is already zero.
    function decrement() external onlyOwner {
        require(count > 0, "Counter: already zero");
        count--;
        emit CountChanged(count);
    }

    /// @notice Proposes a new owner. The new owner must call `acceptOwnership` to complete transfer.
    /// @param newOwner The address to propose as the new owner.
    function proposeOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Counter: zero address");
        pendingOwner = newOwner;
        emit OwnershipTransferProposed(owner, newOwner);
    }

    /// @notice Accepts a pending ownership proposal. Must be called by the pending owner.
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "Counter: not pending owner");
        emit OwnerChanged(pendingOwner);
        owner = pendingOwner;
        pendingOwner = address(0);
    }

    /// @notice Resets the counter to zero. Only callable by the owner.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```
