# Agent Foundry — Orchestrator Comparison

**Decision record | 2026-12-28 | Status: provisional, pending proof of concept**

## Executive verdict

Choose **Paseo** as the initial management layer for Agent Foundry. Keep Herdr as a terminal-first fallback, Orca as a full IDE alternative, T3 Code as a structured delegation alternative, and OpenChamber as an OpenCode-centric alternative. The objective is a replaceable, self-hosted control plane for independently provisioned Docker Sandboxes (SBX), not a new coding agent or infrastructure provisioner.

This document consolidates the conversation's findings and recommendations. Feature claims reflect the earlier discussion and linked project documentation, not a fresh audit or hands-on verification. Unknowns are deliberately retained. Licenses, commands, telemetry defaults and rapidly evolving features must be checked against the exact release deployed.

## 1. Requirements and design principles

- Own sandbox creation, images, mounts, secrets, resource limits, network policy and destruction.
- Access the same environments from Android and laptop; support headless Linux VMs as well as laptop-hosted SBX.
- Preserve official Codex and Claude Code harnesses while allowing OpenCode, Pi and future agents.
- Choose models independently where the selected harness permits; support commercial subscriptions, custom endpoints and local models.
- Prefer open source, self-hosting, private direct networking, minimal telemetry and no mandatory hosted relay.
- Expose custom dashboards, metrics, service status and additional data in the UI.
- Support agent discovery, messaging, delegation, heterogeneous workers and cross-environment orchestration.
- Preserve isolation; a management channel must not silently become unrestricted cross-sandbox access.
- Keep the management layer replaceable and avoid coupling infrastructure lifecycle to it.

## 2. How the investigation evolved

### Existing Codex session on a VM

SSH is the simplest remote access path. If Codex was started inside tmux, reconnect to the actual live terminal:

```bash
ssh user@vm
 tmux ls
 tmux attach -t codex
```

Detach with Ctrl+B, then D. For future sessions, use `tmux new -s codex` followed by `codex`. If the original process was not managed by tmux, `codex resume`, `codex resume --last`, or `codex resume <SESSION_ID>` can recover saved conversation context (normally under `~/.codex/sessions/`), but do not attach to the same live process. Avoid concurrent agents modifying the same checkout.

Android can use Termux with `pkg install openssh`, or another SSH client. Tailscale is an optional private networking layer; an existing VPN is equally valid. The machine must remain awake and reachable.

### Official Codex Remote versus SSH

| Dimension | SSH + tmux | Codex Remote |
|---|---|---|
| Live terminal | Yes, if managed by tmux | Supported connected sessions |
| Prompts and approvals | Terminal | Native mobile UI |
| Diffs and attachments | Terminal/manual | Graphical/integrated |
| Connectivity | SSH/VPN | Official remote connection infrastructure |
| Remote feature enabled | Not required | Required |
| Existing standalone process adoption | Only if terminal can be reattached | Not verified |

The user's organization supplies the Codex subscription, while the infrastructure is personally controlled. Disabled Codex Remote does not technically disable SSH. Subscription terms, organizational data policies and device restrictions still apply; do not assume authorization merely from technical feasibility. Remote access does not inherently change model intelligence.

### Alternatives explored

- T3 Code: graphical self-hosted interface with linked environments and delegation. Earlier discussion identified `t3 serve --tailscale-serve` and `t3 pair --tailscale` as possible commands; verify current CLI syntax.
- Yep Anywhere: mobile-first interface and advertised discovery of existing CLI history; live process takeover not verified.
- Happier: mobile clients, encrypted synchronization and self-hosting.
- Codex Web: Codex-focused web/PWA interface and history.
- Plum Code WebUI: Docker-oriented interface, Git/file browsing and analytics.
- Paseo: daemon-based multi-agent management, extensibility and orchestration.
- OpenChamber: rich OpenCode-centric workbench.
- Herdr: terminal-first process management.
- Orca: agent-oriented IDE with remote runtimes.

## 3. Five-way comparison

Legend: **Yes** means reported/documented in the prior discussion, not independently tested; **?** means not established; **via agent** means the underlying harness determines capability. Some capabilities vary by client or release.

### Architecture and licensing

| Dimension | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Philosophy | Terminal-first | Agent IDE | Unified agent UI | Extensible orchestration | OpenCode workbench |
| Architecture | Persistent terminals | Remote runtime + IDE | Server + clients | Daemon + clients | OpenCode server + clients |
| Primary abstraction | Terminal | Workspace | Conversation | Agent | OpenCode session |
| Agent coupling | Very low | Low | Low | Low | Higher |
| Infrastructure coupling | Very low | Medium | Low | Low | Medium |
| License reported | Apache 2.0 core | MIT | MIT | Apache 2.0 | MIT |
| Self-hosting | Yes | Yes | Yes | Yes | Yes |
| Best fit | Maximum control | Full development experience | Polished interaction | Custom control plane | Model-flexible workbench |

Permissive licenses generally allow modification and redistribution subject to their terms; Apache 2.0 includes an explicit patent grant. Verify licenses of all components, mobile clients and branding separately.

### Agent and model independence

| Capability | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Official Codex | Yes | Yes | Yes | Yes | Indirect/unverified native |
| Official Claude Code | Yes | Yes | Yes | Yes | Indirect |
| OpenCode | Yes | Yes | Yes | Yes | Primary |
| Pi | Yes | Yes | Yes | Yes | Indirect |
| Arbitrary CLI agents | Yes | Yes | Via adapters | Yes | Limited |
| Structured chat | Terminal | Yes | Yes | Yes | Yes |
| ACP | Not needed for terminal | ? | Yes | Yes | ? |
| Custom adapters | Terminal | CLI | Yes | Yes | OpenCode-based |
| Existing subscriptions | Via agent | Via agent | Via agent | Via agent | Provider-dependent |
| Local models | Via agent | Via agent | Via agent | Via agent | Via OpenCode |
| Custom endpoints | Via agent | Via agent | Via agent | Via agent | Yes |
| Mixed harnesses in parallel | Yes | Yes | Yes | Yes | Limited |
| Structured model selection | Agent UI | Yes | Yes | Yes | Yes |
| Raw terminal | Excellent | Excellent | Available | Available | Available |

Agent independence is not model independence: Codex and Claude Code have their own supported model ecosystems, while OpenCode and Pi can offer broader provider selection. ACP (Agent Client Protocol) standardizes frontend-to-agent interaction, not unrestricted model compatibility or conversation portability. Switching harnesses may require a new conversation and explicit context handover.

### Remote access and SBX

| Capability | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Headless Linux | Yes | Yes | Yes | Yes | Yes |
| Desktop access | Yes | Yes | Yes | Yes | Yes |
| Android access | Yes | Yes | Yes | Yes | Yes |
| Browser interface | Not core | ? | Yes | Yes | Yes |
| SSH workflow | Excellent | Yes | Possible | Yes | Possible |
| Private networking | Yes | Yes | Yes | Yes | Possible |
| Persistent processes | Yes | Yes | Yes | Yes | Yes |
| Multiple remote environments | Yes | Yes | Yes | Yes | Yes |
| Unified host management | Terminal-oriented | Yes | Yes | Yes | Server-oriented |
| Manual SBX provisioning fit | Excellent | Good | Good | Excellent | Good |
| Dedicated SBX integration | ? | ? | ? | Community plugin | ? |
| Requires ownership of SBX lifecycle | No | No | No | No | No |
| Arbitrary existing live process takeover | Only if terminal managed | ? | ? | ? | ? |
| No mandatory public exposure | Yes | Yes | Yes | Yes | Yes |

Orca remote servers were described as beta. Exact native Android versus browser/PWA availability and SBX connectivity must be validated for each release.

### Orchestration and communication

| Capability | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Parallel agents | Yes | Yes | Yes | Yes | Yes |
| Agent messaging | Yes | Yes | Yes | Yes | Yes |
| Task delegation | Yes | Yes | Yes | Yes | Yes |
| Different harness delegation | Yes | Yes | Yes | Yes | Limited |
| Different model delegation | CLI | Yes | Yes | Yes | Yes |
| Cross-machine delegation | Scriptable | Remote support | Yes | Yes | ? |
| Agent discovery | Yes | Yes | Yes | Yes | Yes |
| Coordinator-worker | Yes | Yes | Yes | Yes | Yes |
| Structured status | Basic | Yes | Yes | Yes | Yes |
| Completion notifications | Yes | Yes | Yes | Yes | Yes |
| Parent-child relationships | Available | Yes | Reported | Yes | Available |
| Scheduled agents | Scriptable | Reported | Reported | Reported | Reported |
| External API | Socket | CLI/MCP | Available | SDK/MCP | Agent Control Tool |
| Programmatic control | Excellent | Strong | Strong | Excellent | Moderate |
| Custom workflows | Excellent | Strong | Strong | Excellent | Moderate |

T3 Code uses linked environments and a `delegate_task` mechanism, reportedly selecting provider, model, worktree or linked machine. Paseo uses connected hosts, daemon APIs, CLI, MCP and SDK. Herdr orchestrates actual terminal processes; Orca emphasizes coordinator/workspace workers; OpenChamber primarily orchestrates OpenCode sessions. Specific scheduling, messaging and parent-child semantics require release-specific verification.

### Extensibility

| Capability | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Plugins | Yes | Yes | ? | Yes | Yes |
| Registry | Available | Yes | ? | Yes | Yes |
| Dashboard panels | Terminal panes | Yes | ? | Yes | Yes |
| Custom screens | Terminal | Available | ? | Yes | Yes |
| Backend logic | Yes | Available | ? | Yes | Yes |
| Themes | Yes | Yes | Limited | Yes | Yes |
| Agent integrations | Yes | Yes | ACP | Yes | OpenCode |
| Event hooks | Yes | Yes | Available | Yes | Yes |
| Custom commands | Yes | Yes | Yes | Yes | Yes |
| Custom editors | Terminal | Yes | ? | Available | Yes |
| Plugin permissions | Full user access | Approval UI | ? | Full user access | Granular approvals |
| Mobile plugin UI | Limited | ? | ? | Reported | Available |
| Custom SBX dashboard | TUI | Yes | Investigate | Excellent fit | Good fit |

Paseo is preferred for a custom graphical mobile dashboard. OpenChamber has attractive documented extension permission controls, but local services may still execute with full user privileges. Herdr plugins are language-independent and terminal-oriented.

### Privacy and security

| Dimension | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Open-source core | Yes | Yes | Yes | Yes | Yes |
| Telemetry | Desktop usage report | Available/optional | Minimal by default | None advertised | ? |
| Opt-out | Yes | Available | Yes | Not needed per docs | ? |
| Mobile analytics | None advertised | Feature-dependent | Host-dependent | None advertised | ? |
| Mandatory hosted relay | No | No for private server | No | No | No |
| Direct private network | Yes | Yes | Yes | Yes | Yes |
| Mandatory local vendor account | No | ? | No | No | No |
| Prompt/source in usage telemetry | Reportedly excluded | Reportedly excluded | Reportedly excluded | No telemetry advertised | ? |
| Plugin isolation | No | ? | ? | No | Partial permission controls |
| OS-user access | Yes | Yes | Yes | Yes | Yes |
| Entire backend inside SBX | Potentially | Potentially | Potentially | Potentially | Potentially |

T3 Code reportedly collects provider/model, reasoning effort, permission settings, token counts, timing/outcomes and installation/device identifiers via `ingest.t3.codes`; separate relay diagnostics and activity publishing may expose titles. Earlier discussion noted community controversy over default telemetry. Check the current Off setting and environment variables `DO_NOT_TRACK=1` and `T3CODE_TELEMETRY_ENABLED=false` rather than assuming they cover every client.

Paseo advertises no telemetry or mandatory account. Its optional encrypted relay may still observe IP addresses, timing, sizes and session identifiers; direct private networking avoids that relay. Herdr reportedly offers opt-out desktop usage reporting and SSH-based mobile access. Orca's privacy policy covers optional analytics and hosted features. OpenChamber's complete default telemetry behavior remains unverified.

Open source is not proof of safety. All these tools can potentially access files, credentials, processes and networks available to their OS user. Model-provider traffic remains necessary unless using local inference. Audit actual outbound traffic, dependencies and updates.

### Development experience

| Capability | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---|---|---|---|---|
| Terminal | Excellent | Excellent | Yes | Yes | Yes |
| Terminal splits | Excellent | Yes | Available | Yes | Available |
| File browsing | Terminal | Yes | Available | Yes | Yes |
| Editor | Terminal | Yes | Limited | Yes | Available |
| Git worktrees | Manual/scripted | Yes | Yes | Yes | Yes |
| Visual diffs | Tools/plugins | Yes | Yes | Yes | Yes |
| Inline review | Plugins | Yes | Yes | Yes | Yes |
| Pull requests | CLI | Yes | Yes | Yes | Yes |
| Browser previews | External | Yes | Available | Yes | Yes |
| Browser design tools | External | Strong | ? | Available | Available |
| GitHub integration | CLI | Extensive | Yes | Yes | Yes |
| Usage dashboards | Plugins | Yes | Yes | Yes | Yes |
| Voice | Available | Available | ? | Yes | Yes |
| IDE replacement | Low | Excellent | Moderate | Strong | Strong |
| Terminal-first | Excellent | Excellent | Moderate | Strong | Moderate |
| Mobile-first | Strong | Strong | Strong | Strong | Strong |

Orca is the strongest full IDE alternative; Herdr wins on raw terminal independence. Paseo balances structured management with extensibility.

## 4. Paseo implementation details

### Daemon responsibilities

The daemon is a backend running alongside the agents, not merely a terminal proxy. It launches/manages provider processes, persists session state, streams responses, relays approvals, exposes file/Git/terminal access, accepts client connections and runs backend plugin logic. Clients can disconnect while managed agents continue, assuming the daemon and host remain running. It does not replace the underlying reasoning harness.

Earlier documentation indicated Node.js 22+, startup via `npx @getpaseo/cli` or installation via `npm install -g @getpaseo/cli`, and a local WebSocket endpoint `ws://127.0.0.1:6767/ws`. Verify these details and secure authentication before exposing any endpoint. Do not expose unauthenticated daemon ports publicly.

### SBX plugin versus manual provisioning

The community `drungrin/sbx` plugin was described as creating a separate sandbox microVM per workspace, installing a daemon, registering hosts, managing cloning, resources, network policies, agent installation/authentication and deletion. Earlier discussion cited version 0.4.4 and a default 30-minute idle shutdown, plus its own separate SBX instance. These details require confirmation against the current plugin release.

Possible installation: `paseo plugin add drungrin/sbx`. **Do not use it for the initial design**, because the user wants ownership of provisioning. A community sandbox kit `skycoder42/sbx-kit-paseo` was also identified; inspect it or build a controlled kit instead.

Manual workflow:

1. Create SBX with your own scripts and policies.
2. Install approved agents and Paseo daemon inside the sandbox.
3. Start the daemon and configure authenticated private connectivity.
4. Register the daemon with laptop and Android clients.
5. Keep lifecycle, secrets, mounts and resource controls outside Paseo.

The plugin author reportedly warns that trusted-host integration is not a complete hostile-agent security boundary. Do not grant a sandbox unrestricted access to the host or Docker control socket. Existing manually launched Codex processes may require resuming history or restarting under Paseo; live takeover is unverified.

### Custom dashboard plugin

Paseo's reported frontend/backend SDK uses TypeScript/React and Node.js, typed RPCs and live subscriptions. Potential extensions include workspace panels, custom screens, buttons, timeline items, attachments, notifications, hooks, themes and providers.

Illustrative dashboard: CPU, memory, disk, sandbox identity, resource limits, agent/model, quota, service status, Git branch, CI results and network policy. Keep sensitive metrics local and avoid exposing secrets. Example commands from the discussion (verify syntax):

```bash
paseo plugin init ~/my-dashboard
paseo plugin reload my-dashboard
```

Illustrative layout: `paseo-plugin.json`, `package.json`, `tsconfig.json`, `index.client.tsx`, `index.server.ts`, `client/`, `server/`, `shared/`. Earlier example used `client.addSurface("main", Dashboard)`; this is not tested code. Plugins are reportedly unsandboxed, so install only reviewed code and keep privileges minimal.

### Agent communication

Paseo Connected Hosts reportedly exposes MCP operations such as `list_hosts`, `list_workspaces`, `list_agents`, `create_agent`, `send_agent_prompt`, `get_agent_status`, `get_agent_activity`, `subscribe_agent`, `unsubscribe_agent`. Cross-host calls reportedly accept `serverId`. Verify exact names and schemas before integration.

Example CLI from discussion: `paseo send <agent-id> "The API contract changed; update the frontend."` with a global `--host` option for remote targets. Optional external HTTP MCP is reportedly disabled by default. Parent-child relationships and durable completion subscriptions were reported; verify restart behavior.

Example workflow: a coordinator Codex agent discovers a frontend sandbox, delegates UI work to Claude Code, delegates integration tests to OpenCode in another sandbox, receives results and reports to the user. Each worker remains individually accessible. Agents communicate through management APIs, not directly through model APIs.

Three trust patterns:

| Pattern | Benefit | Risk |
|---|---|---|
| Independent sandboxes | Smallest additional trust boundary | Human coordination only |
| Central coordinator | Controlled delegation and reporting | Requires enforceable directional authorization |
| Fully connected | Maximum flexibility | Broad lateral access and larger blast radius |

Start independent. Add a dedicated coordinator only after validating permissions. A tool-group setting alone is not proof of a hardened security boundary; enforce network and credential restrictions outside the agent where possible.

## 5. Weighted decision matrix

Scores are qualitative judgments from the prior comparison, not measured benchmarks. Weights reflect the user's priorities; the weighted mean is sum(weight × score)/100.

| Criterion | Weight | Herdr | Orca | T3 Code | Paseo | OpenChamber |
|---|---:|---:|---:|---:|---:|---:|
| Agent independence | 15 | 10 | 9 | 9 | 9.5 | 5 |
| Model independence | 10 | 10 | 9 | 8 | 9 | 10 |
| Manual SBX control | 15 | 10 | 8 | 8 | 9.5 | 8 |
| Remote/mobile | 15 | 8 | 9 | 9 | 9.5 | 8.5 |
| Privacy | 15 | 9 | 7 | 7 | 10 | 7 |
| Extensibility | 10 | 8 | 9 | 5 | 10 | 9 |
| Orchestration | 15 | 8 | 9 | 9 | 9.5 | 7 |
| Development experience | 5 | 6 | 10 | 8 | 9 | 9 |
| **Weighted total** | **100** | **8.85** | **8.60** | **8.00** | **9.55** | **7.67** |

The scores are not security ratings. Privacy scores reflect advertised policies, not an audit. Reweight after hands-on testing.

| Rank | Tool | Strongest argument | Main tradeoff |
|---:|---|---|---|
| 1 | Paseo | Privacy posture, plugins, heterogeneous orchestration | Broad daemon/plugin privileges, complexity |
| 2 | Herdr | Real terminals, maximum freedom, SSH | Less structured graphical extensibility |
| 3 | Orca | Comprehensive development workbench | Larger feature surface, remote beta/privacy considerations |
| 4 | T3 Code | Structured delegation and polished UI | Default telemetry, less established plugin surface |
| 5 | OpenChamber | Model flexibility, rich extensions | OpenCode-centric architecture |

## 6. Proposed Agent Foundry architecture

```mermaid
flowchart TD
  L[Laptop client] --> N[Private network / authenticated access]
  A[Android client] --> N
  N --> D1[Paseo daemon in SBX 1]
  N --> D2[Paseo daemon in SBX 2]
  N --> D3[Paseo daemon in SBX 3]
  D1 --> C[Codex / GPT]
  D2 --> CC[Claude Code / Claude]
  D3 --> O[OpenCode or Pi / local or cloud models]
  N --> Q[Optional restricted coordinator]
  Q -. authorized delegation .-> D1
  Q -. authorized delegation .-> D2
  Q -. authorized delegation .-> D3
  P[Your provisioning scripts] -. lifecycle .-> D1
  P -. lifecycle .-> D2
  P -. lifecycle .-> D3
```

| Layer | Choice | Responsibility |
|---|---|---|
| Frontend | Paseo | Mobile/desktop interaction |
| Connectivity | Tailscale or approved private network | Reachability and access control |
| Management | Per-SBX Paseo daemon | Agent lifecycle and state |
| Protocol | Native adapters / ACP | Agent integration |
| Harness | Codex, Claude Code, OpenCode, Pi | Reasoning and tools |
| Model | GPT, Claude, Gemini, local LLMs where supported | Inference |
| Isolation | Docker SBX | Execution boundary |
| Provisioning | Your scripts | Images, lifecycle, resources, secrets, network |
| Optional orchestration | Restricted coordinator using MCP/SDK | Delegation and reporting |

The three selectors for new work are environment, harness and model. They are logically independent, but the model list depends on harness and credentials. Do not give the management layer ownership of infrastructure. Keep a direct SSH/terminal recovery path.

## 6.1 Architecture diagram collection

These additional Mermaid diagrams preserve the architectural alternatives discussed in the session. They are conceptual designs, not verified deployment configurations. Arrows represent intended communication or management relationships, not automatically granted permissions.

### Independent agent and model selection

```mermaid
flowchart TD
  U[Laptop or Android] --> F[Paseo frontend]
  F --> E[Select independently provisioned environment]
  E --> D[Per-SBX daemon]
  D --> H[Select agent harness]
  H --> C[Codex]
  H --> CC[Claude Code]
  H --> O[OpenCode or Pi]
  C --> G[GPT or supported endpoint]
  CC --> A[Claude or supported endpoint]
  O --> M[Cloud or local models]
```

### Cross-sandbox delegation and reporting

```mermaid
flowchart TD
  U[User via Paseo] --> C
  subgraph S1[SBX 1 - Coordinator]
    C[Codex coordinator] --> MCP[Paseo MCP tools]
  end
  MCP --> B[Authorized connected-host channel]
  B --> D2
  B --> D3
  subgraph S2[SBX 2 - Frontend worker]
    D2[Paseo daemon] --> W2[Claude Code]
  end
  subgraph S3[SBX 3 - Testing worker]
    D3[Paseo daemon] --> W3[OpenCode]
  end
  W2 -. results and status .-> D2
  W3 -. results and status .-> D3
  D2 -. authorized updates .-> B
  D3 -. authorized updates .-> B
  B -. completion notifications .-> MCP
```

### Trust topology A: fully connected

```mermaid
flowchart TD
  A[SBX 1] <--> B[SBX 2]
  B <--> C[SBX 3]
  C <--> A
```

Maximum collaboration, but every permitted cross-host operation expands the trust boundary.

### Trust topology B: restricted central coordinator (preferred)

```mermaid
flowchart TD
  U[Human operator] --> Q[Restricted coordinator]
  Q <-->|Scoped delegation and results| A[SBX 1]
  Q <-->|Scoped delegation and results| B[SBX 2]
  Q <-->|Scoped delegation and results| C[SBX 3]
```

Workers have no intended direct peer access. Enforce this independently with network policy and scoped credentials; the diagram does not establish that Paseo provides sufficient authorization controls by itself.

### Trust topology C: independent sandboxes

```mermaid
flowchart TD
  U[Human operator] --> A[SBX 1]
  U --> B[SBX 2]
  U --> C[SBX 3]
```

No automated cross-sandbox delegation. Use this as the initial security baseline before introducing a coordinator.

### Infrastructure ownership and custom dashboard

```mermaid
flowchart TD
  subgraph Control[Agent Foundry - infrastructure ownership]
    P[Provisioning scripts] --> S[Docker SBX lifecycle]
    P --> N[Network and access policies]
    P --> K[Secrets and configuration]
    S --> T[Read-only inventory and status API]
  end
  subgraph Presentation[Replaceable presentation and orchestration]
    UI[Paseo desktop and mobile] --> PL[Custom dashboard plugin]
    UI --> D[Authenticated per-SBX daemons]
    PL --> T
  end
  S -. creates environments .-> D
  D --> A[Selectable coding agents]
```

Keep provisioning privileges outside the agent-facing plugin and daemon. A read-only inventory interface is the proposed first extension; any later write operations require separate authorization and review.

## 7. Proof-of-concept acceptance checklist

- [ ] Create SBX manually without Paseo provisioning plugin.
- [ ] Install pinned/reviewed daemon inside SBX.
- [ ] Connect laptop via authenticated private networking.
- [ ] Connect Android without hosted relay.
- [ ] Verify Codex subscription authentication and policy compatibility.
- [ ] Run Claude Code or OpenCode with separately authorized credentials.
- [ ] Disconnect clients; confirm agent execution continues.
- [ ] Test daemon restart, history persistence and recovery.
- [ ] Determine whether existing CLI history can be imported and whether live takeover is possible.
- [ ] Create second independent sandbox; test controlled delegation.
- [ ] Confirm workers cannot reach unauthorized environments or host resources.
- [ ] Build a small read-only dashboard plugin and verify mobile rendering.
- [ ] Inspect outbound traffic and disable unnecessary relay, telemetry and diagnostics.
- [ ] Check credential storage, daemon authentication, port exposure and update integrity.
- [ ] Remove Paseo and verify SBX, project files and agent configuration remain intact.

## 8. References and verification limits

Project links collected during the discussion (not freshly fetched for this export):

- Herdr: https://github.com/herdrdev/herdr ; https://github.com/herdrdev/herdr-core ; https://herdr.dev/ ; https://herdr.dev/privacy/ ; https://herdr.dev/tui/docs/plugins/
- Orca: https://github.com/stablyai/orca ; https://orca.dev/ ; https://orca.dev/privacy ; https://orca.dev/docs/remote-servers
- T3 Code: https://github.com/pingdotgg/t3code ; https://t3.codes/ ; https://t3.codes/docs/telemetry ; https://t3.codes/docs/subagents
- Paseo: https://github.com/getpaseo/paseo ; https://paseo.sh/ ; https://github.com/getpaseo/paseo/security ; https://github.com/getpaseo/paseo/blob/main/docs/architecture.md ; https://github.com/getpaseo/paseo/tree/main/packages/server ; https://github.com/getpaseo/paseo/blob/main/public-docs/plugins/reference.md ; https://paseo.sh/docs/orchestration ; https://paseo.sh/docs/server/connected-hosts ; https://paseo.sh/docs/mcp ; https://paseo.sh/plugins/drungrin/sbx
- OpenChamber: https://github.com/openchamber/openchamber ; https://openchamber.dev/ ; https://docs.openchamber.dev/extensions/
- Networking/terminal: https://tailscale.com/ ; https://termux.dev/
- Community kit: https://hub.docker.com/r/skycoder42/sbx-kit-paseo

No hands-on testing, source audit, network audit or independent release-specific verification was performed for this export. Earlier claims about exact tool names, licenses, mobile clients, telemetry, plugins, and remote features should be treated as provisional. In particular, do not assume cross-host permissions enforce isolation, that any frontend can adopt arbitrary live processes, or that subscription authentication is supported by every third-party harness.

**Final decision:** Pilot Paseo first, with one manually created sandbox and no provisioning plugin or cross-host delegation. Expand only after the acceptance checks pass. Preserve Herdr/SSH as the escape hatch and Orca as the full-IDE alternative. The durable design is Agent Foundry's independently managed infrastructure; Paseo is a replaceable component.
