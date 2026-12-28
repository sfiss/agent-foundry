# Contributing

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for new commits. Write a subject as `type: description` or `type(scope): description`. Use `feat` for features, `fix` for fixes, and `docs` for documentation. Put `!` before the colon for a breaking change, or use a `BREAKING CHANGE:` footer.

```text
feat(cli): add sandbox recreation
fix(kit): install the complete Codex package
docs: explain Collaborative and Delegated modes
```

### Local enforcement

In a trusted AgentFoundry checkout, enable the versioned Git hook:

```sh
git config --local core.hooksPath .githooks
```

Git runs the hook before recording a commit. Configure it once per independent clone, including a Delegated checkout. Collaborative mode shares the host checkout's Git configuration. If the checkout already uses a custom hook path, integrate the [commit-msg check](../.githooks/commit-msg) there before replacing that setting.

### GitHub enforcement

The `Conventional Commit messages` workflow job checks each commit introduced by a pull request. After its first run on GitHub, configure a ruleset for the default branch that requires a pull request and this status check. Local hooks can be bypassed, so branch enforcement belongs on GitHub too. [GitHub rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)

If GitHub offers commit metadata restrictions for the repository, apply the pattern from the hook as a **commit message must match** rule. This also covers commit messages created when GitHub merges a pull request. With squash merges, set the default squash message to the pull request title and use a Conventional Commit title. [GitHub squash settings](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/configuring-commit-squashing-for-pull-requests)
