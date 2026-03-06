# Recommended Fixes: repo

**Date**: 2026-03-06
**Project**: repo / Counter.sol
**Commit**: 7e589de1517fd758dfaad92118b510d747dc00b8

Solidity code patches for all Critical and High severity findings. Each entry shows the before/after diff and a rationale.

---

## Fix 1 (Critical — F-01): Add Zero-Address Check in `setOwner`

**Finding**: Calling `setOwner(address(0))` permanently sets `owner` to `address(0)`, making the contract unrecoverable.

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
/// @notice Transfers contract ownership to `newOwner`.
/// @param newOwner The address to transfer ownership to. Must not be the zero address.
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "new owner is zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Recommended: Two-Step Transfer)

A two-step ownership transfer prevents accidental transfers to wrong addresses (typos, compromised addresses). The new owner must explicitly accept.

```solidity
address public pendingOwner;

event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
event OwnerChanged(address indexed newOwner);

/// @notice Initiates a two-step ownership transfer to `newOwner`.
/// @param newOwner The proposed new owner. Must not be the zero address.
function transferOwnership(address newOwner) external onlyOwner {
    require(newOwner != address(0), "new owner is zero address");
    pendingOwner = newOwner;
    emit OwnershipTransferStarted(owner, newOwner);
}

/// @notice Completes the ownership transfer. Must be called by the pending owner.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    address oldOwner = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(owner);
}
```

**Rationale**: The minimal fix closes the critical zero-address bricking path. The two-step pattern additionally prevents accidental transfers to wrong addresses (e.g., copy-paste errors, compromised external addresses). OpenZeppelin's `Ownable2Step` provides a battle-tested implementation of this pattern.

---

## Fix 2 (High — F-02): Add Access Control to `reset()`

**Finding**: Any address can call `reset()` and zero the counter at any time.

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

**Rationale**: The `onlyOwner` modifier (already defined in the contract) restricts this state-erasing operation to the contract owner. This is a one-line change. If the intention was truly to allow anyone to reset (e.g., in a game contract where reset is a user action), this should be documented and verified as intentional — but in that case, the `setOwner` architecture implies an owner-controlled model, which is inconsistent with an open `reset()`.

---

## Fix 3 (Medium — F-03): Explicit Guard in `decrement()` for Better Error Handling

**Finding**: `decrement()` when `count == 0` causes a Solidity 0.8 `Panic(0x11)` revert with no meaningful error message.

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
/// @notice Decrements the counter by 1. Reverts if count is already zero.
function decrement() external {
    require(count > 0, "count is zero");
    count--;
    emit CountChanged(count);
}
```

**Rationale**: This does not change the behavior (both before and after revert when `count == 0`), but the after version produces a readable revert reason instead of a raw panic code. This is important for integrators who must handle the revert and for debugging. It also makes the intention explicit: decrement below zero is not allowed.

---

## Full Patched Contract

The following shows the complete patched `Counter.sol` incorporating all Critical and High severity fixes plus the Low/Informational improvements:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.25;

/// @title Counter - A stateful counter with owner-controlled reset
/// @notice Allows anyone to increment or decrement a counter.
///         Only the owner can reset the counter or transfer ownership.
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 newCount);
    event OwnerChanged(address indexed newOwner);
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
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
        require(count > 0, "count is zero");
        count--;
        emit CountChanged(count);
    }

    /// @notice Initiates ownership transfer. Must be accepted by `newOwner`.
    /// @param newOwner The proposed new owner. Must not be the zero address.
    function transferOwnership(address newOwner) external onlyOwner {
        require(newOwner != address(0), "new owner is zero address");
        pendingOwner = newOwner;
        emit OwnershipTransferStarted(owner, newOwner);
    }

    /// @notice Accepts ownership transfer. Must be called by the pending owner.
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

**Changes from original**:
1. `pragma solidity ^0.8.25` — upgraded from ^0.8.19 (fixes F-04)
2. `pendingOwner` state variable added for two-step transfer
3. `OwnerChanged` event now has `indexed` address (fixes F-05)
4. `OwnershipTransferStarted` event added
5. `setOwner` replaced with `transferOwnership` + `acceptOwnership` two-step pattern (fixes F-01)
6. `reset()` now has `onlyOwner` modifier (fixes F-02)
7. `decrement()` now has explicit `require(count > 0)` guard (fixes F-03)
8. All functions have NatSpec `@notice` and `@param` (fixes F-07)
