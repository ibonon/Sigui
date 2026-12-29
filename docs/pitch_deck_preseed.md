# 🚀 Sigui Protocol — Pre-Seed Pitch Deck
## $250,000 – $500,000 Round

> *"We're building the native regulatory layer of the post-human economy.
> Every AI agent that moves value goes through Sigui."*

> **Note on figures:** market-size, ARR and ecosystem adoption figures in this deck are planning assumptions or third-party estimates, not independently verified in this audit. Technical figures marked with an asterisk are preliminary, unmeasured estimates; no benchmark artifact is published.

---

## Slide 1 — The Hook

**In 3 years, 80% of on-chain transactions will be initiated by AI agents, not humans.**

There is no trust infrastructure for this.  
No credit scoring. No identity verification. No security standard.  
**That's a $215B problem. We are the solution.**

---

## Slide 2 — The Problem

### The $150B DeFi Liquidity Trap

DeFi protocols hold $150B in TVL.  
They cannot lend a single dollar to an AI agent — not because agents are untrustworthy,
but because there is **no objective way to measure agent trustworthiness**.

- You can't seize an agent's collateral
- You can't pull its credit history
- You can't verify its identity across wallets

**Meanwhile:** 400,000+ ElizaOS agents have real wallets and real funds.
They want credit. They generate yield. **Nobody will lend to them.**

### The Security Vacuum

Every day, AI agents make millions of on-chain decisions — autonomous,
without human review. Without a security oracle:

- Coordinated drain attacks go undetected for hours
- Agent wallets are drained by social engineering
- Flash loan + agent combos create new attack vectors nobody has defenses against

---

## Slide 3 — The Solution

### Sigui: Three Products, One Protocol

```
┌─────────────────────────────────────────────────────────┐
│  SIGUI PROTOCOL                                         │
├─────────────────┬───────────────────┬───────────────────┤
│  🛡️ Security     │  🏦 Credit Score   │  🔐 ZK-Sigui      │
│  Oracle          │  Engine            │  (Coming Q3 2026) │
├─────────────────┼───────────────────┼───────────────────┤
│  $0.001/eval     │  BPS on loans      │  Enterprise tier  │
│  Real-time       │  ERC-8259 score    │  Zero-knowledge   │
│  <50ms target*   │  0–1000 scale      │  proof system     │
│  ALLOW/BLOCK/    │  Dynamic limits    │  HFT-ready        │
│  ESCALATE        │  Rate adjustments  │  Strategy private │
└─────────────────┴───────────────────┴───────────────────┘
```

*<50ms is a preliminary, unmeasured estimate; no benchmark artifact is published.*

---

## Slide 4 — The Traction (Why We're Real)

| Metric | Status |
|---|---|
| 🟢 PyPI Downloads | **122 excluding mirrors since June 2026** — 25/30 days (pypistats, 2026-12-19) |
| ⚠️ Prototype Contract | **ERC-8259 on Sepolia (Legacy Vyper — Deprecated)** — `0x3806...3b29` (No compliant redeployment executed yet) |
| 🟡 AI Artifact | **Imina-Na V2 LoRA adapter** published (`Ibonon/imina_na_v2_lora`); A10G/Modal deployment not verified (roadmap) |
| 🟢 Dataset | **1,000,000** transaction graph topologies published on Hugging Face |
| 🟢 P2P Network | **NexusMind** — real WebSockets mesh, not a simulation |
| 🟡 Academic Paper | **Trustformer** — Zenodo preprint published (not peer-reviewed); arXiv not submitted |
| 🟡 ERC-8259 Status | **ERC-8259** — Draft in `ethereum/ERCs` (PRs #2137, #2138, #2139, #2142 merged; not ratified) |

**We built this with zero funding, from Bobo-Dioulasso, Burkina Faso.**

---

## Slide 5 — The Technology Moat

### Why Nobody Can Copy This in 2 Years

**1. The Dataset**
Sigui DePIN-1M: 1,000,000 transaction graph topologies labeled with attack patterns.
The dataset is public; building a comparable corpus would require substantial additional data collection (no timeline is claimed).

**2. The Model**
Imina Na V2 — LoRA adapter (r=16, α=32) on Qwen2-VL-7B base (`Ibonon/imina_na_v2_lora`; base model per adapter_config.json: `unsloth/qwen2-vl-7b-instruct-unsloth-bnb-4bit`).
Designed for visual graph-topology inspection — a fundamentally different approach
from rule-based security engines.

**3. The Standard**
ERC-8259 is not yet a product. It is a **Draft ERC in `ethereum/ERCs`** (not ratified).
If Ethereum adopts ERC-8259, every wallet, every DEX, every lending protocol
will need to interface with Sigui.

**4. The Network Effect**
Every agent that uses the SDK generates behavioral data.
More data → better model → higher detection rates → more integrations.
This is a winner-take-all dynamic.

---

## Slide 6 — Business Model

### Revenue Streams (3-Year Target: $50M ARR)

| Stream | Mechanism | Year 1 | Year 3 |
|---|---|---|---|
| **Evaluation Fees** | $0.001/eval, DePIN model | $50k | $5M |
| **Credit BPS** | 2-5 BPS on AI-secured loans | $0 | $20M |
| **Dataset API** | $500k-$2M/year to Chainalysis/TRM | $0 | $10M |
| **Enterprise ZK** | Monthly subscription, HFT/hedge funds | $0 | $10M |
| **Token Staking** | $SIGUI slash/reward mechanics | $0 | $5M |

---

## Slide 7 — Market Size

```
Total Addressable Market (2026):

  DeFi TVL accessible to AI agents:     $150B
  → 10% agent penetration × 5 BPS:      ~$750M revenue opportunity

  AI Agent market cap (Virtuals, etc.):  $45B
  → SDK + evaluation fees:              ~$500M opportunity

  Blockchain threat intelligence:        $8B
  → Dataset API premium:                ~$400M opportunity

  ─────────────────────────────────────────────
  TOTAL TAM:                             $215B+
  Sigui Serviceable Market (3yr):        $500M – $2B ARR
```

---

## Slide 8 — Go-To-Market

### Phase 1: Lock the Frameworks (Q3-Q4 2026)
- Become native plugin for ElizaOS, Virtuals Protocol, Autonolas
- "Verified by Sigui" badge = de facto standard for agent trustworthiness
- Target: 10,000 SDK integrations

### Phase 2: Crack DeFi Credit (Q4 2026 – Q1 2027)
- 3-month pilot with one top-5 DeFi protocol
- First AI agent to receive a $1M DeFi loan based on Sigui score
- This event = global crypto media coverage

### Phase 3: Enterprise ZK (Q1-Q2 2027)
- ZK-Sigui for hedge funds and HFT desks
- No strategy exposure, full security certification
- Pricing: $50k-$500k/year enterprise contracts

### Phase 4: The Standard (2027+)
- ERC-8259 adopted by Ethereum → every EVM chain follows
- $SIGUI token launch with node staking
- Immunefi bug bounty ($100k) → model credibility locked in

---

## Slide 9 — The Team

### Founder
**[Your Name]** — Bobo-Dioulasso, Burkina Faso

- Built Sigui from 0 to testnet prototype (legacy Sepolia contract, deprecated) with zero funding
- AI/ML expertise: LoRA adapter published on Hugging Face; published training dataset: 1,000,000 examples
- Web3 depth: ERC standard authorship, multi-chain contracts
- Proof: 122 PyPI downloads excluding mirrors since June 2026 (25/30 days; pypistats, 2026-12-19), legacy Sepolia testnet prototype (deprecated), published dataset

### Key Hire (Pre-Seed)
**ZK / Rust Engineer** — to implement ZK-Sigui proof circuits and $SIGUI staking contracts

---

## Slide 10 — The Ask

### Raising: $250,000 – $500,000

| Allocation | Amount | Purpose |
|---|---|---|
| ZK Engineering | $120k | Hire ZK/Rust engineer, 12 months |
| Compute (GPU) | $50k | Dedicated inference nodes, SLA guarantee |
| Immunefi Bounty | $100k | $100k adversarial attack program |
| Legal & ERC-8259 | $30k | ERC-8259 Draft status follow-up, entity setup |
| Operations | $50k | Runway, travel (ETH Global, conferences) |
| **Buffer** | **$150k** | **12-month runway safety** |

### Terms
- SAFE / Convertible Note preferred
- Cap: $5M – $10M (to be discussed)
- No equity until Series A
- $SIGUI token allocation for seed investors (10%, 18-month lock)

---

## Slide 11 — Why Now, Why Us, Why You

**Why now:** The agent economy is live. ElizaOS has 400k deployments. Virtuals has $200M cap.
The infrastructure for agent trust does not exist yet. In 12 months it will be too late.

**Why us:** We maintain the ERC-8259 Draft reference implementation, a fine-tuned LoRA adapter for
graph topology, and a published 1M-example dataset. We built this with no money.
With $300k, we build the standard.

**Why you:** Your portfolio of [DeFi protocols / agent frameworks / crypto infra] benefits
directly from a security and credit layer. This is infrastructure you would otherwise need
to build yourself — or your portfolio companies will.

---

> *"I am building the immune system of the autonomous economy.
>  In 5 years, this protocol will be as invisible and as essential as HTTPS."*

---

**Contact & Proof:**
- 🔗 GitHub: [github.com/ibonon/Sigui](https://github.com/ibonon/Sigui)
- 📄 Contract: [Sepolia Etherscan (Legacy Vyper - ⚠️ Deprecated pre-PR #2137)](https://sepolia.etherscan.io/address/0x3806aeb76eDD2E22D3cF66A163113c4b24243b29) — *No compliant redeployment executed yet*
- 🤗 Dataset: [Ibonon/sigui-depin-1m](https://huggingface.co/datasets/Ibonon/sigui-depin-1m)
- 🤗 LoRA adapter: [Ibonon/imina_na_v2_lora](https://huggingface.co/Ibonon/imina_na_v2_lora) (base model per adapter_config.json: `unsloth/qwen2-vl-7b-instruct-unsloth-bnb-4bit`)
