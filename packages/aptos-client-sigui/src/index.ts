import type { Aptos } from "@aptos-labs/ts-sdk";

/** Subset of the Aptos SDK used by the read-only client. */
export type SiguiViewClient = Pick<Aptos, "view">;

export interface SiguiAptosClientOptions {
  /** Address where `agent_reputation` and `threat_registry` are published. */
  packageAddress: string;
  /** Account holding the ReputationRegistry resource. */
  registryOwner: string;
  /** Account holding the ThreatRegistry resource (defaults to registryOwner). */
  threatRegistryAddress?: string;
}

export type Tier = 0 | 1 | 2 | 3;

const MODULE_AGENT_REPUTATION = "agent_reputation";
const MODULE_THREAT_REGISTRY = "threat_registry";

function toBoolean(value: unknown): boolean {
  return value === true || value === "true" || value === 1 || value === "1";
}

/** Minimal read-only client for the deployed Sigui Aptos modules. */
export class SiguiAptosClient {
  private readonly threatRegistryAddress: string;

  constructor(
    private readonly aptos: SiguiViewClient,
    private readonly options: SiguiAptosClientOptions,
  ) {
    this.threatRegistryAddress =
      options.threatRegistryAddress ?? options.registryOwner;
  }

  private async view(
    moduleName: string,
    functionName: string,
    functionArguments: (string | number | boolean)[],
  ): Promise<unknown> {
    const [first] = await this.aptos.view({
      payload: {
        function: `${this.options.packageAddress}::${moduleName}::${functionName}`,
        typeArguments: [],
        functionArguments,
      },
    });
    return first;
  }

  async getReputation(agent: string): Promise<number> {
    return Number(
      await this.view(MODULE_AGENT_REPUTATION, "get_reputation", [
        this.options.registryOwner,
        agent,
      ]),
    );
  }

  async getTier(agent: string): Promise<Tier> {
    return Number(
      await this.view(MODULE_AGENT_REPUTATION, "get_tier", [
        this.options.registryOwner,
        agent,
      ]),
    ) as Tier;
  }

  async isActive(agent: string): Promise<boolean> {
    return toBoolean(
      await this.view(MODULE_AGENT_REPUTATION, "is_active", [
        this.options.registryOwner,
        agent,
      ]),
    );
  }

  async getAgentThreatCount(agent: string): Promise<number> {
    return Number(
      await this.view(MODULE_AGENT_REPUTATION, "get_threat_count", [
        this.options.registryOwner,
        agent,
      ]),
    );
  }

  async getThreatCount(): Promise<number> {
    return Number(
      await this.view(MODULE_THREAT_REGISTRY, "get_threat_count", [
        this.threatRegistryAddress,
      ]),
    );
  }

  async isThreatValidated(threatId: number | bigint): Promise<boolean> {
    return toBoolean(
      await this.view(MODULE_THREAT_REGISTRY, "is_threat_validated", [
        this.threatRegistryAddress,
        threatId.toString(),
      ]),
    );
  }
}
