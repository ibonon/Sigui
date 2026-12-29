"""
Sigui — Transaction Resolver (SQLite-backed).

Transactions are not stored in a dedicated table: the MemoClaw `decisions`
table is the append-only ledger of every evaluated action. Each decision row is
mapped to the GraphQL Transaction type:

    action_hash -> hash
    agents.wallet_address -> from_address
    destination -> to_address
    amount_usdc / chain / timestamp
    decision ALLOW -> Confirmed, BLOCK -> Failed, ESCALATE -> Pending
    arc_tx_hash -> exposed in metadata? (not part of the type; hash prefers it)

`evaluate_transaction` calls the real RiskEngine and DecisionEngine.
"""

from __future__ import annotations

import json
import time
from datetime import datetime, timezone
from typing import List, Optional

from agent.loop import AgentMode
from ..schema import Transaction, TransactionInput, Verdict
from ...imina_na_vision import imina_na_vision
from ...memory import memory
from ...security_engine import ActionInput, decision_engine, risk_engine

_ZERO_ADDRESS = "0x0000000000000000000000000000000000000000"

_STATUS_BY_DECISION = {
    "ALLOW": "Confirmed",
    "BLOCK": "Failed",
    "ESCALATE": "Pending",
}

_DECISION_SELECT = """
    SELECT
        d.*,
        COALESCE(a.wallet_address, ?) AS agent_wallet
    FROM decisions d
    LEFT JOIN agents a ON a.agent_id = d.agent_id
"""


def _parse_timestamp(value) -> datetime:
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


def _row_to_transaction(row: dict) -> Transaction:
    decision = str(row.get("decision") or "").upper()
    # Prefer a real on-chain hash when one was recorded, else the action hash.
    onchain_hash = str(row.get("arc_tx_hash") or "").strip()
    action_hash = str(row.get("action_hash") or "")
    tx_hash = onchain_hash if onchain_hash.startswith("0x") else action_hash
    return Transaction(
        hash=tx_hash,
        from_address=(row.get("agent_wallet") or _ZERO_ADDRESS).lower(),
        to_address=(row.get("destination") or _ZERO_ADDRESS).lower(),
        amount_usdc=float(row.get("amount_usdc") or 0.0),
        chain=row.get("chain") or "arc",
        timestamp=_parse_timestamp(row.get("timestamp")),
        status=_STATUS_BY_DECISION.get(decision, "Pending"),
        gas_used=None,
        gas_price=None,
    )


async def get_transaction(hash: str) -> Optional[Transaction]:
    """Return the decision whose action_hash or arc_tx_hash matches."""
    row = await memory.run_query(
        _DECISION_SELECT
        + """
        WHERE d.action_hash = ? OR d.arc_tx_hash = ?
        ORDER BY d.timestamp DESC, d.id DESC
        LIMIT 1
        """,
        (_ZERO_ADDRESS, hash, hash),
        fetch="one",
    )
    if row is None:
        return None
    return _row_to_transaction(dict(row))


async def get_transactions(
    agent_did: Optional[str] = None,
    limit: int = 100,
    offset: int = 0,
) -> List[Transaction]:
    """Return persisted decisions as transactions, optionally filtered by agent."""
    bounded_limit = max(1, min(int(limit), 500))
    bounded_offset = max(0, int(offset))

    if agent_did:
        rows = await memory.run_query(
            _DECISION_SELECT
            + """
            WHERE d.agent_id = ?
            ORDER BY d.timestamp DESC, d.id DESC
            LIMIT ? OFFSET ?
            """,
            (_ZERO_ADDRESS, agent_did, bounded_limit, bounded_offset),
            fetch="all",
        )
    else:
        rows = await memory.run_query(
            _DECISION_SELECT
            + """
            ORDER BY d.timestamp DESC, d.id DESC
            LIMIT ? OFFSET ?
            """,
            (_ZERO_ADDRESS, bounded_limit, bounded_offset),
            fetch="all",
        )
    if not rows:
        return []
    return [_row_to_transaction(dict(row)) for row in rows]


async def evaluate_transaction(input: TransactionInput) -> Verdict:
    """Evaluate an action through the real risk and decision engines."""
    started = time.perf_counter()

    action = ActionInput(
        agent_id=input.agent_id,
        action_type=input.action_type,
        amount_usdc=input.amount_usdc,
        destination=input.destination,
        chain=input.chain,
        context={"metadata": input.metadata or {}},
    )

    agent_profile = await memory.get_agent(action.agent_id)
    pattern_extra = await memory.check_pattern_fuzzy(
        action.action_type, action.destination, action.amount_usdc
    )
    risk = await risk_engine.score(action, agent_profile, pattern_extra)

    vision_confidence: Optional[float] = None
    if risk.risk_score > 0.3:
        vision_input = {
            "agent_id": action.agent_id,
            "action_type": action.action_type,
            "amount_usdc": action.amount_usdc,
            "destination": action.destination,
            "chain": action.chain,
            "context": action.context,
        }
        vision_eval = await imina_na_vision.analyze(vision_input)
        vision_confidence = round(float(vision_eval.confidence), 4)
        if vision_eval.risk_delta > 0:
            risk.risk_score = min(1.0, risk.risk_score + vision_eval.risk_delta)
            risk.rules_triggered.append(
                f"vision_{vision_eval.pattern.lower()}_delta_{vision_eval.risk_delta:.2f}"
            )

    decision_out = await decision_engine.decide(
        agent_id=action.agent_id,
        action_type=action.action_type,
        amount_usdc=action.amount_usdc,
        destination=action.destination,
        risk=risk,
        sigui_mode=AgentMode.EMERGENCY,  # rules-only, deterministic, no LLM call
        escalation_available=False,
        agent_profile=agent_profile,
        skip_onchain_log=True,
    )

    processing_time_ms = round((time.perf_counter() - started) * 1000, 3)

    return Verdict(
        decision=decision_out.decision,
        risk_score=decision_out.risk_score,
        reason=decision_out.reason,
        action_hash=decision_out.action_hash,
        processing_time_ms=processing_time_ms,
        vision_confidence=vision_confidence,
        raw_signals=json.dumps(
            {
                "confidence": decision_out.confidence,
                "policy_source": decision_out.policy_source,
                "rules_triggered": risk.rules_triggered,
                "components": getattr(risk, "components", {}),
            }
        ),
        zk_proof=None,
        encrypted_result=None,
    )
