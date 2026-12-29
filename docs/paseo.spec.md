# Paseo as the orchestration layer

**Status:** proposed, for a proof of concept. Distilled from the [Paseo ideas](../.ideas/agent-foundry.paseo-personas.v2.md), the [supply-chain notes](../.ideas/agent-foundry.paseo-supply-chain.md) and the [orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md), checked against Paseo's source and documentation at release 0.23.0. Terms follow the [ontology](ontology.md).

## 1. Approach

**Separate provisioning from session management.** `af` provisions sandboxes. Paseo manages agent sessions inside them, one daemon per sandbox. Neither does the other's job:

- `af` never starts, lists or resumes agent sessions.
- Paseo never creates, changes or removes sandboxes.
- The only link between them is that a client connects to a sandbox's daemon by SSH address.

The [target architecture](#target-architecture) adds a control daemon on the host machine as every client's single entry point. The PoC proves the in-sandbox path end to end before anything else is built: provision a sandbox with Paseo, connect a client, run Claude Code and Codex sessions in worktrees, and keep them across disconnects and `--recreate`.

**Non-goals for the PoC:** remote and delegation modes, personas, cross-sandbox delegation, phone access, Paseo Hub, and plugins.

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
| Control daemon | Refuses every agent launch with a required `agent.open.before` hook. Saves each sandbox's daemon as a connected host. Reachable from outside the host machine through the relay or Tailscale. |
| `af` plugin | A "Sandboxes" screen and daemon-side RPCs that run `af`. After creating a sandbox, it registers the sandbox's daemon with `paseo host add`. Our own reviewed code, running with the host machine user's rights. |
| Sandbox daemon | Runs that sandbox's agents. Listens on loopback only; reached by the control daemon over SSH. |
| [Orchestrator environment](backlog.md#orchestrator-environment) | A sandbox tied to no project, for research and planning sessions |

**Isolation:** each connected host is one-way and allows one hop. The control daemon reaches every sandbox. No sandbox reaches the control daemon, the host machine or another sandbox, and agents run only in sandboxes.

**Prerequisite:** the Paseo app must show a connected host's workspaces and agent sessions, not only those of daemons it connects to itself. Paseo's API routes such calls (`client.hosts.client(serverId)`); whether the app's sidebar uses that is unconfirmed. If it does not, either our plugin adds screens on the routed API, or clients connect to each sandbox directly: Desktop over SSH, web and phone through a tunnel, published port or relay per sandbox.

**Stages:** the PoC builds the in-sandbox half below, with a client connected directly to one sandbox daemon. The control daemon follows; its first test is the prerequisite.

### PoC layers

```mermaid
flowchart LR
    subgraph Machine["Host machine"]
        af["af"] --> SBX["SBX"]
        Client["Client<br/>(browser or app)"]
    end
    subgraph S1["Sandbox: project-a-collab"]
        Hook["Kit boot hook"] --> D1["Paseo daemon<br/>127.0.0.1:6767"]
        D1 --> C1["Claude Code"]
        D1 --> X1["Codex"]
    end
    subgraph S2["Sandbox: project-b-collab"]
        D2["Paseo daemon"] --> C2["Claude Code"]
    end
    SBX -->|creates, mounts, kits| S1
    SBX -->|creates, mounts, kits| S2
    Client -->|"SSH: project-a-collab.sbx"| D1
    Client -->|"SSH: project-b-collab.sbx"| D2
```

| Concern | `af` | Paseo |
|---|---|---|
| Sandbox, mounts, kits, network policy, GitHub token | ✓ | |
| Agent logins (`af login`) | ✓ | Uses them |
| Daemon installed and started at boot | ✓ (kit) | |
| Daemon configuration defaults | ✓ (kit) | Owns the file |
| Projects, workspaces, worktrees | | ✓ |
| Agent sessions: start, steer, resume, model choice | | ✓ |
| Agent profiles and delegation inside a sandbox | | ✓ (after the PoC) |

### Where state lives

All of it sits on host mounts and survives `--recreate`.

| State | Location |
|---|---|
| Paseo home (`PASEO_HOME`): `config.json`, `paseo.db`, logs, keypair | `<project>_data/.paseo` |
| Paseo-managed worktrees (`worktrees.root`) | `<project>_persistentdir/worktrees/<sandbox>` |
| Conversations | Unchanged: `.claude` and `.codex` in the data directory |

`paseo.db` indexes workspaces and agent sessions and links each to the harness's own session ID. The conversation itself stays in the harness's store.

### Where agents start

An agent session always runs as a child process of the daemon that creates it, in a workspace directory on that daemon's machine.

| Who starts it | How the daemon is chosen | Control |
|---|---|---|
| A person in a client | The Paseo host selected in the client | Clients list only sandbox daemons |
| An agent through Paseo's tools or `paseo run` | The calling daemon, unless the call names a connected host's `serverId` | No connected hosts are registered |
| Hub triggers | A daemon enrolled in Hub | Hub is not used |

So agents can only ever start in their own sandbox if:
- daemons run only in sandboxes,
- no daemon has connected hosts, and
- no client points at a daemon on the host machine.

Paseo Desktop always starts a daemon of its own on the machine it runs on. That daemon is the one exception to rule out (see [risks](#8-risks)).

### Registration

Paseo has two kinds of saved connection. The PoC uses only the first.

| | Paseo host | Connected host |
|---|---|---|
| What | A client's saved connection to a daemon | A link from one daemon to another |
| Stored in | The client: browser, desktop app or phone | The daemon's `$PASEO_HOME/hosts.json` |
| Added with | Client: **Add host → Remote SSH**, or opening a daemon's own web UI | `paseo host add` |
| Purpose | A person works in that sandbox | Agents on one daemon start work on another |
| PoC | ✓ One per sandbox | ✗ None |
| Target | ✓ One: the control daemon | ✓ Control daemon → each sandbox daemon. Never between sandboxes. |

### Client

The client never runs agents; it only connects to daemons. The candidates:

| Option | How it reaches a sandbox | Runs a daemon on the host machine | Fit |
|---|---|---|---|
| **Daemon's own web UI in a host browser** | `ssh -N -L <port>:127.0.0.1:6767 <sandbox>.sbx`, then `http://127.0.0.1:<port>` | No | **PoC default.** The UI ships with the daemon, so versions always match. |
| Paseo Desktop on the host machine | **Add host → Remote SSH** `ssh://<sandbox>.sbx` | Yes, always | Convenient, but its local daemon can run agents on the host machine |
| Web UI served from an [orchestrator environment](backlog.md#orchestrator-environment) | That daemon's UI, plus a direct connection per project sandbox through a tunnel or published port; the web UI cannot use SSH | No | Possible later; the browser still runs on the host machine |
| Paseo Desktop in its own VM | SSH from that VM to the sandboxes | Inside that VM | Possible later. Desktop is a graphical app, so it cannot run in a headless SBX sandbox. |
| Paseo CLI on the host machine | `paseo --host ssh://<sandbox>.sbx …` | No, with `--host` | Scripting and checks |

Desktop adds SSH transport, a bundled local daemon and browser tabs that agents can drive. The web UI has the same workspaces, sessions and timelines, but connects only directly or through the relay.

```mermaid
sequenceDiagram
    participant B as Browser (host machine)
    participant T as SSH tunnel
    participant D as Daemon (sandbox)
    participant A as Claude Code / Codex
    B->>T: http://127.0.0.1:16767
    T->>D: 127.0.0.1:6767 inside the VM
    D-->>B: Web UI, then WebSocket /ws
    B->>D: Create agent in workspace
    D->>A: Start harness (Agent SDK / app-server)
    A-->>D: Events
    D-->>B: Timeline
    Note over B,D: Browser closes: the session keeps running in the daemon
```

### Provisioning in the orchestration layer

Provisioning stays in `af`, on the host machine, because only the host machine can run SBX. Nothing inside a sandbox may create sandboxes. The orchestration layer reaches provisioning in stages:

| Stage | How sandboxes are created | Change |
|---|---|---|
| 1. PoC | A person runs `af`. The summary prints the sandbox's SSH address and tunnel command. | `--with paseo` |
| 2. Machine interface | Tools call `af` and read JSON: `af ls`, `af status`, `af up`, `af rm`, each with `--json`, including the Paseo connection details. | New subcommands |
| 3. Control daemon | The `af` plugin on the [control daemon](#target-architecture) calls `af`, then registers the new sandbox's daemon as a connected host. Alternative: a small standalone controller. | Preferred: control daemon |

**Rejected topology:** one daemon on the host machine wrapping each agent launch into a sandbox with a launch wrap such as `sbx exec`. The daemon's terminals, Git operations and worktrees would then run on the host machine, and one daemon would span trust domains.

```mermaid
flowchart TD
    Person --> af
    Tool["Tools and scripts (stage 2)"] -->|"af … --json"| af
    UI["Host control surface (stage 3)"] -->|"af … --json"| af
    af --> SBX
    SBX --> Sandboxes
    UI -.->|"no agent launches"| X(("✗"))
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
  - Node at least 22.16 and Paseo, under root-owned `/opt/paseo`.
  - Node's libraries are bundled the way the community kit does it, because the base image has no Node.
  - Root ownership means a client's "update daemon" action cannot change the pinned version.
- **Arguments:** `project` and `sandbox`, passed by `af`, like `foundry-mounts`.
- **Capabilities:** `long-running@1`, and `lifecycle@1` with one startup hook, `background: true`.
- **Boot hook:**
  1. Export `PASEO_HOME`, `CLAUDE_CONFIG_DIR` and `CODEX_HOME` from the `project` argument. Taking them from the argument avoids a race: on first boot the hook runs before `af` writes `/etc/sandbox-persistent.sh`, and `paseo daemon restart` keeps the old environment.
  2. Set `worktrees.root` to `<project>_persistentdir/worktrees/<sandbox>` with `paseo daemon config set`.
  3. `exec paseo daemon run` with `PASEO_LISTEN=127.0.0.1:6767` and `PASEO_WEB_UI_ENABLED=true`.
- **Hook environment:** a hook sees only the variables it declares. Declare the SBX proxy and certificate variables (`HTTP(S)_PROXY`, `NO_PROXY` and lowercase forms, `SSL_CERT_FILE`, `SSL_CERT_DIR`, `REQUESTS_CA_BUNDLE`, `CURL_CA_BUNDLE`, `NODE_EXTRA_CA_CERTS`), which agents need behind the SBX proxy.

### Paseo configuration

| Setting | Value | Why |
|---|---|---|
| `daemon.listen` | `127.0.0.1:6767` | Reachable only inside the VM and through SSH |
| `daemon.relay.enabled` | `false` (default) | No outbound relay |
| `features.webUi.enabled` | `true` | Browser client without a host daemon |
| `worktrees.root` | `<project>_persistentdir/worktrees/<sandbox>` | Our worktree convention |
| `pluginsEnabled` | `false` | Fewer moving parts in the PoC |
| Built-in tools | On (default) | Delegation within the sandbox |
| `agents.resumeOnStartup` | Decide in the PoC | Resume interrupted turns after a daemon restart |
| Connected hosts | None | Sandbox isolation |

### Changes to `af`

- Add `--with paseo` to select `foundry-paseo`, passing `project` and `sandbox` as kit arguments.
- Create `<data>/.paseo` and `<persistent>/worktrees/<sandbox>` before creating the sandbox.
- Add a `Paseo:` line to the summary with the SSH host address and a tunnel command. Pick the local port per sandbox, so that several tunnels can be open at once.
- Keep the `/etc/sandbox-persistent.sh` block for shells and SSH sessions. The kit's hook does not depend on it.

## 4. Implementation plan

### PoC

- [ ] **Kit.** Build `foundry-paseo` with a pinned Node digest and a committed lockfile for `@getpaseo/cli` 0.23.0. Record which install scripts run (native modules such as `node-pty`).
- [ ] **Boot.** Create a throwaway sandbox with the kit. Confirm the daemon runs after creation, after `sbx stop` and SSH start, and after `--recreate`, listening on loopback only.
- [ ] **`af`.** Add `--with paseo`, the kit arguments, the directories and the summary line. Add Bats tests for the `sbx` flags, the directories and the summary.
- [ ] **Client.** Open the web UI through the tunnel. Add the workdir as a project.
- [ ] **Sessions.** Sign in to Codex with `af login codex`. Start a Claude Code session and a Codex session. Create a worktree workspace and run a session there.
- [ ] **Persistence.** Close and reopen the browser. Restart the daemon. Recreate the sandbox. Check sessions and worktrees each time.
- [ ] **Docs.** Usage guide section for Paseo, architecture update and validation record.
- [ ] **Smoke test.** Extend `test/host-smoke` with the daemon's loopback-only listener and a CLI call over `--host ssh://`.

### After the PoC

- [ ] Agent profiles for the first personas, then a persona registry in the repository.
- [ ] Provisioning stage 2: `af ls`, `status`, `up` and `rm` with `--json`.
- [ ] Control daemon: test whether the app shows a connected host's workspaces, then the launch refusal hook, then the `af` plugin.
- [ ] Decide the long-term client.
- [ ] Review supply-chain promotion for Paseo updates: lockfile diff, provenance, a waiting period.

## 5. Validation checklist

**Provisioning**
- [ ] `af --with paseo` creates the sandbox, and `paseo --host ssh://<sandbox>.sbx daemon status` reports the pinned version.
- [ ] The kit pins Node by digest and Paseo by lockfile; rebuilding gives the same Paseo version.
- [ ] `test/sandbox-checks` still passes: only the three project mounts, no SSH agent, no host credentials.

**Isolation and network**
- [ ] `ss -ltn` in the sandbox shows the daemon on `127.0.0.1:6767` only.
- [ ] `paseo daemon status` shows the relay disabled; `paseo host ls` is empty.
- [ ] `sbx policy log` shows no new destinations from Paseo during the PoC.
- [ ] Agent processes are children of the daemon inside the sandbox; nothing agent-related runs on the host machine.

**Sessions**
- [ ] Claude Code and Codex start from the client, use the logins in the data directory and the pinned harness versions.
- [ ] A worktree workspace is created under `<project>_persistentdir/worktrees/<sandbox>/`.
- [ ] Closing the client leaves sessions running; reopening shows live output.
- [ ] After a daemon restart and after `--recreate`, sessions are listed and resume with their history.

**Client**
- [ ] The web UI works through the SSH tunnel; two sandboxes work side by side on different local ports.

## 6. Decisions

| Decision | Status | Rationale |
|---|---|---|
| Paseo is the orchestration layer | Decided | [Orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md) |
| Provisioning stays in `af`; Paseo only manages sessions | Decided | Replaceable orchestration; SBX access stays on the host machine |
| One daemon per sandbox, many sessions per daemon | Decided | Sandbox is the trust boundary; personas are not VMs |
| Build our own kit | Decided | Pinned lockfile, our data paths, no plugin auto-install |
| Agents start only in their own sandbox | Decided | Host machine never runs agents |
| Client connects over SSH; no relay | Decided for the PoC | Uses SBX's SSH access; no open ports |
| No connected hosts | Decided for the PoC | The client connects to one sandbox daemon directly |
| Control daemon on the host machine, sandbox daemons as its connected hosts | Proposed target | One entry point for all clients; provisioning through the `af` plugin; one-way, one-hop links keep sandboxes isolated |
| No connected hosts between sandboxes | Decided | Cross-project communication is in the [backlog](backlog.md#cross-project-delegation) |
| Web UI as the PoC client | Proposed | No daemon on the host machine; version always matches |
| Long-term graphical client | Open | Likely isolated from the host machine |
| Stage 3 control surface | Proposed: control daemon | Depends on the app prerequisite and launch refusal |
| `agents.resumeOnStartup` | Open | Auto-resume versus waiting for a person |

## 7. Open questions

| Question | How to answer |
|---|---|
| Does SBX rerun a `lifecycle` startup hook on every boot, restart a background hook that exits, and stop it cleanly on `sbx stop`? What does `long-running@1` change? | Kit spec and the boot step |
| Can a hook read `SANDBOX_NAME`, or must `af` pass the sandbox name as an argument? | Boot step |
| Does the web UI work through an SSH tunnel on another local port, or does it need `PASEO_HOSTNAMES`? | Client step |
| Does Paseo make network requests of its own: update checks, voice model downloads, model catalogs? | Policy log during the PoC |
| Does metadata generation (titles, branch names) start extra model calls, and should it be limited? | Settings review |
| Does the Paseo app show a connected host's workspaces and agent sessions? | First test of the control daemon: two daemons, one `paseo host add` |
| Can a host daemon refuse every agent launch reliably through a required `agent.open.before` hook? | Before stage 3 |
| How should a Paseo version bump be promoted, given that the client must match the daemon? | After the PoC |

## 8. Risks

| Risk | Impact | Mitigation |
|---|---|---|
| Paseo Desktop's local daemon starts agents on the host machine | Agents escape the sandbox | Use the daemon's web UI; if Desktop is used, never start agents on its local host |
| A process on the host machine reaches a tunnelled daemon port | It can drive agents in that sandbox | Same trust as SSH access to the sandbox; set a daemon password if the host machine is shared |
| Client and daemon versions drift | Protocol errors | The web UI is served by the daemon; pin any other client to the kit version |
| npm supply chain: many dependencies, install scripts | Malicious code in every sandbox | Committed lockfile, reviewed bumps, scripts only where needed, pinned Node digest |
| Paseo is pre-1.0 and changes quickly | Breaking changes | Pin versions; `af` and the kit hide Paseo behind one flag |
| `paseo.db` and `hosts.json` hold credentials and history | Leak through backups | They live in the data directory, already treated as credentials |
| Undocumented SBX hook semantics | Daemon missing after a restart | Verify in the boot step; fall back to `af` starting the daemon over SSH |
| The `af` plugin runs with the host machine user's rights | A compromised plugin or client can create and delete sandboxes | Our own reviewed code; limit what remote clients may call |
| Agents inside one sandbox can drive each other through the daemon | Wider effect of a prompt injection | Accepted inside the trust boundary; separate sandboxes for untrusted work |

## References

- Paseo source at commit `68de943` (release 0.23.0): [glossary](https://github.com/getpaseo/paseo/blob/main/docs/glossary.md), [remote access](https://github.com/getpaseo/paseo/blob/main/public-docs/server/remote-access.md), [connected hosts](https://github.com/getpaseo/paseo/blob/main/public-docs/server/connected-hosts.md), [running the daemon](https://github.com/getpaseo/paseo/blob/main/public-docs/server/running-the-daemon.md), [web UI](https://github.com/getpaseo/paseo/blob/main/public-docs/server/web-ui.md), [orchestration](https://github.com/getpaseo/paseo/blob/main/public-docs/orchestration.md), [plugin hooks](https://github.com/getpaseo/paseo/blob/main/public-docs/reference/plugins.md)
- Community SBX kit: [Skycoder42/paseo-sbx](https://github.com/Skycoder42/paseo-sbx)
