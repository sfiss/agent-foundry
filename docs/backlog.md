# Backlog

## Git URL as a Delegated source

Create and mount an empty managed workdir, then clone from the Git URL inside the sandbox on first start. Reuse that checkout on later starts.

Pick this up when the first remote-only project needs it. Private Git authentication is the open question.

## Cross-project delegation

Evaluate T3 Code linked environments after single-sandbox T3 access works. Confirm the source T3 server can reach the destination through an allowed route. Start with a one-way link and verify a handoff, the destination worktree, and the returned result. The host can copy Markdown handoffs between persistent directories in the meantime.

## Script tests on GitHub Actions

Run `test/lint` and `bats test` on a `macos-latest` runner for pull requests. This checks `af` against the real `/bin/bash` 3.2 and `plutil`, which local runs only approximate with a bash 3.2 container and a `plutil` stand-in. Install ShellCheck and bats-core with Homebrew.

Pick this up once the repository has a GitHub remote.

## Project GitHub token

Store one repository-scoped GitHub token per project in the macOS Keychain and set it on each of the project's sandboxes. SBX secrets apply to one sandbox or to all of them, so a global secret would give every project's sandboxes push access to this repository.

| Step | Command |
|---|---|
| Store once, for example with `af github-token <projectdir>` | `security add-generic-password -U -s af-github -a <project> -w` prompts for the token |
| Apply on each create, recreate and reuse | `sbx secret set github --sandbox <sandbox> -t "$(security find-generic-password -s af-github -a <project> -w)"` |

Rerunning `af` after updating the Keychain entry rotates the token. Without an entry, `af` prints a note and continues. Test it with a `security` stand-in.

Open questions: whether `sbx secret set` can read the token from stdin so it stays out of the process list, and whether to key the entry by the `origin` repository instead of the project name, which two folders can share.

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
