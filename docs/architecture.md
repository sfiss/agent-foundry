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
        Checkout["Workdir · afmounts"]

        subgraph Project["Sandbox app · persistent Docker SBX microVM"]
            Access["Shell"]
            Sessions["Codex · Claude Code"]
            Files["Mounted workdir, shared, worktrees and agent data"]
            Engine["Private Docker engine"]
            Access --> Sessions
            Sessions --> Files
            Sessions --> Engine
        end

        Other["Sandbox app-review, or another project's · independent microVM"]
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
- Provider sign-in happens in the VM through `af login` and SSH, from a terminal or the Paseo plugin. Logins are stored in the sandbox's host data directory, so treat it as holding credentials. The login helpers omit the host SSH agent and bind the Codex browser callback to loopback. Use project-scoped credentials when available.
- GitHub access uses a repository-scoped token in the host's secret store. SBX reads it through a host command and injects it into GitHub requests, so it never enters the VM. See [Connect to GitHub](usage.md#connect-to-github).
- Keep master keys, deployment credentials, backups and audit records outside the sandbox.
- Mount only the sandbox's [four folders](#sandbox-layout). A writable mount gives sandbox processes read and write access to its contents, including ignored and untracked files. Keep unrelated files and host credentials outside these directories. Never mount the host Docker socket.
- Run lifecycle commands and apply policy from trusted host configuration. Review changes from the mounted checkout before running them on the host.

## Environment management

`af` uses the SBX `shell` workload. It is opinionated: it adds `foundry-mounts` and only the bundled kits selected with `--with` (`claude`, `codex`, `paseo`, `vscode`), and records the selection on the host. It does not pass arbitrary SBX kits through. The SBX primary-workspace field is unset.

### Modes

Every mode gives the sandbox the [same layout](#sandbox-layout). Only where the workdir lives on the host and how it is filled differ. See the [decision](adr/0002-local-clone-empty-modes.md).

| Mode | Argument | Workdir on the host | Filled by |
|---|---|---|---|
| `local` | `<dir>` | The given directory | The human; edited from both sides |
| `clone` | `<url>` | `afmounts/sandboxes/<sandbox>/workdir/` | `git clone` inside the sandbox during `create`, after its GitHub secret is set. A failed clone keeps the sandbox; `create` retries only into an empty workdir. |
| `empty` | `<name>` | `afmounts/sandboxes/<sandbox>/workdir/` | Nothing |

A project is a name: the directory's, the repository's or the given one, or `--project`. Sandboxes with the same project name share `shared/`. A sandbox is named after its project unless `--name` gives another. Names are lower-case letters, digits and hyphens, at most 54 characters; `shared` and `worktrees` are reserved. See the [decision](adr/0004-project-is-a-name.md).

### Host layout

`~/.agent-foundry/config.json` names the `afmounts` directory, which `af setup` records. Every other command fails until it exists.

| Host path | Use for |
|---|---|
| `~/.agent-foundry/config.json` | `{"mounts": "<afmounts>", "projects": "<dir>"}`; `projects` is optional and only lists choices for `local` mode |
| `afmounts/projects/<project>/shared/` | What a project's sandboxes and the host exchange |
| `afmounts/sandboxes/<sandbox>/sandbox.json` | `af`'s record of the sandbox: name, backend, project, mode, source, branch and tools. Never mounted, so a sandbox cannot change it. |
| `afmounts/sandboxes/<sandbox>/.lock` | Held while `af` changes the sandbox |
| `afmounts/sandboxes/<sandbox>/data/` | Agent data, in `claude/`, `codex/` and `paseo/` |
| `afmounts/sandboxes/<sandbox>/worktrees/` | The sandbox's task worktrees |
| `afmounts/sandboxes/<sandbox>/workdir/` | The checkout, in `clone` and `empty` mode |

### Sandbox layout

The same paths in every sandbox, so instructions, skills and the Paseo kit need no project name. See the [decision](adr/0005-fixed-sandbox-layout.md). For example, two sandboxes of the project `app`, one in `local` mode and one in `clone` mode:

```mermaid
flowchart LR
    subgraph Host["Host"]
        Dir["~/src/app"]
        subgraph AF["afmounts"]
            Shared["projects/app/shared/"]
            A["sandboxes/app/<br/>worktrees/ · data/"]
            B["sandboxes/app-review/<br/>workdir/ · worktrees/ · data/"]
        end
    end
    subgraph SA["Sandbox app · local"]
        A1["~/workspace/app"]
        A2["~/workspace/shared"]
        A3["~/workspace/worktrees · ~/.agent-data"]
    end
    subgraph SB["Sandbox app-review · clone"]
        B1["~/workspace/app"]
        B2["~/workspace/shared"]
        B3["~/workspace/worktrees · ~/.agent-data"]
    end
    Dir --> A1
    Shared --> A2
    Shared --> B2
    A --> A3
    B -->|"workdir/"| B1
    B --> B3
```

| Sandbox path | Host source | Use for | Shared with |
|---|---|---|---|
| `~/workspace/<project>` | The local directory, or `sandboxes/<sandbox>/workdir/` | The project's checkout. The Paseo project, and where agents start. | The host |
| `~/workspace/shared` | `projects/<project>/shared/` | Handoffs, plans, decisions and artifacts passed between sandboxes, sessions and the host. Not versioned. | The project's sandboxes and the host |
| `~/workspace/worktrees` | `sandboxes/<sandbox>/worktrees/` | One Git worktree per task. Paseo's worktree root. | The host |
| `~/.agent-data` | `sandboxes/<sandbox>/data/` | Agent logins, settings and sessions, not work files. Treat as credentials. | No one |
| Everything else | — | Caches, build output and service data. Lost on `--recreate`. | — |

`af` points each agent at its data folder through `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `PASEO_HOME` in `/etc/sandbox-persistent.sh`, and rewrites that block on every `create`. The agent kits allow all of `/home/agent/workspace`, so an agent in the checkout or a worktree can write to `shared/` without a prompt.

### Create

1. Check the record: a name already used for another mode, source or project, or by an SBX sandbox without a record, is refused. Reuse also checks that the sandbox's mounts match the record.
2. Prepare the host folders and write the record.
3. Create or reuse the sandbox, then write the exports.
4. Set the sandbox's GitHub secret when it has a GitHub repository: the URL in `clone` mode, the directory's `origin` in `local` mode.
5. In `clone` mode, clone into an empty workdir.
6. With `paseo`, register the sandbox as a [connected host](#orchestration), and the checkout as a project on the sandbox's daemon. Neither failure fails `create`; each prints the command to finish it.

### System-wide agent configuration

Each agent kit owns its harness's system configuration file:

| Kit file | Path in the VM | Precedence |
|---|---|---|
| [`foundry-claude/managed-settings.json`](../kits/foundry-claude/managed-settings.json) | `/etc/claude-code/managed-settings.json` | Overrides the user's settings |
| [`foundry-codex/config.toml`](../kits/foundry-codex/config.toml) | `/etc/codex/config.toml` | Defaults that user and project config override |

- **Content:** only settings every sandbox needs. Personal settings belong in the data directory.
- **Ownership:** no other kit ships these paths. Another kit adds Claude Code settings as its own file in `/etc/claude-code/managed-settings.d/`; Codex settings go in the `foundry-codex` file.
- **Commit authors:** both files set `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` for the commands the agent runs, to `Claude Code <noreply@anthropic.com>` or `Codex <noreply@openai.com>`. One VM can run both agents, so a sandbox-wide variable cannot tell them apart. The committer stays the identity in the Git configuration. Amending or rebasing keeps the original author.
- **Memory off:** both files turn off the agent's own memory (`autoMemoryEnabled`, Codex's `memories` feature), so shared knowledge lives in the checked-in `AGENTS.md` instead of one sandbox's data directory. Claude Code's setting is enforced; a user can turn Codex's back on in its data directory.

### Lifecycle

Open the checkout in the editor or agent session. Agents run in the SBX terminal, over SSH, in VS Code or through Paseo. Host-side provisioning stays with `af` and SBX.

| Operation | Effect |
|---|---|
| Stop | Stop execution and keep the VM's files and every host folder. |
| Recreate | `af create --recreate <sandbox>` replaces the VM with the recorded mode, source and tools, or a new `--with`. Every host folder carries over, including agent logins and sessions. VM-local state is deleted. |
| Remove | `af rm <sandbox>` deletes the VM and its Paseo host and keeps `sandboxes/<sandbox>/`, so the same `create` brings it back. |
| Back up | Save Git history and the `afmounts` folders outside writable mounts. Preserve VM-local state, such as service data, separately when needed. |
| Delete host data | Delete a sandbox's or project's folder in `afmounts` by hand, after `af rm`. A `local` workdir stays under the developer's control. |

## Structure of af

A layered modular monolith in bash 3.2, with jq, Git and OpenSSH as host requirements. Each product is wrapped by exactly one adapter, so the use cases name none. See the [decision](adr/0001-layered-af.md).

```mermaid
flowchart TB
    Clients["Terminal · Paseo plugin"] --> Facade["Facade: bin/af, cli.sh"]
    Facade --> Commands["Use cases: commands/*.sh"]
    Commands --> Model["Model: model.sh"]
    Commands --> Adapters
    subgraph Adapters["Adapters, one product each"]
        direction LR
        P["provision/sbx.sh"]
        O["orchestrate/paseo.sh"]
        T["tools/*.sh"]
        W["workdir/*.sh"]
        C["credentials/github.sh"]
    end
    W -->|clone runs in the sandbox| P
```

| Layer | Files in `lib/af/` | Owns |
|---|---|---|
| Facade | `cli.sh`, loaded by `bin/af` | Commands, flags, help and exit codes |
| Use cases | `commands/<command>.sh` | The order of one command's steps |
| Model | `model.sh` | Config, `sandbox.json`, name rules, host paths and locks |
| Adapters | The rest | Wrapping one product each |

An interface is a set of function names. Swapping a product means loading another file that defines the same functions.

| Interface | Functions | Adapter | Sole caller of |
|---|---|---|---|
| Provisioning | `provision_create`, `_exists`, `_mounts`, `_list`, `_remove`, `_exec`, `_attach`, `_set_secret`, `_connect_command` | `provision/sbx.sh` | `sbx`, `ssh` |
| Orchestration | `orchestrator_setup`, `_register`, `_add_project`, `_unregister`, `_hosts`, `_link` | `orchestrate/paseo.sh` | `paseo` |
| Tools | `tool_<name>_kit`, `_export`, and for agents `_login` | `tools/<name>.sh`; the registry is every `tool_*_kit` function | — |
| Workdir | `workdir_<mode>_default_project`, `_host`, `_prepare`, `_fill`, `_repo_url`, `_describe` | `workdir/<mode>.sh` | — |
| Credentials | `credential_repo`, `_command`, `_has`, `_save` | `credentials/github.sh` | `security`, `secret-tool` |

- **Adding** a tool means one `tools/<name>.sh` plus its kit; a mode, one `workdir/<mode>.sh`; another backend, one `provision/<backend>.sh`. `sandbox.json` records the backend.
- **Paseo in three places:** the plugin is a client of the facade, `orchestrate/paseo.sh` manages the host's control daemon, and `tools/paseo.sh` with its kit installs a daemon in the sandbox like any other tool.
- **Enforced:** `make lint` fails when a file other than `bin/af` loads a module, or a product is called outside its adapter.

### The facade's contract

The Paseo plugin and scripts rely only on these:

| Part | Contract |
|---|---|
| Commands | As `af --help` lists them |
| Exit codes | `0` success, `1` failure with `af: <reason>` on stderr, `2` wrong usage with the help |
| `af ls --json`, `af dirs --json`, `af logins --json` | The fields in the usage guide: [sandboxes](usage.md#list-sandboxes-for-programs), [project folders](usage.md#list-project-folders-for-programs), [logins](usage.md#check-logins-for-programs) |

## Workspace and collaboration

| Scope | Responsibility |
|---|---|
| MicroVM | Isolates projects and trust levels. Sessions inside may share access to files, processes and credentials. |
| Project Docker engine | Runs builds, services and tests for authorized processes. Use separate VMs if access must differ. |
| Git worktree | Gives each task an independent checkout and shares local commits across sessions. Worktrees live in `~/workspace/worktrees`, so they survive recreation. |
| Shared directory | Holds plans, decisions, Markdown handoffs and artifacts for a project's sandboxes. The host can copy a handoff to another project's shared directory. The receiving agent works in its own project. |
| Session | Each agent CLI owns its conversation and execution state in the sandbox's data directory. |

## Orchestration

[Paseo](https://paseo.sh/) manages agent sessions across sandboxes from one client. `af` keeps provisioning: it never starts sessions, and Paseo changes sandboxes only by running `af`.

```mermaid
flowchart LR
    Client["Paseo Desktop app"] --> Control
    subgraph Host["Execution host"]
        Control["Control daemon<br/>no providers · af plugin"]
        Control -->|"plugin runs af create, rm, ls"| af
        af -->|"paseo host add"| Control
    end
    subgraph VM["Sandbox, --with paseo"]
        Daemon["Sandbox daemon<br/>127.0.0.1:6767"] --> Agents["Codex · Claude Code"]
    end
    Control -->|"connected host, over SSH"| Daemon
    af -->|"paseo project create, over SSH"| Daemon
```

| Part | Where and how | State |
|---|---|---|
| Sandbox daemon | `foundry-paseo` kit, started at every boot. Listens on loopback in the VM, relay off. Paseo is root-owned, so a client cannot update it. | `~/.agent-data/paseo`. Task worktrees in `~/workspace/worktrees`. |
| Control daemon | Paseo Desktop's daemon on the host, set up by `af setup paseo`. Every provider is off, and the required `af` plugin refuses each launch, so the host runs no agents. The plugin lists, creates, recreates and removes sandboxes by running `af`. | `~/.paseo` on the host, with the plugin's config in `plugin-data/af/af.json` |
| Connected host | `af` registers a sandbox created `--with paseo` once, by its SSH name, and `af rm` removes it. The control daemon pins its identity and reconnects after restarts and `--recreate`. | The control daemon's host list |
| Client | Connects only to the control daemon and reaches each sandbox as a routed host, one hop. | None |

Sandbox daemons never connect to each other or to the host. The kit pins an exact Paseo version; the control daemon runs that one or a later patch release, since Paseo Desktop updates itself. See [Update Paseo](contributing.md#update-paseo).

### No agents on the host

An agent runs as a child of the daemon that creates it, so the control daemon must refuse every launch. Two layers do so independently:

1. **Providers off:** `af setup paseo` disables each provider, and the client offers none.
2. **Refusal hook:** the `af` plugin's `agent.open.before` hook refuses every launch, including through a provider that a Paseo update adds. The plugin is required, so the daemon does not start without it.

Launches on a connected host do not pass the control daemon's hook. Sandbox daemons have no connected hosts, so an agent cannot reach another sandbox or the host through Paseo.

### Plugin

- **One interface:** the plugin runs `af` and reads [`af ls --json`](usage.md#list-sandboxes-for-programs), [`af dirs --json`](usage.md#list-project-folders-for-programs) and [`af logins --json`](usage.md#check-logins-for-programs). It knows nothing about SBX and reads nothing on the host itself.
- **Config:** `af setup paseo` records `af`'s path and a PATH, because Paseo Desktop starts with a minimal one. `af` finds its host folders through its own config, so the plugin runs it from any directory.
- **Local folders:** the app mounts only subfolders of the projects folder. The plugin's server half checks each choice against `af dirs --json`, whatever a client sends. The `af` command line accepts any folder.
- **Jobs:** create and remove run in the background with their output kept in memory, so a plugin reload forgets past runs but no sandboxes.
- **Agent sign-in:** the details screen runs `af login --relay`. The owner submits the browser response over the Paseo connection. The plugin passes it on stdin and keeps it out of Runs. The sandbox CLI owns OAuth and credential storage. Codex callback requests stay on sandbox loopback.
- **Permission:** every call needs `daemon.manage`, the owner's permission.

The app uses the Codex browser callback because device-code sign-in can be disabled for the account. The relay starts only when the CLI reports it is signed out. Codex clears its existing login before showing the browser link.

### Decisions and risks

| Choice | Reason |
|---|---|
| One daemon per sandbox | The sandbox is the trust boundary. A single host daemon that wraps each launch into a sandbox would run terminals, Git and worktrees on the host, across projects. |
| Reach daemons over SSH | Uses SBX's SSH access, with no open port or relay. |
| Own kit instead of the [community kit](https://github.com/Skycoder42/paseo-sbx) | Pinned lockfile, our data paths, no install scripts and no automatic plugin installs. |
| Daemon started by the kit's boot hook | SBX runs it on create and on every start, also when SSH starts the sandbox. On first boot it runs before `af` writes `/etc/sandbox-persistent.sh`, so the kit sets the fixed paths itself. |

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
