# 🛡️ Sigui × NexusMind — The Multichain DePIN Security Oracle

[![Contributions Welcome](https://img.shields.io/badge/contributions-welcome-brightgreen.svg?style=flat)](CONTRIBUTING.md)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg?style=flat)](CONTRIBUTING.md)
[![PyPI Downloads](https://img.shields.io/badge/PyPI-122%20downloads%20(excl.%20mirrors%2C%20since%20Jun%202026)%20%C2%B7%2025%2F30d-blue.svg)](https://pypi.org/project/sigui-sdk/)
[![HuggingFace LoRA Adapter](https://img.shields.io/badge/🤗%20HuggingFace-Imina--Na--V2%20LoRA-orange.svg)](https://huggingface.co/Ibonon/imina_na_v2_lora)
[![ERC-8259 Sepolia](https://img.shields.io/badge/ERC--8259-Sepolia%20(Deprecated)-red.svg)](https://sepolia.etherscan.io/address/0x3806aeb76eDD2E22D3cF66A163113c4b24243b29)
[![Vision](https://img.shields.io/badge/🔮%20Vision-5%20Pillars-ff6b35.svg)](VISION.md)
[![npm version](https://img.shields.io/npm/v/erc-8259?label=erc-8259&color=red)](https://www.npmjs.com/package/erc-8259)
[![npm downloads](https://img.shields.io/npm/dw/erc-8259?label=npm%20downloads&color=blue)](https://www.npmjs.com/package/erc-8259)
[![Cairo 2.8.4](https://img.shields.io/badge/Starknet%20Cairo%202.8.4-8%2F8%20Passing-brightgreen.svg)](contracts/starknet)

> [!WARNING]
> **⚠️ DEPRECATED CONTRACT** — The Vyper contract deployed at `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` predates ERC-8259 PR #2137 and does NOT include `verification_expiry`, `get_effective_tier`, or incident lifecycle (`retract_attack`/`resolve_attack`). It accepts `verification_tier` directly at registration (privilege escalation risk). **DO NOT use this address in production or as a reference implementation.** No compliant redeployment has been executed yet.

> **"NexusMind is the network. Sigui is the law."**

Sigui is a decentralized security infrastructure (DePIN) for AI agents, now fully integrated with **NexusMind**, a Real P2P distributed intelligence mesh network. Utilizing the massive parallel power of AMD MI300X GPUs, Sigui detects on-chain threats via visual graph analysis, while NexusMind orchestrates real-time decentralized compute nodes.

In < 50ms, the 5-layer Risk Engine, **Imina Na V2** vision LoRA adapter (published training dataset: 1,000,000 examples), and MemoClaw memory return a verdict: `ALLOW / BLOCK / ESCALATE`. Blocked attacks are permanently recorded in `ThreatRegistry` on Arc L1 (*legacy `ThreatRegistry.vy` pending ERC-8259 lifecycle redeployment*). The loop is fully closed. Zero human intervention.

---

## 🚀 Start here: `sigui-guard` — a verdict in 5 minutes

**One function. One verdict. No blockchain.**

`sigui-guard` answers a single question: *is this agent action safe?* It returns
`ALLOW`, `BLOCK` or `ESCALATE` **offline** — no wallet, no private key, no DID, no
registration, no network call. The local engine is pure Python standard library:
**zero runtime dependencies**.

```bash
pip install ./packages/sigui-guard
```

```python
from sigui_guard import check_action

verdict = check_action(
    action_type="transfer",   # "transfer", "swap", "contract_interaction", ...
    amount_usd=500,           # amount in USD
    destination="0xabc...",   # target address / identifier
)

if verdict.blocked:           # the only field you must enforce
    raise RuntimeError(verdict.reason)
```

That is the entire integration — no key, no wallet, no `await`, no network. The
first call returns a real verdict. Executable proof (one `ALLOW`, one `BLOCK`,
with measured latency):

```bash
python packages/sigui-guard/examples/quickstart.py
```

- Package source → [`packages/sigui-guard/`](packages/sigui-guard)
- Full SDK docs → [`packages/sigui-guard/README.md`](packages/sigui-guard/README.md)
- Framework examples → [CrewAI](packages/sigui-guard/examples/crewai_integration.py) · [LangGraph](packages/sigui-guard/examples/langgraph_integration.py)

**Parity, not a forked rewrite:** the local engine reproduces the platform's
decision algorithm case-for-case — [`tests/test_engine_parity.py`](tests/test_engine_parity.py)
fails on any divergence. It does **not** detect advanced on-chain topologies
(`DRAIN_STAR`, `MIXING_CHAIN`, `COORDINATED_CLUSTER`); those require the
advanced layer below.

---

## 🔮 Advanced layer: portable on-chain reputation (ERC-8259 · ZK · multichain)

Everything below is **optional**. `sigui-guard` works fully offline. This layer
adds cryptographic agent identity, ZK verification, on-chain threat registries
and portable reputation across chains, consumed through
`check_action(engine="hosted")` — never as a prerequisite.

## 🌐 NEW: NexusMind Real P2P Mesh Network
Sigui's network layer has been completely overhauled with **NexusMind**. Instead of a mock simulation, the system now runs a **real WebSockets P2P topology**.

### Core NexusMind Features
- **Real P2P Nodes (`nexus_worker.py`)**: Individual Python processes act as compute nodes, running actual asynchronous Proof-of-Work hashing and Matrix/Prime calculations.
- **Tracker & Gossip Protocol**: The Sigui Gateway doubles as a Bootstrap Tracker. Nodes announce their ports, receive the peer list, and gossip tasks to one another.
- **Scientific Network Telemetry**: The UI visualizes real-time network health, monitoring **Spectral Radius**, **Information Entropy (nats)**, and **Variance** to predict and prevent informational collapse.
- **Cinematic CRT Dashboard**: The Next.js dashboard features a new "Network" view with an Echarts Force-Directed Map, live WebSockets terminal feed, and a hacker-style CRT overlay.

---

## 🛠️ Recent Updates (2026-06-05)

### ⛓️ Multichain Smart Contracts
- **Starknet (Cairo 2.8.4)**:
    - Complete refactor of `agent_reputation.cairo` with enhanced event structures.
    - Implementation of robust saturating math for reputation delta calculations.
    - Updated `Scarb.toml` to use `audited` libfuncs for production readiness.
- **Aptos (Move)**:
    - Optimized `threat_registry.move` by streamlining oracle validation.
    - Standardized naming conventions in `reputation_tests.move` (e.g., `total_agents`).

### 🖥️ Dashboard & UI (Next.js)
- **New Modules**: Added "Swarm Multi-Agent Intelligence" and "System Logs" live streaming panels.
- **UX Overhaul**: Improved layout density with 48px grid spacing and refined typography.
- **Navigation**: Renamed "P2P Network" to "Network" to reflect the broader Sigui × NexusMind integration.

### 🔌 Ecosystem
- **OpenClaw Plugin**: Released version `1.0.0` of the Sigui Security skill, enabling AI agents to query the risk engine directly.

---

## 🌟 Agent Identity System (ERC-8259 — Draft; Sepolia contract deprecated)
Sigui includes a revolutionary Agent DID (Decentralized Identity) system that solves the fundamental problem of agent identity verification: reputation is cryptographically bound to identity, not disposable wallets.

- **Portable Reputation**: Reputation follows identity across wallets/chains.
- **Multi-Tier Verification**: Bronze → Silver → Gold → Platinum verification levels.
- **6-Factor Scoring**: Identity (25%) + Transactions (30%) + Verification (20%) + Cross-chain (10%) + Threat Intel (10%) + Insurance (5%).
- **Specification status — Draft**: ERC-8259 is a Draft in `ethereum/ERCs`. PRs #2137, #2138, #2139 and #2142 are merged into `master`; it is not Review, not Final, and has not been ratified or endorsed by the Ethereum Foundation. The [`isActive` gate fix (PR #2142)](https://github.com/ethereum/ERCs/pull/2142) makes `getEffectiveTier`, `isVerified` and `calculateTrustScore` return 0 / false for inactive agents. npm package `erc-8259@1.3.0` and later (current 1.3.1) include this fix.

### 📍 Contract Deployment Status (Sepolia — Deprecated)

> [!CAUTION]
> ⚠️ **DEPRECATED CONTRACT — DO NOT USE IN PRODUCTION**  
> The Vyper contract deployed at `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` predates ERC-8259 PR #2137 and does NOT include `verification_expiry`, `get_effective_tier`, or incident lifecycle (`retract_attack`/`resolve_attack`). It accepts `verification_tier` directly at registration (privilege escalation risk). DO NOT use this address in production or as a reference implementation. No compliant redeployment has been executed yet.

| Network | Contract | Status | Address |
|---|---|---|---|
| Ethereum Sepolia | ERC-8259 AgentRegistry | ⚠️ **DEPRECATED (Pre-PR #2137)** | [`0x3806aeb76eDD2E22D3cF66A163113c4b24243b29`](https://sepolia.etherscan.io/address/0x3806aeb76eDD2E22D3cF66A163113c4b24243b29) |

### 🛡️ Smart Contract Guard: `erc-8259` (2-Line Integration)
Protect any DeFi vault, liquidity pool, or smart contract from rogue autonomous agents with **2 lines of Solidity**:

```bash
npm install erc-8259
```

```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC8259Guard} from "erc-8259/ERC8259Guard.sol";

contract ProtectedVault is ERC8259Guard {
    constructor(address threatRegistry) ERC8259Guard(threatRegistry, address(0)) {}

    // 🔒 Attackers flagged in the decentralized registry are reverted instantly
    function withdrawLiquidity(uint256 amount) external onlySafeAgent {
        // Safe execution
    }

    // 🌟 Require verified agent tier for high-value operations
    function executeLargeTrade(uint256 amount) external onlyVerifiedAgent {
        // High-value execution
    }
}
```

| Modifier | Effect |
|---|---|
| `onlySafeAgent` | Reverts if `msg.sender` is listed as an attacker in `IThreatRegistry` |
| `onlyVerifiedAgent` | Requires caller to be safe **and** hold a registered verification tier (`Tier > 0`) |
| `minTrustScore(threshold)` | Enforces a minimum trust score (0 to 1000 basis points, e.g. 700 = 70.0%) |

---

## 🧠 Imina Na — The Vision Oracle
Traditional security engines use simple thresholds. Imina Na sees the attack topology.
- **Adapter**: [Ibonon/imina_na_v2_lora](https://huggingface.co/Ibonon/imina_na_v2_lora) — LoRA adapter (PEFT LoRA, r=16, α=32, target modules `q_proj`, `k_proj`, `v_proj`, `o_proj`)
- **Base model (per `adapter_config.json`)**: `unsloth/qwen2-vl-7b-instruct-unsloth-bnb-4bit` (the Hub model card lists `Qwen/Qwen2-VL-7B-Instruct`)
- **Training dataset (published)**: [Sigui DePIN-1M](https://huggingface.co/datasets/Ibonon/sigui-depin-1m) — 1,000,000 labeled transaction graph topologies · [![Zenodo preprint DOI (not peer-reviewed)](https://zenodo.org/badge/DOI/10.5281/zenodo.20550562.svg)](https://doi.org/10.5281/zenodo.20550562)
- **Hardware**: AMD MI300X (ROCm stack) for training and inference
- **Patterns detected**: `DRAIN_STAR`, `MIXING_CHAIN`, `COORDINATED_CLUSTER`

### Architecture Choice: Why 7B over 2B?

> Le choix du 7B par rapport au 2B est dicté par la nécessité de capturer des topologies complexes (drain stars, mixing chains) qui exigent une capacité de raisonnement spatial et sémantique supérieure, tout en restant inférable en <50ms sur AMD MI300X.

The **7B parameter scale** provides the model with sufficient attention heads and depth to distinguish between subtly different multi-hop transaction graphs. The 2B variant was evaluated early in development but consistently failed to differentiate `DRAIN_STAR` (many-to-one convergence with peer senders ≥4) from `COORDINATED_CLUSTER` patterns when graph density exceeded 15 nodes. The 7B variant, with LoRA applied at rank r=16 and scaling factor α=32 on `{q_proj, k_proj, v_proj, o_proj}`, achieves the necessary spatial reasoning depth while the LoRA adapters keep the inference footprint minimal — preserving the <50ms SLA on AMD MI300X.

---

## ⚡ 30-Second Architecture
```text
AI Agent ──── POST /evaluate ($0.001) ────────────────────────────────────┐
                                                                          │
         ┌───────────────────────────────────────────────────────────┐    │
         │  Sigui × NexusMind Core                                   │    │
         │                                                           │    │
         │  ① Agent DID Check    (cryptographic identity)            │    │
         │  ② Behavior Engine    (numpy, < 2ms)                      │    │
         │  ③ Anti-Splitting     (flow tracking, cumulative USDC)    │    │
         │  ④ Imina Na Vision    (AMD MI300X ROCm, < 50ms)           │    │
         │  ⑤ NexusMind P2P      (real-time compute delegation)      │    │
         │                                                           │    │
         │  PolicyBrain ←→ LangGraph ←→ CrewAI (self-critique)       │    │
         └───────────────────────────────────────────────────────────┘    │
                                                                          │
         ALLOW  ──────────────────────────────────────────────────────────┘
         BLOCK  ──── ThreatRegistry (Arc L1, legacy Vyper pending upgrade)
         ESCALATE ── Qwen2.5 (AMD MI300X) → Claude 3.5 fallback
```

---

## 🚀 Quick Start: Run the Real P2P Network

### Prerequisites
- Python 3.11+
- Node.js 18+

### 1. Launch the Sigui Gateway / Tracker
```bash
pip install -r requirements.txt
pip install websockets
uvicorn main:app --port 8000 --reload
# Gateway API: http://localhost:8000
```

### 2. Launch NexusMind P2P Workers
Open multiple terminal tabs to start real compute nodes:
```bash
# Terminal A (Port 8001)
export PORT=8001 && python nexus_worker.py

# Terminal B (Port 8002)
export PORT=8002 && python nexus_worker.py
```

### 3. Launch the Cinematic Dashboard
```bash
cd demo-ui
npm install --legacy-peer-deps
npm run dev
# Dashboard: http://localhost:3001
```

---

## 🆔 SDK Integration
Integrate Sigui into any agent in 3 lines of code (hosted/networked SDK; for offline zero-dependency checks use `sigui-guard` above):

```python
pip install sigui-sdk

from sigui import SiguiClient, AgentIdentity

# Create identity and connect to NexusMind Gateway
identity = AgentIdentity.create(agent_type="trading_bot", verification_tier="silver")

async with SiguiClient(api_url="http://localhost:8000") as client:
    await client.register_identity(identity)
    
    result = await client.evaluate_with_identity(
        amount=5.0,
        destination="0xRecipient",
        agent_did=identity.did
    )
    print(f"Verdict: {result.decision} — {result.processing_time_ms}ms")
```

---

## 📁 Project Structure
```text
Sigui/
├── main.py                         # FastAPI Gateway & Tracker
├── nexus_worker.py                 # Real P2P WebSockets Compute Node
├── packages/
│   └── sigui-guard/                # Zero-dep offline SDK (check_action)
├── modules/
│   ├── gateway.py                  # HTTP Routes & x402 middleware
│   ├── nexusmind_router.py         # P2P WebSockets Tracker & Orchestrator
│   ├── security_engine.py          # 5-layer risk engine (numpy)
│   ├── imina_na_vision.py          # Imina Na vLLM client (AMD MI300X)
│   ├── zk_sigui.py                 # Real Circom Groth16 prover interface
│   └── identity/                   # ERC-8259 Agent DID system
├── circuits/                       # Circom TrustScoreProof Groth16 circuit & prover.js
├── contracts/
│   ├── ethereum/
│   │   ├── ThreatRegistry.vy       # Arc L1 Attack Log (Legacy Vyper - Deprecated)
│   │   ├── Hogonat.vy              # Governance DAO
│   │   └── NexusMindSiguiBridge.vy # P2P Reputation Bridge
│   ├── starknet/                   # Cairo 2.8.4 contracts
│   └── aptos/                      # Move contracts
├── sdk/python/sigui/               # Hosted Python SDK (pip install sigui-sdk)
├── tests/                          # Pytest & Foundry (tests/audit_erc8259/) suites
└── demo-ui/                        # Next.js Live Dashboard (React, Echarts, Tailwind)
```

---

## 🌟 Vision: The AWS of Agent Trust
- **Phase 1 ✅ Agent Identity System** - Cryptographic identity for AI agents
- **Phase 2 ✅ NexusMind Integration** - Real P2P compute and topological metrics
- **Phase 3 🔄 Threat Intelligence Network** - Decentralized marketplace for attack patterns
- **Phase 4 🔄 Open Protocol Standard** - ERC-8259 AgentRegistry: Initial Sepolia deployment (`0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` — ⚠️ Deprecated pre-PR #2137) **DEPRECATED** (predates PR #2137). No compliant redeployment has been executed yet.
- **Phase 5 🔮 Edge Security & TinyML** - Pushing security to the absolute edge of the network.
  - **On-Chip Protection**: Ultra-quantized "Sigui Lite" models running directly inside Hardware Wallets (Ledger, Trezor) to proactively block malicious signatures (e.g., hidden `setApprovalForAll` drains) in an air-gapped environment.
  - **Autonomous DePIN & IoT**: Empowering constrained physical infrastructure and sensors to locally validate the security of their own on-chain micro-transactions without cloud latency.
  - **TEE Optimization**: Running pruned security oracles inside Trusted Execution Environments for cryptographically proven, zero-tamper AI inference.

> **The Goal:** By 2030, every AI agent that moves value goes through Sigui. We're building the trust infrastructure for the autonomous economy.

📌 **See the full strategic roadmap → [VISION.md](VISION.md)**

*Built for the Agentic Economy · Arc + Circle Hackathon · 2026*

---

## 🤝 Contributing

We believe the security of the agentic economy is a community effort. See [CONTRIBUTING.md](CONTRIBUTING.md) to get started — first-time contributors are warmly welcome.