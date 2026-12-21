# KNOWN LIMITATIONS & PENDING TASKS

## ✅ Z3 — Local snarkjs Groth16 circuit integration into gateway (verified locally)

**Status:** Completed; verified by local end-to-end tests only (no deployed public endpoint, no on-chain verifier, no benchmark).

**Implementation details:**
- [`circuits/TrustScoreProof.circom`](circuits/TrustScoreProof.circom) — Circom 2.2.3 Groth16 circuit implementing ERC-8259 trust score verification (88 non-linear constraints).
- [`circuits/prover.js`](circuits/prover.js) — Node.js subprocess prover using `snarkjs.groth16.fullProve` and `snarkjs.groth16.verify`.
- [`modules/zk_sigui.py`](modules/zk_sigui.py) — Async prover interface with zero silent fallback to simulated proofs. Returns typed `zk_error` on failure.
- [`modules/gateway.py`](modules/gateway.py) — 4 active endpoints updated to use the Groth16 circuit (local snarkjs prover):
  - `GET /api/zk-sigui/status`
  - `POST /api/zk-sigui/prove`
  - `POST /api/simulate-attack`
  - `POST /v2/evaluate?zk=true`

All 4 nominal cases and 3 controlled failure modes (missing zkey, missing wasm, constraint violation) pass with verified proof of execution via [`tests/test_zk_gateway.py`](tests/test_zk_gateway.py) and [`circuits/test_circuit.js`](circuits/test_circuit.js).

Tests were run locally against the FastAPI app (ASGI transport) and a local Node.js snarkjs process; no public RPC endpoint or on-chain deployment was tested. Performance metrics remain unmeasured.

---

## ℹ️ Local Test & Toolchain Scope

- **Root Python suite (`pytest -v`):** uses [`pyproject.toml`](pyproject.toml) (`testpaths = ["tests"]`). Tests requiring optional packages not installed in a minimal environment (`rlp` for raw EVM RLP decoding in [`tests/test_sigui_guard.py`](tests/test_sigui_guard.py), `base58` for DID tests in [`tests/test_vision_integration.py`](tests/test_vision_integration.py)) skip explicitly via `pytest.importorskip`.
- **Hosted SDK (`sdk/python/`):** run `pytest` from `sdk/python/` (uses [`sdk/python/pyproject.toml`](sdk/python/pyproject.toml)).
- **Smart contracts & UI:** [`tests/audit_erc8259/`](tests/audit_erc8259) requires `forge` (Foundry), [`contracts/starknet/`](contracts/starknet) requires `scarb`, [`contracts/aptos/`](contracts/aptos) requires `aptos`, and [`demo-ui/`](demo-ui) requires `npm install --legacy-peer-deps` (`next dev -p 3001`). On environments without these toolchains, those targets remain unverified locally.

---

## ⚠️ Sepolia Redeployment (pending)

The ERC-8259 contract at `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` is deprecated
(pre-PR #2137, privilege escalation risk). No compliant redeployment has been
executed yet. Until redeployed, all documentation marks this address as DEPRECATED.

---

## ℹ️ Starknet Grant (no action needed)

Starknet Foundation Seed Grant: **rejected** (generic rejection, no actionable
feedback). No next steps identified.

## ℹ️ Aptos Grant (action required, separate track)

Aptos Foundation: constructive feedback from Corey (July 3). Re-candidature
actionable in 3–4 weeks after:
1. Real testnet deployment with full 64-char tx hash archived
2. Public benchmark report (accuracy / FP / FN on sigui-depin-1m)
3. SDK Aptos TypeScript client (minimal — 50 lines)
4. At least 1 confirmed Aptos ecosystem partner (email evidence)

See full assessment: `.gemini/antigravity/brain/14f02cd7-0b64-4563-99b1-f608fb5edc5d/aptos_grant_assessment.md`
