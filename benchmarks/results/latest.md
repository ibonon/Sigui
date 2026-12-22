# Sigui Risk Engine Benchmark Report

- Generated (UTC): `2026-12-22T18:14:09.376642+00:00`
- Git commit: `f54f19de291278f08398146bbd233088f97e36db`
- Environment: Python 3.13.15 / Windows-11-10.0.26300-SP0 / 12 CPUs
- Corpus: `benchmarks/scenarios.json` (40 scenarios, 20 benign / 20 malicious)
- Corpus SHA-256: `4531a84b8689a24af53980a0794fcbabdbb3f3e86fd5ef6ebd1e39477597cbac`
- Scope: authored labeled scenarios; not sigui-depin-1m

> Metrics below are computed from this run against the versioned scenario corpus. They do not measure performance on the `sigui-depin-1m` dataset.

## Classification

| Operating point | TP | FP | TN | FN | Accuracy | Precision | Recall | F1 | FPR | FNR |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| BLOCK only | 19 | 0 | 20 | 1 | 0.9750 | 1.0000 | 0.9500 | 0.9744 | 0.0000 | 0.0500 |
| BLOCK or ESCALATE | 20 | 1 | 19 | 0 | 0.9750 | 0.9524 | 1.0000 | 0.9756 | 0.0500 | 0.0000 |

Decision counts: {"ALLOW": 19, "BLOCK": 19, "ESCALATE": 2}

## Latency (RiskEngine.score + DecisionEngine.decide, rules-only)

- Actions measured: 400 (10 iterations, 1 warm-up)
- Mean: 0.2703 ms | Median: 0.2537 ms | p95: 0.3114 ms | p99: 0.5537 ms | Min: 0.1309 ms | Max: 3.1638 ms
- Throughput: 3698.929 actions/s

## Failure cases

- Benign flagged: 1
  - `benign_12_swap_ratio15_freq7` -> ESCALATE (R=0.5225)
- Malicious not blocked: 1
  - `malicious_18_gray_band_swap_escalate` -> ESCALATE (R=0.5225)

## Reproduce

```bash
python benchmarks/run_benchmark.py --repeat 10
```
