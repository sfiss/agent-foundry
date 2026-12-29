# Agent Foundry — Paseo personas and execution architecture

**Version:** 2 — ontology and historical baseline correction.

**Status:** Proposed architecture, following the orchestrator comparison. Paseo remains the preferred replaceable orchestration layer. This document consolidates the subsequent discussion; documented interfaces have not been independently runtime-tested or source-audited for this export.

## 1. Design decision and historical baseline

Multiple agent sessions predate the Paseo evaluation. Running agents directly in manually provisioned Docker SBX environments remains the execution baseline; Paseo adds management, not the existence of sessions. Retain multiple heterogeneous agent sessions in a single SBX by default. Use one Paseo daemon per SBX, optional Git worktrees for parallel changes, and separate sandboxes when trust, credentials, network policy or resource isolation require them. Do not equate a persona with a VM.

Agent Foundry owns infrastructure, persona definitions, prompts, skills and security policy. Paseo implements optional session management, interaction and delegation; Agent Foundry retains ownership of the session abstraction. Keep the integration replaceable.

| Dimension | Meaning | Default granularity |
|---|---|---|
| Sandbox | Execution and trust boundary | Project or trust domain |
| Daemon | Session management | One per SBX |
| Workspace | Repository checkout | Shared unless concurrent writes require separation |
| Worktree | Branch and checkout separation | Parallel implementation task |
| Session | Conversation and assignment | Task or ongoing role |
| Persona | Specialization and behavioral instructions | Reusable across projects |
| Harness | Codex, Claude Code, OpenCode, etc. | Per session |
| Model | Inference provider/model | Per session, subject to harness support |
| Skills | Reusable procedures and knowledge | Shared baseline plus role-specific configuration |
| Policies | Enforced permissions | Trust domain and session as supported |
| Coordinator | Task decomposition and delegation | Project or workflow |

## 2. Revised architecture

```mermaid
flowchart TD
  Laptop --> Private[Private network / Tailscale]
  Android --> Private
  Private --> D
  subgraph SBX[Docker SBX — Project A]
    D[Paseo daemon] --> C[Coordinator session]
    C --> A[Architect / Claude Code]
    C --> I[Implementer / Codex]
    C --> R[Reviewer / OpenCode]
    A --> Main[Main checkout]
    I --> WT[Feature worktree]
    R --> WT
    Main --> Repo[Shared Git repository]
    WT --> Repo
    D --- Tools[Shared runtime, tools and baseline skills]
  end
  Foundry[Agent Foundry provisioning and policy] --> SBX
```

The reviewer can inspect the implementer's actual worktree, including uncommitted changes. A separate worktree is not necessary for read-only inspection. The coordinator can instantiate specialists on demand instead of starting every persona at sandbox boot.

## 3. Native Paseo agent profiles

Paseo documents reusable Agent Profiles under Settings → Host → Agent profiles. They are launch presets, not independent agent harnesses or security identities.

| Configuration | Support discussed |
|---|---|
| Name, provider, model | Native |
| System prompt | Native, adapter-dependent semantics |
| Reasoning level and operating mode | Native, provider-dependent |
| Provider features and permission options | Native, provider-dependent |
| Routing description / when to use | Native |
| Discovery by orchestrating agents | `list_profiles` |
| Persona-based delegation | Coordinator resolves profile fields |
| Dedicated skill set per profile | Additional configuration required |

Profiles are stored in `$PASEO_HOME/config.json` under `daemon.agentProfiles` according to the documentation discussed. The following is illustrative, not a validated complete config:

```json
{
  "name": "Security Reviewer",
  "provider": "claude",
  "model": "claude-sonnet-4-6",
  "systemPrompt": "You are a senior security reviewer. Review code without modifying it.",
  "notes": "Use for security-sensitive changes.",
  "options": { "auto_accept": false }
}
```

### Profile application lifecycle

```mermaid
flowchart TD
  P[Saved profile] --> R[Resolve profile and overrides]
  R --> C[Materialize agent creation configuration]
  C --> A[Provider adapter]
  A --> X[Codex native session]
  A --> Y[Claude Code native session]
  A --> Z[OpenCode native session]
  X --> T[Execute task prompt]
  Y --> T
  Z --> T
```

The profile is copied into launch settings rather than passed as a named object to the coding agent. Editing a profile does not automatically update existing sessions. Selecting another profile does not replace the system prompt of an already-created session. Exact resume and override behavior should be tested.

### Delegation via MCP

The documented flow discussed uses `list_profiles` followed by `create_agent`; the latter does not accept a profile ID directly in the interface reviewed. The coordinator copies values into the creation request.

| Profile field | Creation field |
|---|---|
| `provider` + `model` | `provider` |
| `modeId` | `settings.modeId` |
| `thinkingOptionId` | `settings.thinkingOptionId` |
| `systemPrompt` | `settings.systemPrompt` |
| `options` | `settings.features` |
| `notes` | Routing guidance |

Illustrative MCP request (verify against installed version):

```json
{
  "title": "Security review",
  "provider": "claude/claude-sonnet-4-6",
  "initialPrompt": "Review the authentication changes.",
  "settings": {
    "systemPrompt": "You are a senior security reviewer. Review code without modifying it.",
    "features": { "auto_accept": false }
  },
  "subscribe": true
}
```

The coordinator can discover specialists, select a profile and override model or other settings. This flexibility also creates a risk of accidentally omitting security-relevant options. Use deterministic validation for mandatory policies.

## 4. System prompts and provider adapters

Separate the persona instructions from the task prompt. Paseo's `systemPrompt` is described as additional system/developer-level instructions, translated by its provider adapter.

| Harness | Relevant native mechanism | Verification gap |
|---|---|---|
| Claude Code | Custom/appended system instructions | Exact SDK option and append vs replace |
| Codex | Developer instructions | Exact adapter field and precedence |
| OpenCode | Agent/session instructions | Exact adapter mapping |
| ACP agents | Implementation-dependent | Capability and fallback behavior |

Do not assume identical prompt precedence across harnesses. Preserve native coding and tool-use instructions where possible. Inspect adapter source and test with benign marker instructions before relying on behavior.

Example persona prompt:

```markdown
# Role
You are Agent Foundry's senior security reviewer.

# Responsibilities
Identify vulnerabilities, isolation weaknesses, exposed secrets,
privilege escalation and supply-chain risks.

# Constraints
Do not modify source files or access unrelated environments.
Report evidence with file and line references.

# Output
Severity, finding, evidence, impact and recommended remediation.
```

Task prompt: “Review the authentication implementation in the current branch.” The behavioral constraints are not technical enforcement.

## 5. Skills

Paseo can use skills discovered by the underlying harness. Existing Codex, Claude Code and OpenCode configurations can remain in place. Project/global skills and `SKILL.md` support depend on the harness. Selecting a profile does not automatically install a dedicated skill collection.

Directories discussed include `~/.agents/skills/`, `~/.claude/skills/` and `~/.gemini/config/skills/`; confirm actual discovery paths for each installed version.

Paseo also provides collaboration skills, with the installation command discussed:

```bash
npx skills add getpaseo/paseo
```

| Skill | Purpose |
|---|---|
| `/paseo` | Manage agents, workspaces and schedules |
| `/paseo-handoff` | Transfer work and context |
| `/paseo-advisor` | Request a second opinion |
| `/paseo-committee` | Obtain independent analyses |

Inspect packages before installing. Skill availability and invocation syntax are harness-dependent. Persona-specific skills may require separate agent homes, native configuration, or launch-time setup. Separate homes do not constitute security isolation when processes share an OS identity.

## 6. Example personas and workspace choices

| Persona | Example harness/model | Responsibility | Workspace |
|---|---|---|---|
| Coordinator | Claude Code / Opus | Decompose, delegate, consolidate | Main checkout |
| Architect | Claude Code / Opus | Design, planning, trade-offs | Main checkout |
| Implementer | Codex / GPT | Implement plans and run tests | Task worktree when parallel |
| Security reviewer | Claude Code / Sonnet | Independent security findings | Target implementation checkout |
| Code reviewer | Any compatible harness | Review changes | Target checkout |
| QA engineer | Codex or OpenCode | Regression and integration tests | Shared or dedicated worktree |
| Researcher | OpenCode / local model | Documentation and alternatives | Main checkout |
| Experimental agent | Any compatible harness | Competing solutions | Worktree or separate SBX if untrusted |

These are proposed profiles, not built-in personas. Models and authentication must be available to the selected harness.

```mermaid
flowchart TD
  C[Coordinator] --> L[list_profiles]
  L --> A[Architect profile]
  L --> I[Implementer profile]
  L --> R[Reviewer profile]
  A --> AS[Claude Code session]
  I --> IS[Codex session]
  R --> RS[OpenCode session]
  AS --> Results[Plans and results]
  IS --> Results
  RS --> Results
  Results --> C
```

## 7. SDK and plugin integration

Three launch paths: native profiles for convenience, MCP delegation for agent-driven selection, and a deterministic Agent Foundry resolver using the SDK for maximum control.

Illustrative SDK call, not executed:

```typescript
const agent = await client.agents.create({
  config: {
    provider: "codex/gpt-5.5",
    systemPrompt: "You are Agent Foundry's software architect. Produce actionable plans."
  },
  cwd: process.cwd(),
  prompt: "Design the authentication subsystem."
});
```

Documented configuration and extension surfaces discussed include `systemPrompt`, `provider`, `modeId`, `thinkingOptionId`, `featureValues`, `options`, `mcpServers`, `toolPolicy`, `env`, `providerOptions`, `metadata`, `appendSystemPrompt` and `wrap`. These belong to different SDK/configuration or hook interfaces; do not assume they are interchangeable fields.

| Lifecycle hook | Intended use |
|---|---|
| `agent.create.before` | Modify/validate creation configuration |
| `agent.create.after` | React to creation |
| `agent.open.before` | Modify launch-time configuration |

Illustrative hook from the discussion (verify signatures before implementation):

```typescript
server.addHook("agent.create.before", async ({ request }) => {
  if (request.config.title !== "Security Reviewer") return request;
  return {
    ...request,
    config: {
      ...request.config,
      systemPrompt: "You are a security reviewer. Inspect code and report findings."
    }
  };
});
```

A title-based hook is only an example, not authorization. Use stable persona identifiers and trusted policy validation. Plugins may run with daemon-user privileges; audit before installation.

## 8. Agent Foundry persona registry

Keep the authoritative definitions in version control rather than exclusively in Paseo.

```text
agent-foundry/
  personas/
    architect.yaml
    implementer.yaml
    security-reviewer.yaml
    qa-engineer.yaml
    coordinator.yaml
  prompts/
    architect.md
    implementer.md
    security-reviewer.md
    coordinator.md
  skills/
    architecture/SKILL.md
    security-review/SKILL.md
    testing/SKILL.md
    docker-sbx/SKILL.md
  policies/
    agent-permissions.yaml
    delegation.yaml
    network.yaml
  integrations/
    paseo/
    codex/
    claude-code/
    opencode/
  infrastructure/
    sandbox-templates/
    provisioning/
```

Proposed Agent Foundry YAML, **not native Paseo configuration**:

```yaml
id: security-reviewer
name: Security Reviewer
version: 1
description: Independent security review of code and infrastructure.
agent:
  preferred: claude
  alternatives: [codex, opencode]
model:
  preferred: claude-sonnet
  selection: configurable
system_prompt: prompts/security-reviewer.md
skills: [security-review, docker-sbx, dependency-audit]
permissions:
  filesystem: read-only
  shell: approval-required
  network: restricted
  delegation: disabled
routing:
  when_to_use: [authentication changes, infrastructure changes, dependency updates]
execution:
  sandbox: inherit
  workspace: target-agent-workspace
output:
  format: markdown
  require_evidence: true
```

Implementer execution defaults:

```yaml
id: implementer
agent:
  preferred: codex
  alternatives: [claude, opencode]
system_prompt: prompts/implementer.md
skills: [coding-conventions, testing]
execution:
  sandbox: inherit
  workspace: worktree
  branch: task-specific
permissions:
  filesystem: workspace-write
  delegation: allowed
```

Untrusted experiment override:

```yaml
execution:
  sandbox: dedicated
  workspace: independent-clone
  persistent: false
permissions:
  network: restricted
  secrets: none
```

```mermaid
flowchart TD
  Registry[Persona registry / YAML] --> Resolver[Deterministic persona resolver]
  Prompts[Markdown prompts] --> Resolver
  Skills[Skill registry] --> Resolver
  Policies[Security policies] --> Resolver
  Resolver --> SDK[Paseo SDK / profiles / MCP]
  Resolver --> Infra[Agent Foundry SBX and workspace provisioning]
  SDK --> Session[Running agent session]
  Infra --> Session
  Session --> Harness[Selected harness and model]
```

The resolver should validate mandatory policies, select an authorized sandbox and workspace, resolve prompt and skill versions, and translate provider-specific options. Start with native profiles; build the resolver/plugin only when necessary.

## 9. Shared versus dedicated sandboxes

| Dimension | SBX per agent | SBX per project / trust domain |
|---|---|---|
| Infrastructure overhead | High | Lower |
| Memory and startup | More duplication | Less duplication |
| Daemons | Multiple | One per SBX |
| Communication | Cross-host | Local daemon |
| Repository | Multiple clones | Shared repository |
| Worktrees | Optional | Optional |
| Dependencies/tools | Repeated | Potentially shared |
| Credentials | Independently isolatable | Potentially shared |
| Skills | Per SBX | Shared baseline |
| File exchange | Explicit transfer | Direct |
| Parallel implementation | Yes | Yes, with worktrees |
| Security/network isolation | Stronger if configured | Shared trust boundary |
| Lifecycle/debugging | More complex | Simpler |
| Resource limits | Per SBX | Shared by default |
| Best fit | Different trust domains | Collaborative trusted project |

## 10. Three execution isolation levels

### Level 1 — shared checkout

```mermaid
flowchart TD
  subgraph SBX[One SBX]
    A[Architect] --> W[Shared checkout]
    I[Implementer] --> W
    R[Reviewer] --> W
  end
```

Best for planning, sequential implementation and review. Coordinate writers to avoid conflicting edits.

### Level 2 — separate worktrees

```mermaid
flowchart TD
  subgraph SBX[One SBX]
    A[Agent A] --> W1[Worktree A / branch A]
    B[Agent B] --> W2[Worktree B / branch B]
    W1 --> G[Shared Git metadata]
    W2 --> G
  end
```

Best for concurrent implementation, competing solutions and independent branches. Worktrees are not security boundaries. Shared Git metadata, ports, databases, caches and credentials can still conflict.

### Level 3 — separate sandboxes

```mermaid
flowchart LR
  C[Authorized coordinator] --> D1
  C --> D2
  subgraph S1[SBX A]
    D1[Daemon] --> A[Agent / independent clone]
  end
  subgraph S2[SBX B]
    D2[Daemon] --> B[Agent / independent clone]
  end
```

Best for untrusted code, sensitive credentials, destructive experiments, different network policies or trust domains. Cross-sandbox delegation must be explicitly authorized and technically restricted; the diagram is a proposed topology, not proof of Paseo permission enforcement.

## 11. Workspace layout and communication

```text
/workspace/
  project/                 # main checkout, .git, src, AGENTS.md
  worktrees/
    feature-auth/
    feature-dashboard/
    experiment-cache/
  .agent-foundry/
    personas/
    skills/
    prompts/
    tasks/
    artifacts/
```

Paseo manages sessions and working directories; Agent Foundry decides whether to reuse a checkout or provision a worktree. Verify native worktree behavior before delegating its lifecycle to Paseo.

```mermaid
flowchart TD
  subgraph SBX[Project SBX]
    C[Coordinator] --> M[Local Paseo MCP / daemon]
    M --> A[Architect]
    M --> I[Implementer]
    M --> R[Reviewer]
    A --> F[Shared files and task artifacts]
    I --> F
    R --> F
    F --> G[Git integration]
  end
```

| Channel | Purpose |
|---|---|
| Paseo MCP | Discover, create, send messages, subscribe, inspect status |
| Shared filesystem | Plans, specifications, reports and code |
| Git | Versioned changes and integration |
| Optional task registry | Dependencies, ownership and workflow state |
| Local services | Tests, previews and application integration |

Previously discussed tools include `list_profiles`, `list_agents`, `create_agent`, `send_agent_prompt`, `get_agent_status`, `get_agent_activity` and `subscribe_agent`. Confirm names and schemas in the installed version. Connected Hosts are useful across projects/trust domains, but unnecessary for ordinary same-daemon collaboration.

### Example workflow: OAuth authentication

1. Architect inspects main checkout and writes a plan.
2. Coordinator delegates backend and frontend work.
3. Codex implements backend in its task worktree.
4. Claude Code implements frontend in another worktree.
5. Coordinator integrates changes; QA tests combined implementation.
6. Security reviewer inspects the target checkout and reports findings.
7. Coordinator assigns fixes and presents changes for human approval.

All six roles can run in one SBX. Sessions can be created on demand or retained for continuity.

## 12. Security model

| Boundary | What it separates |
|---|---|
| Session | Conversation and configuration |
| Persona | Behavioral specialization |
| Worktree | Checked-out files and branch state |
| Separate agent home | Configuration and skill discovery, not necessarily access |
| OS permissions | Files/processes when properly enforced |
| Docker SBX | Infrastructure execution boundary, subject to configuration |

| Requirement | Enforcement |
|---|---|
| No file modification | Read-only filesystem or enforced sandbox policy |
| No secret access | Credential isolation |
| No agent delegation | Enforced MCP permissions and network restrictions |
| No internet | Network policy |
| Approval required | Enforced tool approval policy |
| Coding conventions | Prompts and skills |
| Role specialization | Persona |

Agents sharing an OS user may access one another's files, credentials, processes and configurations. A reviewer prompt is not a read-only mount. A worktree is not a sandbox. Provider tool policies may not constrain arbitrary shell commands. Avoid granting Docker host access or broad control-plane credentials to worker agents.

Earlier documentation discussion noted unattended delegation may auto-approve shell commands when auto-accept is omitted. Explicitly set `settings.features.auto_accept` to `false` for restricted agents where supported, and test actual behavior; do not treat this setting as sufficient security enforcement.

## 13. Domain model

```mermaid
erDiagram
  PROJECT ||--o{ SANDBOX : contains
  SANDBOX ||--|| DAEMON : hosts
  DAEMON ||--o{ SESSION : manages
  PERSONA ||--o{ SESSION : specializes
  WORKSPACE ||--o{ SESSION : used_by
  HARNESS ||--o{ SESSION : executes
  MODEL ||--o{ SESSION : powers
  REPOSITORY ||--o{ WORKSPACE : provides
  PERSONA }o--o{ SKILL : references
  PERSONA }o--o{ POLICY : requests
```

This is a conceptual Agent Foundry model, not Paseo's database schema. Workspace references must resolve inside the session's authorized sandbox. Requested policy must be checked against enforceable policy.

## 13.1 Agent Foundry ontology

The ontology defines the concepts and relationships independently of any orchestration product. It is a proposed conceptual vocabulary, not a claim about an existing database or an implemented API. Multiple sessions are part of the pre-Paseo baseline; profiles, structured delegation and graphical management are adapter capabilities.

| Concept | Meaning | Identity / lifecycle |
|---|---|---|
| Project | Logical body of work | Independent of execution infrastructure |
| Trust domain | Set of workloads permitted to share resources and credentials | Defined by security policy |
| Sandbox (SBX) | Provisioned execution environment | Created and destroyed by infrastructure management |
| Repository | Versioned source and history | Independent of checkouts |
| Workspace | Authorized working directory for a session | May be shared or dedicated |
| Worktree | Git checkout associated with a repository and branch or detached commit | Optional workspace implementation |
| Persona | Reusable specialization, responsibilities and behavioral defaults | Versioned independently of sessions |
| Prompt | Instruction artifact, including persona instructions or task input | Versioned or session-specific |
| Skill | Reusable procedure or knowledge artifact | Installed or exposed through harness-specific discovery |
| Harness | Agent runtime such as Codex, Claude Code or OpenCode | Selected at launch |
| Model | Inference model selected through a compatible harness/provider | Independent selection subject to compatibility |
| Provider | Service or local runtime supplying inference and authentication | Separate from harness |
| Agent session | Concrete conversational execution instance | Stable logical identity, potentially resumable |
| Runtime process | Actual running harness process or provider session | May stop or restart without ending logical session |
| Task | Assignment with objective, state and acceptance criteria | May span multiple sessions |
| Workflow | Related tasks and dependencies | May involve multiple sandboxes |
| Coordinator | A role performed by an agent session or deterministic service | Not a mandatory separate sandbox |
| Policy | Requested and enforced permissions and constraints | Evaluated at launch and execution |
| Credential | Authentication material scoped to authorized workloads | Never part of persona instructions |
| Artifact | Produced plan, report, patch or other output | Can outlive its producing session |
| Orchestration adapter | Replaceable management interface | Paseo, direct CLI or another implementation |
| Daemon | Running management service | One per SBX by default when using Paseo; optional in core ontology |
| Profile | Adapter-specific launch preset | Derived from persona and launch configuration, not the persona itself |

### Ontology relationships

```mermaid
flowchart TD
  Project -->|organizes| Task
  Project -->|uses| Repo[Repository]
  Project -->|uses| SBX[Sandbox]
  Trust[Trust domain] -->|governs| SBX
  Repo -->|provides| Workspace
  WT[Git worktree] -->|implements| Workspace
  SBX -->|hosts| Workspace
  SBX -->|hosts execution of| Session[Agent session]
  Session -->|uses| Workspace
  Persona -->|specializes| Session
  Persona -->|references| Prompt
  Persona -->|requests| Skill
  Session -->|executes via| Harness
  Harness -->|supports| Model
  Provider -->|serves| Model
  Session -->|has runtime| Process[Runtime process]
  Task -->|assigned to| Session
  Workflow -->|groups| Task
  Session -->|produces| Artifact
  Policy -->|constrains| SBX
  Policy -->|constrains| Session
  Adapter[Orchestration adapter] -.->|manages| Session
  Adapter -.->|may use| Daemon
  Persona -.->|translated into| Profile
  Profile -.->|launch preset| Adapter
```

### Relationship and lifecycle rules

- A sandbox can host zero or many sessions; a session executes in one sandbox at a time. Migration or resume elsewhere is an explicit capability, not assumed.
- A workspace may serve multiple sessions. A worktree is optional; its branch separation does not enforce access control.
- A persona may specialize many sessions. A session records the resolved persona version and overrides at creation; later edits do not silently rewrite history.
- Each session has a selected harness and, where supported, a resolved model/provider configuration. Compatibility and authentication must be validated.
- A task can be assigned to several sessions and a session can handle several tasks over time. Delegation links tasks and sessions rather than implying sandbox creation.
- A logical session and a running process are distinct. Persistence, resume and reattachment depend on the harness and adapter.
- Requested policy is distinct from effective policy. Deny or reject a launch when required restrictions cannot be enforced.
- Adapter identifiers and profile names are mappings, not canonical Agent Foundry identities. Removing Paseo must not require deleting infrastructure, repositories or persona definitions; live-session portability is not guaranteed.

### Ownership and adapter boundary

```mermaid
flowchart TB
  subgraph AF[Agent Foundry — canonical concepts]
    Registry[Persona / prompt / skill registry]
    Inventory[Sandbox / workspace inventory]
    Sessions[Logical sessions / tasks / policies]
  end
  AF --> Interface[Replaceable orchestration interface]
  Interface --> Paseo[Paseo adapter]
  Interface --> CLI[Direct CLI / SSH / tmux adapter]
  Paseo --> Daemon[Paseo daemon]
  Daemon --> Runtime[Native agent harness sessions]
  CLI --> Runtime
  Inventory --> SBX[Manually provisioned Docker SBX]
  SBX --> Runtime
```

| Capability | Before Paseo | With Paseo |
|---|---|---|
| Multiple sessions per SBX | Existing execution concept | Structured management |
| Harness and model selection | Native CLI configuration | Unified provider interface |
| Persistence | Native session state / terminal persistence | Daemon-managed sessions, subject to provider support |
| Worktrees | Git or provisioning scripts | Workspace integration where supported |
| Personas and skills | Native instructions and skill discovery | Profiles and orchestration skills |
| Delegation and messaging | Manual or custom mechanisms | MCP and orchestration interfaces |
| Remote access | SSH / terminal | Graphical clients |
| Infrastructure lifecycle | Agent Foundry | Unchanged |

The ontology is deliberately implementation-neutral. The direct CLI adapter is a conceptual fallback, not a claim that a complete adapter already exists. The exact mapping of native session IDs, profile fields, skill configuration and effective permissions requires validation against the chosen Paseo version.

## 14. Proof of concept and open questions

- [ ] Manually provision one Docker SBX and one Paseo daemon; connect laptop and Android privately.
- [ ] Create multiple sessions with different profiles, harnesses and models in the same SBX.
- [ ] Confirm subscription authentication and organization policy compatibility.
- [ ] Inspect exact provider adapter prompt injection, precedence, resume behavior and profile overrides.
- [ ] Test profile discovery, delegation, messaging and completion subscriptions locally.
- [ ] Verify explicit auto-accept settings and actual approval behavior.
- [ ] Test shared checkout collaboration and parallel Git worktrees, including integration and cleanup.
- [ ] Verify persona-specific skill discovery and isolation; test separate homes if needed.
- [ ] Test reviewer restrictions, secrets, process access and cross-worktree access.
- [ ] Test separate SBX for untrusted work and authorized cross-host delegation.
- [ ] Inspect outbound traffic and daemon/plugin privileges.
- [ ] Validate SDK and hook signatures against the pinned Paseo version.
- [ ] Confirm removing Paseo leaves project files, persona definitions and infrastructure intact.

## 15. Final verdict

Paseo remains the preferred orchestrator. Native profiles make it possible to start with reusable personas without immediately building a custom registry integration. The retained and formalized architecture is **one SBX per project or trust boundary, one daemon per SBX, many agent sessions, optional worktrees**. Separate sandboxes are an escalation for genuine isolation needs, not a default per persona.

Agent Foundry should own where agents run, how they operate, which model they use, who they are, what skills they have and what they are allowed to do. Paseo connects these dimensions as a replaceable execution and presentation layer.

**The sandbox is the boundary of trust. The worktree is the boundary of concurrent development. The session is the boundary of conversation. The persona is the boundary of specialization.**

## References and limitations

References carried forward from the discussion; links and exact APIs should be checked against the pinned release:

- [Paseo repository](https://github.com/getpaseo/paseo)
- [Agent profiles](https://paseo.sh/docs/agent-profiles)
- [Data model](https://github.com/getpaseo/paseo/blob/main/docs/data-model.md)
- [SDK providers](https://github.com/getpaseo/paseo/blob/main/public-docs/sdk/providers.md)
- [Paseo orchestration skill](https://github.com/getpaseo/paseo/blob/main/skills/paseo/SKILL.md)
- [Orchestration](https://paseo.sh/docs/orchestration)
- [Connected Hosts](https://paseo.sh/docs/server/connected-hosts)
- [MCP](https://paseo.sh/docs/mcp)

Companion: `agent-foundry.orchestrator-comparison.md` (or its expanded v2). This document corrects the earlier per-agent sandbox recommendation without implying that multiple sessions originated with Paseo. It does not change the overall comparison verdict. All Mermaid diagrams are editable architecture proposals and have not been render-tested. Code and configuration examples are illustrative, not executed. No fresh source audit was performed for this consolidation.
