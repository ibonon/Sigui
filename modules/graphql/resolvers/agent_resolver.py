"""
Sigui — Agent Resolver (SQLite-backed).

Reads agent profiles from the `agents` table managed by modules.memory.
No static mocks: an unknown DID returns None, an empty table returns [].
"""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import List, Optional

from ..schema import Agent
from ...memory import memory

_ZERO_ADDRESS = "0x0000000000000000000000000000000000000000"


def _parse_timestamp(value) -> datetime:
    """Parse SQLite TIMESTAMP strings (UTC) into naive datetime for GraphQL."""
    if value is None or value == "":
        return datetime.now(timezone.utc).replace(tzinfo=None)
    if isinstance(value, datetime):
        return value
    raw = str(value).strip()
    try:
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    except ValueError:
        try:
            parsed = datetime.strptime(raw, "%Y-%m-%d %H:%M:%S")
        except ValueError:
            return datetime.now(timezone.utc).replace(tzinfo=None)
    if parsed.tzinfo is not None:
        parsed = parsed.astimezone(timezone.utc).replace(tzinfo=None)
    return parsed


def _verification_tier(trust_score: float, tx_count: int) -> str:
    if tx_count >= 100 and trust_score >= 0.80:
        return "Platinum"
    if trust_score >= 0.70:
        return "Gold"
    if trust_score >= 0.40:
        return "Silver"
    return "Bronze"


def _row_to_agent(row: dict) -> Agent:
    trust_score = float(row.get("trust_score") or 0.5)
    tx_count = int(row.get("tx_count") or 0)
    avg_amount = float(row.get("avg_amount_usdc") or 0.0)
    return Agent(
        did=row["agent_id"],
        address=(row.get("wallet_address") or _ZERO_ADDRESS).lower(),
        reputation_score=round(trust_score * 1000, 1),
        verification_tier=_verification_tier(trust_score, tx_count),
        total_transactions=tx_count,
        total_volume_usd=round(avg_amount * tx_count, 2),
        threat_count=int(row.get("total_blocked") or 0),
        created_at=_parse_timestamp(row.get("created_at")),
        last_active=_parse_timestamp(row.get("last_seen")),
        metadata=json.dumps(
            {
                "trust_score": trust_score,
                "avg_amount_usdc": avg_amount,
            }
        ),
    )


async def get_agent(did: str) -> Optional[Agent]:
    """Return the agent stored for this DID, or None if unknown."""
    row = await memory.run_query(
        "SELECT * FROM agents WHERE agent_id = ?",
        (did,),
        fetch="one",
    )
    if row is None:
        return None
    return _row_to_agent(dict(row))


async def get_agents(limit: int = 100, offset: int = 0) -> List[Agent]:
    """Return agents ordered by activity, with bounded pagination."""
    bounded_limit = max(1, min(int(limit), 500))
    bounded_offset = max(0, int(offset))
    rows = await memory.run_query(
        """
        SELECT * FROM agents
        ORDER BY tx_count DESC, agent_id ASC
        LIMIT ? OFFSET ?
        """,
        (bounded_limit, bounded_offset),
        fetch="all",
    )
    if not rows:
        return []
    return [_row_to_agent(dict(row)) for row in rows]
