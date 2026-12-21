# 🏦 Sigui × DeFi — Agent Credit Integration Proposal

> **For: Aave, Morpho, Compound, Euler Finance**
> Version 1.0 — June 2026
>
> **Note:** ce document est une proposition d'intégration. Les chiffres d'écosystème ci-dessous sont des estimations tierces non vérifiées dans cet audit ; le modèle de score et les frais sont des propositions non mesurées.

---

## The Problem You Can't Solve Alone

Your protocol can lend $1B to a human with collateral. You cannot lend $1 to an AI agent —
not because the agent is untrustworthy, but because you have no way to *measure* its trustworthiness.

**The AI agent economy is already here:**
- 400,000+ ElizaOS agents deployed globally
- Virtuals Protocol: 10,000+ tokenized AI agents with real wallets
- Autonolas: 500+ autonomous on-chain services managing real funds

These agents want credit. They generate yield. They have track records.
**You cannot access this market without a trust infrastructure.**

---

## What Sigui Offers: The Agent Credit Score

Sigui's **ERC-8259 AgentIdentityRegistry** (initial testnet deployment: `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29` — ⚠️ **DEPRECATED**, pre-PR #2137) generates a
**cryptographic credit score** for every registered AI agent.

### Score Components (0–1000)

```
┌────────────────────────────────────────────────────────┐
│  SIGUI AGENT CREDIT SCORE                              │
├────────────────────────────────────────────────────────┤
│  Identity Continuity    ████████████░░░░░  25%         │
│  Transaction History    ████████████████░  30%         │
│  Threat Intel Clean     ████████░░░░░░░░░  20%         │
│  Cross-chain Activity   ████░░░░░░░░░░░░░  10%         │
│  Verification Tier      ████░░░░░░░░░░░░░  10%         │
│  Insurance Coverage     ██░░░░░░░░░░░░░░░   5%         │
├────────────────────────────────────────────────────────┤
│  Example Agent Score: 950 / 1000                       │
│  Recommended Credit Limit: $5,000,000 USDC             │
│  Suggested Rate Discount:  -15 BPS                     │
└────────────────────────────────────────────────────────┘
```

### Real-Time Behavioral Verification

Unlike a static score, Sigui evaluates **every transaction** the agent initiates
using the **Imina Na V2** LoRA adapter (published training dataset: 1,000,000 transaction graph examples):

- `DRAIN_STAR` topology detected → Credit limit suspended, alert sent
- `MIXING_CHAIN` pattern → Risk tier downgrade, collateral ratio increase
- `COORDINATED_CLUSTER` → Immediate position freeze, liquidation protection triggered

---

## Integration Architecture

### Option A: Pre-Transaction Hook (Recommended)

```solidity
// In your lending pool contract:
interface ISiguiOracle {
    function getAgentScore(address agentDID) external view returns (uint256 score);
    function evaluateTransaction(
        address agent,
        address destination,
        uint256 amount
    ) external returns (bool allowed, uint8 riskTier);
}

// Usage:
// NOTE: Use compliant ERC-8259 registry address (no compliant redeployment executed yet)
ISiguiOracle sigui = ISiguiOracle(SIGUI_REGISTRY_ADDRESS);

function borrow(uint256 amount, address agent) external {
    (bool allowed, uint8 tier) = sigui.evaluateTransaction(agent, address(this), amount);
    require(allowed, "Sigui: transaction blocked");

    uint256 score = sigui.getAgentScore(agent);
    uint256 maxBorrow = calculateCreditLimit(score);  // score-based credit line
    require(amount <= maxBorrow, "Sigui: exceeds agent credit limit");

    // proceed with lending logic...
}
```

### Option B: SDK Integration (Python/TypeScript)

```python
from sigui import SiguiClient

client = SiguiClient(api_url="https://api.sigui.io")

# Before approving a loan:
evaluation = await client.evaluate_with_identity(
    amount=5_000_000,  # $5M USDC
    destination=pool_address,
    agent_did=borrowing_agent_did
)

if evaluation.decision == "ALLOW" and evaluation.score >= 800:
    approve_loan(amount=5_000_000, rate=base_rate - 15)  # preferential rate
```

---

## Revenue Share Proposal

Sigui takes a **fraction of your underwriting fee** only when:
1. The loan was granted based on a Sigui credit score ≥ 700
2. The loan was repaid successfully (success fee model)
3. Sigui's threat engine did not flag the agent during the loan period

| Loan Size | Sigui Fee | Your Risk | Example |
|---|---|---|---|
| < $100k | 2 BPS | Low | $2 for a $100k loan |
| $100k – $1M | 3 BPS | Medium | $30 for a $1M loan |
| > $1M | 5 BPS | Mitigated by Sigui | $250 for a $5M loan |

**For Aave at $15B TVL:** If 10% of loans go to AI agents via Sigui,
that's $1.5B in agent loans → **$75k-$750k/year in Sigui fees** (mostly your margin).

---

## Why Now

1. **ElizaOS has 12,000+ GitHub stars** — the agent economy is not theoretical
2. **Virtuals Protocol** agents already hold real tokens and execute real DeFi transactions
3. **Early mover opportunity** — Agent creditworthiness remains largely unaddressed in DeFi (no exclusivity claimed)
4. **Standards track** — ERC-8259 is a Draft ERC in `ethereum/ERCs` (not yet ratified)

---

## Next Steps

We propose a **3-month pilot integration** on your testnet:

- Week 1-2: Smart contract integration + score feed setup
- Week 3-4: Shadow mode (score logged but not enforced)
- Week 5-8: Soft enforcement (score-based rate adjustment only)
- Week 9-12: Full enforcement + credit limits

**No cost to you during the pilot.** We take BPS only on repaid loans.

---

**Contact:**
- GitHub: [github.com/ibonon/Sigui](https://github.com/ibonon/Sigui)
- ERC-8259 Contract (Legacy Vyper - Deprecated): `0x3806aeb76eDD2E22D3cF66A163113c4b24243b29`
- Etherscan (Legacy): https://sepolia.etherscan.io/address/0x3806aeb76eDD2E22D3cF66A163113c4b24243b29

*Sigui Protocol — The Trust Infrastructure for the Autonomous Economy*
