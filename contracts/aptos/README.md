# Sigui Protocol — Aptos Move Contracts

This directory contains the Aptos Move implementation of Sigui's two core
modules:

1. **`sigui::agent_reputation`** — per-agent identity (`did:...` bytes) and
   reputation profile stored in a `Table<address, AgentProfile>` inside a
   `ReputationRegistry` resource. **It does not use Move Objects**, and it is
   not a compliant ERC-8259 implementation.
2. **`sigui::threat_registry`** — registry of reported threat patterns with
   multi-oracle validation (two distinct whitelisted oracles required).

Current status at a glance:

| Item | Status |
|---|---|
| Move unit tests | **25 passed, 0 failed** (`aptos move test`) |
| Devnet deployment | **Executed** on 2026-12-22 (module address `0x978c...1581`), 5 transactions verified via devnet REST |
| Aptos testnet deployment | **Not executed** — faucet requires Google/Firebase authentication; account created but unfunded |
| Move Prover | **Attempted, not verified** — 15 roots reported ok, 8 failed; no proof claimed |
| TypeScript read client | Minimal read-only client in `packages/aptos-client-sigui/` (6 unit tests, live devnet smoke script) |
| Security audit | Not performed |

The formal AIP draft in [`AIP_PROPOSAL.md`](AIP_PROPOSAL.md) is a **Draft, not
submitted or ratified**, and has been aligned with this implementation.

## Modules and API

### `agent_reputation`

Constants: `MAX_SCORE = 1_000_000`, `INITIAL_SCORE = 100`, tier lower bounds
`0 / 250 / 500 / 850` → `Bronze (0) / Silver (1) / Gold (2) / Platinum (3)`,
slashing `2_500 / 10_000` basis points (25 %).

| Entry function | Access | Behaviour |
|---|---|---|
| `initialize(admin)` | once per `admin` | Creates `ReputationRegistry` under `admin`; `admin` becomes the oracle. |
| `register_agent(account, registry_owner, did)` | any signer | Registers `account` under `registry_owner` with score 100, Bronze, active. Rejects empty DID and duplicates. |
| `update_reputation(oracle, registry_owner, agent, delta, increase, reason)` | oracle only | Saturating add (cap `MAX_SCORE`) or subtract (floor 0); refuses inactive agents and `delta == 0`; recomputes tier; emits event. |
| `slash_agent(oracle, registry_owner, agent, reason)` | oracle only | Deducts 25 % of score, recomputes tier, marks agent inactive, increments `threat_count`; emits event. |
| `reactivate_agent(oracle, registry_owner, agent)` | oracle only | Sets the agent active again. |
| `transfer_oracle(oracle, registry_owner, new_oracle)` | current oracle only | Transfers oracle authority. |

Views: `get_reputation(registry_owner, agent)`, `get_tier(registry_owner, agent)`,
`is_active(registry_owner, agent)`, `get_threat_count(registry_owner, agent)`,
`get_did(registry_owner, agent)`, `total_agents(registry_owner)`,
`get_oracle(registry_owner)`.

Errors use canonical `std::error` categories (`already_exists`,
`not_found`, `permission_denied`, `invalid_argument`, `invalid_state`) with
subcodes 1–8 (`EALREADY_INITIALIZED` … `EZERO_DELTA`).

### `threat_registry`

| Entry function | Access | Behaviour |
|---|---|---|
| `initialize(admin)` | any signer | Creates `ThreatRegistry` under `admin` if absent (idempotent); seeds `oracles = [admin]`. |
| `add_oracle(admin, registry_addr, new_oracle)` | signer must equal `registry_addr` | Adds a distinct oracle address. No removal function exists. |
| `report_threat_entry(reporter, registry_addr, severity, pattern_hash)` | any signer | Entry wrapper around `report_threat`; stores a threat with auto-incrementing id and emits `ThreatReportedEvent` (via `0x1::event::emit`). |
| `validate_threat(oracle, registry_addr, threat_id)` | whitelisted oracle | Records a distinct oracle validation; same oracle cannot validate twice (`EORACLE_ALREADY_VALIDATED = 4`); sets `validated = true` on the second distinct oracle; emits `ThreatValidatedEvent`. |

Views: `get_threat_count(registry_addr)`,
`is_threat_validated(registry_addr, threat_id)`.

Errors: `ENOT_AUTHORIZED = 1`, `ETHREAT_NOT_FOUND = 2`,
`EALREADY_VALIDATED = 3`, `EORACLE_ALREADY_VALIDATED = 4`.

## Testing

```bash
cd contracts/aptos
aptos move test
```

Last local run (Aptos CLI 9.7.0): **25 passed, 0 failed**
(16 `reputation_tests`, 9 `threat_registry_tests`). The tests cover
initialization, duplicate/empty-DID rejection, default reputation, tier
transitions, saturating arithmetic, slashing/reactivation, oracle-only access,
oracle transfer, threat reporting/ids, distinct-oracle quorum, double
validation by the same oracle, and unknown threats.

## Devnet deployment (real, verified)

Executed on **Aptos devnet** on 2026-12-22 with CLI profile `sigui_devnet`.
Full archive: [`deployments/devnet-2026-12-22.json`](deployments/devnet-2026-12-22.json)
(addresses, full transaction hashes, gas, versions, REST verification,
view results).

- Deployer / package / registry owner / threat registry address:
  `0x978c84160da62827983c17803e3faa94f371067e0b3869595d8c2232edaf1581`
- Agent registered: deployer itself, DID `did:sigui:aptos:devnet-demo`
- Threat reported: id 1, severity 3, pattern `pattern-demo`
  (`0x7061747465726e2d64656d6f`)

| Step | Transaction hash | Gas | Version |
|---|---|---:|---:|
| Publish package (`0x1::code::publish_package_txn`) | `0x4cb7ed215d413705ee0de2a01ff74830df8dc8777427d1aaf0f8051b63309bc8` | 68169 | 46494193 |
| `agent_reputation::initialize` | `0xd2463334f1852a22356560bbb2aca7a708fbd12d848b98745436a41392bcdad0` | 5330 | 46495965 |
| `threat_registry::initialize` | `0xcf7d41fbe2190c560ce5e68049e2c820c025a9d812323a9cb6563a42f7c97a5a` | 4714 | 46496319 |
| `agent_reputation::register_agent` | `0x82523fff628b4e65cfd7b770dc9a8dcaa3833e049be628eaac8708e6bf0ecc4b` | 4561 | 46497847 |
| `threat_registry::report_threat_entry` | `0x20c95269e0b70e2bb397a9edc5764d0c4c747ce8759cb03b8ce84fb15a2cdb41` | 4503 | 46498186 |

All five were re-read from
`https://api.devnet.aptoslabs.com/v1/transactions/by_hash/<hash>` and returned
`success: true`, `vm_status: "Executed successfully"`. Explorer form:
`https://explorer.aptoslabs.com/txn/<hash>?network=devnet`.

Observed views at record time (both REST `/v1/view` and the TypeScript client):

| View | Result |
|---|---|
| `agent_reputation::get_reputation(deployer, deployer)` | `100` |
| `get_tier` | `0` (Bronze) |
| `is_active` | `true` |
| `agent_reputation::get_threat_count` | `0` |
| `threat_registry::get_threat_count` | `1` |
| `threat_registry::is_threat_validated(deployer, 1)` | `false` (needs a second distinct oracle; only the deployer is an oracle) |

### Aptos testnet status

**No testnet deployment exists.** The faucet requires a Google/Firebase
bearer token, which was unavailable; an unauthenticated request to
`https://faucet-e2.testnet.aptoslabs.com/fund` returned HTTP 500. The testnet
profile `sigui_deployer` was created but never funded:
`0x68b4c2d422df6576d9c1af0bd6639d03099d0db99cc2f62d6592e9886f6786a4`.
Do not present the devnet transaction hashes above as testnet hashes.
[`deploy_testnet.py`](deploy_testnet.py) and
[`deploy_testnet.sh`](deploy_testnet.sh) are legacy testnet helpers targeting
the `sigui_deployer` profile; they were not used for the devnet deployment and
have not been run successfully on testnet. No private keys are committed.

## Move Prover status (not verified)

`spec` blocks exist in the sources for the Move Prover, but they are
**unverified** and provide **no mathematical guarantee**.

Attempted locally on Windows with Aptos CLI 9.7.0, Boogie 3.5.6 (`dotnet tool`),
and Z3 4.13.0 via `aptos move prove --dev`:

- The CLI rejected Boogie 3.5.8 ("expected at most version 3.5.6.0") and Z3
  5.5.0 ("expected at most version 4.13.0"), so 3.5.6 / 4.13.0 were used.
- The prover log reports **15 verification roots ok** and **8 failed**, plus
  5 `unexpected boogie output: *** MODEL ...` parser diagnostics; the command
  exits non-zero.
- Failed roots: `agent_reputation::{initialize, register_agent,
  update_reputation, slash_agent, reactivate_agent, transfer_oracle}` and
  `threat_registry::{report_threat, validate_threat}`.
- Reported causes include `abort not covered by any of the aborts_if clauses`,
  `abort code not covered by any of the aborts_if or aborts_with clauses`
  (for example timestamp/event/table aborts not modelled in specs), and a
  `post-condition does not hold` in `slash_agent`.
- An alternative `--lean` attempt failed with `VEREX_ROOT is not set`.

Consequently no contract is claimed formally verified. Fixing the specs
(modelling abort conditions, correcting slash postconditions, resolving the
Boogie model-output parser issue) remains open work.

## TypeScript read client

[`packages/aptos-client-sigui/`](../../packages/aptos-client-sigui) wraps the
view functions listed above with a minimal `@aptos-labs/ts-sdk`-based read
client. It has mocked unit tests and a live read-only devnet smoke script
(`examples/devnet-smoke.mjs`) that reproduced the view values in the table
above on 2026-12-22.

## Known limitations

- Only the registry owner/deployer holds the reputation oracle role; it is a
  single privileged address until `transfer_oracle` is used.
- `threat_registry` starts with one oracle; no oracle removal or governance
  exists, and reporting is permissionless (no bond, fee or anti-spam).
- Threat validation and reputation slashing are separate manual calls; there
  is no automatic on-chain link between them.
- No security audit, no testnet/mainnet deployment, and no verified formal
  proof.
- Deployment scripts are not parameterised for devnet and should not be
  treated as an end-to-end reproducible deployment tool.
- `aptos move test` passes locally and is executed by the `aptos-move-tests`
  CI job (Aptos CLI 9.7.0); the TypeScript client is checked by the
  `aptos-ts-client` CI job.
- No Move Prover verification, testnet or mainnet deployment is available
  yet (see above); the devnet record must not be cited as testnet evidence.
