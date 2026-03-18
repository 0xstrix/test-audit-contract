# Recommended Fixes — repo (Counter Contract)

**Audit Reference:** FINAL-SECURITY-REPORT.md
**Date:** 2026-03-18
**Commit audited:** `7e589de1517fd758dfaad92118b510d747dc00b8`

This document provides Solidity code patches (before/after) for all Critical and High findings, plus recommended improvements for the remaining findings. Patches are designed to be minimal, non-breaking, and immediately applicable.

---

## Fix 1 — REPO-01 (Medium): Restrict `reset()` to Owner

**Finding:** `reset()` has no access control — any caller can zero the counter.
**File:** `src/Counter.sol:39–42`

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

**Change summary:** Add `onlyOwner` modifier to `reset()`. Update NatSpec to remove the intentional-audit-target language and accurately describe the function's behavior.

---

## Fix 2 — REPO-02 (Low): Add Zero-Address Guard to `setOwner()`

**Finding:** `setOwner()` accepts `address(0)`, enabling permanent ownership lockout.
**File:** `src/Counter.sol:33–36`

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
/// @notice Transfers ownership to `newOwner`. Cannot be set to the zero address.
/// @param newOwner The address of the new owner. Must not be address(0).
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: new owner is the zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

**Change summary:** Add `require(newOwner != address(0), ...)` as the first statement. Update NatSpec with accurate `@notice` and `@param` documentation.

---

## Fix 3 — REPO-03 (Informational): Correct Misleading NatSpec on `decrement()`

**Finding:** NatSpec falsely claims an underflow risk that Solidity 0.8+ eliminates.
**File:** `src/Counter.sol:26–30`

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
/// @notice Decrements the counter by 1. Reverts with an arithmetic panic if count is already 0.
function decrement() external {
    count--;
    emit CountChanged(count);
}
```

**Change summary:** Replace the misleading comment with an accurate description of runtime behavior. No code logic changes needed — Solidity 0.8+ checked arithmetic already handles this correctly.

---

## Fix 4 — REPO-04 (Informational): Pin Solidity Pragma

**Finding:** `^0.8.19` is a floating pragma that includes compilers with known bugs.
**File:** `src/Counter.sol:2`

### Before

```solidity
pragma solidity ^0.8.19;
```

### After

```solidity
pragma solidity 0.8.28;
```

**Change summary:** Pin to a specific Solidity version. Use the version configured in `foundry.toml` and validated by the test suite. As of this audit, `0.8.28` is the latest stable release without the flagged bugs.

---

## Fix 5 — REPO-05 (Informational): Index `OwnerChanged` Event Parameter

**Finding:** `OwnerChanged` event address parameter not indexed, making off-chain filtering inefficient.
**File:** `src/Counter.sol:10`

### Before

```solidity
event OwnerChanged(address newOwner);
```

### After

```solidity
event OwnerChanged(address indexed newOwner);
```

**Change summary:** Add `indexed` keyword to the `newOwner` parameter. This is a breaking ABI change for any off-chain consumers already subscribed to this event — update any frontends, subgraphs, or monitoring services accordingly.

---

## Fix 6 — REPO-06 (Informational): Implement Two-Step Ownership Transfer

**Finding:** Single-step ownership transfer allows accidental ownership loss via typos.
**File:** `src/Counter.sol:33–36`

This fix is more involved as it changes the ownership transfer API. It supersedes Fix 2 (which remains valid as a minimal fix).

### Before

```solidity
address public owner;

modifier onlyOwner() {
    require(msg.sender == owner, "not owner");
    _;
}

function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: new owner is the zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

### After (Two-Step Pattern)

```solidity
address public owner;
address public pendingOwner;

event OwnerProposed(address indexed proposedOwner);
event OwnerChanged(address indexed previousOwner, address indexed newOwner);

modifier onlyOwner() {
    require(msg.sender == owner, "Counter: not owner");
    _;
}

/// @notice Proposes a new owner. The proposed owner must call acceptOwnership() to complete the transfer.
/// @param newOwner The address being proposed as the new owner. Must not be address(0).
function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "Counter: proposed owner is zero address");
    pendingOwner = newOwner;
    emit OwnerProposed(newOwner);
}

/// @notice Accepts ownership. Must be called by the pending owner to complete the two-step transfer.
function acceptOwnership() external {
    require(msg.sender == pendingOwner, "Counter: not pending owner");
    address previousOwner = owner;
    owner = pendingOwner;
    pendingOwner = address(0);
    emit OwnerChanged(previousOwner, owner);
}
```

**Change summary:** Replace `setOwner` with a two-step `proposeOwner` + `acceptOwnership` pattern. The new owner must explicitly call `acceptOwnership()`, preventing accidental transfers to mistyped or inaccessible addresses. The updated `OwnerChanged` event now emits both old and new owner addresses (both indexed).

---

## Complete Fixed Contract

Below is the fully patched `Counter.sol` incorporating all fixes:

```solidity
// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

/// @title Counter - A counter with owner-gated privileged operations
/// @notice Provides increment, decrement, and owner-only reset functionality
/// @dev Uses a two-step ownership transfer to prevent accidental ownership loss
contract Counter {
    uint256 public count;
    address public owner;
    address public pendingOwner;

    event CountChanged(uint256 newCount);
    event OwnerProposed(address indexed proposedOwner);
    event OwnerChanged(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "Counter: not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnerChanged(address(0), msg.sender);
    }

    /// @notice Increments the counter by 1.
    function increment() external {
        count++;
        emit CountChanged(count);
    }

    /// @notice Decrements the counter by 1. Reverts with an arithmetic panic if count is already 0.
    function decrement() external {
        count--;
        emit CountChanged(count);
    }

    /// @notice Proposes a new owner. The proposed owner must call acceptOwnership() to finalize.
    /// @param newOwner The address being proposed as the new owner. Must not be address(0).
    function proposeOwner(address newOwner) external onlyOwner {
        require(newOwner != address(0), "Counter: proposed owner is zero address");
        pendingOwner = newOwner;
        emit OwnerProposed(newOwner);
    }

    /// @notice Accepts ownership. Must be called by the address set via proposeOwner().
    function acceptOwnership() external {
        require(msg.sender == pendingOwner, "Counter: not pending owner");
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

## Migration Notes

1. **Event ABI change (REPO-05 + REPO-06):** The `OwnerChanged` event signature changes from `OwnerChanged(address)` to `OwnerChanged(address indexed, address indexed)`. Update all off-chain event listeners, subgraphs, and monitoring alerts.

2. **`setOwner` → `proposeOwner` + `acceptOwnership`:** Any scripts or tooling that call `setOwner()` must be updated to call the two-step flow.

3. **`reset()` now restricted:** If any external scripts or contracts relied on calling `reset()` without being the owner, they will need to be updated or the contract redesigned.

4. **Constructor now emits `OwnerChanged`:** Deployment scripts may need to account for the initialization event in their deployment verification logic.
