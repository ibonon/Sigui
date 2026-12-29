"""Tests for the SQLite-backed GraphQL API (agents, transactions, evaluation)."""

from __future__ import annotations

import pytest
import pytest_asyncio

from config import settings
from modules.graphql.schema import schema
from modules.memory import memory


@pytest_asyncio.fixture
async def graphql_db(tmp_path, monkeypatch):
    orig_db_path = memory.db_path
    orig_db_conn = memory._db
    memory.db_path = str(tmp_path / "graphql_test.db")
    await memory.initialize()
    try:
        yield
    finally:
        await memory.close()
        memory.db_path = orig_db_path
        memory._db = orig_db_conn


@pytest.mark.asyncio
async def test_agent_query_reads_sqlite(graphql_db):
    await memory.ensure_agent("did:sigui:agent-real", "0xAbCdEf0000000000000000000000000000000001")
    await memory.run_query(
        "UPDATE agents SET trust_score = ?, tx_count = ?, avg_amount_usdc = ?, total_blocked = ? "
        "WHERE agent_id = ?",
        (0.82, 10, 12.5, 2, "did:sigui:agent-real"),
    )

    result = await schema.execute(
        """
        query {
          agent(did: "did:sigui:agent-real") {
            did
            address
            reputationScore
            verificationTier
            totalTransactions
            totalVolumeUsd
            threatCount
          }
        }
        """
    )
    assert result.errors is None
    agent = result.data["agent"]
    assert agent["did"] == "did:sigui:agent-real"
    assert agent["address"] == "0xabcdef0000000000000000000000000000000001"
    assert agent["reputationScore"] == 820.0
    assert agent["verificationTier"] == "Gold"
    assert agent["totalTransactions"] == 10
    assert agent["totalVolumeUsd"] == 125.0
    assert agent["threatCount"] == 2

    # Unknown DID is None, not a fabricated profile.
    missing = await schema.execute('query { agent(did: "did:sigui:missing") { did } }')
    assert missing.errors is None
    assert missing.data["agent"] is None

    listed = await schema.execute("query { agents(limit: 10) { did } }")
    assert listed.errors is None
    assert [a["did"] for a in listed.data["agents"]] == ["did:sigui:agent-real"]


@pytest.mark.asyncio
async def test_transaction_queries_read_decisions(graphql_db):
    await memory.ensure_agent("did:sigui:agent-real", "0x00000000000000000000000000000000000000aa")
    await memory.log_decision(
        agent_id="did:sigui:agent-real",
        action_type="transfer",
        amount_usdc=50.0,
        destination="0x00000000000000000000000000000000000000bb",
        action_hash="action-hash-1",
        decision="BLOCK",
        risk_score=0.91,
        confidence=0.9,
        rules_triggered=["blacklist"],
        arc_tx_hash="",
        sigui_mode="NORMAL",
        processing_time_ms=4,
    )
    await memory.log_decision(
        agent_id="did:sigui:agent-real",
        action_type="transfer",
        amount_usdc=5.0,
        destination="0x00000000000000000000000000000000000000cc",
        action_hash="action-hash-2",
        decision="ALLOW",
        risk_score=0.1,
        confidence=0.8,
        rules_triggered=[],
        arc_tx_hash="0xdeadbeef",
        sigui_mode="NORMAL",
        processing_time_ms=2,
    )

    one = await schema.execute(
        'query { transaction(hash: "action-hash-1") { hash fromAddress toAddress amountUsdc status chain } }'
    )
    assert one.errors is None
    tx = one.data["transaction"]
    assert tx["hash"] == "action-hash-1"
    assert tx["fromAddress"] == "0x00000000000000000000000000000000000000aa"
    assert tx["toAddress"] == "0x00000000000000000000000000000000000000bb"
    assert tx["amountUsdc"] == 50.0
    assert tx["status"] == "Failed"

    all_txs = await schema.execute(
        'query { transactions(agentDid: "did:sigui:agent-real") { hash status } }'
    )
    assert all_txs.errors is None
    by_hash = {t["hash"]: t["status"] for t in all_txs.data["transactions"]}
    assert by_hash == {"action-hash-1": "Failed", "0xdeadbeef": "Confirmed"}

    empty = await schema.execute('query { transactions(agentDid: "did:unknown") { hash } }')
    assert empty.errors is None
    assert empty.data["transactions"] == []


@pytest.mark.asyncio
async def test_evaluate_transaction_uses_real_engine(graphql_db, monkeypatch):
    monkeypatch.setattr(settings, "vision_mock_mode", True)
    monkeypatch.setattr(settings, "decision_ai_enabled", False)

    query = """
        query {
          evaluateTransaction(input: {
            actionType: "transfer",
            destination: "0x00000000000000000000000000000000000000cc",
            amountUsdc: 0.25,
            chain: "arc",
            agentId: "did:sigui:agent-real"
          }) {
            decision
            riskScore
            reason
            actionHash
            processingTimeMs
            rawSignals
          }
        }
    """
    evaluated = await schema.execute(query)
    assert evaluated.errors is None
    verdict = evaluated.data["evaluateTransaction"]
    assert verdict["decision"] in {"ALLOW", "BLOCK", "ESCALATE"}
    assert 0.0 <= verdict["riskScore"] <= 1.0
    assert len(verdict["actionHash"]) == 16
    assert verdict["reason"]
    assert verdict["processingTimeMs"] >= 0
