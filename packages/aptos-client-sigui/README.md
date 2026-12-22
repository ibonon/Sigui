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

const packageAddress =
  "0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581"; // devnet deployment

const aptos = new Aptos(new AptosConfig({ network: Network.DEVNET }));
const client = new SiguiAptosClient(aptos, {
  packageAddress,
  registryOwner: packageAddress, // account holding ReputationRegistry
  threatRegistryAddress: packageAddress, // optional, defaults to registryOwner
});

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

After `npm run build`, run the read-only script against the recorded devnet
deployment:

```bash
node examples/devnet-smoke.mjs
```

It calls all six views for the deployer account
(`0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581`) and
prints the JSON result. Override addresses with `SIGUI_PACKAGE_ADDRESS`,
`SIGUI_REGISTRY_OWNER`, `SIGUI_THREAT_REGISTRY` and `SIGUI_AGENT_ADDRESS`.

## Scope

- Package tested with mocked `view` calls in `tests/client.test.ts`.
- No wallet, signing, submission or write payload builders.
- Address formatting is passed through to the SDK; no normalisation is done.
