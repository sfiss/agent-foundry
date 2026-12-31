# Workspace architecture

[AgentFoundry](../README.md) pairs each environment with **a named Docker SBX microVM and host-mounted project directories**. Only mutually trusted sessions share a VM. The [ontology](ontology.md) defines the terms, and the [decision records](adr/README.md) explain the main choices.

## Deployment

The workstation runs `af` and SBX. Codex, Claude Code, and any project services run in the VM. The host can open the same workspace over SSH.

```mermaid
flowchart TB
    subgraph Host["Execution host"]
        Native["SBX terminal · SSH client"]
        Lifecycle["af · SBX CLI"]
        Policy["SBX outbound network policy"]
        Checkout["Host workdir · persistent directory · agent data"]

        subgraph Project["Project A · persistent Docker SBX microVM"]
            Access["Shell"]
            Sessions["Codex · Claude Code"]
            Files["Mounted working, persistent and data directories"]
            Engine["Private Docker engine"]
            Access --> Sessions
            Sessions --> Files
            Sessions --> Engine
        end

        Other["Project B · independent microVM"]
        Lifecycle --> Project
        Lifecycle --> Other
        Native --> Access
        Checkout -->|Read-write mount| Files
        Project --> Policy
        Other --> Policy
    end

    Policy --> Providers["Model providers"]
    Policy --> Dev["Allowed Git and package endpoints"]
```

### Host policy

- SBX enforces outbound network rules on the host. The tested configuration denies unmatched destinations and allows common model, Git and package services. Inspect the active rules with `sbx policy ls <sandbox> --wide`. [SBX outbound access](https://docs.docker.com/sandboxes/network-access/)
- Initial provider sign-in happens in the VM through `af login` and SSH. Logins are stored in the sandbox's host data directory, so treat it as holding credentials. The login helpers omit the host SSH agent and bind the Codex browser callback to loopback. Use project-scoped credentials when available.
- GitHub access uses a repository-scoped token in the host's secret store. SBX reads it through a host command and injects it into GitHub requests, so it never enters the VM. See [Connect to GitHub](usage.md#connect-to-github).
- Keep master keys, deployment credentials, backups and audit records outside the sandbox.
- Mount only the working, persistent and data directories for the selected project. A writable mount gives sandbox processes read and write access to its contents, including ignored and untracked files. Keep unrelated files and host credentials outside these directories. Never mount the host Docker socket.
- Run lifecycle commands and apply policy from trusted host configuration. Review changes from the mounted checkout before running them on the host.

## Environment management

`af` uses the SBX `shell` workload. It is opinionated: it adds `foundry-mounts` and only the bundled kits selected with `--with` (`claude`, `codex`, `paseo`, `vscode`), and records the mode and selection on the host. It does not pass arbitrary SBX kits through. The three explicit mounts sit under the shell's starting directory, `~/workspace`. The SBX primary-workspace field is unset.

`af` requires a project directory argument. Relative project paths and `./af-mounts/` resolve from the directory where `af` is launched. In the table, `<project>` is the name derived from the project directory's basename. See the [usage guide](usage.md) for examples.

| Mount | Host source | Sandbox target | Holds |
|---|---|---|---|
| Workdir, Collaborative | `<projectdir>` | `~/workspace/<project>_workdir` | The developer's own checkout, edited from both sides. |
| Workdir, Delegated | `./af-mounts/<project>_workdir/` | `~/workspace/<project>_workdir` | A managed clone that only the sandbox edits. |
| Persistent, per project | `./af-mounts/<project>_persistent/` | `~/workspace/<project>_persistentdir` | Unversioned coordination files shared by both modes and the host: plans, decisions, handoffs and artifacts. Task worktrees, in a folder per sandbox. |
| Data, per sandbox | `./af-mounts/<sandbox>_data/` | `~/workspace/<project>_data` | Agent logins, settings and sessions. Credentials, never shared between sandboxes. |

1. Resolve the project path and prepare the host directories before creating the sandbox.
2. In Delegated mode, provision the managed workdir on first start. Clone from the local repo and check out the host's current branch at its local commit, including any unpushed commits. Pending host edits stay in the original folder. On later starts, preserve the managed workdir's current branch and edits.
3. Create or reuse a mode-specific sandbox, such as `agent-foundry-collab` or `agent-foundry-delegate`. Check the recorded project source, tool selection and mount sources before reusing or replacing an existing sandbox.
4. Point each selected agent at its folder in the data directory, `.claude` or `.codex`, through `CLAUDE_CONFIG_DIR` or `CODEX_HOME` in `/etc/sandbox-persistent.sh`. `af` rewrites this block on every start, unless the sandbox has no recorded selection.

### System-wide agent configuration

Each agent kit owns its harness's system configuration file:

| Kit file | Path in the VM | Precedence |
|---|---|---|
| [`foundry-claude/managed-settings.json`](../kits/foundry-claude/managed-settings.json) | `/etc/claude-code/managed-settings.json` | Overrides the user's settings |
| [`foundry-codex/config.toml`](../kits/foundry-codex/config.toml) | `/etc/codex/config.toml` | Defaults that user and project config override |

- **Content:** only settings every sandbox needs. Personal settings belong in the data directory.
- **Ownership:** no other kit ships these paths. Another kit adds Claude Code settings as its own file in `/etc/claude-code/managed-settings.d/`; Codex settings go in the `foundry-codex` file.
- **Commit authors:** both files set `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` for the commands the agent runs, to `Claude Code <noreply@anthropic.com>` or `Codex <noreply@openai.com>`. One VM can run both agents, so a sandbox-wide variable cannot tell them apart. The committer stays the identity in the Git configuration. Amending or rebasing keeps the original author.

### Lifecycle

Open the mounted workdir in the editor or agent session. Agents run in the SBX terminal, over SSH or in VS Code. Host-side provisioning stays with `af` and SBX.

| Operation | Effect |
|---|---|
| Stop | Stop execution and retain VM files, saved sessions, logins, and host mounts for reuse. |
| Recreate | Replace the VM using the recorded or requested tools and the same host directories. Agent logins and sessions in the data directory carry over. Other VM-local state is deleted. |
| Back up | Save versioned copies of Git history and files from both mounts outside writable mounts. Preserve sandbox-only state, such as agent sessions or service data, separately when needed. |
| Delete host data | Treat deletion of the managed workdir, shared persistent directory or agent data directory as separate, explicit actions. The Collaborative workdir remains under the developer's control. |

## Workspace and collaboration

| Scope | Responsibility |
|---|---|
| MicroVM | Isolates projects and trust levels. Sessions inside may share access to files, processes and credentials. |
| Project Docker engine | Runs builds, services and tests for authorized processes. Use separate VMs if access must differ. |
| Git worktree | Gives each task an independent checkout and shares local commits across sessions. Task worktrees live in the persistent directory, so they survive recreation. |
| Shared directory | Holds plans, decisions, Markdown handoffs and artifacts. The host can copy a handoff between project persistent directories. The receiving agent works in its own project. |
| Session | Each agent CLI owns its conversation and execution state in the sandbox's data directory. |

## Orchestration

[Paseo](https://paseo.sh/) manages agent sessions across sandboxes from one client. `af` keeps provisioning: it never starts sessions, and Paseo changes sandboxes only by running `af`.

```mermaid
flowchart LR
    Client["Paseo Desktop app"] --> Control
    subgraph Host["Execution host"]
        Control["Control daemon<br/>no providers · refusal plugin"]
        af -->|"paseo host add"| Control
    end
    subgraph VM["Sandbox, --with paseo"]
        Daemon["Sandbox daemon<br/>127.0.0.1:6767"] --> Agents["Codex · Claude Code"]
    end
    Control -->|"connected host, over SSH"| Daemon
```

| Part | Where and how | State |
|---|---|---|
| Sandbox daemon | `foundry-paseo` kit, started at every boot. Listens on loopback in the VM, relay off. Paseo is root-owned, so a client cannot update it. | `<project>_data/.paseo`. Task worktrees in `<project>_persistentdir/worktrees/<sandbox>/`. |
| Control daemon | Paseo Desktop's daemon on the host, set up by `af setup paseo`. Every provider is off, and the required `af` plugin refuses each launch, so the host runs no agents. The plugin lists, creates and removes sandboxes by running `af`. | `~/.paseo` on the host, with the plugin's config in `plugin-data/af/af.json` |
| Connected host | `af` registers a sandbox created `--with paseo` once, by its SSH name, and `af rm` removes it. The control daemon pins its identity and reconnects after restarts and `--recreate`. | The control daemon's host list |
| Client | Connects only to the control daemon and reaches each sandbox as a routed host, one hop. | None |

Sandbox daemons never connect to each other or to the host. The kit pins an exact Paseo version; the control daemon runs that one or a later patch release, since Paseo Desktop updates itself. See [Update Paseo](contributing.md#update-paseo).

### No agents on the host

An agent runs as a child of the daemon that creates it, so the control daemon must refuse every launch. Two layers do so independently:

1. **Providers off:** `af setup paseo` disables each provider, and the client offers none.
2. **Refusal hook:** the `af` plugin's `agent.open.before` hook refuses every launch, including through a provider that a Paseo update adds. The plugin is required, so the daemon does not start without it.

Launches on a connected host do not pass the control daemon's hook. Sandbox daemons have no connected hosts, so an agent cannot reach another sandbox or the host through Paseo.

### Plugin

- **One interface:** the plugin runs `af` and reads [`af ls --json`](usage.md#list-sandboxes-for-programs). It knows nothing about SBX.
- **Config:** `af setup paseo` records `af`'s path, the launch directory and a PATH, because Paseo Desktop starts with a minimal one.
- **Jobs:** create and remove run in the background with their output kept in memory, so a plugin reload forgets past runs but no sandboxes.
- **Permission:** every call needs `daemon.manage`, the owner's permission.

### Decisions and risks

| Choice | Reason |
|---|---|
| One daemon per sandbox | The sandbox is the trust boundary. A single host daemon that wraps each launch into a sandbox would run terminals, Git and worktrees on the host, across projects. |
| Reach daemons over SSH | Uses SBX's SSH access, with no open port or relay. |
| Own kit instead of the [community kit](https://github.com/Skycoder42/paseo-sbx) | Pinned lockfile, our data paths, no install scripts and no automatic plugin installs. |
| Daemon started by the kit's boot hook | SBX runs it on create and on every start, also when SSH starts the sandbox. On first boot it runs before `af` writes `/etc/sandbox-persistent.sh`, so it takes its paths from kit arguments. |

| Remaining risk | Handling |
|---|---|
| A host process can reach the control daemon's port and drive agents in every sandbox | Same trust as the host user, who can SSH into each. On a shared host, set a daemon password. |
| The plugin runs with the host user's rights | Own reviewed code. Limit what remote clients may call before allowing them. |
| Agents in one sandbox can drive each other through its daemon | Accepted inside the trust boundary. Use separate sandboxes for untrusted work. |
| Paseo homes hold credentials and history | Treat the data directory and the host's `~/.paseo` as credentials. |

## Model access and observability

Direct connections preserve native authentication, including OAuth and subscriptions where supported. The gateway and telemetry are independently optional.

```mermaid
flowchart LR
    A[Agent harness]
    A -->|Default| P[Model provider]
    A -.->|Optional| G[Pass-through gateway]
    G --> P
    A -.->|Optional telemetry| O[Observability]
    G -.->|Optional telemetry| O
```

- **Gateway.** Pass requests through with native APIs and streaming intact. No vendor selected.
- **Telemetry.** Prefer native usage records. Collect only metadata by default, such as project, session, model, latency and token counts.

## Technology choices

| Responsibility | Choice | Rationale |
|---|---|---|
| Sandbox | Docker SBX | Team compatibility and a private project VM. |
| Environment | SBX shell workload and Dockerfile-backed kits | Pin agent tooling and reproduce its installation. |
| Human access | SBX terminal and SSH | Use the same mounted project paths over either connection. |
| Automation | `af` and the SBX CLI | Automate provisioning and sign-in while keeping native lifecycle commands. |
| Credentials | Native agent browser sign-in | Keep each login in its sandbox's data directory and retain it across stops and recreation. |
| Orchestration | Paseo | One client for sessions in every sandbox; provisioning stays in `af`, so Paseo can be replaced. See the [comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md). |
