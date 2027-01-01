# PRE-REVIEW — CHECKLIST (brouillons non postés)

## Projet de commentaire ethereum/ERCs#2415

> Please return ERC-8259 to Draft until the implementation fixes are merged and independently reviewed, and the 1.4.0 deployed sources are verified against the published source commit. The optional `Groth16Verifier.sol` component should be dropped from this proposal for now: the demo circuit is not bound to an on-chain state root and its existing proving/verifying artifacts are stale relative to the bounded circuit source. No claim of production-grade ZK verification is intended.

## Premier post réécrit pour Ethereum Magicians #28521 (brouillon)

> ERC-8259 proposes two interfaces: `IAgentIdentityRegistry` (`registerAgent`, `registerAgentFor`, `updateReputationScore`, `updateVerificationTier`, `deactivateAgent`, `reactivateAgent`, `getEffectiveTier`, `getAgentIdentity`, `getAgentByDID`, `isVerified`, `calculateTrustScore`) and `IThreatRegistry` (`recordAttack`, `retractAttack`, `resolveAttack`, `shareThreatPattern`, `isKnownAttacker`, `hasActiveThreat`, `getAttackRecord`, `getAgentAttackHistory`, `getIncidentSummary`, `assessTransactionRisk`). The reference package includes `ERC8259Guard`; it does not define `IAgentReputation` or `submitThreat`. The specification remains a Draft and the 1.4.0 Sepolia contracts are not this branch’s hardened release. Threat reporting is oracle-trust based, not consensus: integrations should require k-of-n independent reports for high-impact actions. Feedback on data model, expiration, identity binding and consumer safety is welcome.

## Human actions restantes

- Review/merge this branch, decide normative spec changes and submit updated ERC text; do not treat these ready-to-paste drafts as posted.
- Independently verify deployed 1.4.0 bytecode/source/compiler settings using commands below; update explorer listings only after evidence.
- Move Sepolia governance from EOA to audited multisig, then timelock: deploy multisig, verify owners/threshold, deploy timelock, propose and wait through delay, have multisig accept governance for both registries, verify on-chain governance addresses, revoke old EOA access, record txs. Do not execute this checklist in code.
- For ZK, regenerate circuit, R1CS, WASM, zkey after a documented trusted setup, verification key and Groth16Verifier; independently audit state-root binding before claiming security.
- Hugging Face `Ibonon/imina_na_v2_lora` card edits: make graph dataset sizes consistent (100k vs 1M, verify actual published artifact before deciding the claim); remove hardcoded 35.30 ms latency because the value was removed by commit `fc857dd`. This worker did not modify or publish the model card.
- Obtain independent security review and explicitly confirm compatibility/migration plan for proposed 2.0.0.

## Verification command templates (no execution/transaction)

Based on `packages/erc8259/deployments/sepolia-2026-12-29.json`, solc `0.8.24`, optimizer enabled, Cancun, constructor argument `0x965eC58346608e7ADd54f92497468b609571cbAA`, and source commit `8a150a3` (1.4.0 source):

```sh
forge verify-contract 0x9Aa17a35e7d089e081767236D53a08d8b9b17D83 packages/erc8259/contracts/AgentIdentityRegistry.sol:AgentIdentityRegistry --chain sepolia --compiler-version v0.8.24+commit.e11b9ed9 --optimizer-runs 200 --evm-version cancun --constructor-args $(cast abi-encode 'constructor(address)' 0x965eC58346608e7ADd54f92497468b609571cbAA)
forge verify-contract 0x86eb57adE8Eb02C3fAfE9f859c6FAbCDc2513Ec1 packages/erc8259/contracts/ThreatRegistry.sol:ThreatRegistry --chain sepolia --compiler-version v0.8.24+commit.e11b9ed9 --optimizer-runs 200 --evm-version cancun --constructor-args $(cast abi-encode 'constructor(address)' 0x965eC58346608e7ADd54f92497468b609571cbAA)
```

Run from a clean worktree at `8a150a3`; metadata settings/remappings must match deployment metadata, and the deployment JSON documents a Tenderly RPC but does not itself contain Standard JSON input or explorer API credentials. Sourcify exact command depends on deployed bytecode metadata and chosen verification server/API; do not invent a successful result. No credentials are included here.
