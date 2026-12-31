# Paseo as the orchestration layer

**Status:** proposed, for a proof of concept. Distilled from the [Paseo ideas](../.ideas/agent-foundry.paseo-personas.v2.md), the [supply-chain notes](../.ideas/agent-foundry.paseo-supply-chain.md) and the [orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md), checked against Paseo's source and documentation at release 0.23.0. Terms follow the [ontology](ontology.md).

## 1. Approach

**Separate provisioning from session management.** `af` provisions sandboxes. Paseo manages agent sessions inside them, one daemon per sandbox. Neither does the other's job:

- `af` never starts, lists or resumes agent sessions.
- Paseo never creates, changes or removes sandboxes itself. Our `af` plugin calls `af` for it.
- A control daemon on the host machine links the two. It runs no agents. It saves each sandbox's daemon as a connected host, and clients connect only to it.

The PoC proves this [target architecture](#target-architecture) end to end, in three milestones:

1. **Sandbox daemon:** `af --with paseo` creates a sandbox whose daemon starts at boot and keeps its state on the host mounts.
2. **Control daemon:** a daemon on the host machine that refuses every agent launch. `af` registers each sandbox with `paseo host add ssh://<sandbox>.sbx`. A client connected only to the control daemon runs Claude Code and Codex sessions in that sandbox, in worktrees, and they survive disconnects and `--recreate`.
3. **`af` plugin:** the control daemon creates a sandbox through `af` and registers it.

**Non-goals for the PoC:** remote and delegation modes, personas, cross-sandbox delegation, phone access, Paseo Hub, and listing or removing sandboxes from the plugin.

## 2. Architecture

### Target architecture

Paseo also runs on the host machine, as a **control daemon** that runs no agents. It is the single entry point for every client, and the only way to create sandboxes from the orchestration interface.

```mermaid
flowchart TD
    subgraph Clients
        Phone
        Browser
        Desktop["Paseo Desktop"]
    end
    subgraph Machine["Host machine"]
        Control["Control daemon<br/>refuses agent launches"]
        Plugin["af plugin: Sandboxes screen"]
        af["af"] --> SBX["SBX"]
        Control --- Plugin
        Plugin -->|"af … --json"| af
    end
    subgraph A["Sandbox: project-a-collab"]
        DA["Daemon"] --> AA["Agents"]
    end
    subgraph B["Sandbox: project-b-collab"]
        DB["Daemon"] --> AB["Agents"]
    end
    subgraph O["Orchestrator environment"]
        DO["Daemon"] --> AO["Research agents"]
    end
    Phone -->|"relay or Tailscale"| Control
    Browser --> Control
    Desktop --> Control
    Control -->|"connected host<br/>ssh://project-a-collab.sbx"| DA
    Control -->|"connected host"| DB
    Control -->|"connected host"| DO
    SBX -.->|creates| A
    SBX -.->|creates| B
```

| Part | Role |
|---|---|
| Client | Saves one Paseo host: the control daemon |
| Control daemon | Runs no agents: every provider is switched off, and a required `agent.open.before` hook refuses any launch as a backstop. Saves each sandbox's daemon as a connected host. Later reachable from outside the host machine through the relay or Tailscale. |
| `af` plugin | A "Sandboxes" screen and daemon-side RPCs that run `af`, which registers each new sandbox's daemon as a connected host. Our own reviewed code, running with the host machine user's rights. |
| Sandbox daemon | Runs that sandbox's agents. Listens on loopback only; reached by the control daemon over SSH. |
| [Orchestrator environment](backlog.md#orchestrator-environment) | A sandbox tied to no project, for research and planning sessions |

**Isolation:** each connected host is one-way and allows one hop. The control daemon reaches every sandbox. No sandbox reaches the control daemon, the host machine or another sandbox, and agents run only in sandboxes.

**Routing, confirmed from source:** when the app connects to a daemon that has connected hosts, it adds each of them to its own host list as a routed host, labelled "Via <origin>", and shows its workspaces and agent sessions like any other host. See `syncHostDiscovery` in [`packages/app/src/runtime/host-runtime.ts`](https://github.com/getpaseo/paseo/blob/68de943/packages/app/src/runtime/host-runtime.ts#L3536-L3590). The app does not discover hosts further through a routed host, which matches the one-hop rule. Routed hosts are in the changelog since 0.22.0, so the pinned 0.23.0 has them. Milestone 2 still checks this at runtime first.

### PoC layers

```mermaid
flowchart LR
    subgraph Machine["Host machine"]
        Client["Client<br/>(browser or Desktop)"]
        Control["Control daemon<br/>no providers"]
        Plugin["af plugin<br/>(milestone 3)"]
        af["af"] --> SBX["SBX"]
        Client --> Control
        Control --- Plugin
        Plugin --> af
    end
    subgraph S1["Sandbox: project-a-collab"]
        Hook["Kit boot hook"] --> D1["Paseo daemon<br/>127.0.0.1:6767"]
        D1 --> C1["Claude Code"]
        D1 --> X1["Codex"]
    end
    SBX -->|creates, mounts, kits| S1
    Control -->|"connected host<br/>ssh://project-a-collab.sbx"| D1
```

| Concern | `af` | Paseo |
|---|---|---|
| Sandbox, mounts, kits, network policy, GitHub token | ✓ | |
| Agent logins (`af login`) | ✓ | Uses them |
| Daemon installed and started at boot | ✓ (kit) | |
| Daemon configuration defaults | ✓ (kit) | Owns the file |
| Registering a sandbox with the control daemon | ✓ (plugin) | Stores it |
| Projects, workspaces, worktrees | | ✓ |
| Agent sessions: start, steer, resume, model choice | | ✓ |
| Agent profiles and delegation inside a sandbox | | ✓ (after the PoC) |

### Where state lives

The sandbox's state sits on host mounts and survives `--recreate`.

| State | Location |
|---|---|
| Sandbox daemon's Paseo home (`PASEO_HOME`): `config.json`, `paseo.db`, logs, keypair | `<project>_data/.paseo` |
| Paseo-managed worktrees (`worktrees.root`) | `<project>_persistentdir/worktrees/<sandbox>` |
| Conversations | Unchanged: `.claude` and `.codex` in the data directory |
| Control daemon's Paseo home, including `hosts.json` | On the host machine; location depends on the [control daemon runtime](#7-open-questions) |

`paseo.db` indexes workspaces and agent sessions and links each to the harness's own session ID. The conversation itself stays in the harness's store.

### Where agents start

An agent session always runs as a child process of the daemon that creates it, in a workspace directory on that daemon's machine.

| Who starts it | How the daemon is chosen | Control |
|---|---|---|
| A person in a client | The host selected in the client: the control daemon, or a routed sandbox host | The control daemon has no providers and refuses launches |
| An agent through Paseo's tools or `paseo run` | The calling daemon, unless the call names a connected host's `serverId` | Sandbox daemons have no connected hosts |
| Hub triggers | A daemon enrolled in Hub | Hub is not used |

So agents can only ever start in their own sandbox if:
- the control daemon has every provider switched off and the refusal hook installed,
- sandbox daemons have no connected hosts, and
- clients save only the control daemon.

Paseo Desktop always starts a daemon of its own on the machine it runs on. If Desktop is the client, that daemon is the control daemon and gets the same configuration (see [risks](#8-risks)).

### Registration

Paseo has two kinds of saved connection. The PoC uses both, each once per role.

| | Paseo host | Connected host |
|---|---|---|
| What | A client's saved connection to a daemon | A link from one daemon to another |
| Stored in | The client: browser, desktop app or phone | The daemon's `$PASEO_HOME/hosts.json` |
| Added with | Client: **Add host**, or opening a daemon's own web UI | `paseo host add` on the control daemon; the app has no screen for it |
| Purpose | A person reaches the control daemon | The control daemon reaches a sandbox daemon |
| PoC | ✓ One: the control daemon | ✓ Control daemon → each sandbox daemon: `af` adds it when the host has the `paseo` CLI |
| Target | ✓ One: the control daemon, also from the phone | ✓ Same. Never between sandboxes. |

### Client

The client never runs agents; it connects only to the control daemon, and reaches sandboxes as routed hosts. The candidates:

| Option | How it reaches the control daemon | Fit |
|---|---|---|
| **Control daemon's web UI in a host browser** | `http://127.0.0.1:6767` | Needs the control daemon to run from the npm CLI. The UI ships with the daemon, so versions always match. |
| **Paseo Desktop on the host machine** | Its bundled local daemon is the control daemon | Graphical, browser tabs that agents can drive. Bundles and updates its own daemon version. |
| Web UI served from an [orchestrator environment](backlog.md#orchestrator-environment) | Through a tunnel or published port | Later; conflicts with provisioning, which needs the host machine |
| Paseo Desktop in its own VM | SSH from that VM to the control daemon | Later. Desktop is a graphical app, so it cannot run in a headless SBX sandbox. |
| Paseo CLI on the host machine | `paseo` against the local daemon | Scripting and checks |

Which of the first two is the PoC client follows from the [control daemon runtime](#7-open-questions).

```mermaid
sequenceDiagram
    participant B as Client (host machine)
    participant C as Control daemon (host machine)
    participant D as Sandbox daemon
    participant A as Claude Code / Codex
    B->>C: Connect (only saved host)
    C-->>B: Connected hosts: project-a-collab
    Note over B: Adds "project-a-collab via control" as a routed host
    B->>C: Create agent on project-a-collab
    C->>D: Routed over SSH to 127.0.0.1:6767 in the VM
    D->>A: Start harness (Agent SDK / app-server)
    A-->>D: Events
    D-->>C: Timeline
    C-->>B: Timeline
    Note over B,D: Client closes: the session keeps running in the sandbox daemon
```

### Provisioning in the orchestration layer

Provisioning stays in `af`, on the host machine, because only the host machine can run SBX. Nothing inside a sandbox may create sandboxes. The orchestration layer reaches provisioning in stages:

| Stage | How sandboxes are created | Change |
|---|---|---|
| 1. By hand (milestones 1–2) | A person runs `af`, which registers the sandbox's daemon as a connected host when the host has the `paseo` CLI | `--with paseo` |
| 2. Plugin creates (milestone 3) | An RPC of the `af` plugin runs `af <path> --with paseo`, which registers the new sandbox | Plugin |
| 3. Full machine interface (after the PoC) | `af ls`, `af status`, `af up`, `af rm`, each with `--json`, behind a "Sandboxes" screen. Removing a sandbox also removes its connected host. `af ls --json`, `af rm` and the screen exist; `status`, `up` and `af rm --json` wait until something needs them. | New subcommands |

**Rejected topology:** one daemon on the host machine wrapping each agent launch into a sandbox with a launch wrap such as `sbx exec`. The daemon's terminals, Git operations and worktrees would then run on the host machine, and one daemon would span trust domains.

```mermaid
flowchart TD
    Person -->|"stage 1"| af
    Plugin["af plugin on the control daemon (stages 2–3)"] -->|"af …"| af
    af --> SBX
    SBX --> Sandboxes
    af -->|"paseo host add"| Control["Control daemon hosts.json"]
    Control -.->|"no agent launches"| X(("✗"))
```

## 3. Design

### Kit: `foundry-paseo`

Built by us, using the [community kit](https://github.com/Skycoder42/paseo-sbx/tree/main/sbx-kit/src) as reference. A mixin like the other `foundry-*` kits.

```text
kits/foundry-paseo/
  foundry-paseo.yaml          kit descriptor: args, capabilities, boot hook
  foundry-paseo.dockerfile    pinned Node image digest; npm ci from the lockfile
  package.json                @getpaseo/cli, exact version
  package-lock.json           committed, reviewed on every bump
  paseo.sh                    wrapper installed as /usr/local/bin/paseo
```

- **Install:**
  - Node 24 (Paseo needs at least 22.16) and Paseo, under root-owned `/opt/paseo`. Root ownership means a client's "update daemon" action cannot change the pinned version.
  - Only the `node` binary is copied: the base image has no Node, but it has the libraries Node links against, because both images are Debian 13.
  - `npm ci --ignore-scripts`. Three packages have install scripts: `node-pty` and `msgpackr-extract` ship prebuilt binaries, and `esbuild`'s script only checks its binary.
  - The Agent SDK's bundled `claude` binary (335 MB) is removed. Paseo runs `claude` from `PATH`, which is the `foundry-claude` release.
- **Arguments:** `project` and `sandbox`, passed by `af`, like `foundry-mounts`.
- **Capabilities:** `long-running@1`, and `lifecycle@1` with one startup hook, `background: true`.
- **Boot hook:**
  1. Export `PASEO_HOME`, `CLAUDE_CONFIG_DIR` and `CODEX_HOME` from the `project` argument. Taking them from the argument avoids a race: on first boot the hook runs before `af` writes `/etc/sandbox-persistent.sh`, and `paseo daemon restart` keeps the old environment.
  2. Set `worktrees.root` to `<project>_persistentdir/worktrees/<sandbox>` with `paseo daemon config set`.
  3. `exec paseo daemon run` with `PASEO_LISTEN=127.0.0.1:6767` and `PASEO_DICTATION_ENABLED=false`. Dictation is on by default and downloads a speech model of about 600 MB at every start.
- **Hook environment:** a hook sees only the variables it declares. Declare the SBX proxy and certificate variables (`HTTP(S)_PROXY`, `NO_PROXY` and lowercase forms, `SSL_CERT_FILE`, `SSL_CERT_DIR`, `REQUESTS_CA_BUNDLE`, `CURL_CA_BUNDLE`, `NODE_EXTRA_CA_CERTS`), which agents need behind the SBX proxy, and `DISABLE_AUTOUPDATER` from `foundry-claude`.

### Control daemon

- **Runtime:** Paseo Desktop's bundled daemon, with home `~/.paseo`, and its `paseo` CLI installed from **Settings → Integrations** as `~/.local/bin/paseo`. Its Paseo version must be the kit's or a later patch release. Quitting the app stops the daemon; starting it starts the daemon, which loads the required plugin.
- **Launch refusal, two layers:**
  1. `agents.providers.<id>.enabled: false` for every provider (`packages/protocol/src/provider-config.ts`). The client then offers no provider on the control daemon.
  2. A required plugin with an `agent.open.before` hook that refuses every launch. This catches a provider that a Paseo update adds, which is enabled by default.
  - Both layers refuse on their own, checked against a 0.23.0 daemon: `Provider 'claude' is disabled`, and `Plugin af agent.open.before failed` for a new agent and for reopening an existing one. Paseo still creates the workspace before refusing.
  - 0.23.0 takes dynamic keys only as a whole object (`paseo daemon config set agents.providers '<json>'`) and has no `plugin install --require`; `paseo plugin require af` follows the install.
  - The plugin's `requirements.paseo` is `~<kit version>`, so a patch update of Paseo Desktop does not stop the daemon. After a minor update the required plugin no longer loads and the daemon refuses to start, until the plugin is checked against that version. `af setup paseo` applies the same rule.
- **Setup:** `af setup paseo` applies both refusal layers, installs or reloads the plugin from the checkout, marks it required, and writes the plugin's config. The app's settings screens play no part. It checks the running daemon, its version and an existing plugin's source first.
- **Connected hosts:** one per sandbox, `ssh://<sandbox>.sbx`, which relies on `sbx setup ssh` on the host machine.
- **Plugin:** our `af` plugin carries the refusal hook from milestone 2 and the provisioning from milestone 3, versioned in this repository and typechecked by `make check`.
  - Config: `af.json` in the plugin's data directory, `<PASEO_HOME>/plugin-data/af`, with the `af` path, the launch directory `af` runs in, and the PATH it gets, since Paseo Desktop starts with a minimal one. That PATH holds only the folders of the commands `af` runs, then the system folders. 0.23.0's CLI cannot write plugin settings, so `af` writes this file and the plugin reads it at every use.
  - `sandbox.create` starts `af --mode <mode> --with <tools>,paseo -- <project>` as a background job and returns its ID. `sandbox.jobs.list` lists jobs; the `sandbox.job.watch` subscription replays a job's output, streams it live and closes when `af` exits. Subscriptions do not replay missed events, so the plugin keeps each job's output, capped at 512 KiB, in memory.
  - `sandbox.list` returns [`af ls --json`](usage.md#list-sandboxes-for-programs), whose format `af` defines, so the plugin knows nothing about SBX. `sandbox.remove` starts `af rm` as a job, like a create.
  - One screen holds the overview, details and create views, chosen by its URL parameters. Removal is confirmed there, since `af rm` does not ask.
  - Every RPC needs `daemon.manage`, the owner's permission. Who may create sandboxes from a remote client is outside the PoC.

### Paseo configuration

| Setting | Sandbox daemon | Control daemon | Why |
|---|---|---|---|
| `daemon.listen` | `127.0.0.1:6767` | `127.0.0.1:6767` (default) | Loopback only. The sandbox daemon is reached over SSH. |
| `daemon.relay.enabled` | `false` (default) | `false` for the PoC | No outbound relay; the phone needs the relay or Tailscale later |
| `features.webUi.enabled` | `false` (default) | `true` with the npm runtime | Clients reach sandboxes through the control daemon |
| `worktrees.root` | `<project>_persistentdir/worktrees/<sandbox>` | Unused | Our worktree convention. Paseo adds a project ID level: `<root>/<id>/<branch>`. |
| `agents.providers.<id>.enabled` | Defaults | `false` for every provider | No agents on the host machine |
| `pluginsEnabled` | `false` | `true`, with the `af` plugin required | The refusal hook and provisioning |
| `features.dictation.enabled` | `false` (`PASEO_DICTATION_ENABLED`) | Default | No model download in each sandbox |
| Built-in tools | On (default) | Unused | Delegation within the sandbox |
| `agents.resumeOnStartup` | Decide in the PoC | Unused | Resume interrupted turns after a daemon restart |
| Connected hosts | None | One per sandbox | One-way, one-hop links |

### Changes to `af`

- Add `--with paseo` to select `foundry-paseo`, passing `project` and `sandbox` as kit arguments.
- Export `PASEO_HOME=<data>/.paseo` in `/etc/sandbox-persistent.sh`, so the CLI in SSH sessions reaches the daemon. Paseo creates its home and the worktree root itself.
- Register the sandbox as a connected host when the host has the `paseo` CLI: `paseo host add ssh://<sandbox>.sbx --label <sandbox>`, skipped when `paseo host ls` already has that label or target, because a repeated add creates another registration. Otherwise, or when the daemon is not running, print the command on the `Paseo:` line.
- Keep the `/etc/sandbox-persistent.sh` block for shells and SSH sessions. The kit's hook does not depend on it.

## 4. Implementation plan

### PoC

**Milestone 1: sandbox daemon**

- [x] **Kit.** Build `foundry-paseo` with a pinned Node digest and a committed lockfile for `@getpaseo/cli` 0.23.0. Record which install scripts run (native modules such as `node-pty`).
- [x] **Boot.** Create a throwaway sandbox with the kit. Confirm the daemon runs after creation, after `sbx stop` and SSH start, and after `--recreate`, listening on loopback only. Check with `ssh <sandbox>.sbx paseo daemon status`.
- [x] **`af`.** Add `--with paseo`, the kit arguments, the `PASEO_HOME` export and the summary line, with a Bats test. Parsable output waits for milestone 3.
- [x] **Logins.** Sign in to Claude Code and Codex with `af login <agent> --mode collaboration <projectdir>`. Each sandbox's data directory needs its own logins.

**Milestone 2: control daemon**

- [x] **Runtime.** Decide the control daemon runtime, then install the same Paseo version as the kit on the host machine.
- [x] **Routing.** Register the throwaway sandbox: rerun `af` with the `paseo` CLI installed, or run `paseo host add ssh://<sandbox>.sbx --label <sandbox>`. Confirm the client shows it as a routed host with its workspaces and sessions. This is the first check: if it fails, stop and rethink the client.
- [x] **Refusal.** Switch off every provider. Add the `af` plugin with only the refusal hook, marked required. Confirm no agent starts on the control daemon, and that agents still start on the routed host.
- [x] **Sessions.** From the client, add the workdir as a project on the routed host. Start a Claude Code session and a Codex session. Create a worktree workspace and run a session there.
- [x] **Persistence.** Close and reopen the client. Restart the sandbox daemon, then the control daemon. Recreate the sandbox. Check sessions and worktrees each time.

**Milestone 3: `af` plugin**

- [x] **Register.** `af` registers a sandbox created `--with paseo` on the control daemon when the host has the `paseo` CLI.
- [x] **Create.** Add a plugin RPC that runs `af <path> --with paseo` for a throwaway project. `af` registers it, so the new sandbox appears in the client without manual steps.

**Wrap-up**

- [x] **Docs.** Usage guide section for Paseo, architecture update and validation record.
- [x] **Smoke test.** Extend `test/host-smoke` with the sandbox daemon's loopback-only listener and a CLI call through the control daemon. The CLI cannot route to a connected host, so the smoke test checks that the control daemon shows the sandbox online.

### After the PoC

- [ ] Agent profiles for the first personas, then a persona registry in the repository.
- [x] Provisioning stage 3, first part: `af ls --json`, `af rm`, and a "Sandboxes" screen with overview, details and removal.
- [ ] Provisioning stage 3, rest: `af status` and `af up`, when needed.
- [ ] Phone access through the relay or Tailscale.
- [ ] Decide the long-term client.
- [ ] Review supply-chain promotion for Paseo updates: lockfile diff, provenance, a waiting period, with the kit and control daemon bumped together.

## 5. Validation checklist

**Provisioning**
- [x] `af --with paseo` creates the sandbox, and `ssh <sandbox>.sbx paseo daemon status` reports the pinned version.
- [ ] The kit pins Node by digest and Paseo by lockfile; rebuilding gives the same Paseo version.
- [ ] `test/sandbox-checks` still passes: only the three project mounts, no SSH agent, no host credentials.
- [x] The `af` plugin creates a sandbox and registers it; the control daemon's `paseo host ls` lists it.

**Isolation and network**
- [x] `ss -ltn` in the sandbox shows the daemon on `127.0.0.1:6767` only.
- [x] The sandbox daemon shows the relay disabled, and its `paseo host ls` is empty.
- [ ] `sbx policy log` shows no new destinations from Paseo during the PoC.
- [ ] Agent processes are children of the sandbox daemon; nothing agent-related runs on the host machine.

**Control daemon**
- [x] The client offers no provider on the control daemon, and a launch through the CLI or API is refused.
- [x] With one provider switched back on for the test, the refusal hook still refuses the launch.
- [x] The control daemon's version matches the kit's.
- [ ] The control daemon listens on loopback only and has the relay disabled.

**Sessions**
- [ ] Claude Code and Codex start from the client on the routed host, use the logins in the data directory and the pinned harness versions.
- [x] A worktree workspace is created under `<project>_persistentdir/worktrees/<sandbox>/`.
- [x] Closing the client leaves sessions running; reopening shows live output.
- [x] After either daemon restarts and after `--recreate`, sessions are listed and resume with their history.

**Client**
- [ ] The client saves only the control daemon and shows each sandbox as "Via" the control daemon.
- [ ] Two sandboxes work side by side through the same control daemon.

## 6. Decisions

| Decision | Status | Rationale |
|---|---|---|
| Paseo is the orchestration layer | Decided | [Orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md) |
| Provisioning stays in `af`; Paseo only manages sessions | Decided | Replaceable orchestration; SBX access stays on the host machine |
| One daemon per sandbox, many sessions per daemon | Decided | Sandbox is the trust boundary; personas are not VMs |
| Build our own kit | Decided | Pinned lockfile, our data paths, no plugin auto-install |
| Agents start only in their own sandbox | Decided | Host machine never runs agents |
| Control daemon on the host machine, sandbox daemons as its connected hosts | Decided | One entry point for all clients; provisioning through the `af` plugin; one-way, one-hop links keep sandboxes isolated. Routing confirmed from source. |
| The PoC covers the full cycle: client, control daemon, sandbox daemon, plugin | Decided | Proves the target, not an interim topology |
| Control daemon refuses launches through switched-off providers plus a required hook | Decided | Providers hide the option; the hook catches providers added by updates |
| Control daemon reaches sandboxes over SSH; no relay | Decided for the PoC | Uses SBX's SSH access; no open ports |
| No connected hosts between sandboxes | Decided | Cross-project communication is in the [backlog](backlog.md#cross-project-delegation) |
| Control daemon runtime: Paseo Desktop | Decided | Graphical client and daemon in one; its auto-update is held in check by the plugin's exact version requirement |
| Long-term graphical client | Open | Likely isolated from the host machine |
| `agents.resumeOnStartup` | Open | Auto-resume versus waiting for a person |

## 7. Open questions

| Question | How to answer |
|---|---|
| ~~How does the control daemon run?~~ Paseo Desktop's bundled daemon. | Decided in milestone 2 |
| ~~If Desktop: does its bundled daemon read the same `config.json`, honour switched-off providers and load required plugins?~~ Yes, from `~/.paseo`. Open: can its auto-update be held back? The plugin's version requirement stops the daemon after one. | Milestone 2 |
| ~~Does the control daemon's `agent.open.before` hook fire for launches routed to a connected host?~~ No: Claude Code and Codex sessions start on the routed host with the hook required. | Refusal step |
| ~~Does the client take a routed host's provider list from the sandbox daemon?~~ Yes: the routed host lists Claude and Codex while every provider is off on the control daemon. | Refusal step |
| ~~Does a connected host reconnect by itself after the sandbox restarts or is recreated?~~ Yes, with the same `serverId`, which the data mount keeps, so no `--replace-identity`. Sessions resume in the new VM; worktrees stay. | Persistence step |
| ~~Does SBX rerun a `lifecycle` startup hook on every boot?~~ Yes: on create, on start after `sbx stop` (also when SSH starts it) and after `--recreate`, as user 1000, logging to `/var/log/sbx-kit-startup.log`. Open: does SBX restart a background hook that exits, and stop it cleanly on `sbx stop`? What does `long-running@1` change? | Boot step; the rest when a crash or shutdown matters |
| ~~Can a hook read `SANDBOX_NAME`?~~ Not needed: `af` passes the sandbox name as a kit argument. | Boot step |
| Does Paseo make network requests of its own: update checks, voice model downloads, model catalogs? Dictation's model download is switched off in the kit; Paseo's Claude Code update check can query `downloads.claude.ai`. About 20 bundled plugins load at start, including `cloudflared-tunnel` and `tailscale-funnel`; review whether to switch them off. | Policy log during the PoC |
| Metadata generation names agents, worktree slugs and branches with extra model calls. Should it be limited? | Settings review |
| ~~Does the Paseo app show a connected host's workspaces and agent sessions?~~ | Confirmed from source ([routing](#target-architecture)); checked at runtime in milestone 2 |
| How should a Paseo version bump be promoted, given that the kit and the control daemon must share a minor version? | After the PoC |

## 8. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| The control daemon starts an agent on the host machine | Agents escape the sandbox | Every provider switched off, plus the required refusal hook; both checked in the validation checklist |
| A Paseo update adds a provider, enabled by default | The control daemon can launch it | The refusal hook refuses every launch, whatever the provider |
| A process on the host machine reaches the control daemon's port | It can drive agents in every sandbox | Same trust as the host machine user, who can already SSH into every sandbox; set a daemon password if the host machine is shared |
| Kit and control daemon versions drift, for example through Desktop's auto-update | Protocol errors on routed hosts | Pin both to one version; bump them together |
| npm supply chain: many dependencies, install scripts | Malicious code in every sandbox and on the host machine | Committed lockfile, reviewed bumps, scripts only where needed, pinned Node digest |
| Paseo is pre-1.0 and changes quickly | Breaking changes | Pin versions; `af` and the kit hide Paseo behind one flag |
| `paseo.db` and `hosts.json` hold credentials and history | Leak through backups | The sandbox daemon's live in the data directory, already treated as credentials; treat the control daemon's home the same way |
| Undocumented SBX hook semantics | Daemon missing after a restart | Verify in the boot step; fall back to `af` starting the daemon over SSH |
| The `af` plugin runs with the host machine user's rights | A compromised plugin or client can create and delete sandboxes | Our own reviewed code; limit what remote clients may call |
| Agents inside one sandbox can drive each other through the daemon | Wider effect of a prompt injection | Accepted inside the trust boundary; separate sandboxes for untrusted work |

## References

- Paseo source at commit `68de943` (release 0.23.0): [glossary](https://github.com/getpaseo/paseo/blob/main/docs/glossary.md), [remote access](https://github.com/getpaseo/paseo/blob/main/public-docs/server/remote-access.md), [connected hosts](https://github.com/getpaseo/paseo/blob/main/public-docs/server/connected-hosts.md), [running the daemon](https://github.com/getpaseo/paseo/blob/main/public-docs/server/running-the-daemon.md), [web UI](https://github.com/getpaseo/paseo/blob/main/public-docs/server/web-ui.md), [orchestration](https://github.com/getpaseo/paseo/blob/main/public-docs/orchestration.md), [plugin hooks](https://github.com/getpaseo/paseo/blob/main/public-docs/reference/plugins.md)
- Routed hosts: [`host-runtime.ts`, `syncHostDiscovery`](https://github.com/getpaseo/paseo/blob/68de943/packages/app/src/runtime/host-runtime.ts#L3536-L3590). Provider switches: [`provider-config.ts`](https://github.com/getpaseo/paseo/blob/68de943/packages/protocol/src/provider-config.ts#L38)
- Community SBX kit: [Skycoder42/paseo-sbx](https://github.com/Skycoder42/paseo-sbx)
