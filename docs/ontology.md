# Ontology

The terms AgentFoundry uses, what each one means, and how they relate. **Status** says whether a term names something that exists today or a planned concept. Paseo terms follow the [Paseo spec](paseo.spec.md); its glossary wins where Paseo is concerned.

## Relationships

```mermaid
flowchart TD
    Machine[Host machine] -->|runs| af
    af -->|provisions| Sandbox
    Project -->|has| PD[Project directory]
    Project -->|has one per mode| Sandbox
    Trust[Trust domain] -->|bounds| Sandbox
    Sandbox -->|composed from| Kit
    Sandbox -->|mounts| Workdir
    Sandbox -->|mounts| Persistent[Persistent directory]
    Sandbox -->|mounts| Data[Data directory]
    Workdir -->|holds| Repo[Repository]
    Repo -->|links| Worktree
    Persistent -->|holds| Worktree
    Persistent -->|holds| Handoff
    Data -->|holds| Login
    Data -->|holds| Session[Agent session]
    Sandbox -->|runs| Harness
    Harness -->|runs| Session
    Harness -->|uses| Model
    Provider -->|serves| Model
    Session -->|works in| Worktree
    Session -->|works on| Task
    Sandbox -.->|planned: runs| Daemon
    Daemon -.->|manages| Session
    Client -.->|Paseo host| Control[Control daemon]
    Control -.->|connected host| Daemon
    Control -.->|calls| af
    Machine -.->|planned: runs| Control
```

## Environment

| Term | Meaning | Status |
|---|---|---|
| **Host machine** | The trusted workstation or server that runs `af`, SBX and the developer's tools. Never runs agents. Say "host machine" when "host" could mean a Paseo host. | Exists |
| **`af`** | The provisioning CLI. Creates, reuses, recreates, lists and removes sandboxes, prepares their host directories and applies host-side settings such as the GitHub token. | Exists |
| **Launch directory** | Where `af` runs. Relative project paths and `af-mounts/` resolve from it. | Exists |
| **Project** | A body of work with one project directory, usually a Git repository. Its name comes from the directory's basename. | Exists |
| **Project directory** | The developer's folder passed to `af`. Mounted directly in collaboration mode, cloned from in delegation mode. | Exists |
| **Mode** | How a sandbox gets its workdir: **collaboration** (the project directory itself), **delegation** (a managed clone), **remote** (planned). Each mode has its own sandbox. | Collaboration and delegation exist |
| **Sandbox** | One Docker SBX microVM for one project and mode, named `<project>-collab` or `<project>-delegate`. The trust and execution boundary. Also called the environment. | Exists |
| **Kit** | A bundled SBX extension that `af` composes into a sandbox, selected with `--with`: `foundry-claude`, `foundry-codex`, `foundry-vscode`, and `foundry-mounts` always. | Exists; `foundry-paseo` planned |
| **Workdir** | Mount holding the checkout the sandbox works on. | Exists |
| **Persistent directory** | Mount shared by a project's sandboxes and the host machine. Holds coordination files: plans, decisions, handoffs, artifacts and task worktrees. Not versioned. | Exists |
| **Data directory** | Mount owned by one sandbox. Holds agent logins, settings and sessions. Treated as credentials. | Exists |
| **`af-mounts/`** | Folder in the launch directory with the host side of the persistent and data directories, the delegation workdir and `af`'s records. | Exists |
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
| **Worktree** | A Git worktree for one task, in `<project>_persistentdir/worktrees/<sandbox>/`. Separates concurrent edits; not a security boundary. | Exists |
| **Handoff** | A Markdown file in `<project>_persistentdir/handoffs/` passing a task's state between sessions. Deleted once the task's branch is merged. | Exists |
| **Artifact** | Any output that outlives its session: a plan, report or patch. | Concept |

## Orchestration

| Term | Meaning | Paseo term | Status |
|---|---|---|---|
| **Orchestration layer** | Starts, monitors, steers and resumes agent sessions across harnesses. Replaceable. Never provisions sandboxes. | — | Planned: Paseo |
| **Daemon** | The orchestration server process. One per sandbox, where agent sessions run as its children, plus the control daemon. | Daemon | Planned |
| **Client** | A user interface to daemons: browser, desktop app, phone or CLI. | Device, app | Planned |
| **Paseo host** | A connection to a daemon saved by a client. Not a machine. | Host | Planned |
| **Connected host** | A connection to a daemon saved by another daemon, which can then route work there. One-way, one hop. | Connected host | Target: control daemon → sandbox daemons. Between sandboxes: [backlog](backlog.md#cross-project-delegation) |
| **Control daemon** | A daemon on the host machine that runs no agents. Every client's single Paseo host; reaches sandbox daemons as connected hosts and manages sandboxes through `af`. | — | [Target](paseo.spec.md#target-architecture) |
| **Paseo project** | A directory registered on one daemon, grouping its workspaces: a sandbox's workdir. Narrower than a project, which has one Paseo project per sandbox. | Project | PoC |
| **Workspace** | One working directory in a Paseo project where agent sessions run: the workdir or a worktree. | Workspace | PoC |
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
