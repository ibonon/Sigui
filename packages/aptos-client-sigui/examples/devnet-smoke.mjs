// Live read-only smoke test against the recorded Aptos devnet deployment.
// Usage: npm run build && node examples/devnet-smoke.mjs
import { Aptos, AptosConfig, Network } from "@aptos-labs/ts-sdk";

import { SiguiAptosClient } from "../dist/index.js";

const packageAddress =
  process.env.SIGUI_PACKAGE_ADDRESS ??
  "0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581";
const registryOwner = process.env.SIGUI_REGISTRY_OWNER ?? packageAddress;
const threatRegistryAddress =
  process.env.SIGUI_THREAT_REGISTRY ?? registryOwner;
const agent = process.env.SIGUI_AGENT_ADDRESS ?? packageAddress;

const aptos = new Aptos(new AptosConfig({ network: Network.DEVNET }));
const client = new SiguiAptosClient(aptos, {
  packageAddress,
  registryOwner,
  threatRegistryAddress,
});

console.log(
  JSON.stringify(
    {
      network: "devnet",
      packageAddress,
      agent,
      reputation: await client.getReputation(agent),
      tier: await client.getTier(agent),
      active: await client.isActive(agent),
      agentThreatCount: await client.getAgentThreatCount(agent),
      threatCount: await client.getThreatCount(),
      threat1Validated: await client.isThreatValidated(1),
    },
    null,
    2,
  ),
);
