// Live read-only smoke test against an Aptos devnet deployment.
// Usage: npm run build && SIGUI_PACKAGE_ADDRESS=<module-address> node examples/devnet-smoke.mjs
import { Aptos, AptosConfig, Network } from "@aptos-labs/ts-sdk";

import { SiguiAptosClient } from "../dist/index.js";

const packageAddress = process.env.SIGUI_PACKAGE_ADDRESS?.trim();
if (!packageAddress) {
  console.error(
    "Missing required environment variable SIGUI_PACKAGE_ADDRESS (deployed module address).",
  );
  process.exit(1);
}
const registryOwner = process.env.SIGUI_REGISTRY_OWNER?.trim() || packageAddress;
const threatRegistryAddress =
  process.env.SIGUI_THREAT_REGISTRY?.trim() || registryOwner;
const agent = process.env.SIGUI_AGENT_ADDRESS?.trim() || packageAddress;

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
