# Agent Foundry — Modularized Architecture and OpenShell Alternative

**Status:** Proposed target architecture / architectural decision record  
**Date:** 2026-12-30  
**Baseline:** Working Paseo + Docker SBX deployment  
**Scope:** Platform ownership, modular execution, governance, replaceable orchestration and execution backends.

> **Agent Foundry could be a vendor-independent management and governance platform for agent execution environments.**

## 1. Executive decision

Retain Paseo and Docker SBX as the working baseline. Build Agent Foundry around its own domain model and lifecycle contracts, not around either product. Separate host provisioning, sandbox provisioning, software acquisition, harness installation, session orchestration and task governance. Evaluate NVIDIA OpenShell as an alternative execution backend, without requiring a migration of existing SBX workloads.

The differentiating value of Agent Foundry is reproducible, governed execution across heterogeneous environments: portable personas, approved software, explicit trust boundaries, canonical task and session identity, and a unified management surface. Reimplementing every coding-agent protocol or mobile client is not the initial goal.

**Acceptance test:** Removing Paseo must not remove Agent Foundry's infrastructure, installed harnesses, personas, policies, task records or platform identity. Replacing SBX must not require replacing the task model or orchestration interface. Neither test implies transparent migration of a live process or native conversation.

## 2. Context and architectural principles

Multiple agent sessions already existed as a design concept before Paseo. Paseo adds structured session management, interaction and delegation; it does not introduce the underlying execution abstraction. The default remains one sandbox per project or trust boundary, with multiple sessions and optional worktrees. Separate sandboxes are appropriate for different security requirements.

- Own the domain and policy; delegate implementation through explicit adapters.
- Keep privileged provisioning credentials outside agent workloads and orchestration daemons.
- Install and authenticate harnesses independently of the session engine.
- Distribute reviewed software through immutable, approved artifacts; no uncontrolled runtime installation or updates.
- Distinguish requested policy from effective enforcement. Fail closed when mandatory guarantees cannot be established.
- Keep task completion separate from session completion.
- Prefer existing implementations over custom protocol engines until concrete limitations justify replacement.
- Preserve native harness capabilities through explicit extensions rather than forcing every provider into a lowest-common-denominator API.

## 3. Target modular architecture

```mermaid
flowchart TB
    U[Agent Foundry dashboard / API] --> CP[Agent Foundry control plane]
    CP --> T[Task and persona management]
    CP --> I[Infrastructure management]
    CP --> S[Software supply chain]
    CP --> H[Harness management]
    CP --> R[Session registry and audit]
    CP --> P[Policy and capability resolver]
    I --> HP[Host provisioning adapters]
    I --> EB[Execution backend adapters]
    S --> AR[Approved artifact registry]
    H --> AR
    P --> EB
    T --> OA[Session orchestration adapters]
    R --> OA
    OA --> PA[Paseo]
    OA --> CLI[Direct CLI fallback]
    OA --> ACP[Future ACP client]
    EB --> SBX[Docker SBX]
    EB --> OS[OpenShell candidate]
    AR --> SBX
    AR --> OS
    HP --> SBX
    HP --> OS
    PA --> W[Authorized agent workloads]
    CLI --> W
    ACP --> W
    SBX --> W
    OS --> W
```

Arrows indicate logical dependencies or control flows, not unrestricted network access. Backend-specific launch and connectivity mechanisms are hidden behind adapters.

| Layer | Canonical owner | Implementation / responsibility | Must not own |
|---|---|---|---|
| Platform control plane | Agent Foundry | Inventory, identity, desired state, audit | Native agent protocol internals |
| Host provisioning | Agent Foundry | VM/host creation, network and host lifecycle | Agent conversations |
| Execution provisioning | Agent Foundry | SBX or OpenShell adapter; sandbox lifecycle | Task semantics |
| Software supply chain | Agent Foundry | Approved kits, images, lockfiles, signatures, SBOMs | Runtime conversation state |
| Harness management | Agent Foundry | Install, pin, configure and authenticate Codex, Claude Code, OpenCode | Task routing |
| Workspace management | Agent Foundry | Repository, checkout, worktree and artifact lifecycle | Security isolation by worktree alone |
| Persona and skill management | Agent Foundry | Versioned prompts, skills, requested capabilities | Enforcement by prompt alone |
| Runtime security | Infrastructure / trusted enforcement | Network, filesystem, credential and process controls | Trust decisions delegated to agent text |
| Task orchestration | Agent Foundry | Assignment, dependencies, retries, validation | Native protocol details |
| Session orchestration | Replaceable adapter | Launch, stream, interrupt, approve, resume, local delegation | Host provisioning authority |
| Interaction | Paseo / Agent Foundry UI | Mobile, desktop, dashboard and operator workflows | Canonical platform identity |

These are logical modules, not a requirement for separate microservices. Start with a modular monolith and explicit interfaces; split processes where trust boundaries or operational needs justify it.

## 4. Control plane versus workload plane

```mermaid
flowchart LR
    subgraph Trusted[Trusted management plane]
      AF[Agent Foundry]
      PR[Provisioner]
      REG[Artifact registry]
      POL[Policy and credential authority]
      AF --> PR
      AF --> POL
    end
    subgraph Project[Project execution trust domain]
      D[Paseo daemon]
      A[Agent sessions]
      W[Repository / worktrees]
      D --> A
      A --> W
    end
    PR -->|Provision and revoke| Project
    REG -->|Approved artifacts| Project
    POL -->|Scoped grants / enforced rules| Project
    AF -->|Authorized session operations| D
    D -->|Session events| AF
```

A compromised Paseo daemon must not acquire host Docker sockets, provisioning SSH keys, artifact signing keys, global cloud credentials or unrestricted cross-project access. It can still compromise accessible project data and credentials. Enforce the boundary outside the workload; a diagram or application-level tool toggle is not a security control.

## 5. Replaceable session orchestration

Use Paseo for its existing structured session engine, provider integrations, streaming, approvals, remote clients and delegation. Keep harness installation and authentication separate. Treat Paseo profiles as derived launch presets, not the canonical persona registry.

| Strategy | Decision | Rationale |
|---|---|---|
| Adopt Paseo as entire platform | Avoid | Overlapping lifecycle ownership and excessive coupling |
| Thin Agent Foundry adapter around Paseo | Adopt | Reuse expensive protocol and UI functionality while retaining platform control |
| Direct CLI / tmux | Maintain as fallback | Native behavior and independent execution path; reduced structured capabilities |
| Own ACP client | Research | Potentially reduces provider-specific integration effort |
| Full custom session engine | Defer | High ongoing cost for protocol compatibility, recovery, approvals and remote UI |

### Proposed adapter contract

```typescript
interface SessionOrchestrator {
  capabilities(): Promise<Capabilities>;
  createSession(request: SessionRequest): Promise<SessionBinding>;
  sendPrompt(binding: SessionBinding, prompt: string): Promise<void>;
  getSession(binding: SessionBinding): Promise<SessionState>;
  subscribe(binding: SessionBinding, cursor?: string): AsyncIterable<SessionEvent>;
  respondToApproval(binding: SessionBinding, response: ApprovalResponse): Promise<void>;
  interrupt(binding: SessionBinding): Promise<void>;
  closeSession(binding: SessionBinding): Promise<void>;
}
```

Illustrative contract, not Paseo SDK types. Define idempotency, timeout semantics, event ordering, reconnect behavior and capability negotiation before production use. Unsupported operations must be explicit. A fallback adapter need not support every feature.

Maintain three distinct identities: Agent Foundry logical session ID, orchestrator session ID and native harness conversation reference. Record the environment, harness version, persona revision and adapter version alongside them. Native session resume is provider-specific; live process migration is not assumed.

## 6. Execution backend abstraction

The execution backend is orthogonal to the orchestration adapter. Docker SBX and OpenShell are alternative implementations of environment provisioning and runtime security; Paseo is a candidate session engine for either.

```typescript
interface ExecutionBackend {
  capabilities(): Promise<BackendCapabilities>;
  provision(spec: EnvironmentSpec, requestId: string): Promise<EnvironmentRef>;
  inspect(ref: EnvironmentRef): Promise<EnvironmentState>;
  verifyPolicy(ref: EnvironmentRef, requirements: RuntimeRequirements): Promise<EnforcementEvidence>;
  start(ref: EnvironmentRef): Promise<void>;
  stop(ref: EnvironmentRef): Promise<void>;
  destroy(ref: EnvironmentRef): Promise<void>;
}
```

The environment specification references approved artifacts, workspace requirements, resource limits, trust domain, required network/filesystem restrictions and credential bindings. Do not expose a generic privileged shell API to session orchestrators. Connectivity and process launch should use narrowly authorized mechanisms.

## 7. Proposal: swap Docker SBX for OpenShell

### Recommended topology: parallel backends, same platform

```mermaid
flowchart TB
    AF[Agent Foundry control plane] --> RES[Backend selection and policy resolver]
    AF --> ORCH[Session orchestration adapter]
    RES --> SBXA[Docker SBX adapter]
    RES --> OSA[OpenShell adapter]
    subgraph Current[Current default: Docker SBX]
      SBXA --> SBX[Project sandbox]
      KIT[Approved SBX kits] --> SBX
      SBX --> P1[Paseo daemon]
      P1 --> A1[Codex / Claude Code / OpenCode sessions]
    end
    subgraph Alternative[Candidate: OpenShell]
      OSA --> GW[OpenShell gateway / supervisor]
      IMG[Approved sandbox image] --> ENV[Governed execution environment]
      GW --> ENV
      ENV --> P2[Paseo daemon if compatible]
      P2 --> A2[Codex / Claude Code / OpenCode sessions]
    end
    ORCH --> P1
    ORCH -. validated integration .-> P2
```

This is the proposed swap: change the execution backend and its packaging/policy translation, not the platform or session orchestration contract. The OpenShell-side Paseo deployment is a hypothesis requiring validation. Direct CLI execution is the initial fallback if Paseo cannot run or connect under OpenShell policy.

### What changes and what stays

| Concern | Docker SBX baseline | OpenShell candidate |
|---|---|---|
| Provisioning | SBX CLI/API adapter | OpenShell gateway adapter |
| Runtime packaging | Approved SBX kits | Approved sandbox image / runtime artifacts |
| Isolation | SBX project trust boundary | OpenShell runtime and selected compute driver |
| Runtime policy | SBX and external infrastructure controls | OpenShell policy translation and supervisor enforcement |
| Credential handling | Scoped existing harness authentication | Provider mediation where compatible; otherwise approved scoped auth |
| Remote access | Existing private Paseo connectivity | Validated private forwarding/connectivity under policy |
| Agent harness | Independently installed | Same approved harness where compatible |
| Session engine | Paseo | Paseo if validated, direct CLI fallback |
| Personas, tasks, identities | Agent Foundry | Unchanged |
| Audit | Platform + SBX events | Platform + OpenShell policy/runtime events |

OpenShell's documented design emphasizes filesystem/network restrictions, supervised execution and provider credential mediation. Exact guarantees depend on the release, driver, policy and configuration. Do not infer stronger host isolation from finer-grained policy controls. Verify any claimed policy prover or HTTP method/path controls in the chosen version.

### Alternative integration patterns

| Pattern | Decision |
|---|---|
| Replace all SBX workloads immediately | Reject for now; unnecessary disruption |
| Independent OpenShell backend alongside SBX | Preferred; incremental evaluation and rollback |
| Nest OpenShell inside SBX | Experimental; may require privileges or nested runtime support that undermine isolation |
| Implement an SBX compute driver for OpenShell | Research only; Docker Engine support does not establish native Docker SBX support |

```mermaid
flowchart TD
    AF[Agent Foundry] --> OS[OpenShell security control plane]
    OS -. hypothetical integration .-> DR[Custom SBX compute driver]
    DR -.-> SBX[Docker SBX infrastructure boundary]
    SBX --> A[Agent workloads / optional Paseo]
```

The custom driver is not an available or validated integration in this proposal. It would require explicit lifecycle, supervisor trust, networking and policy enforcement tests. Do not expose the host Docker socket merely to make nesting work.

### Backend selection by assignment

| Assignment | Initial selection |
|---|---|
| Interactive project development | Docker SBX |
| Multiple collaborating personas in one project | Docker SBX |
| Parallel implementation worktrees | Docker SBX |
| Restricted read-only review | OpenShell candidate |
| Untrusted repository analysis | Dedicated environment; compare both backends |
| Unattended automation with scoped API access | OpenShell candidate |
| Subscription-authenticated Codex | Existing SBX until compatibility is demonstrated |

```yaml
# Proposed Agent Foundry configuration, not native product syntax
id: security-review
persona: security-reviewer@1
harness: codex
orchestration: paseo
execution:
  backend: openshell
  isolation: dedicated
  workspace: readonly
  artifact: approved-security-review-image
requirements:
  filesystem: {repository: read-only, output: read-write}
  network: {default: deny, allow: [model-provider]}
  credentials: mediated
  policy_expansion: human-approval
  audit: required
```

If the selected backend cannot enforce a mandatory requirement, reject the assignment rather than silently relaxing it. In particular, subscription-based Codex OAuth must not be assumed compatible with API-key mediation.

## 8. Migration and rollback procedure

```mermaid
flowchart TD
    A[Existing SBX remains running] --> B[Provision disposable OpenShell environment]
    B --> C[Install approved harness and test direct execution]
    C --> D{Auth and policy tests pass?}
    D -->|No| X[Keep SBX; record blocker]
    D -->|Yes| E[Install approved Paseo artifact]
    E --> F{Connectivity and session tests pass?}
    F -->|No| X
    F -->|Yes| G[Run representative non-sensitive assignment]
    G --> H{Acceptance criteria met?}
    H -->|No| X
    H -->|Yes| I[Opt-in OpenShell backend for selected tasks]
    I --> J[Monitor and retain SBX rollback path]
```

1. Inventory the existing environment: repository revision, worktree state, approved harness and Paseo versions, persona revision, policies and native session references.
2. Provision a separate OpenShell environment using approved images and disposable credentials. Do not mutate the existing SBX.
3. Transfer only authorized repository snapshots or commits and required artifacts; do not copy broad credential stores or entire home directories.
4. Test native harness authentication, model access, denied filesystem writes and denied outbound connections before introducing Paseo.
5. Test Paseo daemon startup, private client connectivity, streaming, approvals, interruption, restart and session recovery.
6. Run a representative task and validate results against the SBX baseline. Test negative policy cases, including cross-project access and unauthorized delegation.
7. Promote only after approval. Drain old sessions at a task boundary; create a new binding in the new environment. Resume native conversation only if supported and safe.
8. Roll back by routing new tasks to SBX and restoring authorized workspace state from commits/artifacts. Do not promise live session migration. Revoke candidate credentials and destroy failed environments.

## 9. Task orchestration versus session orchestration

```mermaid
sequenceDiagram
    participant T as Agent Foundry task manager
    participant P as Policy resolver
    participant E as Execution backend
    participant O as Session orchestrator
    participant A as Agent
    T->>P: Resolve persona and mandatory requirements
    P->>E: Provision approved environment
    E-->>P: Environment and enforcement evidence
    P-->>T: Authorized execution grant
    T->>O: Create session with scoped grant
    O->>A: Launch native harness and prompt
    A-->>O: Events and results
    O-->>T: Session status and artifact references
    T->>T: Validate task outcome independently
```

Local delegation through Paseo is useful, but it must stay within authorized scope. Cross-trust-domain delegation requires a new platform authorization. An agent must not be able to select a weaker backend or broaden credentials merely by changing a prompt or profile.

## 10. Ontology refinement

Extend the existing persona, supply-chain and runtime ontology rather than replacing it. The following concepts are canonical or refinements of existing concepts; product-specific identifiers are external bindings.

| Concept | Meaning |
|---|---|
| InfrastructureProvider | Host provisioning implementation |
| ExecutionBackend | Provisioning and runtime implementation with declared capabilities |
| ExecutionEnvironment | Concrete provisioned workload environment |
| BackendCapabilities | Supported lifecycle and enforceable security features |
| HarnessInstallation | Actual executable, version and approved artifact in an environment |
| OrchestrationAdapter | Session engine integration contract |
| OrchestratorInstance | Running daemon or equivalent session engine |
| AdapterCapabilities | Supported session operations and protocol features |
| AgentSession | Canonical logical session independent of external IDs |
| SessionBinding | Mapping to an orchestrator instance and external session |
| NativeSessionReference | Provider-specific conversation identity and resume metadata |
| Task / TaskExecution | Assignment and particular execution attempt |
| DelegationPolicy | Authorized scope for creating and contacting subagents |
| RuntimePolicy / PolicyRevision | Versioned desired runtime constraints |
| PolicyEnforcement | Observed effective enforcement and evidence |
| CredentialBinding | Scoped association between environment and credential authority |
| TrustDomain | Boundary of shared trust and permitted access |
| Artifact / Kit / ApprovalRecord | Existing supply-chain identity, composition and approval concepts |

```mermaid
erDiagram
    EXECUTION_BACKEND ||--o{ EXECUTION_ENVIRONMENT : provisions
    TRUST_DOMAIN ||--o{ EXECUTION_ENVIRONMENT : contains
    EXECUTION_ENVIRONMENT ||--o{ HARNESS_INSTALLATION : contains
    EXECUTION_ENVIRONMENT ||--o{ ORCHESTRATOR_INSTANCE : hosts
    ORCHESTRATION_ADAPTER ||--o{ ORCHESTRATOR_INSTANCE : manages
    TASK ||--o{ TASK_EXECUTION : attempts
    TASK_EXECUTION ||--o{ AGENT_SESSION : uses
    PERSONA_REVISION ||--o{ AGENT_SESSION : specializes
    AGENT_SESSION ||--o{ SESSION_BINDING : maps_to
    ORCHESTRATOR_INSTANCE ||--o{ SESSION_BINDING : serves
    AGENT_SESSION ||--o{ NATIVE_SESSION_REFERENCE : references
    HARNESS_INSTALLATION ||--o{ NATIVE_SESSION_REFERENCE : supports
    RUNTIME_POLICY_REVISION ||--o{ POLICY_ENFORCEMENT : evaluated_as
    EXECUTION_ENVIRONMENT ||--o{ POLICY_ENFORCEMENT : enforces
    EXECUTION_ENVIRONMENT ||--o{ CREDENTIAL_BINDING : receives
    ARTIFACT ||--o{ HARNESS_INSTALLATION : supplies
```

Cardinalities are a proposed first model. A logical session may have historical bindings, but simultaneous active bindings should be prohibited unless explicitly supported. Persist policy revisions and evidence with task attempts. Do not store raw secrets in the canonical registry.

## 11. Supply-chain and operational governance

The earlier signed SBX kit approach remains valid. Generalize it to approved artifacts: SBX kits, OCI images, harness binaries, Node dependencies, OpenShell gateway/supervisor binaries and adapter packages.

```mermaid
flowchart LR
    UP[Upstream releases] --> B[Isolated build / acquisition]
    B --> V[Lock, scan, SBOM, provenance review]
    V --> G{Approval gate}
    G -->|Approved| R[Immutable artifact registry]
    G -->|Rejected| Q[Quarantine]
    R --> K[SBX kit deployment]
    R --> O[OpenShell image deployment]
```

Pin by digest where supported; verify signatures against trusted identities; retain previous approved artifacts; disable uncontrolled updates; review dependency and lifecycle script changes. A signature proves identity/integrity under its trust model, not benign behavior. OpenShell adds security-critical components that themselves require review. Keep build/signing credentials separate from workload credentials.

## 12. Research pointers and prioritized backlog

Priorities below are proposed, not commitments. P0 protects the working baseline; P1 validates modularity; P2 explores alternatives.

| Priority | Research / implementation item | Deliverable / acceptance criterion |
|---|---|---|
| P0 | Inventory current Paseo + SBX setup | Versioned manifest of kits, harnesses, daemon config, network and credentials |
| P0 | Define ownership and trust boundaries | Provisioner secrets inaccessible to workload; explicit API authorization |
| P0 | Approve immutable Paseo/harness artifacts | Lockfiles, digests, SBOM, review evidence and rollback artifact |
| P0 | Canonical task/session registry | Logical IDs independent of Paseo; native references retained |
| P1 | Thin Paseo SDK adapter | Create, prompt, stream, approve, interrupt and recover tested |
| P1 | Direct CLI fallback | Run a representative task with Paseo absent; document feature gaps |
| P1 | Execution backend interface | SBX adapter implements lifecycle and capability discovery |
| P1 | Policy resolver and enforcement evidence | Mandatory unsupported requirements rejected; negative tests recorded |
| P1 | OpenShell architecture and release review | Verify actual drivers, supervisor boundaries, policy features and supply-chain evidence |
| P1 | OpenShell direct harness PoC | Disposable environment, auth compatibility, filesystem and egress tests |
| P1 | Paseo on OpenShell PoC | Private connectivity, session lifecycle, approvals and recovery verified |
| P1 | Credential mediation research | Test API credentials and subscription OAuth separately; document unsupported cases |
| P2 | Look into ACP (Agent Client Protocol) | Minimal client prototype; compare native adapters, permissions, streaming, resume and capability negotiation |
| P2 | Cross-backend delegation | Authorized task handoff without global credentials or shared trust assumptions |
| P2 | Unified dashboard | Inventory, task state, session state, policy evidence and artifact versions |
| P2 | OpenShell SBX compute driver feasibility | Determine whether supervisor/network boundaries can be implemented without unsafe privileges |
| P2 | Orchestrator alternatives | Compare Herdr, T3 Code, Orca and OpenChamber against actual adapter requirements |
| P2 | Session portability and recovery | Test native resume and event reconciliation; document nonportable state |
| P2 | Hardened fork criteria | Define patch maintenance, upstream contribution and replacement thresholds |

### ACP research questions

ACP is a protocol, not a complete orchestration platform. Investigate which harnesses support it natively or via bridges; whether approvals, cancellation, model selection, session loading and custom capabilities are equivalent to native integrations; how transport authentication and remote connectivity are handled; and how protocol versioning affects compatibility. Build a minimal client before considering a replacement for Paseo. Do not assume ACP provides infrastructure provisioning, persistence, task governance or a mobile UI.

### Research references

These are starting points from the prior discussion, not a newly verified source audit:

- Paseo repository and SDK/provider documentation: https://github.com/getpaseo/paseo and https://paseo.sh/docs/orchestration
- Paseo profiles: https://paseo.sh/docs/agent-profiles
- Agent Client Protocol specification: https://agentclientprotocol.com/
- NVIDIA OpenShell repository: https://github.com/ai-openshell/openshell
- OpenShell documentation: https://docs.nvidia.com/openshell/
- Docker documentation (Sandbox kits, lifecycle and security): https://docs.docker.com/
- Herdr: https://github.com/herdrdev/herdr
- T3 Code: https://github.com/pingdotgg/t3code
- Orca: https://github.com/stablyai/orca
- OpenChamber: https://github.com/openchamber/openchamber
- Supply-chain tooling: https://docs.npmjs.com/cli/ ; https://github.com/sigstore/cosign ; https://github.com/anchore/syft ; https://github.com/google/osv-scanner

## 13. Delivery roadmap and replacement criteria

**Phase 1:** Keep the working environment. Establish approved artifacts, separate provisioning and harness installation, and document trust boundaries.

**Phase 2:** Implement the canonical registry, task model, policy resolver and thin Paseo adapter. Start with a modular monolith rather than a distributed control plane.

**Phase 3:** Implement SBX backend contract and direct CLI fallback. Validate restart, upgrade, rollback and operation without Paseo.

**Phase 4:** Evaluate OpenShell in parallel. Promote only for workloads whose requirements it demonstrably satisfies. Explore ACP and cross-backend delegation selectively.

Replace or restrict Paseo when concrete evidence warrants it: unresolved security issues, unacceptable telemetry, loss of self-hosting, mandatory infrastructure ownership, unreliable session recovery, unsuitable SDK, maintenance abandonment or a simpler validated alternative. Prefer upstream contributions or minimal patches over a full fork. Do not build a replacement solely to achieve theoretical independence.

## 14. Decisions and verification limitations

- Adopt modular ownership and replaceable adapters as the target architecture.
- Keep Paseo + Docker SBX as the current default; OpenShell is an optional candidate, not an approved replacement.
- Treat governance as a platform responsibility and enforcement as a trusted runtime responsibility.
- Preserve task/session identity and approved artifact records across backend changes; no promise of live migration.
- The diagrams, TypeScript interfaces, YAML and ontology are conceptual proposals, not tested implementations or native product schemas.
- No new source-code audit, release verification, runtime benchmark or OpenShell/Paseo integration test was performed for this document. Current product capabilities and links should be checked against the selected versions. Mermaid diagrams have not been independently render-tested.
- The proposed backlog priorities and modular-monolith starting point are architectural recommendations, not user-approved commitments.

### Companion documents

- `agent-foundry.orchestrator-comparison.v2.md`
- `agent-foundry.paseo-personas.v2.md`
- `agent-foundry.paseo-supply-chain.md`

This document consolidates the modular target architecture and OpenShell alternative; it does not overwrite the earlier companion documents.
