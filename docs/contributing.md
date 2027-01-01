# Contributing

## Workflow

Every change goes through a pull request that a human merges. Agents never push to `main` or merge pull requests.

1. Branch from `origin/main` in a task worktree, as in [Parallel work](../AGENTS.md#parallel-work).
2. Run `make check`, commit and push the branch.
3. Check that the branch holds only this task's commits, since merging it also merges any others it was built on:

   ```sh
   git fetch origin
   git log --oneline origin/main..HEAD
   ```

   Then open a pull request with `gh pr create` and a [description](#pull-request-descriptions). If it builds on another pull request on purpose, name that one in the summary.
4. A human reviews and merges it with **Create a merge commit**, which keeps the pull request as a unit, or **Rebase and merge**, for a straight history. Both keep each commit and its author. Keep the merge commit's title as the pull request's Conventional Commit title, since the commit policy checks it.
5. Remove the task's worktree and branch, and update `main`. After a rebase merge the commits on `main` have new hashes, so `git branch -d` refuses; check that the pull request is merged, then force the deletion. Run this from the project checkout, which stays on `main`:

   ```sh
   gh pr view <branch> --json state --jq .state   # MERGED
   git worktree remove "$wt/<task>"               # if the task had a worktree
   git branch -D <branch>
   git push origin --delete <branch>              # unless GitHub deleted it
   git fetch --prune
   git pull --ff-only                             # only on a clean main
   ```

   To have GitHub delete merged branches, turn on **Automatically delete head branches** under **Settings > General**.

Agents push with the human's GitHub token, so GitHub sees their actions as the human's. The ruleset below blocks direct pushes to `main`; only the agent instructions keep agents from merging.

GitHub Actions runs on each push to `main` and on pull requests:

| Workflow | Job | Checks |
|---|---|---|
| [Checks](../.github/workflows/checks.yml) | Lint and tests (Linux containers) | `make check` on `ubuntu-latest` |
| | Tests (macOS bash 3.2) | `bats test` on `macos-15-intel` with the system `/bin/bash` and jq |
| [Commit policy](../.github/workflows/commit-messages.yml) | Conventional Commit messages | Each new commit's subject |

Fix a failing run on `main` before merging other work.

### Pull request descriptions

Every pull request describes its change, how it was verified and how a human can try it:

| Section | Content |
|---|---|
| Summary | What changes and why, including anything users must do, such as `--recreate`. |
| Verification | The automated checks that ran, such as `make check`, and their results. Include one-off checks, and name what was not covered. |
| Walkthrough | Manual acceptance test for the reviewer: setup, then numbered steps with full commands and the expected result of each. Say where each step runs, on the host or in the sandbox. If there is nothing to try by hand, say so and why. |

Report only checks that ran. Leave walkthrough steps as unticked checkboxes for the human who performs them. Update the description when later commits change the behavior or the results.

The pull request is the only record of a manual check: add its results under Verification. Put a gap that stays open after the merge in the [backlog](backlog.md).

### Reviews and handoffs

Create task worktrees as in [Parallel work](../AGENTS.md#parallel-work). To review a branch locally, add a second worktree on the same commit:

```sh
git worktree add --detach "$wt/review-<task>" <branch>
```

Write a handoff as `~/workspace/shared/handoffs/<date>-<task>.md`, with the branch, commit, worktree, change, verification and review requests. The reviewing session writes its findings beside it. Delete both once the branch is merged.

In `local` mode, Git records the worktrees in the host checkout's `.git` under sandbox paths, so the host's `git worktree list` marks them prunable. Manage them in the sandbox, and do not run `git worktree prune` on the host while they are in use.

### Update Paseo

The kit pins an exact version. The plugin accepts it and later patch releases, so only a new minor version stops Paseo Desktop's daemon. For any bump:

1. Read the [changelog](https://github.com/getpaseo/paseo/blob/main/CHANGELOG.md) and change every place the test "the paseo kit and the af plugin name the version the kit installs" checks.
2. Regenerate both lockfiles with the kit's Node image, as the [kit's dockerfile](../kits/foundry-paseo/foundry-paseo.dockerfile) describes. Review each changed package, and any new one with an install script. Leave out updates Paseo does not need.
3. Start the new version's daemon with the plugin. Check that it still refuses an agent launch with the providers off, and with one switched on.
4. Run `test/host-smoke`. Existing sandboxes keep their version until `--recreate`.

### Update an agent CLI

When updating the Codex or Claude Code kit, check its [Paseo sign-in flow](usage.md#sign-in-from-paseo). First check that the new CLI produces a link the plugin accepts. Use a throwaway config in a network-disabled container and stop after the link appears. Use a disposable sandbox for browser verification and record the result in the pull request.

### Ruleset for `main`

In the repository's **Settings > Rules > Rulesets**, add a branch ruleset that targets the default branch, with enforcement active and no bypass list:

| Rule | Setting |
|---|---|
| Restrict deletions | On |
| Block force pushes | On |
| Require linear history | Off, since it forbids merge commits |
| Require a pull request before merging | On, with 0 required approvals, since GitHub forbids approving one's own pull request. Allowed merge methods: Merge and Rebase. Squash replaces each commit's author with one. |
| Require status checks to pass | `Lint and tests (Linux containers)`, `Tests (macOS bash 3.2)` and `Conventional Commit messages` |

In **Settings > General > Pull Requests**, set the default message of **Allow merge commits** to **Pull request title**. GitHub's default, `Merge pull request #<n> from <branch>`, fails the commit policy.

[GitHub rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)

## Tests and linting

| Command | Checks | Requires |
|---|---|---|
| `make lint` | ShellCheck over the shell scripts in `bin/`, `lib/`, `.githooks/`, `kits/` and `test/`, the [boundaries between `af`'s layers](architecture.md#structure-of-af), Bats checks that cannot fail, and [relative links and anchors](../test/doc-links) in tracked Markdown. ShellCheck runs from a pinned image, so local runs and CI agree; without Docker it falls back to ShellCheck on PATH, whose version may report different findings. | Docker or ShellCheck, and Python 3 |
| `make test` | The [`af` tests](../test/af.bats) and [link check tests](../test/doc-links.bats) under bash 3.2, the version macOS ships, then on Debian with a real Secret Service, including [its own tests](../test/secret-service.bats). | Docker |
| `make typecheck` | The [Paseo plugin](../paseo-plugin/) against its pinned SDK and runs synthetic sign-in tests. Paseo compiles the plugin at install time. | Docker |
| `make check` | All three. | Docker |

The tests replace `sbx` and `ssh` with [stand-ins](../test/stubs/), so they need no sandbox. Commands `af` runs in a sandbox find the sandbox's own `paseo`, `sleep` and `timeout` [stand-ins](../test/stubs-sandbox/) first. Tests of the GitHub token replace `uname`, `security` and `secret-tool` with [secret store stand-ins](../test/stubs-secrets/). Paseo tests use a [`paseo` stand-in](../test/stubs-paseo/paseo) or remove any `paseo` from PATH, so a real Paseo daemon is never changed. On macOS, `bats test` runs them with the system bash, jq, Git and Python 3. Real SBX behavior needs the [real-system checks](#real-system-checks).

Confirm that each new test fails without the change it covers. In Bats tests, end each `[[ ]]`, `(( ))` or `! command` check with `|| false`. Bash 3.2 ignores the first two when they fail before the last line of a test, and every bash version ignores the third. `make lint` rejects checks that omit it. [Bats gotchas](https://bats-core.readthedocs.io/en/stable/gotchas.html)

The versioned pre-commit hook runs `test/lint` when a commit changes a file under `bin/`, `lib/`, `.githooks/`, `kits/` or `test/`, and `test/doc-links` when it changes a Markdown file or deletes or renames any file. Enable it with the commit-message hook below.

## Real-system checks

These scripts cover what the stand-ins cannot. Neither runs in CI, which has no SBX.

| Script | Run | Checks |
|---|---|---|
| [`test/sandbox-checks`](../test/sandbox-checks) | Inside a sandbox, from the checkout | The sandbox's own Docker engine, only the four mounts, no SSH agent or host credentials, allowed and denied endpoints, no proxy bypass, and the GitHub token's push access. Set `AF_CHECK_DENIED_REPO=<owner>/<name>` to check a repository the token must not push to. |
| [`test/host-smoke`](../test/host-smoke) | On the host with SBX, after `af setup` | Creates a throwaway `af-smoke-<pid>` sandbox in `local` mode, reuses it, recreates it with agent data kept, and checks its mounts, the VS Code kit's prerequisite, the Paseo daemon on loopback only with the checkout as its project, and a Compose service behind a loopback-only published port, then lists it and removes it with `af rm`, keeping its folders. Checks that a `clone` sandbox clones inside the sandbox and keeps the checkout across `--recreate`, and that an `empty` sandbox in the same project shares its folder. With a Paseo daemon on the host, it also checks that the registration is added and removed. Deletes its sandboxes and folders at the end. |

Run both after changing `af`, a kit, the base image, SBX or the network policy. The denied-endpoint check requests `example.com`; without a rule for it, SBX blocks it and leaves a pending approval on the host. Dismiss it with `sbx policy approval respond <id> --option dismiss`. Browser sign-in and the VS Code window stay manual.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for new commits. Write a subject as `type: description` or `type(scope): description`. Use `feat` for features, `fix` for fixes, and `docs` for documentation. Put `!` before the colon for a breaking change, or use a `BREAKING CHANGE:` footer.

```text
feat(cli): add sandbox recreation
fix(kit): install the complete Codex package
docs: explain the local, clone and empty modes
```

### Local enforcement

In a trusted AgentFoundry checkout, enable the versioned Git hooks:

```sh
git config --local core.hooksPath .githooks
```

Git runs the hooks before recording a commit. Configure it once per independent clone, including a `clone` sandbox's checkout. `local` mode shares the host checkout's Git configuration. If the checkout already uses a custom hook path, integrate the [commit-msg check](../.githooks/commit-msg) there before replacing that setting.

### GitHub enforcement

The `Conventional Commit messages` job checks each commit a pull request adds, and each commit that reaches `main`. The [ruleset](#ruleset-for-main) requires it before a merge. It reports after the push, so the local hook stays the first line of enforcement.

If GitHub offers commit metadata restrictions for the repository, also apply the pattern from the hook as a **commit message must match** rule. It rejects a bad push before it lands.
