# Sigui SDK — Autonomous Security for AI Agents (v0.3.1)

[![PyPI version](https://img.shields.io/pypi/v/sigui-sdk.svg)](https://pypi.org/project/sigui-sdk/)
[![Downloads](https://img.shields.io/badge/downloads-122%20(excl.%20mirrors%2C%20since%20Jun%202026)%20%C2%B7%2025%2F30d-blue.svg)](https://pypi.org/project/sigui-sdk/)
[![Python 3.11+](https://img.shields.io/badge/python-3.11+-blue.svg)](https://python.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![HuggingFace LoRA Adapter](https://img.shields.io/badge/🤗-Imina--Na--V2%20LoRA-orange.svg)](https://huggingface.co/Ibonon/imina_na_v2_lora)
[![Starknet](https://img.shields.io/badge/Starknet-Cairo_2.x-red.svg)](https://starknet.io)
[![Aptos](https://img.shields.io/badge/Aptos-Move-green.svg)](https://aptosfoundation.org)

**Sigui** is an open-source security oracle that protects AI agents from sending erroneous or malicious crypto payments. 

In version **0.3.1**, we introduce **ElizaOS Native Integration**, a built-in **Local Mock Server** for hackathons, a **`from_pretrained` entrypoint** (currently simulated, see below), and **Multi-Chain Smart Contracts** (EVM, Starknet Cairo, Aptos Move).

## Table of Contents

1. [Installation](#-installation)
2. [What's New in 0.3.1](#-whats-new-in-031)
3. [Local Development (Mock Server)](#-local-development-mock-server-new)
4. [Framework Integrations (ElizaOS, LangChain, etc.)](#-framework-integrations)
5. [DePIN Node: from_pretrained](#-depin-node-from_pretrained)
6. [Multi-Chain Smart Contracts](#-multi-chain-smart-contracts-new)
7. [Core API Reference](#-core-api-reference)

---

## 📦 Installation

```bash
pip install sigui-sdk==0.3.1
```

Install the extras for your preferred agent framework:

```bash
pip install "sigui-sdk[elizaos]"         # ElizaOS (Node.js/Python hybrid)
pip install "sigui-sdk[langchain]"       # LangChain & LangGraph
pip install "sigui-sdk[crewai]"          # CrewAI
pip install "sigui-sdk[autogen]"         # Microsoft AutoGen (AG2)
pip install "sigui-sdk[openai-agents]"   # OpenAI Agents SDK
pip install "sigui-sdk[smolagents]"      # HuggingFace smolagents
```

---

## 🔥 What's New in 0.3.1

- **ElizaOS Plugin**: Natively integrate Sigui into the Eliza ecosystem.
- **Local Mock Server**: Test your integration without spinning up Docker or needing a GPU.
- **LoRA Adapter**: [`Ibonon/imina_na_v2_lora`](https://huggingface.co/Ibonon/imina_na_v2_lora) is published on Hugging Face (PEFT LoRA, r=16, α=32; base model per `adapter_config.json`: `unsloth/qwen2-vl-7b-instruct-unsloth-bnb-4bit`). The SDK's `from_pretrained()` does not load it yet (see below).
- **Multichain Reputation**: Support for ERC-8259 across Ethereum (Solidity), Starknet (Cairo), and Aptos (Move).

---

## 🛠️ Local Development (Mock Server) [NEW]

You no longer need to run the full Docker stack to build with Sigui. The SDK now ships with an embedded FastAPI mock server that simulates probabilistic risk heuristics.

```python
import asyncio
from sigui import SiguiClient, start_mock_server

async def main():
    # 1. Start the mock server in a background thread
    server = start_mock_server(port=8765)
    
    # 2. Connect the client to the mock URL
    async with SiguiClient(api_url=server.url) as client:
        result = await client.evaluate(
            amount=5000.0, 
            destination="0x000000000000000000000000000000000000dead" # Known bad
        )
        print(f"Verdict: {result.verdict} | Risk: {result.risk_score}")
        # -> Verdict: Verdict.BLOCK | Risk: 0.97
        
    # 3. Shutdown cleanly
    server.stop()

asyncio.run(main())
```

---

## 🤖 Framework Integrations

### 🔴 ElizaOS (New in 0.3.1)
Use Sigui as a security plugin in your ElizaOS character config.

```python
# The python backend for the Eliza plugin
from sigui.integrations.elizaos import SiguiElizaPlugin

plugin = SiguiElizaPlugin(api_url="http://localhost:8000", agent_id="eliza_defi")
```
*Note: This pairs with the `@elizaos/plugin-sigui` npm package in your TypeScript agent.*

### 🦜 LangChain / LangGraph
```python
from sigui import SiguiClient
from sigui.integrations.langchain import create_langchain_tool

client = SiguiClient(api_url="http://localhost:8000")
sigui_tool = create_langchain_tool(client, auto_escalate=True)

# Add sigui_tool to your LangChain agent's tool list
```

---

## 🖥️ DePIN Node: `from_pretrained`

> **Current behavior (v0.3.1)**: `from_pretrained()` does **not** download or load the Imina-Na V2 LoRA adapter (`Ibonon/imina_na_v2_lora`). It simulates a download/progress bar (it does not call `snapshot_download`) and starts the bundled local mock server (`start_mock_server`). The `model_id` argument is only used in console output.

```python
import asyncio
from sigui import from_pretrained

async def run_node():
    # Simulated progress + local mock server — no real model inference.
    client = await from_pretrained()

    result = await client.evaluate(amount=100, destination="0xAbc...")
    print(result.verdict)

    await client.close()

asyncio.run(run_node())
```

---

## ⛓️ Multi-Chain Smart Contracts [NEW]

Sigui enforces reputation across execution environments:

- **Ethereum (Solidity)**: Reference implementations for the ERC-8259 Draft (`packages/erc8259`, `assets/erc-8259`); Draft in `ethereum/ERCs`, not ratified. *Note: Legacy Vyper prototype in `contracts/ethereum` is deprecated (Sepolia address predates PR #2137; no compliant redeployment has been executed yet).*
- **Starknet (Cairo 2.x)**: Native ZK-Rollup multi-oracle oracle validation (`contracts/starknet`). High-throughput proprietary architecture.
- **Aptos (Move)**: `contracts/aptos` has a recorded **devnet** reference deployment (2026-12-22; devnet resets periodically and is not testnet; testnet not deployed). Move unit tests pass (25/25); the Move Prover was not executed in a valid configuration, so its `spec` blocks are unverified and no proof is claimed. A minimal read-only TypeScript client lives in `packages/aptos-client-sigui`.

---

## 📄 License
MIT © Sigui Protocol.
*Built for the Agentic Economy.*
