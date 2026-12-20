# Sigui Protocol — Aptos Move Contracts

This directory contains the Aptos Move smart contracts for the Sigui Protocol, targeting the Aptos Foundation grant.

## Architecture

Sigui Protocol on Aptos utilizes two core modules:
1. **`agent_reputation`**: Move source prototype for ERC-8259 Draft identity and reputation concepts (source only, not deployed; not a compliant ERC-8259 implementation).
2. **`threat_registry`**: A decentralized ledger of visual/semantic AI threat patterns, validated by multi-oracles.

## Formal Verification (Move Prover)

The contracts are equipped with `spec` blocks designed for the Move Prover. **The Move Prover has not been executed in this repository**, so these specs are unverified and provide no mathematical guarantee yet.

- Safety properties are written for reputation score bounds (not proved).
- Access control validation is specified but not formally verified.

## Prerequisites

- [Aptos CLI](https://aptos.dev/cli-tools/aptos-cli-tool/install-aptos-cli)

## Testing

Aptos Foundation requires robust test coverage.

```bash
cd contracts/aptos
aptos move test
```

## Proving

To run the Move Prover for formal verification:

```bash
aptos move prove
```

## Deployment on Aptos Testnet

1. Initialize your Aptos account (this creates `.aptos/config.yaml`):
```bash
aptos init --network testnet
```

2. Run the deployment script:
```bash
chmod +x deploy_testnet.sh
./deploy_testnet.sh
```

## High-Performance DePIN

If deployed on Aptos, Sigui would leverage **Block-STM** (Software Transactional Memory) parallel execution. The throughput claim (thousands of simultaneous inspections per second) is a design target, not a measured result.
