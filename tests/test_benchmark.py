"""Regression tests for modules/benchmark.py metric units and honesty."""

from __future__ import annotations

import pytest

import modules.benchmark as bench


@pytest.mark.asyncio
async def test_benchmark_reports_milliseconds_without_x1000(monkeypatch):
    monkeypatch.setattr(bench, "_measure_cpu_latency_ms", lambda: 0.004)
    monkeypatch.setattr(bench, "_measure_torch_latency_ms", lambda: (0.001, "CPU-PyTorch"))

    async def fake_run_query(*args, **kwargs):
        return []

    monkeypatch.setattr(bench.memory, "run_query", fake_run_query)

    metrics = await bench.BenchmarkService().get_metrics()
    risk = metrics["risk_engine"]

    # Values returned by the helpers are already ms; they must not be scaled.
    assert risk["cpu_baseline_ms"] == 0.004
    assert risk["runtime_avg_ms"] == 0.001
    assert risk["target_gpu_ms"] == 0.001
    assert risk["speedup_vs_cpu"] == 4.0
    assert risk["device"] == "CPU-PyTorch"
    assert risk["measured"] is True

    # No vision benchmark exists: the field must be flagged unmeasured, not faked.
    vision = metrics["vision_layer"]
    assert vision["measured"] is False
    assert vision["baseline_ms"] is None
    assert vision["target_ms"] is None
