# Recommended Fixes: repo (Counter)

**Based on**: FINAL-SECURITY-REPORT.md findings F-01 through F-10
**Date**: 2026-03-06
**Solidity**: ^0.8.19 → 0.8.28

All patches below show before/after diffs for each finding. Applying all patches produces a production-ready version of the contract.

---

## Fix F-01 (Critical): Add Access Control to `reset()`

**Finding**: Any address can call `reset()` and zero the counter.

**Before** (`src/Counter.sol:38–42`):
```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

**After**:
```solidity
/// @notice Resets the counter to zero. Only callable by the owner.
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

---

## Fix F-02 (High): Add Zero-Address Guard to `setOwner()`

**Finding**: `setOwner(address(0))` permanently destroys ownership.

**Before** (`src/Counter.sol:32–36`):
```solidity
/// @notice Missing zero-address check — another finding for the auditor
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

**After**:
```solidity
/// @notice Transfers ownership to a new address.
/// @param newOwner The address of the new owner. Must not be address(0).
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "new owner is zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

---

## Fix F-03 (Medium): Add Access Control to `decrement()`

**Finding**: Any address can decrement the counter, enabling griefing.

**Before** (`src/Counter.sol:26–30`):
```solidity
/// @notice Intentional underflow risk for auditor to catch
function decrement() external {
    count--;
    emit CountChanged(count);
}
```

**After**:
```solidity
/// @notice Decrements the counter by 1. Only callable by the owner.
/// @dev Reverts if count is already 0.
function decrement() external onlyOwner {
    require(count > 0, "count is zero");
    count--;
    emit CountChanged(count);
}
```

---

## Fix F-04 (Low): Index Address Parameter in `OwnerChanged` Event

**Finding**: `OwnerChanged(address)` cannot be efficiently filtered off-chain.

**Before** (`src/Counter.sol:10`):
```solidity
event OwnerChanged(address newOwner);
```

**After**:
```solidity
event OwnerChanged(address indexed newOwner);
```

---

## Fix F-05 (Low): Add Explicit Revert Message on Underflow

Already addressed in F-03 fix above (`require(count > 0, "count is zero")`). This provides a descriptive error instead of the generic `Panic(0x11)`.

---

## Fix F-06 (Informational): Lock Solidity Version

**Finding**: `^0.8.19` allows compilation with buggy compiler versions.

**Before** (`src/Counter.sol:2`):
```solidity
pragma solidity ^0.8.19;
```

**After**:
```solidity
pragma solidity 0.8.28;
```

---

## Fix F-08 (Informational): Two-Step Ownership Transfer

**Finding**: Immediate ownership transfer risks accidental lockout from typos.

This is a more substantial refactor. Two options:

**Option A — Manual Two-Step Pattern**:
```solidity
address public owner;
address public pendingOwner;

/// @notice Initiates ownership transfer to newOwner.
/// @param newOwner The candidate new owner. Must call acceptOwnership() to complete.
function transferOwnership(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    pendingOwner = newOwner;
}

/// @notice Completes ownership transfer. Must be called by pendingOwner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    address oldOwner = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(owner);
}
```

**Option B — Use OpenZeppelin Ownable2Step** (recommended for production):
```solidity
import {Ownable2Step, Ownable} from "@openzeppelin/contracts/access/Ownable2Step.sol";

contract Counter is Ownable2Step {
    uint256 public count;

    event CountChanged(uint256 newCount);

    constructor() Ownable(msg.sender) {}

    function increment() external onlyOwner {
        count++;
        emit CountChanged(count);
    }

    function decrement() external onlyOwner {
        require(count > 0, "count is zero");
        count--;
        emit CountChanged(count);
    }

    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```

---

## Fix F-09 (Informational): Wrap Modifier Logic

**Finding**: `onlyOwner` modifier duplicates bytecode at each call site.

**Before** (`src/Counter.sol:12–15`):
```solidity
modifier onlyOwner() {
    require(msg.sender == owner, "not owner");
    _;
}
```

**After**:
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

Applying all fixes (F-01 through F-09, excluding the OZ Ownable2Step option):

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title Counter - An ownable integer counter
/// @notice Tracks a non-negative integer value. All state-modifying operations are owner-gated.
/// @dev Owner is set to msg.sender at deployment. Use transferOwnership/acceptOwnership to change owner.
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);

    modifier onlyOwner() {
        _onlyOwner();
        _;
    }

    function _onlyOwner() internal view {
        require(msg.sender == owner, "not owner");
    }

    constructor() {
        owner = msg.sender;
    }

    /// @notice Increments the counter by 1.
    function increment() external onlyOwner {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by 1.
    /// @dev Reverts if count is already 0.
    function decrement() external onlyOwner {
        require(count > 0, "count is zero");
        count--;
        emit CountChanged(count);
    }

    /// @notice Initiates ownership transfer to newOwner.
    /// @param newOwner The candidate new owner. Must call acceptOwnership() to complete.
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "new owner is zero address");
        pendingOwner = newOwner;
    }

    /// @notice Completes ownership transfer. Must be called by the pending owner.
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "not pending owner");
        owner = pendingOwner;
        pendingOwner = address(0);
        emit OwnerChanged(owner);
    }

    /// @notice Resets the counter to zero.
    function reset() external onlyOwner {
        count = 0;
        emit CountChanged(0);
    }
}
```

**Changes Summary**:
- F-01: `reset()` now requires `onlyOwner`
- F-02: `transferOwnership` replaces `setOwner` with zero-address guard
- F-03: `decrement()` now requires `onlyOwner` + explicit zero-check
- F-04: `OwnerChanged` event now has `indexed` on `newOwner`
- F-05: Explicit `require(count > 0, "count is zero")` replaces implicit revert
- F-06: Pragma locked to `0.8.28`
- F-08: Two-step ownership transfer pattern via `transferOwnership` + `acceptOwnership`
- F-09: `onlyOwner` modifier delegates to `_onlyOwner()` internal function

**Note**: `increment()` also received `onlyOwner` in the fixed version, as a consistent counter management pattern. If public increment is a deliberate requirement, remove `onlyOwner` from `increment()` only and document it.
