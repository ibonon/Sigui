# @sigui/aptos-client

Minimal TypeScript read-only client for the Sigui Aptos Move modules
(`sigui::agent_reputation` and `sigui::threat_registry`).

- Zero runtime dependencies beyond a structural `view` client (use an
  `@aptos-labs/ts-sdk` `Aptos` instance; declared as a peer dependency).
- Wraps six view functions: `get_reputation`, `get_tier`, `is_active`,
  per-agent `get_threat_count`, registry `get_threat_count` and
  `is_threat_validated`.
- Reads only; write entry payloads are intentionally out of scope for this
  minimal client.

## Install and build

```bash
cd packages/aptos-client-sigui
npm ci
npm run build
npm test
```

## Usage

```ts
import { Aptos, AptosConfig, Network } from "@aptos-labs/ts-sdk";
import { SiguiAptosClient } from "@sigui/aptos-client";

const packageAddress = process.env.SIGUI_PACKAGE_ADDRESS;
if (!packageAddress) {
  throw new Error("SIGUI_PACKAGE_ADDRESS is required");
}

const aptos = new Aptos(new AptosConfig({ network: Network.DEVNET }));
const client = new SiguiAptosClient(aptos, {
  packageAddress,
  registryOwner: process.env.SIGUI_REGISTRY_OWNER ?? packageAddress, // account holding ReputationRegistry
  threatRegistryAddress:
    process.env.SIGUI_THREAT_REGISTRY ?? packageAddress, // optional
});

const agentAddress = process.env.SIGUI_AGENT_ADDRESS ?? packageAddress;
const reputation = await client.getReputation(agentAddress); // u64 -> number
const tier = await client.getTier(agentAddress); // 0..3
const active = await client.isActive(agentAddress); // boolean
const agentThreats = await client.getAgentThreatCount(agentAddress);
const threatCount = await client.getThreatCount();
const validated = await client.isThreatValidated(1);
```

`get_reputation`, `get_tier`, `is_active` and per-agent `get_threat_count`
take `(registry_owner, agent)` on-chain; the client passes `registryOwner`
automatically. `getThreatCount` and `isThreatValidated` target the threat
registry resource address (`threatRegistryAddress`).

## Live devnet smoke test

After `npm run build`, run the read-only script against an Aptos devnet
deployment:

```bash
SIGUI_PACKAGE_ADDRESS=<deployed-module-address> node examples/devnet-smoke.mjs
```

`SIGUI_PACKAGE_ADDRESS` is required — the script has **no hardcoded default
address**. Optional overrides: `SIGUI_REGISTRY_OWNER`, `SIGUI_THREAT_REGISTRY`
and `SIGUI_AGENT_ADDRESS` (the latter two default to the package address, and
the recorded 2026-12-22 devnet address lives in
[`contracts/aptos/deployments/devnet-2026-12-22.json`](../../../contracts/aptos/deployments/devnet-2026-12-22.json)).
It calls all six views and prints the JSON result.

## Scope

- Package tested with mocked `view` calls in `tests/client.test.ts`.
- No wallet, signing, submission or write payload builders.
- Address formatting is passed through to the SDK; no normalisation is done.
