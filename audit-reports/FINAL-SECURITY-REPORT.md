# Security Audit Report: test-audit-contract

**Project**: rdoria1/test-audit-contract  
**Repository**: https://github.com/rdoria1/test-audit-contract  
**Commit**: `7e589de1517fd758dfaad92118b510d747dc00b8`  
**Report Date**: 2026-04-13  
**Solidity Version**: `^0.8.19`  
**Audited By**: Automated security review (Slither, Aderyn, Mythril, Halmos, Forge, Trail of Bits skills, manual Claude review)

---

## Executive Summary

The `test-audit-contract` repository contains a single Solidity contract, `Counter`, consisting of 43 lines (30 SLOC). The contract implements a basic counter with owner-gated ownership transfer. The codebase is intentionally minimal and was created as a test target for automated audit tooling.

The most significant finding is a missing zero-address validation in `setOwner`, which allows the current owner to irreversibly lock the contract into a permanently bricked state — any subsequent call to `setOwner` (the only `onlyOwner` function) would revert forever. Beyond that, three functions (`increment`, `decrement`, `reset`) carry no access control, enabling any external account to freely manipulate the counter. While the current business logic has no direct fund risk, the unrestricted `reset` function represents a griefing vector that defeats the counter's entire purpose, and the unguarded `decrement` allows a denial-of-service when `count == 0` by forcing a revert under Solidity 0.8's overflow protection.

Testing quality is mixed: all 6 unit tests pass with 100% line and function coverage, but branch coverage is 0% — both critical branches (`decrement` at zero, `setOwner` to the zero address) are never exercised. No fuzz tests and no invariant tests exist. Documentation is sparse, with only partial `@notice` annotations and no architecture specification.

---

## Deployment Recommendation

> **DEPLOY WITH FIXES**

Resolve the missing zero-address check in `setOwner` (M-01) and add access controls to `reset` (M-02) before any production deployment. All remaining findings are Low or Informational severity.

---

## Scope

| Item | Value |
|------|-------|
| Repository | rdoria1/test-audit-contract |
| Git Commit | `7e589de1517fd758dfaad92118b510d747dc00b8` |
| Review Date | 2026-04-13 |
| Solidity Version | `^0.8.19` |
| Source Files | 1 (`src/Counter.sol`) |
| Total Lines | 43 |
| SLOC | 30 |
| Contracts | 1 (`Counter`) |
| External Dependencies | None (forge-std for tests only) |

---

## Review Methodology

The following tools and techniques were applied during this review:

| Tool | Version / Notes | Status |
|------|----------------|--------|
| **Slither** | 101 detectors, compiled with Foundry | Ran successfully |
| **Aderyn** | 88 detectors, solc v0.8.33 | Ran successfully |
| **Forge Tests** | 6 unit tests | Ran successfully |
| **Forge Coverage** | Line, statement, branch, function | Ran successfully |
| **Forge Gas Report** | Per-function gas usage | Ran successfully |
| **Forge Fuzz** | No fuzz tests exist in suite | No fuzz tests found |
| **Halmos** | Symbolic execution | No `check_`/`prove_` functions found |
| **Mythril** | Symbolic execution | Ran successfully — clean |
| **Surya** | Contract structure and visibility | Ran successfully |
| **Solhint** | Linting / style | No issues reported |
| **ToB Secure Workflow Guide** | 5-step workflow analysis | Applied |
| **ToB Entry Point Analyzer** | Attack surface mapping | Applied |
| **ToB Code Maturity Assessor** | 9-category maturity scoring | Applied |
| **ToB Audit Prep Assistant** | Audit readiness review | Applied |
| **ToB Guidelines Advisor** | 11-area best practices review | Applied |
| **Manual Claude Review** | Source code analysis, attack modeling | Applied |

---

## Findings Summary

| ID | Title | Severity | Confidence | Tools |
|----|-------|----------|------------|-------|
| M-01 | `setOwner` accepts `address(0)`, permanently locking the contract | Medium | High | Slither, Aderyn, ToB Guidelines, Manual |
| M-02 | `reset()` is unrestricted — any caller can zero the counter | Medium | High | Slither (vars-auth), ToB, Manual |
| L-01 | `decrement()` is unrestricted; DoS when `count == 0` | Low | High | Slither (vars-auth), ToB, Manual |
| L-02 | `increment()` is unrestricted | Low | Medium | Slither (vars-auth), ToB, Manual |
| L-03 | Centralization risk — single EOA owner with no recovery | Low | High | Aderyn L-1, ToB Guidelines |
| I-01 | Floating pragma `^0.8.19` with known compiler bugs | Informational | High | Slither `solc-version`, Aderyn L-5 |
| I-02 | `OwnerChanged` event address parameter not indexed | Informational | High | Slither `unindexed-event-address` |
| I-03 | PUSH0 opcode risk for non-mainnet/L2 deployments | Informational | Medium | Aderyn L-3 |
| I-04 | `onlyOwner` modifier used only once — consider inlining | Informational | Low | Aderyn L-2 |
| I-05 | 0% branch coverage — critical branches untested | Informational | High | Forge coverage |
| I-06 | No fuzz or invariant tests | Informational | High | Manual, ToB Maturity |

**Severity totals**: Critical: 0 | Medium: 2 | Low: 2 | Informational: 5 (+ 2 informational notes)

---

## Detailed Findings

---

### M-01 — `setOwner` Accepts `address(0)`, Permanently Locking the Contract

**File**: `src/Counter.sol:33–35`  
**Severity**: Medium  
**Confidence**: High  
**Found by**: Slither detector `missing-zero-check` (Low), Aderyn L-4, ToB Guidelines Advisor F-01 (High), confirmed by manual review

**Description**

`setOwner` transfers ownership to an arbitrary address supplied by the caller without validating that `newOwner != address(0)`:

```solidity
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;          // ← no zero-address check
    emit OwnerChanged(newOwner);
}
```

If the current owner — intentionally or by mistake — calls `setOwner(address(0))`, the `owner` state variable is set to `address(0)`. All subsequent calls to `onlyOwner`-protected functions (including `setOwner` itself) will revert permanently because `msg.sender` can never equal `address(0)`. There is no recovery mechanism.

**Impact**

Permanent loss of all privileged administration. The contract can never be re-owned after this mistake. In a production system this would permanently block any upgrade or administrative action.

**Recommended Fix**

```solidity
// Before
function setOwner(address newOwner) external onlyOwner {
    owner = newOwner;
    emit OwnerChanged(newOwner);
}

// After
function setOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    owner = newOwner;
    emit OwnerChanged(newOwner);
}
```

Additionally, consider a two-step transfer pattern (propose → accept) to guard against fat-finger mistakes:

```solidity
address public pendingOwner;

function proposeOwner(address newOwner) external onlyOwner {
    require(newOwner != address(0), "zero address");
    pendingOwner = newOwner;
}

function acceptOwnership() external {
    require(msg.sender == pendingOwner, "not pending owner");
    emit OwnerChanged(pendingOwner);
    owner = pendingOwner;
    pendingOwner = address(0);
}
```

---

### M-02 — `reset()` Is Unrestricted — Any Caller Can Zero the Counter

**File**: `src/Counter.sol:39–42`  
**Severity**: Medium  
**Confidence**: High  
**Found by**: Slither `vars-auth` printer (no `msg.sender` condition on `reset`), ToB Entry Point Analyzer (Tier A), ToB Secure Workflow Guide (M-1), ToB Guidelines Advisor F-03, manual review

**Description**

`reset()` is callable by any external account with no access control:

```solidity
/// @notice Unrestricted — anyone can reset
function reset() external {
    count = 0;
    emit CountChanged(0);
}
```

An adversary can front-run or grief any counter accumulation by resetting it at any time. This is explicitly noted in the source comment.

**Impact**

Complete denial-of-service against the counter's accumulated state. Any on-chain or off-chain system relying on `count` to track activity can be griefed at zero gas cost to the attacker (beyond transaction fees).

**Recommended Fix**

Gate `reset` with `onlyOwner` (or an appropriate role):

```solidity
function reset() external onlyOwner {
    count = 0;
    emit CountChanged(0);
}
```

---

### L-01 — `decrement()` Is Unrestricted; DoS When `count == 0`

**File**: `src/Counter.sol:27–30`  
**Severity**: Low  
**Confidence**: High  
**Found by**: Slither `vars-auth` (no `msg.sender` condition on `decrement`), ToB Entry Point Analyzer (Tier A, EP-A2), ToB Secure Workflow Guide (M-2), manual review

**Description**

`decrement()` has no access control. The function comment notes "Intentional underflow risk for auditor to catch." Under Solidity 0.8+, integer arithmetic reverts on underflow, so actual underflow cannot occur — but calling `decrement()` when `count == 0` will revert unconditionally. Additionally, anyone can call `decrement()` to reduce the count without authorization.

```solidity
function decrement() external {
    count--;    // reverts if count == 0 (Solidity 0.8 overflow check)
    emit CountChanged(count);
}
```

**Impact**

(a) Griefing: any attacker can reduce the counter at will. (b) When `count` reaches zero, any call to `decrement` will revert, creating a predictable denial-of-service condition for callers who depend on this function. An attacker can manipulate `count` to zero then repeatedly trigger reverts or render decrement unusable.

**Recommended Fix**

Add access control and/or a bounds check:

```solidity
function decrement() external onlyOwner {
    require(count > 0, "counter at zero");
    count--;
    emit CountChanged(count);
}
```

---

### L-02 — `increment()` Is Unrestricted

**File**: `src/Counter.sol:21–24`  
**Severity**: Low  
**Confidence**: Medium  
**Found by**: Slither `vars-auth` (no `msg.sender` condition on `increment`), ToB Entry Point Analyzer (Tier A, EP-A1), manual review

**Description**

`increment()` can be called by any external account, allowing arbitrary inflation of the counter:

```solidity
function increment() external {
    count++;
    emit CountChanged(count);
}
```

While less destructive than `reset` or `decrement`, unrestricted increment allows spam, griefing, and manipulation of any system depending on the counter's value.

**Impact**

Low — any attacker can inflate the count. Impact depends entirely on how the counter value is consumed downstream.

**Recommended Fix**

Add `onlyOwner` or a role-based check if the counter should only be incremented by authorized parties:

```solidity
function increment() external onlyOwner {
    count++;
    emit CountChanged(count);
}
```

---

### L-03 — Centralization Risk: Single EOA Owner With No Recovery

**File**: `src/Counter.sol:7, 12–15, 33–36`  
**Severity**: Low  
**Confidence**: High  
**Found by**: Aderyn L-1 (`Centralization Risk`), ToB Maturity Assessor (Decentralization: Weak/1), ToB Guidelines Advisor F-09, manual review

**Description**

The contract uses a single-address owner pattern with no multisig, no timelock, and no recovery path. If the owner's private key is lost or compromised, there is no way to transfer ownership.

**Impact**

Key loss → permanent loss of admin rights. Key compromise → adversary can call `setOwner` to take control.

**Recommended Fix**

For production deployment: use a multisig (e.g., Gnosis Safe) as the owner. For higher-value contexts, add a timelock to ownership changes.

---

### I-01 — Floating Pragma `^0.8.19` With Known Compiler Bugs

**File**: `src/Counter.sol:2`  
**Severity**: Informational  
**Confidence**: High  
**Found by**: Slither detector `solc-version` (Informational), Aderyn L-5 (`Unspecific Solidity Pragma`)

**Description**

```solidity
pragma solidity ^0.8.19;
```

The caret (`^`) allows compilation with any version `>=0.8.19 <0.9.0`. Slither reports that `^0.8.19` covers compiler versions with three known bugs:
- `VerbatimInvalidDeduplication`
- `FullInlinerNonExpressionSplitArgumentEvaluationOrder`
- `MissingSideEffectsOnSelectorAccess`

Floating pragmas also mean the deployed bytecode depends on which compiler version is actually used, making auditing harder.

**Recommended Fix**

Pin to a specific, up-to-date version without known bugs:

```solidity
pragma solidity 0.8.28;
```

---

### I-02 — `OwnerChanged` Event Address Parameter Not Indexed

**File**: `src/Counter.sol:10`  
**Severity**: Informational  
**Confidence**: High  
**Found by**: Slither detector `unindexed-event-address` (Informational)

**Description**

```solidity
event OwnerChanged(address newOwner);
```

The `newOwner` address is not indexed, making it impossible to efficiently filter `OwnerChanged` events by address in off-chain tooling (e.g., `eth_getLogs` with topic filters).

**Recommended Fix**

```solidity
event OwnerChanged(address indexed newOwner);
```

---

### I-03 — PUSH0 Opcode Risk for Non-Mainnet / L2 Deployments

**File**: `src/Counter.sol:2`  
**Severity**: Informational  
**Confidence**: Medium  
**Found by**: Aderyn L-3 (`PUSH0 Opcode`)

**Description**

Solidity `>=0.8.20` defaults to the Shanghai EVM target, which emits `PUSH0` opcodes. Some L2 chains and non-mainnet networks do not yet support `PUSH0`. If this contract is compiled with `solc >=0.8.20` and deployed to such a network, deployment will fail.

**Recommended Fix**

If deploying to L2s or non-mainnet networks, explicitly set the EVM target in `foundry.toml`:

```toml
[profile.default]
evm_version = "paris"
```

or pin the pragma to `0.8.19` exactly.

---

### I-04 — `onlyOwner` Modifier Used Only Once

**File**: `src/Counter.sol:12–15`  
**Severity**: Informational  
**Confidence**: Low  
**Found by**: Aderyn L-2 (`Modifier Invoked Only Once`)

**Description**

The `onlyOwner` modifier is defined and used exactly once (on `setOwner`). Aderyn and the Halmos/forge lint output both flag this as a code-size concern. Inlining the check would marginally reduce deployment gas.

**Recommended Fix**

Either inline the check or (preferably once more functions use it) add `onlyOwner` to `reset`, `increment`, and `decrement` as appropriate — making the modifier worth keeping.

---

### I-05 — 0% Branch Coverage — Critical Branches Untested

**File**: `test/Counter.t.sol` / `src/Counter.sol`  
**Severity**: Informational  
**Confidence**: High  
**Found by**: Forge coverage (`0.00% (0/2) branches`)

**Description**

Forge reports 0% branch coverage (0 of 2 branches covered) despite 100% line and function coverage. The two uncovered branches are:

1. `decrement()` when `count == 0` → should revert (underflow protection)
2. `setOwner(address(0))` → should not silently succeed (or should revert if M-01 is fixed)

These are exactly the two branches most relevant to the security findings in this report.

**Recommended Fix**

Add targeted branch tests:

```solidity
function test_DecrementRevertsAtZero() public {
    vm.expectRevert();
    counter.decrement();
}

function test_SetOwnerRejectsZeroAddress() public {
    vm.expectRevert("zero address");
    counter.setOwner(address(0));
}
```

---

### I-06 — No Fuzz Tests or Invariant Tests

**File**: `test/Counter.t.sol`  
**Severity**: Informational  
**Confidence**: High  
**Found by**: Manual review, ToB Maturity Assessor (Testing: Moderate/2), ToB Audit Prep

**Description**

The test suite contains only 6 unit tests. There are no fuzz tests for counter arithmetic, no invariant tests for state consistency, and no symbolic check functions for Halmos. Halmos explicitly reported: `ERROR No tests with --match-test '^(check|invariant)_.*'`.

Key invariants that should be tested include:
- `count` never underflows (revert safety)
- Only the current owner can change ownership
- After `reset()`, `count == 0` always holds

**Recommended Fix**

See `SUGGESTED-TESTS.sol` in this report package for fuzz and invariant test templates.

---

## Slither Results

**Slither version**: Ran with 101 detectors against 1 contract.  
**Result**: 3 findings, 0 medium/high.

| Detector | Severity | Confidence | Location | Description |
|----------|----------|------------|----------|-------------|
| `missing-zero-check` | Low | Medium | `src/Counter.sol:33–34` | `setOwner` does not validate `newOwner != address(0)` |
| `solc-version` | Informational | High | `src/Counter.sol:2` | `^0.8.19` covers buggy compiler versions |
| `unindexed-event-address` | Informational | High | `src/Counter.sol:10` | `OwnerChanged(address)` has no indexed parameters |

Slither's `vars-auth` printer revealed that `increment`, `decrement`, and `reset` all write to `count` with no `msg.sender` conditions. Only `setOwner` enforces an access check. Slither's `function-summary` printer confirmed `onlyOwner` is the sole modifier in use.

---

## Aderyn Results

**Aderyn version**: 88 detectors, compiled with solc v0.8.33.  
**Result**: 0 High, 5 Low findings.

| ID | Severity | Location | Title |
|----|----------|----------|-------|
| L-1 | Low | `src/Counter.sol:33` | Centralization Risk |
| L-2 | Low | `src/Counter.sol:12` | Modifier Invoked Only Once |
| L-3 | Low | `src/Counter.sol:2` | PUSH0 Opcode |
| L-4 | Low | `src/Counter.sol:34` | Address State Variable Set Without Checks |
| L-5 | Low | `src/Counter.sol:2` | Unspecific Solidity Pragma |

Aderyn L-4 corroborates Slither's `missing-zero-check` finding. Aderyn L-1 (Centralization Risk) correctly identifies the single-owner pattern as an operational risk.

---

## Other Tool Results

### Mythril (Symbolic Execution)
`The analysis was completed successfully. No issues were detected.`

Mythril found no exploitable vulnerabilities, including no reentrancy, no integer overflow, and no SWC-listed issues.

### Halmos (Formal Verification)
`ERROR No tests with --match-contract '' --match-test '^(check|invariant)_.*'`

No symbolic test functions (`check_*` / `prove_*` prefixed) exist in the test suite. Halmos was unable to perform formal verification.

### Surya (Contract Structure)
```
Counter
  [Pub] <Constructor>  #
  [Ext] increment      #
  [Ext] decrement      #
  [Ext] setOwner       #  (modifiers: onlyOwner)
  [Ext] reset          #
```

All non-constructor functions are `external` (state-changing). `setOwner` is the only function with a modifier. `increment`, `decrement`, and `reset` are fully unrestricted.

### Solhint
No issues reported.

### Forge Build (Compiler Warnings)
The forge lint emitted two notes:
- `unwrapped-modifier-logic`: The `onlyOwner` modifier body could be wrapped in a private function to reduce bytecode size.
- `unaliased-plain-import`: Test file imports should use named imports.

Neither constitutes a security risk.

---

## Test Coverage Assessment

**Source**: `forge coverage` output

| File | Lines | Statements | Branches | Functions |
|------|-------|-----------|----------|-----------|
| `src/Counter.sol` | 100% (16/16) | 100% (10/10) | **0% (0/2)** | 100% (6/6) |

All 6 unit tests pass. 100% line and function coverage is achieved, but **0% branch coverage** is a significant gap. The two uncovered branches correspond directly to the two highest-impact security findings:

1. **Branch 1**: `count == 0` in `decrement()` → underflow revert path (L-01)
2. **Branch 2**: `newOwner == address(0)` in `setOwner()` → zero-address path (M-01)

No fuzz tests exist. No invariant tests exist. Halmos found no formal verification tests.

**Gas Report Summary**:

| Function | Avg Gas |
|----------|---------|
| `increment` | 40,538 |
| `decrement` | 22,868 |
| `setOwner` | 26,126 |
| `reset` | 22,820 |
| `count` (view) | 2,402 |
| `owner` (view) | 2,552 |

Deployment: 376,831 gas / 1,486 bytes.

---

## Trail of Bits Assessment Summary

### Maturity Scorecard (9 Categories, 0–4 Scale)

| Category | Score | Verdict |
|----------|-------|---------|
| Arithmetic | 2 | Moderate — implicit 0.8 guards only; 0% branch coverage |
| Auditing | 2 | Moderate — events present but not indexed; no monitoring infra |
| Authentication / Access Controls | 2 | Moderate — `onlyOwner` correct but zero-address bricking and unrestricted `reset` unaddressed |
| Complexity Management | 4 | Strong — all functions ≤3 lines, cyclomatic complexity 1 throughout |
| Decentralization | 1 | Weak — single owner EOA, no timelock, no multisig, `reset` griefable by anyone |
| Documentation | 2 | Moderate — partial `@notice` only; no `@param`, no `@return`, no architecture docs |
| Transaction Ordering Risks | 3 | Satisfactory — no financial MEV; `reset` griefable via mempool |
| Low-Level Manipulation | 4 | Strong — zero assembly, zero external calls, Mythril clean |
| Testing & Verification | 2 | Moderate — 100% line/function coverage; 0% branch; no fuzz; no invariants |
| **Overall** | **22/36 (61%)** | **Moderate** |

### Entry Point Analysis Summary

| Category | Count | Functions |
|----------|-------|-----------|
| Public (Unrestricted) | 3 | `increment`, `decrement`, `reset` |
| Role-Restricted (onlyOwner) | 1 | `setOwner` |
| Contract-Only | 0 | — |
| **Total** | **4** | |

The `constructor` is not listed as an entry point (deployment-only). Three of four state-changing functions have no access restriction.

### Audit Readiness
Overall readiness: **Moderate**. The codebase is buildable, cleanly compiled, and statically analyzed. The primary gaps before a formal engagement would be: (1) resolving M-01 and M-02, (2) adding branch-covering tests, (3) adding at least one fuzz test per critical function, and (4) completing NatSpec documentation.

### Guidelines Compliance
Ten guidelines violations were identified (3 High, 4 Medium, 3 Low priority). The highest-priority items are:
- **F-01 (High)**: `setOwner(address(0))` permanently bricks `onlyOwner`
- **F-02 (High)**: `decrement()` has no explicit underflow guard or access control
- **F-03 (High)**: `reset()` is completely unrestricted

---

## Domain-Specific Security Assessments

### Access Control Assessment

The contract uses a minimal, hand-rolled `onlyOwner` pattern. The modifier itself is correctly implemented (checks `msg.sender == owner`), but its application is incomplete:

| Function | Access Control | Risk |
|----------|---------------|------|
| `increment` | None | Low — unrestricted counter inflation |
| `decrement` | None | Low/Medium — unrestricted counter reduction + DoS at zero |
| `setOwner` | `onlyOwner` | Medium — missing zero-address guard |
| `reset` | None | Medium — unrestricted counter zeroing |

The `constructor` correctly initializes `owner = msg.sender`. There is no role separation, no pause mechanism, and no multisig integration.

### Counter State Integrity Assessment

The core counter invariant — that `count` changes only through authorized operations — is violated by the unrestricted public exposure of `increment`, `decrement`, and `reset`. Any external actor can:
- Spam `increment` to overflow the counter (not possible — Solidity 0.8 reverts at `type(uint256).max + 1`)
- Call `decrement` when `count > 0` to reduce the count
- Call `reset` at any time to set `count = 0`

A well-designed counter should restrict at minimum `reset` to the owner.

### Arithmetic Safety Assessment

Solidity 0.8+ provides built-in overflow/underflow protection for all arithmetic operations. The `++` and `--` operators on `uint256` are fully guarded:
- `count++` at `type(uint256).max` → revert (overflow protection)
- `count--` at `0` → revert (underflow protection)

There is no custom arithmetic, no `unchecked` blocks, and no assembly. The arithmetic safety is considered satisfactory despite the 0% branch coverage gap.

---

## Attack Scenario Verdicts

The following 10 attack vectors were modeled against this contract:

| # | Attack Vector | Verdict |
|---|---------------|---------|
| 1 | **Reentrancy** | Not vulnerable — no external calls, no ETH transfers, no callbacks |
| 2 | **Access control bypass** | Partially vulnerable — `increment`, `decrement`, `reset` have no access control by design |
| 3 | **Front-running / MEV** | Partially vulnerable — `reset` can be front-run to grief counter accumulation |
| 4 | **Replay attacks** | Not applicable — no signatures |
| 5 | **Fund drainage** | Not applicable — contract holds no ETH or tokens |
| 6 | **Callback manipulation** | Not applicable — no callbacks or external calls |
| 7 | **Impersonation / spoofing** | Not vulnerable — `onlyOwner` modifier correctly validates `msg.sender` |
| 8 | **Denial of service** | Vulnerable — `decrement` can be used to force `count` to zero, making `decrement` revert permanently; `reset` can deny accumulated state |
| 9 | **Admin/privilege escalation** | Vulnerable (M-01) — owner can call `setOwner(address(0))` to permanently surrender all admin rights |
| 10 | **Input manipulation** | Vulnerable (M-01) — `setOwner` accepts zero-address input without validation |

---

## Appendix: Tool Availability

| Tool | Status | Notes |
|------|--------|-------|
| Slither | Available | Ran with Foundry compilation, 101 detectors |
| Aderyn | Available | Ran with solc v0.8.33, 88 detectors |
| Forge (tests) | Available | 6 tests, all pass |
| Forge (coverage) | Available | 100% line/function, 0% branch |
| Forge (gas report) | Available | Per-function gas reported |
| Forge (fuzz) | Available | No fuzz tests exist in test suite |
| Halmos | Available | No `check_`/`prove_` functions found |
| Mythril | Available | Completed successfully, no issues |
| Surya | Available | Contract structure described |
| Solhint | Available | No issues reported |
| ToB Secure Workflow Guide | Available | Applied |
| ToB Entry Point Analyzer | Available | Applied |
| ToB Code Maturity Assessor | Available | Applied |
| ToB Audit Prep Assistant | Available | Applied |
| ToB Guidelines Advisor | Available | Applied |
