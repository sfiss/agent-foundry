# Backlog

## Git URL as a Delegated source

Create and mount an empty managed workdir, then clone from the Git URL inside the sandbox on first start. Reuse that checkout on later starts.

Pick this up when the first remote-only project needs it. Private Git authentication is the open question.

## Cross-project delegation

If a [session interface](#session-management) is adopted, evaluate its linked environments. Confirm the source can reach the destination through an allowed route. Start with a one-way link and verify a handoff, the destination worktree, and the returned result. The host can copy Markdown handoffs between persistent directories in the meantime.

## Session management

Decide how agent sessions are started, kept alive across disconnects, monitored and resumed. Today each agent CLI runs in the shell that started it; closing the connection can end it, and `claude --continue` or `codex resume --last` restores the conversation from the data directory.

| Option | How it works | Trade-offs |
|---|---|---|
| tmux | Start the agent CLI in a tmux session; reattach from any SSH, VS Code or SBX terminal connection. | Established and needs no service. Tested: a session survives SSH disconnects, and a shell opened by tmux sees `CLAUDE_CONFIG_DIR` and `CODEX_HOME`. A command passed directly, as in `tmux new -d 'claude'`, skips the login shell and can miss them. Ends with the sandbox. |
| Session interface | A long-lived server in the sandbox drives agents through the Claude Agent SDK and `codex app-server`, and resumes them by session ID after restarts. T3 Code and Paseo work this way; neither uses tmux, and T3 Code tells agents not to. | Adds a service, a UI and telemetry to check. Both place worktrees outside the repository. The [orchestrator comparison](../.ideas/agent-foundry.orchestrator-comparison.v2.md) ranks the candidates. |

Decisions so far: tmux is not an established practice, and no session interface is adopted. Any server runs inside the sandbox behind the SBX policy. Pick this up when several long-running sessions per sandbox become routine.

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
