# Recommended Fixes: repo

**Project**: repo — Counter.sol
**Date**: 2026-03-06
**Findings Addressed**: H-01, H-02, H-03, M-01, M-02, I-01, I-02

This document provides Solidity code patches (before/after) for all Critical and High findings, plus Medium fixes.

---

## H-01 — Fix Unrestricted `reset()`

**Finding**: Any caller can zero the counter.

**Before** (`src/Counter.sol:38-42`):
```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

**After**:
```solidity
/// @notice Reset the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

---

## H-02 — Fix Unrestricted `increment()`

**Finding**: Any caller can inflate the counter.

**Before** (`src/Counter.sol:21-24`):
```solidity
function increment() external {
    count++;
    emit CountChanged(count);
}
```

**After**:
```solidity
/// @notice Increment the counter by 1. Only callable by the owner.
function increment() external onlyOwner {
    count++;
    emit CountChanged(count);
}
```

---

## H-03 — Fix Unrestricted `decrement()`

**Finding**: Any caller can deflate the counter.

**Before** (`src/Counter.sol:26-30`):
```solidity
/// @notice Intentional underflow risk for auditor to catch
function decrement() external {
    count--;
    emit CountChanged(count);
}
```

**After** (also fixes M-01 — precondition guard):
```solidity
/// @notice Decrement the counter by 1. Only callable by the owner.
/// @dev Reverts if count is already zero.
function decrement() external onlyOwner {
    require(count > 0, "Counter: count is zero");
    count--;
    emit CountChanged(count);
}
```

---

## M-01 — Fix Decrement Panic DoS (combined with H-03 above)

**Finding**: `count--` when `count == 0` produces opaque `Panic(0x11)`.

See H-03 fix above — the `require(count > 0, "Counter: count is zero")` guard is included in the H-03 patch.

---

## M-02 — Fix `setOwner(address(0))` Ownership Bricking

**Finding**: Setting owner to zero address permanently disables ownership.

### Option A — Simple Zero-Address Guard (Minimal Fix)

**Before** (`src/Counter.sol:32-36`):
```solidity
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

**After**:
```solidity
/// @notice Transfer ownership to a new address. Only callable by the owner.
/// @param newOwner The address of the new owner. Must not be the zero address.
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### Option B — Two-Step Ownership Transfer (Recommended for Production)

Add `pendingOwner` state variable and two-function transfer pattern to prevent accidental transfers:

```solidity
address public pendingOwner;

event OwnershipProposed(address indexed proposedOwner);
event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

/// @notice Propose a new owner. The proposed owner must accept.
/// @param newOwner The address being proposed as the new owner.
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: zero address");
    require(newOwner != owner, "Counter: already owner");
    pendingOwner = newOwner;
    emit OwnershipProposed(newOwner);
}

/// @notice Accept the ownership proposal. Only callable by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "Counter: not pending owner");
    address previousOwner = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnershipTransferred(previousOwner, owner);
}
```

---

## I-01 — Fix Compiler Version

**Finding**: ^0.8.19 contains known bugs.

**Before** (`src/Counter.sol:2`):
```solidity
pragma solidity ^0.8.19;
```

**After**:
```solidity
pragma solidity 0.8.28;
```

> Note: Use a fixed version rather than a range to ensure deterministic builds. Version 0.8.28 is the latest stable release without the bugs listed in the Slither finding.

---

## I-02 — Fix Unindexed Event Address

**Finding**: `OwnerChanged` address parameter not indexed.

**Before** (`src/Counter.sol:10`):
```solidity
event OwnerChanged(address newOwner);
```

**After**:
```solidity
event OwnerChanged(address indexed newOwner);
```

---

## Complete Fixed Contract

The following is the fully patched `Counter.sol` incorporating all fixes:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title Counter - A minimal on-chain counter with owner access control
/// @notice Tracks a uint256 counter. All state-modifying operations are owner-restricted.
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
        emit OwnerChanged(msg.sender);
    }

    /// @notice Increment the counter by 1.
    function increment() external onlyOwner {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrement the counter by 1. Reverts if count is zero.
    function decrement() external onlyOwner {
        require(count > 0, "Counter: count is zero");
        count--;
        emit CountChanged(count);
    }

    /// @notice Propose a new owner. New owner must call acceptOwnership().
    /// @param newOwner The proposed new owner address.
    function proposeOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Counter: zero address");
        require(newOwner != owner, "Counter: already owner");
        pendingOwner = newOwner;
        emit OwnershipProposed(newOwner);
    }

    /// @notice Accept the pending ownership proposal.
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "Counter: not pending owner");
        owner = pendingOwner;
        pendingOwner = address(0);
        emit OwnerChanged(owner);
    }

    /// @notice Reset the counter to zero.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```

**Changes summary**:
- All `increment`, `decrement`, `reset` now require `onlyOwner` (fixes H-01, H-02, H-03)
- `decrement` has precondition `require(count > 0)` (fixes M-01)
- `setOwner` replaced by two-step `proposeOwner` + `acceptOwnership` pattern (fixes M-02)
- `pragma solidity 0.8.28` (fixes I-01)
- `OwnerChanged` event address is `indexed` (fixes I-02)
- Constructor emits `OwnerChanged` for initial owner visibility
- Removed vulnerability-exposing NatSpec comments
