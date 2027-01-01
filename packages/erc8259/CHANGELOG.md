# Changelog - `erc-8259`

All notable changes to the `erc-8259` NPM package are documented here.

---

## [2.0.0] — unreleased (proposed, breaking ABI)
- Audit hardening: guarded registry addresses, bounded incident TTL/amount, revoked-oracle retraction rules, bounded verification validity, cleared tier on reactivation, nonpayable registration calls, ERC-165, EIP-712 deadline and ERC-1271 support.
- `registerAgentFor` gains `deadline`; `AttackRecord` gains `expiresAt`; `payable` removed; `string did` un-indexed; consumers must regenerate signatures and update selectors.
- `1.4.0` remains the published npm version and deployed Sepolia source, not these changes.

---

## [1.4.0] - 2026-12-29 (Published to npm; deployed on Sepolia)

### Added
- **`AgentIdentityRegistry.sol`**: Concrete, dependency-free Solidity reference implementation of `IAgentIdentityRegistry`, enforcing:
  - Strict Tier 0 / `reputationScore = 500` / `verificationExpiry = 0` initialization on registration.
  - Canonical DID binding (`did:agent:<chainId>:<lowercase 0x-prefixed address>`) to prevent DID front-running.
  - EIP-712 `registerAgentFor` with relayer binding, per-agent nonce (anti-replay), and EIP-2 signature malleability checks.
  - Role separation (`governance` with 2-step transfer, `isVerifier`, `isReputationOracle`), `AgentDeactivated` / `AgentReactivated` audit events, and T1-T8 invariants.
- **`ThreatRegistry.sol`**: Concrete, dependency-free Solidity reference implementation of `IThreatRegistry`, enforcing:
  - Role separation (`governance` with 2-step transfer, `isSecurityOracle`, `isResolver`).
  - Input bounds (`riskMilli <= 1000`, `layer` in `1..4`).
  - `ACTIVE -> RETRACTED / RESOLVED` lifecycle, `subject != msg.sender` on `resolveAttack` (even if subject holds a role), and O(1) attacker/summary reads.
- **`tests/audit_erc8259/ReferenceContracts.t.sol`**: 14 Foundry tests verifying the concrete contracts and end-to-end `ERC8259Guard` integration (31/31 tests passing across 5 suites).

### Changed
- **Aligned `IAgentIdentityRegistry.sol` with ERC-8259 PR #2415**:
  - Updated event signatures (`AgentRegistered`, `AgentUpdated`, `ReputationScoreUpdated`, `VerificationTierUpdated`) and removed non-standard `AgentDeactivated` / `AgentReactivated` events from the interface (kept on concrete `AgentIdentityRegistry.sol`).
  - Renamed `reason` parameter to `updateReason` in `updateReputationScore`.
  - Added `registerAgentFor`, `deactivateAgent`, and `reactivateAgent`.
- Updated `package.json` exports and `index.js` to expose `AgentIdentityRegistry.sol` and `ThreatRegistry.sol`.

### Published & Deployed
- Published to npm as `erc-8259@1.4.0` (verified live on `registry.npmjs.org`).
- Deployed and verified on Ethereum Sepolia (block `12433341`, see `deployments/sepolia-2026-12-29.json`):
  - `AgentIdentityRegistry`: `0x9Aa17a35e7d089e081767236D53a08d8b9b17D83` (tx `0x4eaa711dd1924fc82f8b695565850be3d43fb37f3f986da5d609f328010a3bdc`)
  - `ThreatRegistry`: `0x86eb57adE8Eb02C3fAfE9f859c6FAbCDc2513Ec1` (tx `0xf08b5e4a85e514df2138f19f51e5e901c0cadfb9837edb531475abd1a9aa5e5b`)

---

## [1.3.1] - 2026-11-08

### Corrected - Documentation Integrity

- **Corrected Aptos deployment status in README**: the "Live Deployments" table listed
  `agent_reputation` as "Active Testnet" at `0x833279d9…c828`. On-chain verification
  against the Aptos testnet REST API showed that no transaction was ever sent from
  that account (`sequence_number = 0`, no published modules) and the claimed
  transaction hashes do not exist on-chain.
- **Honest status**: testnet deployment was planned but not yet executed — no verified
  on-chain transactions exist. The README now marks Aptos as "Not deployed — source
  only"; the full 64-character transaction hash will be published upon actual deployment.
- No contract code changes in this release: `contracts/` content is identical to 1.3.0.

---

## [1.3.0] - 2026-11-04

### Security - CRITICAL

> **CRITICAL SECURITY FIX - UPGRADE IMMEDIATELY**:
> CRITICAL: deactivated agents were previously treated as verified by `getEffectiveTier()` and
> `calculateTrustScore()`, allowing banned or compromised agents to retain trust score and pass
> ERC8259Guard checks.
>
> Specifically, in versions prior to 1.3.0:
> - `getEffectiveTier(agent)` only checked `block.timestamp > verificationExpiry` but NOT `isActive`.<br/>
>   A deactivated agent (rogue or key-compromised) with an active, unexpired tier would still return
>   their tier level, not 0.
> - `isVerified(agent)` returned `true` for deactivated agents with unexpired tiers.
> - `calculateTrustScore(agent)` awarded the full tier-based multiplier (+100-400 pts) to deactivated
>   agents, allowing them to pass `minTrustScore()` guards in ERC8259Guard.
>
> **This flaw was present since v1.0.0. It was found by internal audit (C2), not raised by the community.**
> **Identified and fixed 2026-11-04.**

### Fixed
- `getEffectiveTier`: MUST return 0 if `isActive == false` OR `block.timestamp > verificationExpiry`
- `isVerified`: MUST return false for inactive agents (`isActive == false`)
- `calculateTrustScore`: MUST return 0 for inactive agents

---

## [1.2.1] - 2026-11-03

### Security Notice & Critical Desynchronization Resolution
> âš ï¸ **CRITICAL UPGRADE NOTICE FOR USERS OF v1.0.x / v1.1.0**:
> Package versions `1.0.0`, `1.0.1`, and `1.1.0` contained an out-of-date version of `IAgentIdentityRegistry.sol` that did NOT match the official Ethereum ERC-8259 specification.
> 
> Specifically, versions prior to 1.2.0:
> 1. **Missing `verificationExpiry`**: The `AgentIdentity` struct lacked the `uint256 verificationExpiry` field, preventing verification decay.
> 2. **Missing `getEffectiveTier`**: The interface lacked the `getEffectiveTier(address)` function, making it impossible to evaluate expiration dynamically.
> 3. **Critical Privilege Escalation Vector**: `registerAgent()` still accepted `uint8 verificationTier`, allowing newly registered agents to self-assign their verification tier upon registration.
>
> In v1.2.0+, `registerAgent(string did, bytes32 publicKey, string metadataURI)` strictly enforces the Tier 0 (UNVERIFIED) initialization invariant specified by the ERC-8259 Draft merged in PR #2137. Verification tier upgrades require an explicit authorized call to `updateVerificationTier(agent, newTier, validityPeriod)`.
>
> Any project using `erc-8259` v1.1.0 or lower MUST upgrade to v1.2.1 immediately.

### Fixed
- **NatSpec Parsing Error**: Resolved docstring tag parsing errors in `ERC8259Guard.sol` under strict `solc` compilers.
- **Spec alignment**: Aligned `packages/erc8259/contracts/` with the upstream ERC-8259 Draft (`ERCS/erc-8259.md`, PRs #2137, #2139).

---

## [1.2.0] - 2026-11-03

### Changed
- Reconciled `IAgentIdentityRegistry.sol` with upstream ERC-8259 (PR #2137, PR #2139).
- Removed `verificationTier` parameter from `registerAgent()`.
- Added `verificationExpiry` and `getEffectiveTier()`.
- Added explicit requirement in the ERC-8259 Draft for `calculateTrustScore()` to use `getEffectiveTier()`.
- Fixed NatSpec comment syntax in `ERC8259Guard.sol`.

---

## [1.1.0] - 2026-11-02

### Added
- Added incident lifecycle support in `IThreatRegistry.sol` (`IncidentStatus` enum, `retractAttack`, `resolveAttack`, `getIncidentSummary`) as specified in the ERC-8259 Draft (PR #2138).

---

## [1.0.1] - 2026-11-01

### Initial Release
- Initial published release of `erc-8259` interfaces and `ERC8259Guard.sol`.
