# ERC-8259 Trust Score Groth16 Zero-Knowledge Circuit

> [!WARNING]
> **DEMO ONLY — NOT SOUND / NOT FOR PRODUCTION.** Proofs are not bound to an on-chain state root (see issue #6). Existing zkey/verifier artifacts come from a local dev setup, not a multi-party trusted setup ceremony. Do not deploy or rely on these artifacts in production.

This directory contains a demo Zero-Knowledge circuit implementing the default formula of `AgentIdentityRegistry.calculateTrustScore()` (`tierBoosts = [0, 50, 100, 150, 200]`).

## 1. Specification & Draft Formula

The circuit models the exact formula merged in `ethereum/ERCs:master` (PR #2142 & PR #2143):

```solidity
function calculateTrustScore(address agent) external view returns (uint256) {
    if (!registry.isActive(agent)) {
        return 0;
    }
    uint8 tier = this.getEffectiveTier(agent);
    uint256 base = registry.getReputationScore(agent);
    uint256 score = base + (uint256(tier) * 50);
    return score > 1000 ? 1000 : score;
}
```

```solidity
function getEffectiveTier(address agent) external view returns (uint8) {
    if (!registry.isActive(agent)) {
        return 0;
    }
    if (block.timestamp > registry.getVerificationExpiry(agent)) {
        return 0;
    }
    return registry.getTier(agent);
}
```

## 2. Signals and Scope (v0 development circuit)

- **Public Signals** (Known to verifier / on-chain caller):
  - `trustScore`: The calculated trust score (0..1000).
  - `currentTimestamp`: Timestamp at evaluation time (UNIX seconds).
  - `agentAddress`: Agent identifier (field element representation).

- **Witness inputs** (prover-supplied, not confidential):
  - `isActive`: Boolean flag (0 = inactive, 1 = active).
  - `storedTier`: Base tier from registry (uint8).
  - `verificationExpiry`: Verification expiration timestamp.
  - `reputationScore`: Base reputation score (0..1000).

**Scope and privacy caveat (see [issue #6](https://github.com/ibonon/Sigui/issues/6))**:
this v0 circuit does **not** bind its witness to ERC-8259 registry state and
does **not** provide the privacy originally claimed. No registry state root or
storage proof is a public input, so a prover can choose the four witness values
freely and still obtain a valid proof for a chosen `trustScore`. Those inputs
also correspond to public registry getters, so they are not confidential from
an on-chain observer. A proof only demonstrates arithmetic conformance of
`trustScore` to prover-supplied inputs for `(currentTimestamp, agentAddress)`;
see §6.

## 3. Circuit Metrics & Constraints

Compiled with `circom 2.2.3`:
- Non-linear constraints: **88**
- Linear constraints: **7**
- Total wires: **99**
- Public inputs: **3**
- Private inputs: **4**

## 4. Benchmark Measurements (Local Hardware)

- **Proof Size**:
  - JSON format: **725 bytes**
  - EVM calldata / raw curve coordinates: **3 group elements** (2 in $G_1$, 1 in $G_2$) = **128 bytes** (compressed) / **256 bytes** (uncompressed)
- **Proof Generation Time**: **~850 ms**
- **Verification Time**: **~43 ms** (Node.js snarkjs) / **sub-millisecond** (Solidity pairing check)

## 5. Reproduction & Testing

```bash
# 1. Compile circuit
npm run compile

# 2. Run automated test suite (6 cases: positive, expired, inactive, fraud attempt, score tampering, corrupted proof)
npm test

# 3. Direct CLI verification
npx snarkjs groth16 verify verification_key.json public.json proof.json
```

## 6. On-chain (EVM) Verification

`contracts/erc8259/Groth16Verifier.sol` is the Solidity verifier exported by
snarkjs from `TrustScoreProof_final.zkey`:

```bash
node node_modules/snarkjs/build/cli.cjs zkey export solidityverifier \
  TrustScoreProof_final.zkey ../contracts/erc8259/Groth16Verifier.sol

# Regenerate the checked-in real proofs used by the Foundry test
node export_evm_fixture.js

# From the repository root
forge test --match-contract Groth16VerifierTest -vvv
```

The Foundry suite (`tests/audit_erc8259/Groth16Verifier.t.sol`) verifies real
Groth16 proofs on the EVM (unexpired active agent and inactive agent) and
checks that forged public signals, tampered proof points and cross-scenario
replays are rejected.

**What this proves — and what it does not**

- **Verified:** the on-chain verifier checks Groth16 proof validity for the
  arithmetic relation encoded in `TrustScoreProof.circom` and the three public
  inputs `(trustScore, currentTimestamp, agentAddress)`. Nothing else is
  checked on-chain; the verifier contract does not read ERC-8259 storage.
- **No registry link ([issue #6](https://github.com/ibonon/Sigui/issues/6)):**
  there is no registry state root, storage proof or Merkle binding among the
  public inputs. Witness values are chosen by the prover, so a valid proof does
  **not** show that an agent's actual on-chain ERC-8259 state produced
  `trustScore`. A prover can construct valid proofs for arbitrary chosen state.
- **Local non-ceremonial setup:** `TrustScoreProof_final.zkey` (and
  `pot10_final.ptau`) are local development artifacts from a non-ceremonial
  setup; no multi-party ceremony transcript or contribution record is present
  in the repository. Toxic waste is therefore uncontrolled, and this zkey or
  verifier must not be used in production or for security-critical decisions.
- **Operational status:** the contract and Foundry tests are local artifacts;
  there is no deployed verifier or independent audit. Treat proofs as
  development/regression artifacts until issue #6 (registry binding) is fixed,
  a proper trusted setup is performed, and the verifier is audited/deployed.
