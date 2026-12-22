# Sigui Risk Engine Benchmark

Reproducible benchmark of the deterministic rules layer of Sigui:

- `RiskEngine.score` (`modules/security_engine.py`)
- `DecisionEngine.decide` (`modules/security_engine.py`)

The LLM policy brain (`settings.decision_ai_enabled = False`), on-chain
logging, and escalation service are disabled or stubbed so the measurement
isolates the local scoring/decision path. The latency is **not** an end-to-end
measurement of the hosted gateway or of any LLM/vision model.

## Scope and honesty

- The corpus is [`scenarios.json`](scenarios.json): **40 authored, labeled
  scenarios** (20 `benign`, 20 `malicious`) covering whitelisted transfers,
  swaps, API calls, verified/malicious contracts, blacklisted destinations,
  pattern-confirmed attacks, frequency spikes, amount anomalies, splitting and
  sybil flows, and gray-zone escalations.
- It is **not** a sample from the `sigui-depin-1m` dataset. The Hugging Face
  dataset (`qwen2_vl_real_data.jsonl`, `images.tar`, ~10.8 GB) was not
  downloaded in this repository, so no accuracy or latency claim is made for
  it.
- Labels encode the intended security verdict (`malicious` = should be
  blocked or escalated, `benign` = should be allowed). Metrics are computed at
  run time from the recorded decisions; no result is hardcoded in the script or
  report generator.
- Policy thresholds in the corpus are `allow_threshold = 0.35`,
  `block_threshold = 0.65`, `agent_mode = NORMAL`,
  `escalation_available = false` — the defaults used by `PolicyBrain` and
  `AgentMode`.

## Reproduce

```bash
python benchmarks/run_benchmark.py --repeat 10
```

Outputs:

- `benchmarks/results/latest.json` — environment (git commit, Python,
  platform, CPU count), corpus SHA-256, policy, classification metrics,
  per-scenario decisions, latency distribution, failure cases and per-category
  counts.
- `benchmarks/results/latest.md` — human-readable summary.

Options: `--scenarios PATH`, `--repeat N` (measured latency passes),
`--warmup N`, `--json-out PATH`, `--md-out PATH`.

## Archived result

[`results/latest.md`](results/latest.md) is a real run archived from this
repository. It reports the generated timestamp, base git commit, environment
and corpus hash so the number can be checked and reproduced. On another
machine, latency will differ; classification metrics (decisions) are
deterministic.

## Tests

```bash
pytest tests/test_benchmark_report.py -q
```

The tests verify that metrics are derived from labels (synthetic rows), that
the corpus is valid and labeled, and that the benchmark is deterministic across
runs while keeping its latency measurement positive.

## Known limitations

- Small authored corpus: useful for regression tracking, not for estimating
  performance on real-world DePIN/inference workloads.
- Rules-only path: excludes LLM policy inference, vision model evaluation,
  on-chain gas, RPC, network and storage costs.
- Timing uses `time.perf_counter()` around the async calls; Python scheduling
  noise dominates at sub-millisecond scale.
