# Environment

Agents usually run inside an AgentFoundry sandbox. Before answering questions about the sandbox, mounts, SSH, VS Code, logins or agent data, read [architecture](docs/architecture.md) and [usage](docs/usage.md) and check the live environment. Do not answer from general knowledge.

# Documentation

- **Be concise.** Use the fewest words that preserve meaning, constraints and rationale. Prefer diagrams for relationships, tables for comparisons and bullets for lists. Skip prose that repeats a visual.
- **Write for reuse.** Describe the project and its workflows without first-person narration. Use direct instructions for procedures.
- **Keep each document focused.** Include only what answers the reader’s question. Link to the document that owns related details.
- **Separate design from planning.** The README introduces the project. Architecture explains components, boundaries and decisions. Plans and roadmaps own milestones, tasks, checkboxes and progress.
- **Review before finishing.** Cut repetition, move misplaced content and verify affected links.

# Testing

Use red/green TDD. Watch each new test fail for the expected reason before making it pass; never weaken a test to get there. If it passes immediately, break the code briefly to prove it can fail.

Run `make check` before finishing. See [Tests and linting](docs/contributing.md#tests-and-linting).

# Commits

Use [Conventional Commits](docs/contributing.md#commit-messages). Enable the versioned hook in a trusted clone with `git config --local core.hooksPath .githooks`.
