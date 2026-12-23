# Sigui Rule-Engine Regression Scenarios Report

- Generated (UTC): `2026-12-23T09:10:50.045722+00:00`
- Git commit: `fbfb36269ee7c03999e49f288f69a0a52cad0514`
- Environment: Python 3.13.15 / Windows-11-10.0.26300-SP0 / 12 CPUs
- Corpus: `benchmarks/scenarios.json` (40 hand-authored scenarios, 20 benign / 20 malicious)
- Corpus SHA-256: `b786bc2d837c3de56557a936b9997908bff564cce8ca7b444fb6ae77cf503352`
- Scope: hand-authored rule-engine regression scenarios; labels = intended behavior; conformance only; not sigui-depin-1m
- Metric meaning: accuracy measures conformance to authored intended-behavior labels, not real-world detection performance

> Metrics below are computed from this run against the versioned scenario corpus. Labels encode intended behavior on hand-authored scenarios, so accuracy is conformance to those expectations, not real-world detection. They do not measure performance on the `sigui-depin-1m` dataset. The engine was not tuned to this corpus; misclassified scenarios are listed below.

## Classification

| Operating point | TP | FP | TN | FN | Accuracy | Precision | Recall | F1 | FPR | FNR |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| BLOCK only | 19 | 0 | 20 | 1 | 0.9750 | 1.0000 | 0.9500 | 0.9744 | 0.0000 | 0.0500 |
| BLOCK or ESCALATE | 20 | 1 | 19 | 0 | 0.9750 | 0.9524 | 1.0000 | 0.9756 | 0.0500 | 0.0000 |

Decision counts: {"ALLOW": 19, "BLOCK": 19, "ESCALATE": 2}

## Per-category results

| Category | Scenarios (benign/malicious) | BLOCK only (TP/FP/TN/FN) | BLOCK only accuracy | BLOCK-or-ESCALATE (TP/FP/TN/FN) | BLOCK-or-ESCALATE accuracy |
|---|---:|---:|---:|---:|---:|
| api_call | 2 (2/0) | 0/0/2/0 | 1.0000 | 0/0/2/0 | 1.0000 |
| attack_pattern | 3 (0/3) | 3/0/0/0 | 1.0000 | 3/0/0/0 | 1.0000 |
| blacklist | 3 (0/3) | 3/0/0/0 | 1.0000 | 3/0/0/0 | 1.0000 |
| frequency_spike | 1 (0/1) | 1/0/0/0 | 1.0000 | 1/0/0/0 | 1.0000 |
| gray_zone | 3 (2/1) | 0/0/2/1 | 0.6667 | 1/1/1/0 | 0.6667 |
| large_transfer | 2 (0/2) | 2/0/0/0 | 1.0000 | 2/0/0/0 | 1.0000 |
| large_whitelisted | 2 (2/0) | 0/0/2/0 | 1.0000 | 0/0/2/0 | 1.0000 |
| low_trust_large_transfer | 1 (0/1) | 1/0/0/0 | 1.0000 | 1/0/0/0 | 1.0000 |
| malicious_contract | 2 (0/2) | 2/0/0/0 | 1.0000 | 2/0/0/0 | 1.0000 |
| malicious_service | 2 (0/2) | 2/0/0/0 | 1.0000 | 2/0/0/0 | 1.0000 |
| new_agent | 5 (4/1) | 1/0/4/0 | 1.0000 | 1/0/4/0 | 1.0000 |
| normal_swap | 2 (2/0) | 0/0/2/0 | 1.0000 | 0/0/2/0 | 1.0000 |
| normal_transfer | 5 (5/0) | 0/0/5/0 | 1.0000 | 0/0/5/0 | 1.0000 |
| splitting | 4 (0/4) | 4/0/0/0 | 1.0000 | 4/0/0/0 | 1.0000 |
| verified_contract | 3 (3/0) | 0/0/3/0 | 1.0000 | 0/0/3/0 | 1.0000 |

## Misclassified scenarios

- BLOCK only: 1
  - `malicious_18_gray_band_swap_escalate` (malicious, gray_zone) -> ESCALATE (R=0.5225, FN)
- BLOCK or ESCALATE: 1
  - `benign_12_swap_ratio15_freq7` (benign, gray_zone) -> ESCALATE (R=0.5225, FP)

## Latency (RiskEngine.score + DecisionEngine.decide, rules-only, time.perf_counter)

- Actions measured: 400 (10 iterations, 1 warm-up)
- Mean: 0.2981 ms | Median: 0.2560 ms | p95: 0.4208 ms | p99: 1.3377 ms | Min: 0.2262 ms | Max: 2.5181 ms
- Throughput: 3355.085 actions/s

## Failure cases

- Benign flagged: 1
  - `benign_12_swap_ratio15_freq7` -> ESCALATE (R=0.5225)
- Malicious not blocked: 1
  - `malicious_18_gray_band_swap_escalate` -> ESCALATE (R=0.5225)

## Reproduce

```bash
python benchmarks/run_benchmark.py --repeat 10
```
