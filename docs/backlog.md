# Backlog

## Git URL as a Delegated source

Create and mount an empty managed workdir, then clone from the Git URL inside the sandbox on first start. Reuse that checkout on later starts.

Pick this up when the first remote-only project needs it. Private Git authentication is the open question.

## Sandbox naming and modes

Today each project gets one sandbox per mode, named `<project>-collab` or `<project>-delegate`, and each sandbox gets its own Paseo host.

- **Several sandboxes per project:** let `af` take a sandbox name, for parallel environments with different kits, policies or trust levels for the same project.
- **One sandbox per mode:** check whether separate sandboxes for collaboration and delegation are worth it. The mode changes only where the workdir comes from, and the host machine rarely edits the project while agents work.
- **Collaboration mode:** check whether it is needed at all, given delegation plus the shared persistent directory and VS Code over SSH.

Decide before the clean rebuild, since names and modes shape `af-mounts/`, the data directories and the Paseo hosts.

## Orchestrator environment

A sandbox that belongs to no project and runs its own Paseo daemon, for sessions that need no development environment: research, planning, writing, triage.

- It could also serve the Paseo web UI that a browser on the host machine opens, and be the entry point for other clients.
- Mounts: a persistent and a data directory, but no project workdir.
- Network policy: research needs wider web access than a project sandbox, so it needs its own rules. Keep project credentials out of it.
- Open: how its sessions hand results to project sandboxes, given that sandboxes cannot reach each other. See [cross-project delegation](#cross-project-delegation).

## Provisioning from the orchestration interface

Keep SBX provisioning in `af` on the host machine, separate from the orchestration layer, yet let people create and manage sandboxes from the orchestration interface, including a phone. The control daemon is the [target architecture](paseo.spec.md#target-architecture); see also [provisioning in the orchestration layer](paseo.spec.md#provisioning-in-the-orchestration-layer).

| Option | How it works | Trade-offs |
|---|---|---|
| **Control daemon on the host machine (preferred)** | A Paseo daemon on the host machine runs no agents (providers switched off, and a required hook refuses every launch) and adds a plugin that calls `af`. It saves each sandbox's daemon as a connected host over `ssh://<sandbox>.sbx`. Phone and browser connect only to it, through the relay or Tailscale. | One entry point; host machine → sandbox is a single permitted hop, and sandboxes still cannot reach each other or the host machine. Depends on refusing launches reliably. |
| Interface in a sandbox, bridged to the host machine | The UI runs in the orchestrator environment and asks a narrow host-side service to run `af`. | Keeps Paseo off the host machine, but adds a channel from a sandbox to the host machine that SBX deliberately blocks. Probably not worth it. |
| Paseo Desktop on the host machine | Desktop's local daemon acts as the control daemon. | Simplest; the same launch refusal is needed, since Desktop always starts that daemon. |

Open questions:
- ~~Can a client browse workspaces and sessions on a connected host?~~ Yes, as a routed host; confirmed from source, checked at runtime in the [PoC](paseo.spec.md#4-implementation-plan).
- Can a required `agent.open.before` hook refuse every agent launch, including after crashes and plugin failures?
- How does a phone authenticate to the control daemon, and what may it do there?

## Full host setup

Let `af setup`, with no target, run every [host setup](usage.md#host-setup) step that `af` can own, so a new host needs one command after installing the tools.

- **SBX:** mainly `sbx setup ssh`, plus checking `sbx login`.
- **Paseo:** run [`af setup paseo`](usage.md#paseo) when `paseo` is installed, and skip it otherwise.
- **Safe to rerun:** check everything before changing anything, as `af setup paseo` does.
- **Open:** whether `af` installs missing tools or only names them, and how to handle the browser sign-in of `sbx login`.

## Cross-project delegation

Let agents in one project's sandbox communicate with agents in another project's sandbox. Until then, the host machine copies Markdown handoffs between persistent directories.

With Paseo, the mechanism would be [connected hosts](paseo.spec.md#registration): daemon A saves daemon B with `paseo host add`, and A's agents pass B's `serverId` to `create_agent` or `send_agent_prompt`. The [PoC](paseo.spec.md) registers none between sandboxes, only from the control daemon to each sandbox, so this reverses a deliberate isolation decision.

| Constraint | Consequence |
|---|---|
| Sandboxes cannot reach each other on the network | Daemon A must not live in a project sandbox. It needs a route to B, for example a coordinating daemon outside the project sandboxes, reaching B over `ssh://<sandbox>.sbx`. |
| A connected host is one-way and one hop | A reaches B, but B gets no access back, and A → B → C is refused |
| Routed calls get the intersection of the caller's grants and the link's credential | Scope each link to the actions it needs |
| Agents may not run on the host machine | A coordinating daemon on the host machine must refuse agent launches, or run in its own sandbox with an allowed route |

Start with one one-way link between two trusted projects. Verify the handoff, the destination worktree and the returned result. Then check that B cannot reach A, and that the link is gone after `paseo host rm`.

## Session management

Decide how agent sessions are started, kept alive across disconnects, monitored and resumed. Today each agent CLI runs in the shell that started it; closing the connection can end it, and `claude --continue` or `codex resume --last` restores the conversation from the data directory.

| Option | How it works | Trade-offs |
|---|---|---|
| tmux | Start the agent CLI in a tmux session; reattach from any SSH, VS Code or SBX terminal connection. | Established and needs no service. Tested: a session survives SSH disconnects, and a shell opened by tmux sees `CLAUDE_CONFIG_DIR` and `CODEX_HOME`. A command passed directly, as in `tmux new -d 'claude'`, skips the login shell and can miss them. Ends with the sandbox. |
| Session interface | A long-lived server in the sandbox drives agents through the Claude Agent SDK and `codex app-server`, and resumes them by session ID after restarts. T3 Code and Paseo work this way; neither uses tmux, and T3 Code tells agents not to. | Adds a service, a UI and telemetry to check. Both place worktrees outside the repository. The [orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md) ranks the candidates. |

Decisions so far: tmux is not an established practice, and no session interface is adopted. Any server runs inside the sandbox behind the SBX policy. Pick this up when several long-running sessions per sandbox become routine.

## Agent commit authors

Bake per-agent `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` into the agent kits, so agents author their commits and the human stays the committer. Use `/etc/claude-code/managed-settings.json` for Claude Code and a wrapper or Codex's shell environment setting for Codex. One VM can run both agents, so a sandbox-wide variable cannot distinguish them. The author names the harness; the model stays in the `Co-Authored-By` trailer, since one harness can switch models. Merge commits and rebase merges keep these authors on `main`; squash merges do not.

## Agent GitHub identity

Give agents their own GitHub identity, such as a GitHub App or a machine account, instead of the human's token. Then a ruleset can restrict updates to `main` to the human, so agents cannot merge pull requests even by mistake, and pull requests and pushes show as the agent's. Changes how `af` stores and hands out GitHub tokens.

## Skills for repeated processes

Package processes that agents repeat as skills, so each run follows the same steps without a long prompt.

| Skill | Captures |
|---|---|
| Handover | Write a dated Markdown file to the persistent directory with completed work, current state, the next step and future steps. Check claims against Git, and list uncommitted and untested work. First document the format and location in the [agent workflow](usage.md#agent-workflow): required sections, links to the specs a task needs, open decisions, environment facts and constraints. Then turn it into the skill. |
| Review | Run the checks, reproduce suspected bugs with the test stand-ins and rank findings by impact. Report before changing code. Then fix them using the [testing rules](../AGENTS.md#testing). |
| Retro | Review the session for wrong assumptions, wasted tool calls and slow progress. Propose changes to `AGENTS.md`, docs, checks or skills, and apply only the approved ones. |

Open questions: whether one skill definition can serve both Claude Code and Codex, and whether skills belong in this repository or in a kit that every sandbox can use.

Pick this up once each process has been run by hand a few times and its steps are stable.
