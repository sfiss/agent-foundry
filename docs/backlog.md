# Backlog

## Git URL as a Delegated source

Create and mount an empty managed workdir, then clone from the Git URL inside the sandbox on first start. Reuse that checkout on later starts.

Pick this up when the first remote-only project needs it. Private Git authentication is the open question.

## Cross-project delegation

Evaluate T3 Code linked environments after single-sandbox T3 access works. Confirm the source T3 server can reach the destination through an allowed route. Start with a one-way link and verify a handoff, the destination worktree, and the returned result. The host can copy Markdown handoffs between persistent directories in the meantime.

## Script tests on GitHub Actions

Run `test/lint` and `bats test` on a `macos-latest` runner for pull requests. This checks `af` against the real `/bin/bash` 3.2 and `plutil`, which local runs only approximate with a bash 3.2 container and a `plutil` stand-in. Install ShellCheck and bats-core with Homebrew.

Pick this up once the repository has a GitHub remote.
