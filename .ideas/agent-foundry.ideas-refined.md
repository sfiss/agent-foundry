# AgentFoundry

> An opinionated, reproducible setup for secure, local-first, multi-agent software development.

**Design decisions · 28 December 2026**  
This document records the intended setup. The [original exploration](agent-foundry.ideas.md) covers alternatives and open questions. The integrations and isolation guarantees still need end-to-end testing.

## Vision

AgentFoundry is a collection of configurations, conventions, documentation and lightweight automation for agentic software development. It brings existing tools together in persistent, isolated workspaces where humans and AI agents can collaborate.

It starts with my own development setup. I want to open a project, resume yesterday’s sessions, give several agents independent tasks, inspect their changes in my usual editor and run the project’s services. We should be able to exchange work locally before anything goes to GitHub.

Someone else should be able to reproduce the parts they like and replace the rest. Moving a workspace to a remote host or changing an agent, model or editor should preserve the way we work.

## Principles

### 1. Minimize operational ownership

**Every additional service needs a reason to exist and someone to maintain it.** Prefer existing tools, managed services and native capabilities. Self-host when a concrete security, privacy, functionality or cost requirement justifies the work.

The baseline should need no always-on AgentFoundry service. Docker SBX manages the sandboxes, agents talk directly to providers, and GitHub runs CI. A fresh setup should work with the gateway, telemetry backend and web interfaces all absent.

### 2. Compose before building

Start with native configuration and documented commands. Put repeated steps in small scripts or a Taskfile. Keep the underlying commands usable independently. A custom CLI, daemon, universal configuration schema or scheduler would need a demonstrated use case.

### 3. Keep the project workspace at the center

Humans and agents use the same project environment, dependencies and development services. Sessions come and go. The repository, worktrees, handoffs and working state persist. Each participant can inspect the others’ work using ordinary files and Git.

### 4. Isolate by trust boundary

Use one persistent sandbox per project by default. Separate customers, credentials or agents with different trust requirements into different sandboxes, even within a project. Enforce access restrictions outside agent control. Keep host administration and production credentials outside development workspaces.

### 5. Stay local-first and remote-ready

Start on a workstation. Use SSH, Git and explicit port forwarding so the same workflow can reach a remote execution host later. A remote Git push should never be required just to hand work to another local agent.

### 6. Keep tools replaceable

Prefer open standards and open-source components where practical. Share dependency definitions and bootstrap scripts across environments. Keep runtime policy specific to the runtime. Choose the agent harness, model, task role and interface independently wherever the tools allow.

## Target architecture

**One persistent microVM per project or trust boundary, with multiple mutually trusted sessions inside.** The workstation initially serves as both the user device and the trusted execution host. The diagram separates those roles so the execution host can move later.

Solid arrows show the default paths. Dashed arrows show optional capabilities. The diagram shows logical access paths. Network behavior still needs validation.

```mermaid
flowchart TB
    subgraph Clients["User device"]
        Native["VS Code · T3 Code · terminal"]
        Browser["Browser"]
    end

    subgraph Host["Trusted execution host"]
        Lifecycle["SBX CLI · optional Taskfile"]
        Policy["Host-enforced network and credential policy"]

        subgraph Project["Project A · persistent Docker SBX microVM"]
            Access["SSH · VS Code Server · T3 Code server"]
            Web["Optional web IDE and T3 Code web access"]
            Sessions["Claude Code · Codex · OpenCode · tmux"]
            Files["Private clone · Git worktrees · shared files"]
            Engine["One project Docker engine"]
            Services["Application · databases · test services"]
            Access --> Sessions
            Access --> Files
            Web -.-> Access
            Web -.-> Files
            Sessions --> Files
            Sessions -->|When authorized| Engine
            Access -->|Developer shell| Engine
            Engine --> Services
        end

        Other["Project B · independent microVM"]
        Lifecycle --> Project
        Lifecycle --> Other
        Project --> Policy
        Other --> Policy
    end

    Native -->|SSH| Access
    Browser -.->|Forwarded ports| Web
    Policy --> Providers["Model providers"]
    Policy --> GitHub["GitHub · pull requests · GitHub Actions"]
    Policy -.-> Gateway["Optional pass-through gateway"]
    Gateway -.-> Providers
    Policy -.-> Observe["Optional observability"]
    Gateway -.-> Observe
```

### What lives where

- **User device.** Keep VS Code Remote SSH, T3 Code Desktop and a terminal as the familiar starting point. Browser access is optional.
- **Trusted host.** Run the sandbox lifecycle commands and enforce network, credential and mount policies here. Keep master credentials, backups and any authoritative audit records outside the project VM.
- **Project sandbox.** Run the editor and agent backends next to the files, tools and development services. Prefer a private clone over a writable host mount. Use the sandbox’s private Docker engine for Compose, builds and integration tests. Never mount the host Docker socket.
- **GitHub.** Publish work when it is ready for review. Run tests and builds on independent GitHub-hosted runners. Keep deployment credentials and approvals separate from development sessions.

### Human access

The native clients and browser interfaces should reach the same project files. For browser-only access, try code-server and T3 Code’s web interface inside the project sandbox. Containerize those services where useful, keeping the browser on the user device. Verify extension compatibility, workspace paths, agent execution and port forwarding before relying on this mode.

Keep the existing Dev Container workflow available. Share the Dockerfile and bootstrap scripts with SBX wherever practical. Opening an SBX workspace over SSH should not require starting a second development container.

### Agent collaboration

A **session** holds conversation and execution state. A **Git worktree** gives a task its own checkout. The **microVM** separates trust boundaries. Agents in one VM may be able to access each other’s files, processes and credentials.

Planner, developer and reviewer are task assignments. Any suitable harness can take any role. The Docker engine belongs to the project. A planner reading a diff has no inherent need for Docker access. A developer running integration tests may need it. Where access must be strictly separated, use separate sandboxes unless finer controls have been verified.

```text
/workspace/
  repo/                 Private project clone
  worktrees/            Independent checkouts for concurrent tasks
  shared/
    PLAN.md
    TASKS.md
    DECISIONS.md
    handoffs/
    artifacts/
  state/
    sessions/
```

For example, one session writes a plan, another commits a change on a local branch, and a third reviews that commit from its own worktree. The human can inspect the same diff in VS Code. Assign ownership of shared files to avoid conflicting edits. Add a coordination service only if Git and files become insufficient.

## Model access and observability

**Start with direct provider connections.** Preserve native authentication, including subscription and OAuth flows where supported. Leave gateway and observation capabilities independent so either can be introduced on its own.

```mermaid
flowchart LR
    A[Agent harness]
    A -->|Default| P[Model provider]
    A -.->|Optional| G[Pass-through gateway]
    G --> P
    A -.->|Optional telemetry| O[Observability]
    G -.->|Optional telemetry| O
```

The direct path still follows the host’s network and credential policies. It requires no AgentFoundry model service.

- **Observation first, if needed.** Use native usage records where available. Start with metadata such as project, session, model, latency and token counts. Keep prompts, responses, code, tool output and secrets out of logs by default.
- **Pass-through later, if justified.** Preserve provider APIs, authentication and streaming. Test each harness before introducing a proxy. Routing, translation, billing enforcement and a database are outside the current scope.
- **No gateway vendor selected.** The [March](https://blog.pypi.org/posts/2026-04-02-incident-report-litellm-telnyx-supply-chain-attack/) and [October](https://docs.litellm.ai/blog/security-incident-oct-21-2026-attack-chain) 2026 LiteLLM release compromises weigh against making it a trusted dependency. Helicone’s [asynchronous logging](https://docs.helicone.ai/references/availability) is a useful design reference. Its [maintenance-mode announcement](https://www.helicone.ai/blog/joining-mintlify) weighs against adopting it for a new setup.

## Technology choices

| Responsibility | Starting choice | Scope and rationale |
|---|---|---|
| Sandbox lifecycle and isolation | Docker SBX | Team compatibility and a private project VM. Revisit OpenShell only if a concrete policy need arises. |
| Reproducible environment | Dockerfile, Dev Container spec, shared bootstrap scripts | Reuse project dependencies. Keep SBX configuration native. |
| Development services | Private sandbox Docker engine and Docker Compose | One engine per sandbox, shared by authorized users and processes. |
| Human development | VS Code Remote SSH and terminal | Optional browser IDE via code-server. |
| Agent interface | T3 Code | Backend inside the sandbox. Optional web access. |
| Agent harnesses | Claude Code, Codex, OpenCode | Select per task. No fixed model or role mapping. |
| Sessions | T3 Code sessions and tmux | Independent terminal sessions remain available. |
| Collaboration | Local Git branches, worktrees and Markdown files | Exchange commits, plans and artifacts without pushing. |
| Automation | Native SBX commands, shell scripts and Taskfile as needed | Automate repeated steps with minimal glue. |
| Credentials and network | OS keychain, scoped credentials, SBX proxy and policies where supported | Deny outbound access by default, allow required endpoints and forward selected ports to loopback. Disable host SSH agent forwarding by default. |
| Inference | Direct provider access | Optional transparent gateway later. |
| Observability | Native usage data where available | Optional metadata collection. No dedicated monitoring stack required. |
| Source control and delivery | GitHub, pull requests and GitHub Actions | Use GitHub-hosted runners. Adopt Issues, Projects, GHCR, Dependabot and Releases as needed. |

## How to validate the setup

Use one real project for the first milestone. Check the following before expanding the setup.

- VS Code and T3 Code reach the intended sandbox filesystem. Two agents can exchange a local commit and a handoff without a remote push.
- A project can start its services and run tests without access to the host Docker socket, unrelated host files or another project’s VM.
- Only intended network destinations, ports and credentials are available. The actual SBX configuration enforces the intended restrictions.
- Sessions and work survive a restart. A separate backup can restore uncommitted changes, worktrees and important session state after sandbox loss.
- GitHub Actions validates a pull request independently. Deployment credentials remain outside the sandbox.
- The complete workflow works with no gateway, central telemetry service, custom daemon or self-hosted CI runner.

When a new requirement appears, first check whether an existing tool or a small configuration change can meet it. Record what a new component would solve, what it would cost to operate and how to remove it again.
