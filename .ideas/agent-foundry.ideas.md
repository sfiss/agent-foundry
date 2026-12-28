# AgentFoundry — ideas and architecture

> Historical design notes · 28 December 2026
>
> See the [usage guide](../docs/usage.md) and [architecture](../docs/architecture.md) for the current setup.

## 1. Motivation and requirements

AgentFoundry should provide flexible, secure development environments for humans and multiple AI agents. Prefer established open standards and open-source components, while retaining compatibility with colleagues who already use Docker SBX.

- **Flexibility first:** interchangeable runtimes, agent harnesses, models and interfaces.
- **Team compatibility:** Docker SBX is the initial runtime because colleagues already use it.
- **Human development:** preserve the existing VS Code + Dev Container workflow; allow direct remote editing of each project's sandbox.
- **Local first:** run on a workstation initially, with a path to remote hosting.
- **Multiple agents:** multiple sessions and models per project sandbox, with local exchange of code, plans and artifacts without requiring remote Git pushes.
- **Security:** meaningful host isolation, configurable mounts, port forwarding, scoped secrets and outbound network control.
- **Future capabilities:** monitoring, cost tracking, CI/CD, automated coordination and centralized governance.

The name **AgentFoundry** describes a place where agents are provisioned, equipped, isolated and put to work. Repository: `agent-foundry`. Potential CLI: `foundry up`, `foundry code`, `foundry agent start`, `foundry status`. Name availability has not been checked.

## 2. Landscape: execution environments

| Technology | Main role | Strengths | Trade-offs |
|---|---|---|---|
| Docker SBX | Agent sandbox runtime | MicroVM isolation, private Docker engine, workspace and network controls, team adoption | Runtime-specific configuration; not necessarily fully open source |
| NVIDIA OpenShell | Governed agent execution | Policy-driven filesystem, network, credentials and inference; runtime options | Additional control-plane complexity; integration maturity varies |
| VS Code Dev Containers | Reproducible development environment | Established specification, editor integration, portable dependencies | Ordinary containers share a kernel; not sufficient alone for hostile agents |
| OpenSandbox | Programmable sandbox platform | APIs and self-hosted orchestration | More infrastructure to operate |
| E2B | Managed programmable sandboxes | Convenient ephemeral agent execution | Service dependency and cost |
| Daytona | Programmable development sandboxes | Workspace lifecycle and developer tooling | Evaluate isolation and deployment model |
| Modal | Managed compute | Elastic execution and infrastructure abstraction | Less aligned with local persistent workspaces |
| Microsandbox / BoxLite | Lightweight VM-oriented execution | Interesting local isolation alternatives | Evaluate maturity, platform support and integrations |
| gVisor | Container isolation building block | Userspace kernel reduces direct host-kernel exposure | Not a complete agent workspace platform |
| Firecracker / Kata Containers | VM isolation building blocks | Hardware-backed isolation | Requires orchestration and developer tooling |

These are qualitative architectural comparisons, not measured security or performance benchmarks. Managed offerings and exact runtime features need version-specific verification.

### Focus points

| Criterion | Why it matters |
|---|---|
| Isolation boundary | Agents execute arbitrary code and may be influenced by untrusted inputs |
| Persistence | Human and agent sessions should resume without rebuilding everything |
| Local collaboration | Agents need to exchange state and code cheaply |
| Docker compatibility | Projects may need databases, test containers and image builds |
| Remote access | Human IDE and agent UI should not dictate where execution happens |
| Policy enforcement | Restrictions should be outside agent control |
| Portability | Avoid tying project dependencies to one sandbox vendor |
| Operational maturity | Prefer Git, SSH, OCI, tmux and other established interfaces |
| Observability | Attribute usage, failures and costs to projects and sessions |

## 3. Alternative runtime architectures

### A. OpenShell inside Docker SBX

```mermaid
flowchart TD
    H[Trusted host] --> V
    subgraph V[SBX microVM]
      D[Private Docker daemon] --> G[OpenShell gateway / supervisor]
      G --> A[Agent container A]
      G --> B[Agent container B]
    end
```

**Why consider it:** SBX provides an outer VM boundary and private Docker engine; OpenShell could provide finer policy enforcement for inner agents.

**Why not initially:** nested networking, credential proxies, lifecycle management and resource overhead. Agents must not be able to access the private daemon if that would bypass inner restrictions. This is experimental, not a verified supported integration.

### B. OpenShell with a custom SBX driver

```mermaid
flowchart TD
    G[OpenShell gateway] --> D[Custom SBX driver]
    D --> V1[SBX VM A]
    D --> V2[SBX VM B]
    V1 --> A[Supervisor integration + agent]
    V2 --> B[Supervisor integration + agent]
```

Potentially cleaner centralized lifecycle management, but requires implementing provisioning, supervisor communication and policy enforcement. A CLI wrapper alone is not enough. No native SBX driver was established in the earlier research.

### C. OpenShell native VM runtime

```mermaid
flowchart TD
    G[OpenShell gateway] --> S[Native VM driver / host supervisor]
    S --> A[MicroVM A + agent]
    S --> B[MicroVM B + agent]
```

Potentially removes the need for SBX if native VM isolation and governance meet requirements. Verify host OS support, runtime availability, network mediation and private Docker needs against the installed release.

### D. Shared environment, independent runtimes — preferred portability strategy

```mermaid
flowchart TD
    R[Repository: Dockerfile + devcontainer.json + bootstrap] --> I[Portable tools / OCI base image]
    I --> D[Dev Container]
    I --> S[Docker SBX kit]
    I --> O[OpenShell image]
    I --> C[CI runner]
```

Keep dependencies portable and runtime policies separate. Dev Container lifecycle hooks and SBX kits are not automatically interchangeable.

**Decision:** start with SBX; evaluate OpenShell as an alternative runtime before attempting nesting. Team compatibility and lower integration effort outweigh speculative benefits of combining both immediately.

## 4. Agent interface landscape

T3 Code is an agent management interface, not the security boundary. Its backend should run inside the sandbox.

| Candidate | Focus | Potential fit |
|---|---|---|
| T3 Code | Graphical multi-agent sessions and remote environments | Initial choice; earlier research identified documented SBX SSH integration |
| Orca | Agent development environment, remote workspaces | Direct GUI alternative |
| Paseo | Self-hosted daemon and remote clients | Persistent remote agents and ACP |
| Paradev / Superset | Agentic IDE and workspaces | More integrated development platform |
| Emdash Classic | Multiple agent CLIs and issue integrations | SSH-oriented alternative; verify maintenance status |
| Conductor | Polished commercial workspace | Less aligned with open-source preference |
| Podium | Task coordination and dependencies | Future autonomous backlog execution |
| Agent Deck | Terminal session management | Lightweight in-sandbox option |
| Agent of Empires | Terminal orchestration and container awareness | Infrastructure-oriented alternative |
| Claude Squad | Parallel CLI sessions | Simple terminal-based option |

Licenses, supported harnesses, product names and remote execution features change rapidly; verify upstream repositories before selection. Except where explicitly documented, sandbox integrations are proposals rather than tested compatibility.

```mermaid
flowchart TD
    UI[T3 Code client] -->|SSH| S
    subgraph VM[SBX microVM]
      S[T3 Code server] --> A[Claude Code]
      S --> B[Codex]
      S --> C[OpenCode]
      A --> W[Project workspace]
      B --> W
      C --> W
      W --> D[Private Docker engine / services]
    end
```

For OpenShell, the analogous design would place the T3 Code server and harnesses inside an OpenShell sandbox, subject to remote connectivity and policy validation.

```mermaid
flowchart TD
    T[T3 Code / Orca / Paseo] --> R[SSH / API / compatible daemon]
    R --> A[Sandbox A: backend + agent]
    R --> B[Sandbox B: backend + agent]
    R --> C[Sandbox C: backend + agent]
    I[Portable environment definition] --> A
    I --> B
    I --> C
```

**Why T3 Code first:** lower integration effort with SBX. **Why tmux as well:** established persistent terminal sessions and an escape hatch from GUI lock-in. T3 Code and tmux need not attach to the same underlying session. ACP is worth adopting where supported; MCP is useful for exposing tools and shared state, not as a replacement for a sandbox.

## 5. Goal architecture

**One persistent sandbox per project or trust boundary; multiple mutually trusted agent sessions within it.**

```mermaid
flowchart TD
    subgraph H[Trusted workstation or remote host]
      V[VS Code Remote SSH]
      T[T3 Code / alternative UI]
      L[Taskfile / lifecycle CLI]
      P[Host-enforced network and credential policy]
      M[LiteLLM model gateway]
      O[Telemetry collector / monitoring]
      G[Git and CI/CD]
      V --> R[SSH / workspace lifecycle]
      T --> R
      L --> R
    end
    subgraph A[Project A: SBX microVM]
      R --> B[VS Code server / agent backend]
      B --> A1[Planner: Claude Code]
      B --> A2[Developer: Codex]
      B --> A3[Reviewer: OpenCode]
      A1 --> W[Git worktrees + shared state]
      A2 --> W
      A3 --> W
      W --> D[Private Docker engine / development services]
    end
    subgraph Z[Project B: independent sandbox]
      R --> Z1[Agents + private workspace]
    end
    A --> P
    Z --> P
    P --> M
    P --> O
    P --> G
    M --> U[Model providers / local inference]
```

The arrows represent logical access paths, not a guarantee of native integration or a complete network topology.

| Layer | Initial choice | Evolution |
|---|---|---|
| Runtime | Docker SBX | OpenShell / OpenSandbox |
| Environment | Dockerfile + Dev Container spec + scripts | OCI images |
| Human IDE | VS Code Remote SSH | VSCodium / Zed / terminal |
| Agent UI | T3 Code | Orca / Paseo / Agent Deck |
| Harnesses | Claude Code, Codex, OpenCode | Aider / custom harnesses |
| Sessions | tmux and UI-managed sessions | Agent-specific daemon |
| Collaboration | Git worktrees + files | SQLite / project MCP server |
| Provisioning | Native SBX configuration + Taskfile | Thin Go/Python adapter |
| Secrets | SBX proxy + OS keychain | OpenBao / SOPS + age |
| Network | SBX policies | Application-aware gateway / OpenShell |
| Models | Direct APIs initially; LiteLLM next | Alternative gateway |
| Monitoring | LiteLLM usage + OpenTelemetry | Grafana, Prometheus, Loki, Langfuse |
| CI/CD | Existing team Git platform | Forgejo Actions |
| Shared infrastructure | Docker Compose | Kubernetes only if justified |

Not every component is fully open source: VS Code remote extensions, commercial harnesses and SBX tooling require separate licensing review. Favor open interfaces and replaceability.

## 6. Human development and reproducibility

```mermaid
flowchart LR
    subgraph Old[Current workflow]
      V1[VS Code] --> D[Dev Container: tools + files]
    end
    subgraph New[Proposed workflow]
      V2[VS Code] -->|Remote SSH| S[SBX: VS Code server + tools + files + agents]
    end
```

Earlier research identified official VS Code and T3 Code SSH integration with SBX. Example commands from the discussion (verify against installed CLI version):

```bash
sbx setup ssh
cd ~/projects/my-project
sbx create --name my-project shell .
ssh my-project.sbx
code --remote ssh-remote+my-project.sbx
```

T3 Code kit example:

```bash
sbx run claude --kit docker.io/sbx/t3code:latest --name demo
ssh demo.sbx
```

Connect the T3 Code SSH environment to the sandbox hostname and select the workspace. Do not assume the shell and T3 kit examples create identical environments.

Suggested repository layout:

```text
my-project/
  .devcontainer/
    devcontainer.json
    Dockerfile
  .sandbox/
    workspace.yaml
    kit/
  scripts/
    bootstrap.sh
    install-tools.sh
  compose.yaml
  Taskfile.yml
  AGENTS.md
  src/
```

**Why:** preserve current developer workflow and CI reproducibility while avoiding unnecessary nested containers. Use shared bootstrap scripts and thin runtime-specific adapters. Pin versions for reproducibility.

## 7. Multi-agent collaboration

```mermaid
flowchart TD
    subgraph VM[One project sandbox]
      P[Planner] --> W1[Planner worktree]
      D[Developer] --> W2[Developer worktree]
      R[Reviewer] --> W3[Reviewer worktree]
      W1 --> G[Shared local Git object database]
      W2 --> G
      W3 --> G
      P <--> S[Shared plans / tasks / handoffs / artifacts]
      D <--> S
      R <--> S
      W1 --> T[Shared test services]
      W2 --> T
      W3 --> T
    end
```

Git commits, branches, diffs and merges work locally; no remote push is necessary for agent collaboration.

```bash
git worktree add ../feature-auth -b agent/auth
git worktree add ../feature-api -b agent/api
git worktree add ../review -b agent/review
```

```text
/workspace/
  repo/
  worktrees/
    agent-auth/
    agent-api/
    agent-review/
  shared/
    PLAN.md
    DECISIONS.md
    TASKS.md
    handoffs/
    artifacts/
  state/
    sessions/
```

Start with files and Git. Assign ownership of shared files or use atomic writes to avoid conflicts. Add SQLite or a local MCP task/message service only when concurrent coordination warrants it.

| Boundary | Purpose |
|---|---|
| VM | Security between projects / trust levels |
| Git worktree | Avoid accidental conflicting edits |
| Agent session | Independent conversation and execution state |

Worktrees are **not security boundaries**. Agents in one VM can potentially access each other's files, credentials and processes. Use separate VMs for different customers, trust levels or sensitive credentials. Avoid mounting the trusted host Docker socket.

## 8. Filesystem and persistence

```mermaid
flowchart LR
    subgraph Mount[Direct mount]
      H1[Host project] <-->|Read/write| S1[Sandbox]
    end
    subgraph Clone[Private clone]
      H2[Host repository] -->|Seed / read-only source| S2[Sandbox clone]
    end
    subgraph Private[Mountless]
      S3[Sandbox-only filesystem]
    end
```

| Mode | Use | Risk |
|---|---|---|
| Direct mount | Trusted interactive development | Agent can modify/delete mounted host files |
| Private clone | Preferred starting point | Must export or back up important changes |
| Mountless | Untrusted code / remote-ready workflows | Explicit import/export required |

SBX workspace modes and additional mounts must be checked against the installed release. Additional writable mounts can weaken the intended boundary. Never mount the entire home directory or credential stores.

Keep source, worktrees, conversations, caches and development databases inside the VM. Keep infrastructure configuration, master credentials and authoritative monitoring outside. Export important artifacts and back up worktrees, uncommitted changes and session state. Persistence across restart is not protection against deletion.

## 9. Security, network and secrets

```mermaid
flowchart TD
    A[Untrusted project agents] --> P[Host-enforced deny-by-default policy]
    P --> M[Scoped model endpoint]
    P --> G[Approved Git / package registries]
    P --> T[Telemetry ingestion]
    M --> K[Provider credentials outside VM]
    T --> L[External audit records]
    X[Admin APIs / production secrets / host socket] -. blocked .- A
```

Proposed profiles (not native SBX profile names):

| Capability | Restricted | Development | Research |
|---|---|---|---|
| Model gateway | Allow | Allow | Allow |
| Git | Read | Scoped write | Read |
| Package registries | Deny | Allowlist | Allowlist |
| Arbitrary web | Deny | Deny | Selected |
| Host services | Deny except approved gateway | Selected ports | Deny except approved gateway |
| Host SSH agent | Deny | Deny by default | Deny |
| Host files | None | Optional scoped mount | None |
| Production credentials | Deny | Deny | Deny |

Network allowlists do not prevent exfiltration to an allowed service. Hostname/IP filtering can have shared-IP limitations; verify direct IP, DNS, IPv6 and proxy bypass behavior. Use scoped credentials and application-aware gateways where necessary.

Temporary port forwarding:

```bash
ssh -N -L 127.0.0.1:8080:127.0.0.1:3000 my-project.sbx
```

Persistent SBX forwarding examples from earlier discussion:

```bash
sbx port publish my-project 8080:3000
sbx port unpublish my-project 8080:3000
```

Verify binding defaults; prefer loopback and explicit ports. VS Code Ports panel can handle temporary forwards.

Earlier proposed SSH agent setting (verify version and global impact):

```bash
sbx settings set ssh.agentForwardingEnabled false
sbx daemon restart
```

Secrets strategy: SBX credential proxy where supported; OS keychain for personal credentials; project-scoped Git and model keys; SOPS + age for encrypted configuration; OpenBao and short-lived OIDC identities later. SOPS does not protect decrypted secrets inside a VM. Never expose master provider keys, production credentials or host administrative interfaces.

## 10. Models, cost and observability

```mermaid
flowchart TD
    A[Claude Code / Codex / OpenCode] --> M[LiteLLM gateway outside VM]
    M --> P[OpenAI / Anthropic / Google / local inference]
    M --> DB[PostgreSQL: usage and cost]
    M --> O[OpenTelemetry collector]
    A --> O
    H[Host / SBX metrics] --> O
    O --> PR[Prometheus]
    O --> L[Loki]
    O --> F[Langfuse]
    PR --> G[Grafana]
    L --> G
```

**Why gateway:** centralized provider keys, model routing, virtual keys, rate limits, budgets and usage attribution. Start with direct provider access if gateway compatibility delays the MVP. Validate each harness, especially subscription/OAuth-based authentication; API costs and subscription quotas are not interchangeable. Check provider terms and feature licensing.

Use project-scoped virtual keys and optionally session identities. Per-agent keys in a shared VM are accounting aids, not security isolation. Budget enforcement and billing estimates need testing.

Telemetry identifiers: `project.id`, `sandbox.id`, `agent.id`, `session.id`, `task.id`, `model.id`, `git.commit`.

Monitor resource usage, active/idle/failed sessions, tokens, latency, cache hits, costs, retries, tests, commits, denied network requests and credential use. Not every harness exposes equivalent telemetry. Agent-emitted events are untrusted; authoritative gateway and host logs should remain outside the sandbox. Redact prompts, code, secrets and tool outputs; define retention.

Start with gateway usage records; add OpenTelemetry, Grafana/Prometheus/Loki and Langfuse incrementally. Avoid running a full observability stack in each VM.

## 11. CI/CD

```mermaid
flowchart LR
    A[Agents collaborate locally] --> T[Local tests and review]
    T --> G[Commit / pull request]
    G --> C[Independent clean CI runner]
    C --> S[Tests / scans / build]
    S --> R[Human or policy approval]
    R --> D[Trusted deployment identity]
```

Use existing company Git and CI infrastructure initially. Forgejo Actions is a self-hosted option. Consider Trivy, Cosign and Renovate. Keep production credentials and trusted deployment identities out of development sandboxes. Treat agent-generated changes and CI inputs as untrusted; isolate runners and restrict permissions. SBX may also be useful for headless agent jobs, subject to runtime support.

## 12. Declarative workspace configuration

Prefer native SBX environment files where supported. Add a portable abstraction only for requirements not covered by native configuration.

```yaml
# Proposed schema, NOT native SBX syntax
version: 1
project:
  name: project-alpha
runtime:
  provider: sbx
  persistent: true
  cpu: 4
  memory: 8GiB
workspace:
  mode: clone
  repository: .
  worktrees: true
environment:
  bootstrap: scripts/bootstrap.sh
  services: compose.yaml
access:
  ssh: true
  vscode: true
  agent_ui: t3code
agents:
  - name: planner
    harness: claude-code
    model: claude-default
  - name: developer
    harness: codex
    model: gpt-default
  - name: reviewer
    harness: opencode
    model: review-default
collaboration:
  shared_directory: /workspace/shared
  state_backend: filesystem
security:
  profile: development
  host_ssh_agent: false
  network:
    default: deny
    allow:
      - model-gateway.internal
      - github.com
      - registry.npmjs.org
      - pypi.org
      - files.pythonhosted.org
ports:
  - name: frontend
    guest: 3000
    host: auto
  - name: backend
    guest: 8080
    host: auto
secrets:
  provider: sbx
  model_gateway: project-alpha
observability:
  enabled: true
  project_id: project-alpha
  tracing: opentelemetry
budget:
  monthly_usd: 100
```

Proposed Taskfile interface:

```bash
task workspace:up
task workspace:ssh
task workspace:code
task workspace:agents
task workspace:status
task workspace:backup
task workspace:stop
task workspace:destroy
```

These tasks and the portable schema require implementation. Switching `runtime.provider` to `openshell` requires a tested adapter and capability checks; it is not automatically supported.

## 13. Deployment placement

```mermaid
flowchart TD
    subgraph Host[Trusted host]
      CLI[SBX / SSH / Task / VS Code / T3 Code client]
      subgraph Infra[Shared Docker Compose infrastructure]
        M[LiteLLM + PostgreSQL]
        O[OTel / Grafana / Prometheus / Loki / Langfuse]
      end
    end
    subgraph A[Project Alpha VM]
      A1[Agent backend + agents + Git + tools + services]
    end
    subgraph B[Project Beta VM]
      B1[Agent backend + agents + Git + tools + services]
    end
    CLI --> A1
    CLI --> B1
    A1 -->|Restricted inference / telemetry endpoints| Infra
    B1 -->|Restricted inference / telemetry endpoints| Infra
```

Only expose necessary inference and ingestion endpoints, never administrative APIs or databases. Earlier discussion identified `host.docker.internal` as a potential SBX access path for approved host services; validate reachability and policy.

## 14. Implementation roadmap

### Phase 1 — Local MVP (roughly 1–2 days)
- [ ] Configure SBX and SSH.
- [ ] Create persistent private-clone sandbox.
- [ ] Connect VS Code and T3 Code.
- [ ] Run multiple harnesses and sessions.
- [ ] Validate port forwarding, network controls and SSH agent restrictions.

### Phase 2 — Reproducibility and collaboration (2–4 days)
- [ ] Extract portable bootstrap scripts from Dev Containers.
- [ ] Create native SBX environment or kit.
- [ ] Add worktrees and shared handoff directories.
- [ ] Add Taskfile lifecycle commands.
- [ ] Implement backup, export and restore.

### Phase 3 — Model management (1–3 days)
- [ ] Deploy LiteLLM and PostgreSQL outside VMs.
- [ ] Configure scoped virtual keys and model routes.
- [ ] Test each harness, budgets and attribution.

### Phase 4 — Observability and CI/CD (3–5 days)
- [ ] Add telemetry and correlation identifiers.
- [ ] Add dashboards and tracing as needed.
- [ ] Integrate independent CI and deployment approval.

### Phase 5 — Remote and enterprise operation
- [ ] Evaluate remote hosting and OpenShell alternative runtime.
- [ ] Evaluate OpenBao and centralized policy.
- [ ] Add remote backup and automated task coordination.

Estimates are rough planning assumptions for one developer, not commitments.

### Acceptance tests before trusting the setup

- Agents cannot access unrelated host files, host Docker socket or other project VMs.
- Network deny rules hold against direct IP and other bypass paths.
- Only intended ports are reachable, with loopback binding by default.
- Credentials are scoped and revocable; host SSH forwarding is disabled or explicitly justified.
- Two agents can exchange local commits and handoffs without remote pushes.
- VS Code and agent UI operate on the intended sandbox filesystem.
- Restart preserves state; backup/restore recovers work after deletion.
- Gateway costs correlate with sessions; telemetry does not leak secrets.
- CI runs independently without exposing deployment credentials.

## 15. Resource planning

Illustrative RAM budget: host OS/apps 8 GB + number of active VMs × VM RAM + shared infrastructure (roughly 3 GB light or 10 GB full). Three 8 GB VMs plus light infrastructure implies 35 GB allocated. 32 GB is a reasonable starting point for fewer concurrent workloads; 64 GB is preferable for several projects. Builds, browser automation, language servers and local inference can substantially increase requirements. These are estimates, not benchmarks.

## 16. Decision record and open questions

| Decision | Why | Revisit when |
|---|---|---|
| SBX first | Team adoption and documented remote integrations | Governance or runtime portability becomes limiting |
| Project-level VM | Efficient local collaboration | Agents have different trust levels |
| Private clone | Protect host project while allowing remote editing | Explicit shared host access is needed |
| VS Code Remote SSH | Retain familiar workflow without mandatory nested container | Alternative IDE requirements |
| T3 Code + tmux | Convenience plus established fallback | Another interface offers better compatibility |
| Git + files first | Simple, inspectable, established | Coordination becomes too complex |
| Portable bootstrap | Avoid vendor-specific dependency definitions | Runtime adapters mature |
| Gateway outside VM | Protect master keys and attribute usage | Harness compatibility or provider terms prevent use |
| Compose before Kubernetes | Minimize local operational overhead | Multi-host scheduling becomes necessary |
| Independent CI | Trusted validation and deployment | Never remove this separation merely for convenience |

Open questions: installed SBX version and host OS; actual RAM and workload sizes; company Git/CI policies; provider subscriptions versus API billing; open-source licensing requirements; sandbox backup semantics; exact network enforcement guarantees; session portability and telemetry support; whether per-agent isolation is needed for particular tasks.

## 17. Reference starting points

These links are carried forward from the discussion; they have not been freshly checked for this document. Earlier claims should be revalidated against current versions before implementation.

- Docker SBX: <https://docs.docker.com/sandboxes/>
- Docker SBX development workflow: <https://docs.docker.com/sandboxes-cli/workflows/development/>
- NVIDIA OpenShell: <https://github.com/NVIDIA/OpenShell>
- OpenShell runtimes: <https://docs.nvidia.com/openshell/dev/how-it-works/sandboxes/runtimes>
- Dev Container specification: <https://containers.dev/>
- VS Code Remote SSH: <https://code.visualstudio.com/docs/remote/ssh>
- T3 Code: <https://t3.codes/> and <https://github.com/pingdotgg/t3code>
- Agent orchestrator directory: <https://orchdex.com/directory>
- Agent Client Protocol: <https://agentclientprotocol.com/>
- LiteLLM: <https://github.com/BerriAI/litellm>
- OpenTelemetry: <https://opentelemetry.io/>
- Prometheus: <https://prometheus.io/>
- Grafana: <https://grafana.com/>
- Langfuse: <https://github.com/langfuse/langfuse>
- Forgejo: <https://forgejo.org/>
- Task: <https://taskfile.dev/>

## 18. Status

This is an ideas and architecture document, not a deployed or security-certified platform. No end-to-end integration, benchmark or penetration test has been performed. Commands, product features, licenses and compatibility are version-sensitive. The design assumes cooperating agents within a project are mutually trusted and models primarily run remotely. The diagrams are editable Mermaid source and require a Mermaid-capable Markdown viewer for rendering.

**Start small:** SBX + VS Code Remote SSH + T3 Code + Git. Preserve the interfaces that allow the rest of AgentFoundry to evolve independently.
