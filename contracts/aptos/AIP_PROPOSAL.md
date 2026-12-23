---
aip:
title: On-Chain Autonomous Agent Identity and Security Reputation on Aptos
author: Eric Warma (@ibonon) <ericwarma2006@gmail.com>, Sigui Protocol Team
discussions-to: https://github.com/aptos-foundation/AIPs/issues
Status: Draft (not submitted, not ratified)
type: Standard (Framework)
created: 09/13/2026
---

# AIP-XXX: On-Chain Autonomous Agent Identity & Security Reputation (Draft)

> **Status accuracy note (2026-12-22).** This is a working draft kept in the
> repository for review; it has **not** been submitted to the Aptos AIP process
> and is not ratified. The reference Move implementation exists, passes 25 unit
> tests, and was deployed to **Aptos devnet** (not testnet) on 2026-12-22;
> devnet is periodically reset, so this is a point-in-time record. The Move
> Prover was **not executed** (its specs are unverified), the contracts have
> **not** been audited, and no public testnet or mainnet deployment exists. See
> [`deployments/devnet-2026-12-22.json`](deployments/devnet-2026-12-22.json) and
> [`README.md`](README.md).
>
> Earlier revisions of this file described Move Objects, a 0–1000 score with
> `INITIAL_SCORE = 500`, and quoted transaction hashes that did not exist. None
> of those claims match the current implementation and they have been removed.

## Summary

This draft proposes a minimal, composable registry for autonomous AI agents on
Aptos:

1. **Agent identity and reputation (`sigui::agent_reputation`)**: each agent
   address may register a W3C DID (`did:sigui:aptos:...` encoded as UTF-8
   bytes) and receives a reputation profile held in an on-chain table. An
   authorised oracle can update score, slash an agent (25 %, marking it
   inactive), reactivate it, and transfer its oracle role. Protocols can read
   score, tier and active status through view functions.
2. **Threat registry (`sigui::threat_registry`)**: any signer can report a
   threat pattern (severity + opaque hash); a whitelist of oracles validates
   reports, requiring **two distinct oracles** before a threat is marked
   validated.

The current implementation uses ordinary Aptos resources and
`aptos_std::table::Table`, **not Move Objects**; agents do not own transferable
capability objects. Identity is simply an address-keyed profile registered by
the agent's signer account.

## Motivation

Autonomous agents interacting with Aptos protocols need portable, queryable
signals about identity and past behaviour, and a shared record of known
malicious patterns. A small on-chain registry can let other Move modules gate
actions with checks such as `agent_reputation::get_tier(owner, agent)`, while
keeping the trust assumptions explicit (oracle privileges, reporting openness,
and the absence of an on-chain economic bond).

## Out of scope

- Off-chain LLM/vision inference and GPU scheduling.
- Automatic slashing triggered by `threat_registry`; currently validation and
  reputation slashing are manual, separate entry calls.
- Economic bonds, staking, fees, arbitration, governance or oracle slashing.
- Bridging, fiat on-ramps, privacy, and cross-chain state.
- A compliant ERC-8259 implementation (this draft is Aptos-native and minimal).

## Current implementation status

| Deliverable | Status (2026-12-22) |
|---|---|
| Move modules `agent_reputation`, `threat_registry` | Implemented in `contracts/aptos/sources/` |
| Move unit tests | **25 passed, 0 failed** locally with Aptos CLI 9.7.0 |
| Devnet deployment | **Executed**; 5 transactions verified through devnet REST; devnet is reset periodically (point-in-time record) |
| Aptos testnet deployment | **Not executed**; faucet requires Google/Firebase authentication, created account remains unfunded |
| Move Prover (`aptos move prove --dev`) | **Not executed**; no proof claimed (exact toolchain errors below) |
| TypeScript read client | Minimal read-only client in `packages/aptos-client-sigui/` (6 unit tests, live devnet smoke test) |
| Benchmark | Rule-engine regression scenarios on 40 hand-authored scenarios (conformance, not real-world detection); **not** an evaluation on `sigui-depin-1m` |
| Independent security audit | Not performed |

## Specification

### `agent_reputation`

Constants:

```move
const MAX_SCORE: u64 = 1_000_000;
const INITIAL_SCORE: u64 = 100;
const TIER_BRONZE: u8 = 0;
const TIER_SILVER: u8 = 1;
const TIER_GOLD: u8 = 2;
const TIER_PLATINUM: u8 = 3;
// Tier lower bounds: 0, 250, 500, 850
// Slashing: 2_500 / 10_000 basis points = 25 %
```

Data model:

```move
struct AgentProfile has store {
    reputation_score: u64,
    tier: u8,
    threat_count: u64,
    is_active: bool,
    registered_at: u64,
    last_updated: u64,
    did: vector<u8>,
}

struct ReputationRegistry has key {
    agents: Table<address, AgentProfile>,
    total_agents: u64,
    oracle: address,
    agent_registered_events: EventHandle<AgentRegisteredEvent>,
    reputation_updated_events: EventHandle<ReputationUpdatedEvent>,
    agent_slashed_events: EventHandle<AgentSlashedEvent>,
}
```

The registry is stored under the `registry_owner` address that calls
`initialize`. That signer becomes the initial oracle. Functions take the
registry owner address explicitly so one contract package can serve multiple
registries.

Entry functions:

```move
public entry fun initialize(admin: &signer)
public entry fun register_agent(account: &signer, registry_owner: address, did: vector<u8>)
public entry fun update_reputation(oracle: &signer, registry_owner: address, agent: address, delta: u64, increase: bool, reason: vector<u8>)
public entry fun slash_agent(oracle: &signer, registry_owner: address, agent: address, reason: vector<u8>)
public entry fun reactivate_agent(oracle: &signer, registry_owner: address, agent: address)
public entry fun transfer_oracle(oracle: &signer, registry_owner: address, new_oracle: address)
```

Behaviour:

- `register_agent` requires an existing registry, non-empty `did`, and no
  existing profile for the signing account. It creates a profile with score
  `100`, tier Bronze (`0`), `threat_count = 0`, active `true`, timestamps from
  `timestamp::now_seconds()`.
- `update_reputation` accepts only the current oracle, requires `delta > 0`,
  an existing active agent, and applies saturating addition capped at
  `MAX_SCORE` or saturating subtraction floored at `0`; tier is recomputed.
- `slash_agent` accepts only the current oracle, requires an active agent,
  deducts `floor(score * 2500 / 10000)`, recomputes tier, sets `is_active =
  false`, and increments `threat_count`.
- `reactivate_agent` accepts only the current oracle and sets `is_active =
  true`.
- `transfer_oracle` accepts only the current oracle and replaces it.

View functions:

```move
#[view] public fun get_reputation(registry_owner: address, agent: address): u64
#[view] public fun get_tier(registry_owner: address, agent: address): u8
#[view] public fun is_active(registry_owner: address, agent: address): bool
#[view] public fun get_threat_count(registry_owner: address, agent: address): u64
#[view] public fun get_did(registry_owner: address, agent: address): vector<u8>
#[view] public fun total_agents(registry_owner: address): u64
#[view] public fun get_oracle(registry_owner: address): address
```

The per-agent views abort if the registry or profile does not exist.

Error codes use `std::error` categories with local subcodes:

- `EALREADY_INITIALIZED = 1` (`already_exists`)
- `ENOT_INITIALIZED = 2` (`not_found`)
- `ENOT_ORACLE = 3` (`permission_denied`)
- `EAGENT_NOT_FOUND = 4` (`not_found`)
- `EAGENT_ALREADY_EXISTS = 5` (`already_exists`)
- `EAGENT_INACTIVE = 6` (`invalid_state`)
- `EDID_EMPTY = 7` (`invalid_argument`)
- `EZERO_DELTA = 8` (`invalid_argument`)

### `threat_registry`

Data model:

```move
struct ThreatPattern has store, drop, copy {
    id: u64,
    severity: u8,
    pattern_hash: vector<u8>,
    reporter: address,
    validated: bool,
    timestamp: u64,
    validator_count: u64,
    validators: vector<address>, // prevents one oracle validating twice
}

struct ThreatRegistry has key {
    threats: Table<u64, ThreatPattern>,
    threat_count: u64,
    oracles: vector<address>,
}
```

Functions:

```move
public entry fun initialize(admin: &signer)
public entry fun add_oracle(admin: &signer, registry_addr: address, new_oracle: address)
public fun report_threat(reporter: &signer, registry_addr: address, severity: u8, pattern_hash: vector<u8>): u64
public entry fun report_threat_entry(reporter: &signer, registry_addr: address, severity: u8, pattern_hash: vector<u8>)
public entry fun validate_threat(oracle: &signer, registry_addr: address, threat_id: u64)
#[view] public fun get_threat_count(registry_addr: address): u64
#[view] public fun is_threat_validated(registry_addr: address, threat_id: u64): bool
```

Behaviour:

- `initialize` creates the registry under the admin signer if absent and seeds
  the oracle whitelist with the admin address. It is idempotent (returns
  without changes if the resource already exists).
- `add_oracle` requires the signer address to equal `registry_addr` and adds a
  new distinct address to the oracle whitelist.
- `report_threat` is permissionless, assigns the next sequential id, stores
  the threat with `validated = false`, emits `ThreatReportedEvent`, and returns
  the id. `report_threat_entry` is the entry wrapper.
- `validate_threat` requires a whitelisted oracle signer, an existing threat
  not already validated, and that the same oracle has not already validated
  that threat (`EORACLE_ALREADY_VALIDATED = 4`). It records the oracle; on the
  second distinct validator, `validated` becomes `true`.
  `is_threat_validated` returns `false` for an unknown threat id.
- Events are `#[event]` structs emitted through `0x1::event::emit`.

Errors: `ENOT_AUTHORIZED = 1`, `ETHREAT_NOT_FOUND = 2`,
`EALREADY_VALIDATED = 3`, `EORACLE_ALREADY_VALIDATED = 4`.

## Formal verification

`spec` blocks are present in both modules for the Move Prover, covering
abort conditions, score bounds, update monotonicity, access control and
registry invariants. **They are not verified: the Move Prover was not executed
in a valid configuration.**

With Aptos CLI 9.7.0 the local attempt could not run the prover and was
rejected by the toolchain checks with the exact errors
`expected at most version 3.5.6.0` (Boogie 3.5.8 installed) and
`expected at most version 4.13.0` (Z3 5.5.0 installed); the alternative
`--lean` invocation failed with `VEREX_ROOT is not set`. No successful prover
run was obtained and no formal proof is claimed.

Until the prover is executed successfully, this draft makes **no formal
correctness or overflow-freedom guarantee**; integer widths and saturating
guards are an implementation property, not a proven theorem.

## On-chain deployment record (devnet only)

The current reference package is deployed on **Aptos devnet** (not testnet;
devnet is periodically reset, so this is a point-in-time record), package and
deployer address:

`0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581`

| Action | Transaction hash (devnet) |
|---|---|
| Publish package | `0x4cb7ed215d413705ee0de2a01ff74830df8dc8777427d1aaf0f8051b63309bc8` |
| `agent_reputation::initialize` | `0xd2463334f1852a22356560bbb2aca7a708fbd12d848b98745436a41392bcdad0` |
| `threat_registry::initialize` | `0xcf7d41fbe2190c560ce5e68049e2c820c025a9d812323a9cb6563a42f7c97a5a` |
| `agent_reputation::register_agent` | `0x82523fff628b4e65cfd7b770dc9a8dcaa3833e049be628eaac8708e6bf0ecc4b` |
| `threat_registry::report_threat_entry` | `0x20c95269e0b70e2bb397a9edc5764d0c4c747ce8759cb03b8ce84fb15a2cdb41` |

All five transactions were checked via
`https://api.devnet.aptoslabs.com/v1/transactions/by_hash/<hash>` (`success:
true`). Recorded views: `get_reputation = 100`, `get_tier = 0` (Bronze),
`is_active = true`, per-agent `get_threat_count = 0`, registry
`get_threat_count = 1`, `is_threat_validated(1) = false`. Full archive:
[`deployments/devnet-2026-12-22.json`](deployments/devnet-2026-12-22.json).

**No testnet deployment exists.** The testnet faucet requires Google/Firebase
bearer authentication, unavailable at deployment time; an unauthenticated POST
to `https://faucet-e2.testnet.aptoslabs.com/fund` returned HTTP 500. A testnet
account was created but left unfunded
(`0x68b4c2d422df6576d9c1af0bd6639d03099d0db99cc2f62d6592e9886f6786a4`). No
testnet transaction hash is claimed.

## Testing, benchmark and client

- Move unit tests: `25 passed, 0 failed` (`contracts/aptos/tests/`:
  `reputation_tests.move` 16, `threat_registry_tests.move` 9) covering
  initialization, duplicates, empty DID, defaults, saturating updates, tier
  transitions, slashing, reactivation, oracle transfer/access, threat ids,
  distinct-oracle quorum, double validation by the same oracle, and unknown
  threats.
- Rule-engine regression scenarios: `benchmarks/run_benchmark.py` runs 40
  hand-authored scenarios (20 benign / 20 malicious) written after reading
  the engine; labels encode intended behavior, so accuracy measures
  conformance, not real-world detection, and this is **not** `sigui-depin-1m`.
  Archived run (base commit `fbfb362`): BLOCK-only accuracy `0.9750` (19 TP,
  0 FP, 20 TN, 1 FN — one malicious scenario escalated); BLOCK-or-ESCALATE
  accuracy `0.9750` (20 TP, 1 FP, 19 TN, 0 FN; F1 `0.97561`); rules-only
  `perf_counter` latency mean `0.2981 ms`, median `0.2560 ms`, p95 `0.4208 ms`
  on the recorded Windows run. Per-category results, the two misclassified
  scenarios, commit, Python, platform and corpus SHA-256 are in
  `benchmarks/results/latest.json` and `latest.md`. The engine was not tuned to
  reach 100%, and the HF dataset (~10.8 GB) was not downloaded; no performance
  claim is made for it.
- TypeScript read client: `packages/aptos-client-sigui/` wraps six views via
  `@aptos-labs/ts-sdk`, passes 6 mocked unit tests, builds with `tsc`, and its
  live devnet smoke test reproduced the view values above. Write payloads are
  not included.

Pending: Move Prover execution/verification, testnet deployment on a funded
account, benchmark on `sigui-depin-1m` or another public real dataset,
independent audit, and an Aptos ecosystem partner confirmation.

## Risks and drawbacks

- **Oracle centralisation**: `agent_reputation` has one oracle per registry
  with unilateral update/slash/reactivate/transfer powers. `threat_registry`
  starts with one oracle; quorum validation only works after `add_oracle` and
  there is no oracle removal, governance, or oracle slashing.
- **Permissionless reporting**: anyone can create threat entries; there is no
  bond, fee, rate limit, expiry or deletion, so spam/griefing and storage
  growth are unaddressed.
- **No automatic enforcement**: validating a threat does not slash an agent or
  block its transactions on-chain; consumers and oracles must act separately.
- **Slashing granularity**: integer division truncates to zero for scores
  below 4, and `reactivate_agent` does not require the agent to be inactive.
- **Unverified code**: specs do not currently verify, and no security audit
  has been performed.
- **Deployment asymmetry**: only devnet is live; testnet funding is blocked,
  and devnet state is not a production or mainnet commitment.

## Reference implementation

- Move modules and tests: [`contracts/aptos/`](.) —
  `sources/agent_reputation.move`, `sources/threat_registry.move`,
  `tests/reputation_tests.move`, `tests/threat_registry_tests.move`.
- Deployment archive: [`deployments/devnet-2026-12-22.json`](deployments/devnet-2026-12-22.json).
- TypeScript read client:
  [`packages/aptos-client-sigui/`](../../packages/aptos-client-sigui).
- Benchmark harness and report: [`benchmarks/`](../../benchmarks).

## Suggested next milestones

1. Set up a supported Move Prover toolchain (Boogie ≤ 3.5.6, Z3 ≤ 4.13.0),
   execute the prover and publish a full successful verification run; the
   current status is “not executed”.
2. Fund an Aptos testnet account through the authenticated faucet, deploy the
   same package, verify every transaction via testnet REST, and record it in a
   separate `deployments/testnet-*.json` file.
3. Evaluate the risk engine on `sigui-depin-1m` (or another public real
   dataset) with reproducible scripts and clear provenance, instead of relying
   on the authored scenario corpus.
4. Commission an independent Move audit before any mainnet or AIP submission.
5. Seek ecosystem partner confirmation and decide whether economic bonding /
   oracle governance belongs in a future version of this standard.
