#!/usr/bin/env python3
"""Rule-engine regression scenarios for the deterministic Sigui risk/decision pipeline.

The 40 scenarios in benchmarks/scenarios.json were hand-authored after
reading modules/security_engine.py. Labels encode intended behavior (what the
engine should do), so accuracy measures conformance to those authored
expectations, NOT real-world detection performance, and NOT an evaluation on
sigui-depin-1m.

Measures, from real executions against the versioned scenario corpus:
  * classification metrics at the BLOCK and flagged (BLOCK or ESCALATE)
    operating points;
  * latency of RiskEngine.score + DecisionEngine.decide, timed with
    time.perf_counter() around each async evaluation.

No metric in the output is hardcoded: every number is computed from the
corpus labels and timings collected during this run. The risk/decision engine
is not tuned to this corpus; every misclassified scenario is listed in the
report.

Usage:
    python benchmarks/run_benchmark.py
    python benchmarks/run_benchmark.py --repeat 20 \
        --json-out benchmarks/results/latest.json \
        --md-out benchmarks/results/latest.md
"""

from __future__ import annotations

import argparse
import asyncio
import hashlib
import json
import platform
import statistics
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from loguru import logger  # noqa: E402

from agent.loop import AgentMode  # noqa: E402
from modules import security_engine as se  # noqa: E402
from modules.ai_engines import policy_brain  # noqa: E402
from modules.security_engine import ActionInput  # noqa: E402
from config import settings  # noqa: E402

DEFAULT_SCENARIOS = ROOT / "benchmarks" / "scenarios.json"
DEFAULT_OUT_DIR = ROOT / "benchmarks" / "results"


def _git_commit() -> str | None:
    try:
        return subprocess.run(
            ["git", "rev-parse", "HEAD"],
            cwd=ROOT,
            capture_output=True,
            text=True,
            timeout=10,
            check=True,
        ).stdout.strip()
    except Exception:
        return None


def _corpus_sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _percentile(sorted_values: list[float], q: float) -> float:
    """Linear-interpolation percentile (q in [0, 1]) on sorted samples."""
    if not sorted_values:
        return 0.0
    if len(sorted_values) == 1:
        return sorted_values[0]
    pos = (len(sorted_values) - 1) * q
    lo = int(pos)
    hi = min(lo + 1, len(sorted_values) - 1)
    frac = pos - lo
    return sorted_values[lo] + (sorted_values[hi] - sorted_values[lo]) * frac


def _safe_div(numerator: int, denominator: int) -> float | None:
    if denominator == 0:
        return None
    return round(numerator / denominator, 6)


def _classification_metrics(rows: list[dict], positive) -> dict:
    tp = fp = tn = fn = 0
    for row in rows:
        truth = row["label"] == "malicious"
        pred = bool(positive(row["decision"]))
        if truth and pred:
            tp += 1
        elif not truth and pred:
            fp += 1
        elif not truth and not pred:
            tn += 1
        else:
            fn += 1
    total = tp + fp + tn + fn
    precision = _safe_div(tp, tp + fp)
    recall = _safe_div(tp, tp + fn)
    f1 = (
        round(2 * precision * recall / (precision + recall), 6)
        if precision is not None and recall is not None and (precision + recall) > 0
        else None
    )
    return {
        "tp": tp,
        "fp": fp,
        "tn": tn,
        "fn": fn,
        "total": total,
        "accuracy": _safe_div(tp + tn, total),
        "precision": precision,
        "recall": recall,
        "f1": f1,
        "false_positive_rate": _safe_div(fp, fp + tn),
        "false_negative_rate": _safe_div(fn, fn + tp),
    }


def _misclassified(rows: list[dict], positive) -> list[dict]:
    """Return every scenario whose decision disagrees with its authored label."""
    out = []
    for row in rows:
        expected_malicious = row["label"] == "malicious"
        predicted_positive = bool(positive(row["decision"]))
        if expected_malicious == predicted_positive:
            continue
        out.append(
            {
                "id": row["id"],
                "label": row["label"],
                "category": row["category"],
                "decision": row["decision"],
                "risk_score": row["risk_score"],
                "error": "FN" if expected_malicious else "FP",
            }
        )
    return out


def _per_category(rows: list[dict]) -> dict[str, dict]:
    """Per-category counts and the same two operating-point metric grids."""
    out: dict[str, dict] = {}
    for category in sorted({row["category"] for row in rows}):
        cat_rows = [row for row in rows if row["category"] == category]
        decisions: dict[str, int] = {}
        for row in cat_rows:
            decisions[row["decision"]] = decisions.get(row["decision"], 0) + 1
        out[category] = {
            "total": len(cat_rows),
            "benign": sum(row["label"] == "benign" for row in cat_rows),
            "malicious": sum(row["label"] == "malicious" for row in cat_rows),
            "allowed": decisions.get("ALLOW", 0),
            "flagged": decisions.get("BLOCK", 0) + decisions.get("ESCALATE", 0),
            "blocked": decisions.get("BLOCK", 0),
            "decision_counts": decisions,
            "metrics": {
                "blocked_only": _classification_metrics(
                    cat_rows, lambda d: d == "BLOCK"
                ),
                "flagged_block_or_escalate": _classification_metrics(
                    cat_rows, lambda d: d in {"BLOCK", "ESCALATE"}
                ),
            },
        }
    return out


async def _evaluate_scenario(scenario: dict, policy: dict) -> tuple[dict, float]:
    action = ActionInput(**scenario["action"])
    profile = dict(scenario["profile"])
    pattern_extra = float(scenario.get("pattern_extra", 0.0))
    t0 = time.perf_counter()
    risk = await se.risk_engine.score(action, profile, pattern_extra=pattern_extra)
    out = await se.decision_engine.decide(
        agent_id=action.agent_id,
        action_type=action.action_type,
        amount_usdc=action.amount_usdc,
        destination=action.destination,
        risk=risk,
        sigui_mode=AgentMode[policy.get("agent_mode", "NORMAL")],
        escalation_available=bool(policy.get("escalation_available", False)),
        agent_profile=profile,
        skip_onchain_log=True,
    )
    elapsed_ms = (time.perf_counter() - t0) * 1000.0
    return {
        "id": scenario["id"],
        "label": scenario["label"],
        "category": scenario.get("category", "uncategorized"),
        "decision": out.decision,
        "risk_score": round(float(out.risk_score), 4),
        "policy_source": out.policy_source,
        "rules_triggered": list(risk.rules_triggered),
        "hard_block": bool(risk.hard_block),
    }, elapsed_ms


async def run(scenarios_path: Path, repeat: int, warmup: int = 1) -> dict:
    payload = json.loads(scenarios_path.read_text(encoding="utf-8"))
    policy = payload["policy"]
    scenarios = payload["scenarios"]
    if not scenarios:
        raise ValueError("scenario corpus is empty")
    ids = [s["id"] for s in scenarios]
    if len(ids) != len(set(ids)):
        raise ValueError("scenario ids must be unique")
    for s in scenarios:
        if s["label"] not in {"benign", "malicious"}:
            raise ValueError(f"invalid label for {s['id']}: {s['label']}")

    allow = float(policy["allow_threshold"])
    block = float(policy["block_threshold"])

    # Deterministic, offline configuration: no LLM, fixed thresholds.
    original_ai = settings.decision_ai_enabled
    original_thresholds = policy_brain.get_thresholds
    settings.decision_ai_enabled = False

    async def _fixed_thresholds() -> tuple[float, float]:
        return allow, block

    policy_brain.get_thresholds = _fixed_thresholds
    logger.remove()  # avoid logging I/O inside measured latency

    try:
        # Warm-up pass (also primes caches/imports).
        for _ in range(max(0, warmup)):
            se._frequency_windows.clear()
            for scenario in scenarios:
                await _evaluate_scenario(scenario, policy)

        # Quality pass (decisions are deterministic).
        se._frequency_windows.clear()
        rows: list[dict] = []
        for scenario in scenarios:
            row, _ = await _evaluate_scenario(scenario, policy)
            rows.append(row)

        # Latency passes.
        latencies_ms: list[float] = []
        per_scenario_latencies: dict[str, list[float]] = {s["id"]: [] for s in scenarios}
        for _ in range(max(1, repeat)):
            se._frequency_windows.clear()
            for scenario in scenarios:
                row, elapsed_ms = await _evaluate_scenario(scenario, policy)
                latencies_ms.append(elapsed_ms)
                per_scenario_latencies[scenario["id"]].append(elapsed_ms)
                # Decisions must remain identical across repetitions.
                if row["decision"] != next(r["decision"] for r in rows if r["id"] == row["id"]):
                    raise RuntimeError(f"non-deterministic decision for {row['id']}")
    finally:
        policy_brain.get_thresholds = original_thresholds
        settings.decision_ai_enabled = original_ai

    blocked = _classification_metrics(rows, lambda d: d == "BLOCK")
    flagged = _classification_metrics(rows, lambda d: d in {"BLOCK", "ESCALATE"})
    misclassified = {
        "blocked_only": _misclassified(rows, lambda d: d == "BLOCK"),
        "flagged_block_or_escalate": _misclassified(
            rows, lambda d: d in {"BLOCK", "ESCALATE"}
        ),
    }

    decision_counts: dict[str, int] = {}
    for row in rows:
        decision_counts[row["decision"]] = decision_counts.get(row["decision"], 0) + 1

    label_counts: dict[str, int] = {}
    for row in rows:
        label_counts[row["label"]] = label_counts.get(row["label"], 0) + 1

    failures = {
        "benign_flagged": [
            {"id": r["id"], "decision": r["decision"], "risk_score": r["risk_score"], "category": r["category"]}
            for r in rows
            if r["label"] == "benign" and r["decision"] != "ALLOW"
        ],
        "malicious_not_blocked": [
            {"id": r["id"], "decision": r["decision"], "risk_score": r["risk_score"], "category": r["category"]}
            for r in rows
            if r["label"] == "malicious" and r["decision"] != "BLOCK"
        ],
        "malicious_not_flagged": [
            {"id": r["id"], "decision": r["decision"], "risk_score": r["risk_score"], "category": r["category"]}
            for r in rows
            if r["label"] == "malicious" and r["decision"] == "ALLOW"
        ],
    }

    categories = _per_category(rows)

    sorted_lat = sorted(latencies_ms)
    total_ms = sum(sorted_lat)
    latency = {
        "unit": "ms",
        "timer": "time.perf_counter",
        "warmup_iterations": warmup,
        "measured_iterations": max(1, repeat),
        "actions_measured": len(sorted_lat),
        "mean_ms": round(statistics.fmean(sorted_lat), 6) if sorted_lat else 0.0,
        "median_ms": round(statistics.median(sorted_lat), 6) if sorted_lat else 0.0,
        "p95_ms": round(_percentile(sorted_lat, 0.95), 6) if sorted_lat else 0.0,
        "p99_ms": round(_percentile(sorted_lat, 0.99), 6) if sorted_lat else 0.0,
        "min_ms": round(sorted_lat[0], 6) if sorted_lat else 0.0,
        "max_ms": round(sorted_lat[-1], 6) if sorted_lat else 0.0,
        "throughput_actions_per_s": (
            round(len(sorted_lat) / (total_ms / 1000.0), 3) if total_ms > 0 else None
        ),
        "per_scenario_median_ms": {
            sid: round(statistics.median(vals), 6) for sid, vals in per_scenario_latencies.items()
        },
    }

    try:
        import numpy
        numpy_version = numpy.__version__
    except Exception:
        numpy_version = None
    try:
        import pydantic
        pydantic_version = pydantic.__version__
    except Exception:
        pydantic_version = None

    return {
        "schema_version": 1,
        "kind": "sigui-rule-engine-regression-scenarios",
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "environment": {
            "git_commit": _git_commit(),
            "python": platform.python_version(),
            "platform": platform.platform(),
            "machine": platform.machine(),
            "processor": platform.processor() or None,
            "cpu_count": __import__("os").cpu_count(),
            "numpy": numpy_version,
            "pydantic": pydantic_version,
        },
        "corpus": {
            "path": str(scenarios_path.relative_to(ROOT)).replace("\\", "/"),
            "sha256": _corpus_sha256(scenarios_path),
            "scenario_count": len(scenarios),
            "labels": label_counts,
            "description": payload.get("description", ""),
            "scope": "hand-authored rule-engine regression scenarios; labels = intended behavior; conformance only; not sigui-depin-1m",
            "metric_meaning": "accuracy measures conformance to authored intended-behavior labels, not real-world detection performance",
        },
        "policy": {
            "allow_threshold": allow,
            "block_threshold": block,
            "escalation_available": bool(policy.get("escalation_available", False)),
            "agent_mode": policy.get("agent_mode", "NORMAL"),
            "decision_ai_enabled": False,
        },
        "metrics": {"blocked_only": blocked, "flagged_block_or_escalate": flagged},
        "decision_counts": decision_counts,
        "latency": latency,
        "failures": failures,
        "misclassified": misclassified,
        "per_category": categories,
        "rows": rows,
    }


def render_markdown(report: dict) -> str:
    env = report["environment"]
    corpus = report["corpus"]
    latency = report["latency"]
    m_block = report["metrics"]["blocked_only"]
    m_flag = report["metrics"]["flagged_block_or_escalate"]
    lines = [
        "# Sigui Rule-Engine Regression Scenarios Report",
        "",
        f"- Generated (UTC): `{report['generated_at_utc']}`",
        f"- Git commit: `{env.get('git_commit')}`",
        f"- Environment: Python {env['python']} / {env['platform']} / {env['cpu_count']} CPUs",
        f"- Corpus: `{corpus['path']}` ({corpus['scenario_count']} hand-authored scenarios, "
        f"{corpus['labels'].get('benign', 0)} benign / {corpus['labels'].get('malicious', 0)} malicious)",
        f"- Corpus SHA-256: `{corpus['sha256']}`",
        f"- Scope: {corpus['scope']}",
        f"- Metric meaning: {corpus['metric_meaning']}",
        "",
        "> Metrics below are computed from this run against the versioned scenario corpus. "
        "Labels encode intended behavior on hand-authored scenarios, so accuracy is conformance "
        "to those expectations, not real-world detection. They do not measure performance on "
        "the `sigui-depin-1m` dataset. The engine was not tuned to this corpus; misclassified "
        "scenarios are listed below.",
        "",
        "## Classification",
        "",
        "| Operating point | TP | FP | TN | FN | Accuracy | Precision | Recall | F1 | FPR | FNR |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]

    def fmt(v):
        return "n/a" if v is None else f"{v:.4f}"

    for name, m in (("BLOCK only", m_block), ("BLOCK or ESCALATE", m_flag)):
        lines.append(
            f"| {name} | {m['tp']} | {m['fp']} | {m['tn']} | {m['fn']} | "
            f"{fmt(m['accuracy'])} | {fmt(m['precision'])} | {fmt(m['recall'])} | "
            f"{fmt(m['f1'])} | {fmt(m['false_positive_rate'])} | {fmt(m['false_negative_rate'])} |"
        )
    lines += [
        "",
        f"Decision counts: {json.dumps(report['decision_counts'], sort_keys=True)}",
        "",
        "## Per-category results",
        "",
        "| Category | Scenarios (benign/malicious) | BLOCK only (TP/FP/TN/FN) | BLOCK only accuracy | BLOCK-or-ESCALATE (TP/FP/TN/FN) | BLOCK-or-ESCALATE accuracy |",
        "|---|---:|---:|---:|---:|---:|",
    ]
    for category, data in report["per_category"].items():
        m_b = data["metrics"]["blocked_only"]
        m_f = data["metrics"]["flagged_block_or_escalate"]
        lines.append(
            f"| {category} | {data['total']} ({data['benign']}/{data['malicious']}) | "
            f"{m_b['tp']}/{m_b['fp']}/{m_b['tn']}/{m_b['fn']} | {fmt(m_b['accuracy'])} | "
            f"{m_f['tp']}/{m_f['fp']}/{m_f['tn']}/{m_f['fn']} | {fmt(m_f['accuracy'])} |"
        )
    lines += [
        "",
        "## Misclassified scenarios",
        "",
    ]
    point_labels = (
        ("blocked_only", "BLOCK only"),
        ("flagged_block_or_escalate", "BLOCK or ESCALATE"),
    )
    for point, label in point_labels:
        items = report["misclassified"][point]
        lines.append(f"- {label}: {len(items)}")
        for item in items:
            lines.append(
                f"  - `{item['id']}` ({item['label']}, {item['category']}) -> "
                f"{item['decision']} (R={item['risk_score']}, {item['error']})"
            )
    lines += [
        "",
        "## Latency (RiskEngine.score + DecisionEngine.decide, rules-only, time.perf_counter)",
        "",
        f"- Actions measured: {latency['actions_measured']} "
        f"({latency['measured_iterations']} iterations, {latency['warmup_iterations']} warm-up)",
        f"- Mean: {latency['mean_ms']:.4f} ms | Median: {latency['median_ms']:.4f} ms | "
        f"p95: {latency['p95_ms']:.4f} ms | p99: {latency['p99_ms']:.4f} ms | "
        f"Min: {latency['min_ms']:.4f} ms | Max: {latency['max_ms']:.4f} ms",
        f"- Throughput: {latency['throughput_actions_per_s']} actions/s",
        "",
        "## Failure cases",
        "",
        f"- Benign flagged: {len(report['failures']['benign_flagged'])}",
    ]
    for f in report["failures"]["benign_flagged"]:
        lines.append(f"  - `{f['id']}` -> {f['decision']} (R={f['risk_score']})")
    lines.append(f"- Malicious not blocked: {len(report['failures']['malicious_not_blocked'])}")
    for f in report["failures"]["malicious_not_blocked"]:
        lines.append(f"  - `{f['id']}` -> {f['decision']} (R={f['risk_score']})")
    lines += [
        "",
        "## Reproduce",
        "",
        "```bash",
        f"python benchmarks/run_benchmark.py --repeat {latency['measured_iterations']}",
        "```",
        "",
    ]
    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scenarios", type=Path, default=DEFAULT_SCENARIOS)
    parser.add_argument("--repeat", type=int, default=10, help="measured latency passes")
    parser.add_argument("--warmup", type=int, default=1, help="warm-up latency passes")
    parser.add_argument("--json-out", type=Path, default=DEFAULT_OUT_DIR / "latest.json")
    parser.add_argument("--md-out", type=Path, default=DEFAULT_OUT_DIR / "latest.md")
    args = parser.parse_args(argv)

    report = asyncio.run(run(args.scenarios, repeat=args.repeat, warmup=args.warmup))
    args.json_out.parent.mkdir(parents=True, exist_ok=True)
    args.md_out.parent.mkdir(parents=True, exist_ok=True)
    args.json_out.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    args.md_out.write_text(render_markdown(report), encoding="utf-8")

    m = report["metrics"]["flagged_block_or_escalate"]
    b = report["latency"]
    print(
        json.dumps(
            {
                "scenarios": report["corpus"]["scenario_count"],
                "flagged": {
                    "accuracy": m["accuracy"],
                    "fp": m["fp"],
                    "fn": m["fn"],
                    "f1": m["f1"],
                },
                "latency_mean_ms": b["mean_ms"],
                "latency_p95_ms": b["p95_ms"],
                "json_out": str(args.json_out),
                "md_out": str(args.md_out),
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
