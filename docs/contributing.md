# Contributing

## Workflow

Develop trunk-based: commit to `main` and push after `make check` passes. Use a short-lived branch only for a change that needs validation on the host before it lands, and merge it once validated. Pull requests are optional.

GitHub Actions runs on each push to `main` and on pull requests:

| Workflow | Job | Checks |
|---|---|---|
| [Checks](../.github/workflows/checks.yml) | Lint and tests (Linux containers) | `make check` on `ubuntu-latest` |
| | Tests (macOS bash 3.2) | `bats test` on `macos-15-intel` with the system `/bin/bash` and jq |
| [Commit policy](../.github/workflows/commit-messages.yml) | Conventional Commit messages | Each new commit's subject |

Fix a failing run on `main` before pushing other work.

## Tests and linting

| Command | Checks | Requires |
|---|---|---|
| `make lint` | ShellCheck over the shell scripts in `bin/`, `.githooks/`, `kits/` and `test/`, Bats checks that cannot fail, and [relative links and anchors](../test/doc-links) in tracked Markdown. | ShellCheck or Docker, and Python 3 |
| `make test` | The [`af` tests](../test/af.bats) and [link check tests](../test/doc-links.bats) under bash 3.2, the version macOS ships, then on Debian with a real Secret Service, including [its own tests](../test/secret-service.bats). | Docker |
| `make typecheck` | The [Paseo plugin](../paseo-plugin/) against its pinned SDK. Paseo compiles the plugin itself, so this check is the only one before install. | Docker |
| `make check` | All three. | Docker |

The tests replace `sbx` and `ssh` with [stand-ins](../test/stubs/), so they need no sandbox. Tests of the GitHub token replace `uname`, `security` and `secret-tool` with [secret store stand-ins](../test/stubs-secrets/). Paseo tests use a [`paseo` stand-in](../test/stubs-paseo/paseo) or remove any `paseo` from PATH, so a real Paseo daemon is never changed. On macOS, `bats test` runs them with the system bash, jq, Git and Python 3. Real SBX behavior stays in the [validation plan](validation-plan.md).

Confirm that each new test fails without the change it covers. In Bats tests, end each `[[ ]]`, `(( ))` or `! command` check with `|| false`. Bash 3.2 ignores the first two when they fail before the last line of a test, and every bash version ignores the third. `make lint` rejects checks that omit it. [Bats gotchas](https://bats-core.readthedocs.io/en/stable/gotchas.html)

The versioned pre-commit hook runs `test/lint` when a commit changes a file under `bin/`, `.githooks/`, `kits/` or `test/`, and `test/doc-links` when it changes a Markdown file or deletes or renames any file. Enable it with the commit-message hook below.

## Real-system checks

These scripts cover what the stand-ins cannot. Neither runs in CI, which has no SBX.

| Script | Run | Checks |
|---|---|---|
| [`test/sandbox-checks`](../test/sandbox-checks) | Inside a sandbox, from the project workdir | The sandbox's own Docker engine, only the project mounts, no SSH agent or host credentials, allowed and denied endpoints, no proxy bypass, and the GitHub token's push access. Set `AF_CHECK_DENIED_REPO=<owner>/<name>` to check a repository the token must not push to. |
| [`test/host-smoke`](../test/host-smoke) | On the host with SBX | Creates a throwaway `af-smoke-<pid>-collab` sandbox, reuses it, recreates it with agent data kept, checks the VS Code kit's prerequisite, the Paseo daemon on loopback only, and a Compose service behind a loopback-only published port, then removes it. With a Paseo daemon on the host, it also checks the sandbox's registration and removes it. |

Run both after changing `af`, a kit, the base image, SBX or the network policy. The denied-endpoint check requests `example.com`; without a rule for it, SBX blocks it and leaves a pending approval on the host. Dismiss it with `sbx policy approval respond <id> --option dismiss`. Browser sign-in and the VS Code window stay manual.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for new commits. Write a subject as `type: description` or `type(scope): description`. Use `feat` for features, `fix` for fixes, and `docs` for documentation. Put `!` before the colon for a breaking change, or use a `BREAKING CHANGE:` footer.

```text
feat(cli): add sandbox recreation
fix(kit): install the complete Codex package
docs: explain Collaborative and Delegated modes
```

### Local enforcement

In a trusted AgentFoundry checkout, enable the versioned Git hooks:

```sh
git config --local core.hooksPath .githooks
```

Git runs the hooks before recording a commit. Configure it once per independent clone, including a Delegated checkout. Collaborative mode shares the host checkout's Git configuration. If the checkout already uses a custom hook path, integrate the [commit-msg check](../.githooks/commit-msg) there before replacing that setting.

### GitHub enforcement

The `Conventional Commit messages` job checks each commit pushed to `main` or added by a pull request. It reports after the push, so the local hook stays the first line of enforcement. Configure a ruleset for the default branch that blocks force pushes and deletion, without requiring pull requests. [GitHub rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)

If GitHub offers commit metadata restrictions for the repository, apply the pattern from the hook as a **commit message must match** rule. It rejects a bad push before it lands, including commits GitHub creates when merging a pull request. With squash merges, set the default squash message to the pull request title and use a Conventional Commit title. [GitHub squash settings](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/configuring-commit-squashing-for-pull-requests)
