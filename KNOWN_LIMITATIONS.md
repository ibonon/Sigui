# KNOWN LIMITATIONS & PENDING TASKS

## ⚠️ Z3 — DEMO ONLY — NOT SOUND / NOT FOR PRODUCTION

The proof is not bound to an on-chain state root; it proves only caller-supplied witness values. Existing `.r1cs`, `.wasm`, `.zkey`, verification key, generated verifier and proof fixtures are stale relative to circuit source until a new trusted setup and full artifact regeneration/review. Do not deploy or rely on these artifacts.

## Z3 — Local snarkjs Groth16 circuit integration into gateway (historical status, not soundness verification)

**Status:** Completed; verified by local end-to-end tests only (no deployed public endpoint, no deployed on-chain verifier, no registry-state binding — see issue #6, no benchmark).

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
- **Aptos local status (2026-12-22):** Move unit tests pass locally (`aptos move test`: 25 passed, 0 failed, CLI 9.7.0); the Move Prover was **not executed** in a valid configuration (exact toolchain errors: `expected at most version 3.5.6.0` with Boogie 3.5.8, `expected at most version 4.13.0` with Z3 5.5.0, and `VEREX_ROOT is not set` with `--lean`), so no proof is claimed; the devnet deployment is verifiable via REST for now (devnet is reset periodically and is not testnet), testnet is blocked; `packages/aptos-client-sigui` passes 6 Vitest tests and `tsc` build locally (Node 24.19.0 / npm 11.17.0).

---

## EIP-8037 gas impact estimate (not measured under EIP-8037)

The registry has no storage rewrite; `expiresAt` adds one `uint256` per incident and active-ID maintenance adds storage writes and bounded loops (maximum 32 active IDs per agent). Local Solc 0.8.24 / Foundry measurements (standard gas schedule, **not** EIP-8037):
- `AgentIdentityRegistry`: `9,497 B` runtime / `10,118 B` initcode; deploy `2,188,740` gas; `registerAgent` max `278,377` gas; `registerAgentFor` max `310,318` gas.
- `ThreatRegistry`: `6,359 B` runtime / `6,550 B` initcode; deploy `1,497,766` gas; `recordAttack` max `326,768` gas; `retractAttack` max `88,011` gas; `resolveAttack` max `85,235` gas.
EIP-8037 gas impact itself remains unmeasured in this audit; re-run benchmarks against the EIP parameters active at deployment.

## ⚠️ Sepolia Redeployment (pending)

The ERC-8259 contract at `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` is deprecated
(pre-PR #2137, privilege escalation risk). The legacy Vyper address remains deprecated. Solidity registries at `0x9Aa17a35e7d089e081767236D53a08d8b9b17D83` and `0x86eb57adE8Eb02C3fAfE9f859c6FAbCDc2513Ec1` were deployed at 1.4.0; this audited branch is not deployed there.

---

## ℹ️ Starknet Grant (no action needed)

Starknet Foundation Seed Grant: **rejected** (generic rejection, no actionable
feedback). No next steps identified.

## ℹ️ Aptos Grant (separate track — partial progress, blockers remain)

Aptos Foundation: constructive feedback from Corey (July 3). Re-candidature
actionable in 3–4 weeks after:
1. Real testnet deployment with full 64-char tx hash archived
   - **Partial — devnet done, testnet not done.** Real devnet deployment on 2026-12-22 recorded with full hashes, gas, versions and REST checks in [`contracts/aptos/deployments/devnet-2026-12-22.json`](contracts/aptos/deployments/devnet-2026-12-22.json): publish, `agent_reputation::initialize`, `threat_registry::initialize`, `register_agent`, `report_threat_entry` all returned `success: true` on `https://api.devnet.aptoslabs.com/v1/transactions/by_hash/<hash>`. Module address `0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581`. Aptos devnet is reset periodically, so this is a point-in-time record, not a testnet.
   - **Testnet blocked:** faucet requires Google/Firebase bearer authentication; unauthenticated `POST https://faucet-e2.testnet.aptoslabs.com/fund` returned HTTP 500. Testnet account `sigui_deployer` (`0x68b4c2d422df6576d9c1af0bd6639d03099d0db99cc2f62d6592e9886f6786a4`) created but unfunded. No testnet transaction hash exists; do not confuse the devnet hashes with testnet.
2. Public benchmark report (accuracy / FP / FN on sigui-depin-1m)
   - **Partial — rule-engine regression scenarios on a hand-authored corpus, not an evaluation on `sigui-depin-1m`.** [`benchmarks/run_benchmark.py`](benchmarks/run_benchmark.py) measures the rules-only `RiskEngine.score` + `DecisionEngine.decide` path on 40 scenarios (20 benign / 20 malicious) in [`benchmarks/scenarios.json`](benchmarks/scenarios.json), hand-written after reading the engine. Labels encode intended behavior, so accuracy measures conformance to those authored expectations, not real-world detection; the engine was not tuned for 100%. Archived real run [`benchmarks/results/latest.md`](benchmarks/results/latest.md) / [`latest.json`](benchmarks/results/latest.json) (base commit `fbfb362`): BLOCK-only accuracy 0.9750, TP 19, FP 0, TN 20, FN 1; BLOCK-or-ESCALATE accuracy 0.9750, TP 20, FP 1, TN 19, FN 0, precision 0.9524, recall 1.0, F1 0.9756; rules-only latency via `time.perf_counter` mean 0.2981 ms, median 0.2560 ms, p95 0.4208 ms on the recorded Windows run (400 measured actions, 10 iterations). The report lists per-category results, both misclassified scenarios (`malicious_18_gray_band_swap_escalate` FN at BLOCK-only; `benign_12_swap_ratio15_freq7` FP at BLOCK-or-ESCALATE), git commit, Python, platform and corpus SHA-256.
   - **Dataset not evaluated:** Hugging Face `Ibonon/sigui-depin-1m` (`qwen2_vl_real_data.jsonl` ≈260 MB, `images.tar` ≈10.8 GB) is not present locally and was not downloaded; no LLM/vision/on-chain latency is measured.
3. SDK Aptos TypeScript client (minimal — 50 lines)
   - **Minimal read-only client done.** [`packages/aptos-client-sigui/`](packages/aptos-client-sigui) (`@sigui/aptos-client`) wraps six views with `@aptos-labs/ts-sdk`: `getReputation`, `getTier`, `isActive`, `getAgentThreatCount`, `getThreatCount`, `isThreatValidated`. 6 Vitest tests pass, `tsc` build passes, and live devnet smoke test [`examples/devnet-smoke.mjs`](packages/aptos-client-sigui/examples/devnet-smoke.mjs) returned reputation 100, tier 0, active true, agentThreatCount 0, threatCount 1, threat1Validated false. Read-only (no wallet, signing, write payloads or npm publication).
4. At least 1 confirmed Aptos ecosystem partner (email evidence)
   - **Not done.** No confirmed Aptos ecosystem partner or email evidence yet.

Additional honest status: Move unit tests pass (25/25); the Move Prover was **not executed** in a valid configuration (exact toolchain errors: `expected at most version 3.5.6.0`, `expected at most version 4.13.0`, `VEREX_ROOT is not set`), so the `spec` blocks are unverified and no formal proof is claimed; no independent security audit has been performed.

See full assessment: `.gemini/antigravity/brain/14f02cd7-0b64-4563-99b1-f608fb5edc5d/aptos_grant_assessment.md`
