# Environment

Agents usually run inside an AgentFoundry sandbox. Before answering questions about the sandbox, mounts, SSH, VS Code, logins or agent data, read [architecture](docs/architecture.md) and [usage](docs/usage.md) and check the live environment. Do not answer from general knowledge.

For parallel work, see [Parallel work](#parallel-work) and [Reviews and handoffs](docs/contributing.md#reviews-and-handoffs). For services, see [Run project services](docs/usage.md#run-project-services).

# Documentation

- **Be concise.** Use the fewest words that preserve meaning, constraints and rationale. Prefer diagrams for relationships, tables for comparisons and bullets for lists. Skip prose that repeats a visual.
- **Write for reuse.** Describe the project and its workflows without first-person narration. Use direct instructions for procedures.
- **Keep each document focused.** Include only what answers the reader’s question. Link to the document that owns related details.
- **Separate design from planning.** The README introduces the project. Architecture explains components, boundaries and decisions. The backlog owns open work. Pull requests own plans, results and progress, so do not add plan, spec or validation documents.
- **Review before finishing.** Cut repetition, move misplaced content and verify affected links.

# Testing

Use red/green TDD. Watch each new test fail for the expected reason before making it pass; never weaken a test to get there. If it passes immediately, break the code briefly to prove it can fail.

Write only tests that capture real behavior:

- Test what a user or caller relies on, through `af`'s interface. Each test must catch a bug someone could plausibly introduce.
- Check outcomes, not implementation. Assert an exact command line only for an external contract the stand-ins cannot enforce, such as `sbx` flags.
- Skip tests that restate the code, test the stand-ins or cover wiring without logic. Prefer one end-to-end outcome over several intermediate steps.
- Put behavior that stand-ins cannot reach in a [real-system check](docs/contributing.md#real-system-checks) or the pull request's walkthrough, not in Bats.

Run `make check` before finishing. See [Tests and linting](docs/contributing.md#tests-and-linting).

# Workflow

Never push to `main` or merge a pull request: work on a branch and open a pull request for a human to merge, as the [workflow](docs/contributing.md#workflow) describes.

## Parallel work

The project checkout is shared by every session and, in Collaborative mode, is the human's own checkout: its branch decides the `af` and Paseo plugin code the host runs. Keep it on `main` and only fast-forward it, with `git pull --ff-only` while it is on `main` and clean. Otherwise leave it and tell the human. Switch its branch only when the human asks, for example to work on a branch together or to test it by hand, and switch back to `main` when they are done.

Give each task its own worktree and branch, started from `origin/main`, so it never builds on another session's work:

```sh
git fetch origin
wt=~/workspace/agent-foundry_persistentdir/worktrees/$SANDBOX_NAME
git worktree add "$wt/<task>" -b <branch> origin/main
```

Run one session per worktree, and run `make check`, commits and pushes there. A session's subagents may share its worktree when they only read or edit while it waits; give a subagent that edits concurrently or opens its own pull request its own worktree and branch. Once the human says the pull request is merged, the session that opened it cleans up as in step 5 of the [workflow](docs/contributing.md#workflow).

To clear leftovers when asked, list local branches whose pull requests are merged and worktrees whose branch is gone (`git worktree prune` drops those with a missing folder). Remove each only after checking that it is merged and has no uncommitted changes. `git branch -D` refuses a branch that a worktree has checked out.

@docs/contributing.md

# Commits

Use [Conventional Commits](docs/contributing.md#commit-messages). Enable the versioned hook in a trusted clone with `git config --local core.hooksPath .githooks`.
