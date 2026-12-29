# Backlog

## Git URL as a Delegated source

Create and mount an empty managed workdir, then clone from the Git URL inside the sandbox on first start. Reuse that checkout on later starts.

Pick this up when the first remote-only project needs it. Private Git authentication is the open question.

## Cross-project delegation

If a session interface is adopted, evaluate its linked environments. Confirm the source can reach the destination through an allowed route. Start with a one-way link and verify a handoff, the destination worktree, and the returned result. The host can copy Markdown handoffs between persistent directories in the meantime.

## Session interface

Choose a graphical or remote interface for starting, monitoring and steering sessions only if tmux over SSH falls short. The [orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md) ranks the candidates. Check telemetry defaults and that it runs inside the sandbox behind the SBX policy.

## Agent commit authors

Bake per-agent `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` into the agent kits, so agents author their commits and the human stays the committer. Use `/etc/claude-code/managed-settings.json` for Claude Code and a wrapper or Codex's shell environment setting for Codex. One VM can run both agents, so a sandbox-wide variable cannot distinguish them.

## Skills for repeated processes

Package processes that agents repeat as skills, so each run follows the same steps without a long prompt.

| Skill | Captures |
|---|---|
| Handover | Write a dated Markdown file to the persistent directory with completed work, current state, the next step and future steps. Check claims against Git, and list uncommitted and untested work. |
| Review | Run the checks, reproduce suspected bugs with the test stand-ins and rank findings by impact. Report before changing code. Then fix them using the [testing rules](../AGENTS.md#testing). |
| Retro | Review the session for wrong assumptions, wasted tool calls and slow progress. Propose changes to `AGENTS.md`, docs, checks or skills, and apply only the approved ones. |

Open questions: whether one skill definition can serve both Claude Code and Codex, and whether skills belong in this repository or in a kit that every sandbox can use.

Pick this up once each process has been run by hand a few times and its steps are stable.
