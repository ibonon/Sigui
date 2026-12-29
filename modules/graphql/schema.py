"""
Sigui — GraphQL Schema (live subset).

Only fields backed by real data are exposed here:
- agents: read from the SQLite `agents` table (MemoClaw memory)
- transactions: read from the SQLite `decisions` table
- evaluate_transaction: runs the real RiskEngine + DecisionEngine

The previous v4 scaffold declared many fields (threats, marketplace,
governance, simulations, ZK, FHE) whose resolvers did not exist and whose
types were never imported. They have been removed rather than left as mocks.
"""

from datetime import datetime
from typing import List, Optional

import strawberry
from strawberry.scalars import JSON


# ─── Types ─────────────────────────────────────────────────────────────────


@strawberry.type
class Agent:
    did: str
    address: str  # lowercased hex wallet address
    reputation_score: float
    verification_tier: str  # Bronze, Silver, Gold, Platinum
    total_transactions: int
    total_volume_usd: float
    threat_count: int
    created_at: datetime
    last_active: datetime
    metadata: JSON


@strawberry.type
class Transaction:
    hash: str
    from_address: str  # lowercased hex wallet address
    to_address: str  # lowercased hex destination
    amount_usdc: float
    chain: str
    timestamp: datetime
    status: str  # Pending, Confirmed, Failed
    gas_used: Optional[float]
    gas_price: Optional[float]


@strawberry.type
class Verdict:
    decision: str  # ALLOW, BLOCK, ESCALATE
    risk_score: float
    reason: str
    action_hash: str
    processing_time_ms: float
    vision_confidence: Optional[float]
    raw_signals: JSON
    zk_proof: Optional[str]
    encrypted_result: Optional[str]


# ─── Inputs ────────────────────────────────────────────────────────────────


@strawberry.input
class TransactionInput:
    action_type: str
    destination: str
    amount_usdc: float
    chain: str = "arc"
    metadata: Optional[JSON] = None
    agent_id: str = "graphql-anonymous"


# ─── Query ─────────────────────────────────────────────────────────────────


@strawberry.type
class Query:
    # Agents
    @strawberry.field
    async def agent(self, did: str) -> Optional[Agent]:
        from .resolvers.agent_resolver import get_agent

        return await get_agent(did)

    @strawberry.field
    async def agents(self, limit: int = 100, offset: int = 0) -> List[Agent]:
        from .resolvers.agent_resolver import get_agents

        return await get_agents(limit, offset)

    # Transactions
    @strawberry.field
    async def transaction(self, hash: str) -> Optional[Transaction]:
        from .resolvers.transaction_resolver import get_transaction

        return await get_transaction(hash)

    @strawberry.field
    async def transactions(
        self,
        agent_did: Optional[str] = None,
        limit: int = 100,
        offset: int = 0,
    ) -> List[Transaction]:
        from .resolvers.transaction_resolver import get_transactions

        return await get_transactions(agent_did, limit, offset)

    # Evaluation
    @strawberry.field
    async def evaluate_transaction(self, input: TransactionInput) -> Verdict:
        from .resolvers.transaction_resolver import evaluate_transaction

        return await evaluate_transaction(input)


schema = strawberry.Schema(query=Query)
