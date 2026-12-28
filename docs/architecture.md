# Workspace architecture

[AgentFoundry](../README.md) targets **one persistent Docker SBX microVM per project or trust boundary**. Only mutually trusted sessions share a VM.

## Deployment

The workstation doubles as the execution host. SSH lets the host move elsewhere. Dashed arrows mark optional paths.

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

### Host policy

- Deny outbound traffic by default. Allow required provider, Git and package endpoints on both direct and proxied paths.
- Scope credentials per project. Disable host SSH agent forwarding and bind forwarded ports to loopback by default.
- Keep master keys, deployment credentials, backups and audit records outside the sandbox.
- Use a private clone. Never mount the host Docker socket.

### Workspace and collaboration

| Scope | Responsibility |
|---|---|
| MicroVM | Isolates projects and trust levels. Sessions inside may share access to files, processes and credentials. |
| Project Docker engine | Runs builds, services and tests for authorized processes. Use separate VMs if access must differ. |
| Git worktree | Gives each task an independent checkout and shares local commits across sessions. |
| Shared directory | Holds plans, decisions, handoffs and artifacts. Assign each shared file an owner to avoid conflicting edits. |
| Session | Keeps conversation and execution state. Any suitable agent can plan, implement or review. |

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
| Environment | Dockerfile, Dev Container spec, bootstrap scripts | Share dependencies across workflows without requiring a nested Dev Container. |
| Services | Docker Compose | Run project dependencies on the sandbox engine. |
| Human access | VS Code Remote SSH and terminal | Optional containerized code-server and T3 Code web interfaces use the same project files. |
| Sessions | T3 Code server inside the VM, tmux | Support graphical and independent terminal sessions. |
| Agents | Claude Code, Codex, OpenCode | Choose by task, independently of role. |
| Collaboration | Git worktrees and Markdown | Exchange changes and handoffs locally. |
| Automation | SBX CLI, shell scripts, optional Taskfile | Automate repeated steps without a custom daemon. |
| Credentials | OS keychain and SBX proxy where supported | Keep master secrets on the trusted host. |
| Delivery | GitHub pull requests and GitHub Actions | Independent checks on GitHub-hosted runners. |
