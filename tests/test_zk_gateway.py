"""Integration tests for ZK-Sigui Groth16 prover and FastAPI gateway endpoints."""

from __future__ import annotations

import shutil
from pathlib import Path

import pytest
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient

import modules.zk_sigui as zk_module
from config import settings
from modules.gateway import register_routes
from modules.memory import memory
from modules.treasury import treasury


def _create_test_app() -> FastAPI:
    app = FastAPI()
    register_routes(app)
    return app


@pytest.fixture
def zk_client():
    if shutil.which("node") is None:
        pytest.skip("node binary not available in PATH")
    app = _create_test_app()
    transport = ASGITransport(app=app)
    return AsyncClient(transport=transport, base_url="http://test")


@pytest.mark.asyncio
async def test_zk_status_endpoint(zk_client):
    async with zk_client as client:
        resp = await client.get("/api/zk-sigui/status")
    assert resp.status_code == 200
    data = resp.json()
    assert data["real_circuit"] is True
    assert data["protocol"] == "Groth16"
    assert data["curve"] == "BN128"
    assert data["artifacts_ok"] is True
    assert data["artifact_error"] is None


@pytest.mark.asyncio
async def test_zk_prove_nominal_cases(zk_client):
    cases = [
        {
            "isActive": 1,
            "storedTier": 2,
            "verificationExpiry": 1800000000,
            "reputationScore": 450,
            "agentAddress": 123456789,
            "currentTimestamp": 1750000000,
            "trustScore": 650,
        },
        {
            "isActive": 1,
            "storedTier": 2,
            "verificationExpiry": 1800000000,
            "reputationScore": 450,
            "agentAddress": 123456789,
            "currentTimestamp": 1850000000,
            "trustScore": 450,
        },
        {
            "isActive": 0,
            "storedTier": 3,
            "verificationExpiry": 1800000000,
            "reputationScore": 850,
            "agentAddress": 123456789,
            "currentTimestamp": 1750000000,
            "trustScore": 0,
        },
    ]

    async with zk_client as client:
        for payload in cases:
            resp = await client.post("/api/zk-sigui/prove", json=payload)
            assert resp.status_code == 200
            data = resp.json()
            assert data["zk_error"] is None
            proof = data["zk_proof"]
            assert proof is not None
            assert proof["real_circuit"] is True
            assert proof["verified"] is True
            assert proof["proof_type"] == "groth16_circom_v1"
            assert int(proof["public_signals"][0]) == payload["trustScore"]


@pytest.mark.asyncio
async def test_zk_prove_constraint_violation_has_no_fallback(zk_client):
    payload = {
        "isActive": 0,
        "storedTier": 2,
        "verificationExpiry": 1800000000,
        "reputationScore": 450,
        "agentAddress": 123456789,
        "currentTimestamp": 1750000000,
        "trustScore": 650,
    }
    async with zk_client as client:
        resp = await client.post("/api/zk-sigui/prove", json=payload)
    assert resp.status_code == 200
    data = resp.json()
    assert data["zk_proof"] is None
    assert data["zk_error"] is not None
    assert data["zk_error"].startswith("constraint_violation:")


@pytest.mark.asyncio
@pytest.mark.parametrize("attr_name,label", [("_ZKEY_PATH", "zkey"), ("_WASM_PATH", "wasm")])
async def test_zk_prove_missing_artifact_fails_explicitly(zk_client, monkeypatch, tmp_path, attr_name, label):
    monkeypatch.setattr(zk_module, attr_name, Path(tmp_path) / f"missing_{label}")
    payload = {
        "isActive": 1,
        "storedTier": 2,
        "verificationExpiry": 1800000000,
        "reputationScore": 450,
        "agentAddress": 123456789,
        "currentTimestamp": 1750000000,
        "trustScore": 650,
    }
    async with zk_client as client:
        resp = await client.post("/api/zk-sigui/prove", json=payload)
    assert resp.status_code == 200
    data = resp.json()
    assert data["zk_proof"] is None
    assert data["zk_error"] is not None
    assert data["zk_error"].startswith(f"artifact_missing: {label}")


@pytest.mark.asyncio
async def test_simulate_attack_returns_real_zk_proof(zk_client):
    async with zk_client as client:
        resp = await client.post(
            "/api/simulate-attack",
            json={"attack_type": "DRAIN_STAR", "victim_count": 5, "amount_usdc": 250.0, "chain": "ethereum"},
        )
    assert resp.status_code == 200
    data = resp.json()
    assert data["decision"] == "BLOCK"
    assert data["zk_error"] is None
    assert data["zk_proof"] is not None
    assert data["zk_proof"]["real_circuit"] is True
    assert data["zk_proof"]["verified"] is True


@pytest.mark.asyncio
async def test_evaluate_v2_with_zk_true(zk_client, monkeypatch, tmp_path, sigui_api_key):
    temp_db = tmp_path / "test_sigui.db"
    orig_db_path = memory.db_path
    orig_db_conn = memory._db
    orig_vision_mock = settings.vision_mock_mode
    orig_lebe_mock = settings.lebe_mock_mode

    monkeypatch.setattr(settings, "vision_mock_mode", True)
    monkeypatch.setattr(settings, "lebe_mock_mode", True)
    memory.db_path = str(temp_db)
    await memory.initialize()
    treasury.set_db(memory)

    try:
        async with zk_client as client:
            resp = await client.post(
                "/v2/evaluate?zk=true",
                headers={"Authorization": f"Bearer {sigui_api_key}"},
                json={
                    "agent_id": "0x1111111111111111111111111111111111111111",
                    "action_type": "transfer",
                    "amount_usdc": 10.0,
                    "destination": "0x2222222222222222222222222222222222222222",
                },
            )
        assert resp.status_code == 200
        data = resp.json()
        assert data["api_version"] == "v2"
        assert data["decision"] in ("ALLOW", "BLOCK", "ESCALATE")
        assert data["zk_error"] is None
        assert data["zk_proof"] is not None
        assert data["zk_proof"]["real_circuit"] is True
        assert data["zk_proof"]["verified"] is True
    finally:
        await memory.close()
        memory.db_path = orig_db_path
        memory._db = orig_db_conn
        settings.vision_mock_mode = orig_vision_mock
        settings.lebe_mock_mode = orig_lebe_mock
