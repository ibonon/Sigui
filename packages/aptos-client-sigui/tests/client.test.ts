import { describe, expect, it, vi } from "vitest";

import { SiguiAptosClient, type SiguiViewClient } from "../src/index.js";

const PACKAGE = "0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581";
const OWNER = PACKAGE;
const AGENT = "0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581";

function makeClient(result: unknown, extra: { threatRegistryAddress?: string } = {}) {
  const view = vi.fn().mockResolvedValue([result]);
  const client = new SiguiAptosClient(
    { view } as unknown as SiguiViewClient,
    { packageAddress: PACKAGE, registryOwner: OWNER, ...extra },
  );
  return { client, view };
}

describe("SiguiAptosClient", () => {
  it("reads agent reputation through agent_reputation::get_reputation", async () => {
    const { client, view } = makeClient("100");

    await expect(client.getReputation(AGENT)).resolves.toBe(100);
    expect(view).toHaveBeenCalledWith({
      payload: {
        function: `${PACKAGE}::agent_reputation::get_reputation`,
        typeArguments: [],
        functionArguments: [OWNER, AGENT],
      },
    });
  });

  it("reads tier as a number", async () => {
    const { client, view } = makeClient(2);
    await expect(client.getTier(AGENT)).resolves.toBe(2);
    expect(view.mock.calls[0][0].payload.function).toBe(
      `${PACKAGE}::agent_reputation::get_tier`,
    );
  });

  it("normalises boolean views returned as booleans or strings", async () => {
    await expect(makeClient(true).client.isActive(AGENT)).resolves.toBe(true);
    await expect(makeClient("false").client.isActive(AGENT)).resolves.toBe(false);
    expect(makeClient(true).view).toBeDefined();
  });

  it("reads the per-agent threat count and registry threat count", async () => {
    const agentCount = makeClient("3");
    await expect(agentCount.client.getAgentThreatCount(AGENT)).resolves.toBe(3);
    expect(agentCount.view.mock.calls[0][0]).toEqual({
      payload: {
        function: `${PACKAGE}::agent_reputation::get_threat_count`,
        typeArguments: [],
        functionArguments: [OWNER, AGENT],
      },
    });

    const registryCount = makeClient("1", {
      threatRegistryAddress: "0xabc",
    });
    await expect(registryCount.client.getThreatCount()).resolves.toBe(1);
    expect(registryCount.view.mock.calls[0][0]).toEqual({
      payload: {
        function: `${PACKAGE}::threat_registry::get_threat_count`,
        typeArguments: [],
        functionArguments: ["0xabc"],
      },
    });
  });

  it("reads threat validation with stringified u64 ids", async () => {
    const { client, view } = makeClient(true);
    await expect(client.isThreatValidated(1)).resolves.toBe(true);
    expect(view).toHaveBeenCalledWith({
      payload: {
        function: `${PACKAGE}::threat_registry::is_threat_validated`,
        typeArguments: [],
        functionArguments: [OWNER, "1"],
      },
    });

    const big = makeClient(false);
    await expect(big.client.isThreatValidated(9007199254740993n)).resolves.toBe(
      false,
    );
    expect(big.view.mock.calls[0][0].payload.functionArguments).toEqual([
      OWNER,
      "9007199254740993",
    ]);
  });

  it("propagates view errors", async () => {
    const view = vi.fn().mockRejectedValue(new Error("module not found"));
    const client = new SiguiAptosClient(
      { view } as unknown as SiguiViewClient,
      { packageAddress: PACKAGE, registryOwner: OWNER },
    );
    await expect(client.getReputation(AGENT)).rejects.toThrow("module not found");
  });
});
