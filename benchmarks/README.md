# Sigui Rule-Engine Regression Scenarios

Reproducible regression scenarios for the deterministic rules layer of Sigui:

- `RiskEngine.score` (`modules/security_engine.py`)
- `DecisionEngine.decide` (`modules/security_engine.py`)

The LLM policy brain (`settings.decision_ai_enabled = False`), on-chain
logging, and escalation service are disabled or stubbed so the measurement
isolates the local scoring/decision path. The latency is **not** an end-to-end
measurement of the hosted gateway or of any LLM/vision model.

## Scope and honesty

- The corpus is [`scenarios.json`](scenarios.json): **40 hand-authored
  scenarios** (20 `benign`, 20 `malicious`) covering whitelisted transfers,
  swaps, API calls, verified/malicious contracts, blacklisted destinations,
  pattern-confirmed attacks, frequency spikes, amount anomalies, splitting and
  sybil flows, and gray-zone escalations.
- The scenarios were written by hand after reading the risk/decision engine.
  They are regression expectations, not recorded production traffic.
- Labels encode **intended behavior** (`malicious` = should be blocked or
  escalated, `benign` = should be allowed). Accuracy therefore measures
  **conformance** to these authored labels, **not real-world detection**
  performance.
- **No engine tuning:** thresholds and rules in the engine were not adjusted
  to make the scenarios pass. Every misclassified scenario is listed in the
  generated report for both operating points.
- It is **not** an evaluation of the `sigui-depin-1m` dataset. The Hugging
  Face dataset (`qwen2_vl_real_data.jsonl`, `images.tar`, ~10.8 GB) was not
  downloaded in this repository, so no accuracy or latency claim is made for
  it.
- Metrics are computed at run time from the recorded decisions; no result is
  hardcoded in the script or report generator.
- Policy thresholds in the corpus are `allow_threshold = 0.35`,
  `block_threshold = 0.65`, `agent_mode = NORMAL`,
  `escalation_available = false` — the defaults used by `PolicyBrain` and
  `AgentMode`.
- Latency uses `time.perf_counter()` around each awaited
  `RiskEngine.score` + `DecisionEngine.decide` call; it is rules-only local
  timing.

## Reproduce

```bash
python benchmarks/run_benchmark.py --repeat 10
```

Outputs:

- `benchmarks/results/latest.json` — environment (git commit at run time,
  Python version, platform, CPU count), corpus SHA-256, policy, overall and
  per-category classification metrics, explicit `misclassified` lists per
  operating point, per-scenario decisions, latency distribution and failure
  cases. The scope, metric meaning and timer (`time.perf_counter`) are
  recorded in the JSON as well.
- `benchmarks/results/latest.md` — human-readable summary with overall and
  per-category results and every misclassified scenario.

Options: `--scenarios PATH`, `--repeat N` (measured latency passes),
`--warmup N`, `--json-out PATH`, `--md-out PATH`.

## Archived result

[`results/latest.md`](results/latest.md) and
[`results/latest.json`](results/latest.json) are a real run archived from this
repository. They report the generated timestamp, the git commit at execution
time, environment, corpus hash, per-category results and misclassified
scenarios so the numbers can be checked and reproduced. On another machine,
latency will differ; classification outcomes are deterministic for a given
corpus and policy. The archived report's commit precedes its own archival
commit, so check out that commit to reproduce the recorded run.

## Tests

```bash
pytest tests/test_benchmark_report.py -q
```

The tests verify that metrics are derived from labels (synthetic rows), that
the corpus is valid and labeled, and that the report includes environment
provenance, per-category results and consistent misclassified lists while
remaining deterministic across runs with positive latency.

## Known limitations

- Small hand-authored corpus: useful for rule-engine regression tracking and
  conformance checks, not for estimating performance on real-world
  DePIN/inference workloads.
- Labels are authored expectations, so accuracy is not a detection benchmark
  and can be changed by editing the corpus; the corpus hash records the exact
  version.
- Rules-only path: excludes LLM policy inference, vision model evaluation,
  on-chain gas, RPC, network and storage costs.
- Timing uses `time.perf_counter()` around the async calls; Python scheduling
  noise dominates at sub-millisecond scale.
