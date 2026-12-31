# Environment

Agents usually run inside an AgentFoundry sandbox. Before answering questions about the sandbox, mounts, SSH, VS Code, logins or agent data, read [architecture](docs/architecture.md) and [usage](docs/usage.md) and check the live environment. Do not answer from general knowledge.

For parallel sessions, task worktrees, handoffs and project services, follow the [agent workflow](docs/usage.md#agent-workflow).

# Documentation

- **Be concise.** Use the fewest words that preserve meaning, constraints and rationale. Prefer diagrams for relationships, tables for comparisons and bullets for lists. Skip prose that repeats a visual.
- **Write for reuse.** Describe the project and its workflows without first-person narration. Use direct instructions for procedures.
- **Keep each document focused.** Include only what answers the reader’s question. Link to the document that owns related details.
- **Separate design from planning.** The README introduces the project. Architecture explains components, boundaries and decisions. Plans and roadmaps own milestones, tasks, checkboxes and progress.
- **Review before finishing.** Cut repetition, move misplaced content and verify affected links.

# Testing

Use red/green TDD. Watch each new test fail for the expected reason before making it pass; never weaken a test to get there. If it passes immediately, break the code briefly to prove it can fail.

Write only tests that capture real behavior:

- Test what a user or caller relies on, through `af`'s interface. Each test must catch a bug someone could plausibly introduce.
- Check outcomes, not implementation. Assert an exact command line only for an external contract the stand-ins cannot enforce, such as `sbx` flags.
- Skip tests that restate the code, test the stand-ins or cover wiring without logic. Prefer one end-to-end outcome over several intermediate steps.
- Put behavior that stand-ins cannot reach in a [real-system check](docs/contributing.md#real-system-checks) or the [validation plan](docs/validation-plan.md), not in Bats.

Run `make check` before finishing. See [Tests and linting](docs/contributing.md#tests-and-linting).

# Workflow

Never push to `main` or merge a pull request: work on a branch and open a pull request for a human to merge, as the [workflow](docs/contributing.md#workflow) describes.

@docs/contributing.md

# Commits

Use [Conventional Commits](docs/contributing.md#commit-messages). Enable the versioned hook in a trusted clone with `git config --local core.hooksPath .githooks`.
