"""Tests for the reproducible benchmark script (no hardcoded result values)."""

from __future__ import annotations

import asyncio
import importlib.util
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def _load_benchmark_module():
    spec = importlib.util.spec_from_file_location(
        "sigui_benchmark_runner", ROOT / "benchmarks" / "run_benchmark.py"
    )
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


def test_benchmark_metrics_are_derived_from_labels():
    bench = _load_benchmark_module()
    rows = [
        {"label": "malicious", "decision": "BLOCK"},
        {"label": "malicious", "decision": "ESCALATE"},
        {"label": "malicious", "decision": "ALLOW"},
        {"label": "benign", "decision": "BLOCK"},
        {"label": "benign", "decision": "ALLOW"},
        {"label": "benign", "decision": "ALLOW"},
    ]

    blocked = bench._classification_metrics(rows, lambda d: d == "BLOCK")
    assert blocked["tp"] == 1
    assert blocked["fn"] == 2
    assert blocked["fp"] == 1
    assert blocked["tn"] == 2
    assert blocked["accuracy"] == round(3 / 6, 6)

    flagged = bench._classification_metrics(rows, lambda d: d in {"BLOCK", "ESCALATE"})
    assert flagged["tp"] == 2
    assert flagged["fn"] == 1
    assert flagged["fp"] == 1
    assert flagged["tn"] == 2
    assert flagged["recall"] == round(2 / 3, 6)


def test_corpus_is_valid_labeled_set():
    payload = json.loads((ROOT / "benchmarks" / "scenarios.json").read_text(encoding="utf-8"))
    scenarios = payload["scenarios"]
    assert len(scenarios) >= 30
    assert all(s["label"] in {"benign", "malicious"} for s in scenarios)
    assert {s["label"] for s in scenarios} == {"benign", "malicious"}
    assert len({s["id"] for s in scenarios}) == len(scenarios)
    description = payload["description"].lower()
    assert "not sampled from sigui-depin-1m" in description
    assert "authored for reproducibility" in description
    assert "rule-engine regression scenarios" in description
    assert "intended behavior" in description
    assert "conformance" in description


def test_benchmark_runs_and_is_deterministic():
    bench = _load_benchmark_module()
    scenarios_path = ROOT / "benchmarks" / "scenarios.json"
    payload = json.loads(scenarios_path.read_text(encoding="utf-8"))

    report_a = asyncio.run(bench.run(scenarios_path, repeat=1, warmup=0))
    report_b = asyncio.run(bench.run(scenarios_path, repeat=1, warmup=0))

    assert report_a["rows"] == report_b["rows"]
    assert report_a["metrics"] == report_b["metrics"]
    assert report_a["corpus"]["scenario_count"] == len(report_a["rows"])
    assert report_a["latency"]["actions_measured"] == len(report_a["rows"])
    assert report_a["latency"]["mean_ms"] > 0
    assert report_a["kind"] == "sigui-rule-engine-regression-scenarios"
    assert report_a["latency"]["timer"] == "time.perf_counter"
    assert report_a["environment"]["git_commit"]
    assert report_a["environment"]["python"]
    assert report_a["environment"]["platform"]
    assert len(report_a["corpus"]["sha256"]) == 64

    # Metrics must be internally consistent with the recorded rows.
    blocked = report_a["metrics"]["blocked_only"]
    flagged = report_a["metrics"]["flagged_block_or_escalate"]
    assert blocked["tp"] + blocked["fn"] == report_a["corpus"]["labels"]["malicious"]
    assert flagged["tp"] + flagged["fn"] == report_a["corpus"]["labels"]["malicious"]
    for point, metrics in (
        ("blocked_only", blocked),
        ("flagged_block_or_escalate", flagged),
    ):
        mismatches = report_a["misclassified"][point]
        assert len(mismatches) == metrics["fp"] + metrics["fn"]

    # Per-category results cover the corpus exactly.
    categories = {s["category"] for s in payload["scenarios"]}
    assert set(report_a["per_category"]) == categories
    assert sum(c["total"] for c in report_a["per_category"].values()) == len(report_a["rows"])
    for row in report_a["rows"]:
        if row["label"] == "malicious":
            assert row["decision"] in {"ALLOW", "ESCALATE", "BLOCK"}
        else:
            assert row["decision"] in {"ALLOW", "ESCALATE", "BLOCK"}
