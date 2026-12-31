# Ontology

The terms AgentFoundry uses, what each one means, and how they relate. **Status** says whether a term names something that exists today or a planned concept. [Paseo's glossary](https://github.com/getpaseo/paseo/blob/main/docs/glossary.md) wins for Paseo terms.

## Relationships

```mermaid
flowchart TD
    Machine[Host machine] -->|runs| af
    af -->|provisions| Sandbox
    Project -->|has one or more| Sandbox
    Project -->|has| Shared[Shared directory]
    Trust[Trust domain] -->|bounds| Sandbox
    Sandbox -->|composed from| Kit
    Sandbox -->|mounts| Workdir
    Sandbox -->|mounts| Shared
    Sandbox -->|mounts| Worktrees
    Sandbox -->|mounts| Data[Data directory]
    Workdir -->|holds| Repo[Repository]
    Repo -->|links| Worktree
    Worktrees -->|holds| Worktree
    Shared -->|holds| Handoff
    Data -->|holds| Login
    Data -->|holds| Session[Agent session]
    Sandbox -->|runs| Harness
    Harness -->|runs| Session
    Harness -->|uses| Model
    Provider -->|serves| Model
    Session -->|works in| Worktree
    Session -->|works on| Task
    Sandbox -->|runs| Daemon
    Daemon -.->|manages| Session
    Client -->|Paseo host| Control[Control daemon]
    Control -->|connected host| Daemon
    Control -->|calls| af
    Machine -->|runs| Control
```

## Environment

| Term | Meaning | Status |
|---|---|---|
| **Host machine** | The trusted workstation or server that runs `af`, SBX and the developer's tools. Never runs agents. Say "host machine" when "host" could mean a Paseo host. | Exists |
| **`af`** | The provisioning CLI. Creates, reuses, recreates, lists and removes sandboxes, prepares their host directories and applies host-side settings such as the GitHub token. | Exists |
| **Config** | `~/.agent-foundry/config.json`, written by `af setup`. Names the `afmounts` directory and, optionally, the folder holding the developer's projects. | Exists |
| **`afmounts`** | The host folder with every project's shared directory, and each sandbox's record, data, worktrees and managed workdir. | Exists |
| **Project** | A name that groups sandboxes, taken from the directory, the repository or the given name, or `--project`. Its sandboxes share one shared directory. | Exists |
| **Mode** | Where a sandbox's workdir comes from: **local** (a host directory), **clone** (a Git URL, cloned inside the sandbox) or **empty**. Required. | Exists |
| **Sandbox** | One Docker SBX microVM, named after its project or with `--name`. The trust and execution boundary. Also called the environment. | Exists |
| **Sandbox record** | `sandbox.json` in the sandbox's `afmounts` folder: mode, source, branch, project and tools. Never mounted. | Exists |
| **Kit** | A bundled SBX extension that `af` composes into a sandbox, selected with `--with`: `foundry-claude`, `foundry-codex`, `foundry-paseo`, `foundry-vscode`, and `foundry-mounts` always. | Exists |
| **Workdir** | Mount at `~/workspace/<project>` holding the project's checkout. | Exists |
| **Shared directory** | Mount at `~/workspace/shared`, shared by a project's sandboxes and the host machine. Holds coordination files: plans, decisions, handoffs and artifacts. Not versioned. | Exists |
| **Worktrees directory** | Mount at `~/workspace/worktrees`, owned by one sandbox. Holds its task worktrees. | Exists |
| **Data directory** | Mount at `~/.agent-data`, owned by one sandbox. Holds agent logins, settings and sessions. Treated as credentials. | Exists |
| **Network policy** | SBX's outbound rules, enforced on the host machine. | Exists |
| **Trust domain** | Workloads allowed to share files, processes and credentials. One sandbox never spans two. | Concept |

## Agents

| Term | Meaning | Status |
|---|---|---|
| **Harness** | An agent runtime such as Claude Code, Codex or OpenCode. Paseo calls it a **provider**. | Claude Code and Codex exist |
| **Model** | The inference model a harness uses, chosen through the harness's own settings. | Exists |
| **Model provider** | The service that serves a model and authenticates its use, such as Anthropic or OpenAI. | Exists |
| **Login** | A harness's stored sign-in, created with `af login` and kept in the data directory. | Exists |
| **Agent session** | One conversation with a harness, with its own ID, stored by the harness in the data directory and resumable by that ID. | Exists |
| **Persona** | A reusable specialization: responsibilities, instructions, skills and requested permissions. Versioned in the repository. | Planned |
| **Skill** | A reusable procedure a harness discovers, such as a `SKILL.md`. | Planned |

## Work

| Term | Meaning | Status |
|---|---|---|
| **Task** | An assignment with an objective and acceptance criteria. May span several sessions. | Concept |
| **Worktree** | A Git worktree for one task, in `~/workspace/worktrees`. Separates concurrent edits; not a security boundary. | Exists |
| **Handoff** | A Markdown file in `~/workspace/shared/handoffs/` passing a task's state between sessions. Deleted once the task's branch is merged. | Exists |
| **Artifact** | Any output that outlives its session: a plan, report or patch. | Concept |

## Orchestration

| Term | Meaning | Paseo term | Status |
|---|---|---|---|
| **Orchestration layer** | Starts, monitors, steers and resumes agent sessions across harnesses. Replaceable. Never provisions sandboxes. | — | Paseo |
| **Daemon** | The orchestration server process. One per sandbox, where agent sessions run as its children, plus the control daemon. | Daemon | Exists |
| **Client** | A user interface to daemons: browser, desktop app, phone or CLI. | Device, app | Exists |
| **Paseo host** | A connection to a daemon saved by a client. Not a machine. | Host | Exists |
| **Connected host** | A connection to a daemon saved by another daemon, which can then route work there. One-way, one hop. | Connected host | Control daemon → sandbox daemons: exists. Between sandboxes: [backlog](backlog.md#cross-project-delegation) |
| **Control daemon** | A daemon on the host machine that runs no agents. Every client's single Paseo host; reaches sandbox daemons as connected hosts and manages sandboxes through `af`. | — | [Exists](architecture.md#orchestration) |
| **Paseo project** | A directory registered on one daemon, grouping its workspaces: a sandbox's workdir. Narrower than a project, which has one Paseo project per sandbox. | Project | Exists |
| **Workspace** | One working directory in a Paseo project where agent sessions run: the workdir or a worktree. | Workspace | Exists |
| **Agent profile** | A saved launch preset: harness, model, mode and instructions. A persona is translated into one. | Agent profile | Planned |
| **Coordinator** | An agent session that splits a task and delegates to subagents in the same sandbox. A role, not a separate sandbox. | — | Planned |
| **Subagent** | An agent session started by another agent session. | Subagent | Planned |

## Boundaries

| Boundary | Separates |
|---|---|
| Sandbox | Trust, credentials, network policy and processes |
| Worktree | Concurrent edits to the same repository |
| Agent session | Conversations |
| Persona | Specializations |
