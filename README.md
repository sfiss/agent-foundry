# AgentFoundry

An opinionated, reproducible setup for secure, local-first, multi-agent software development.

AgentFoundry runs agents and development tools in Docker SBX while keeping project checkouts on the execution host. Developers can work alongside agents, resume sessions and review changes locally before pushing to GitHub.

## Project status

**Working local CLI.** AgentFoundry runs on Apple silicon macOS with Docker SBX. `af` also runs on Linux, untested with real SBX. The `af` command provisions and reuses sandboxes. `--with` selects bundled kits for pinned Codex and Claude Code releases and VS Code Remote SSH, and agent logins and sessions persist on the host. Run agents in the SBX terminal, over SSH, in VS Code or through Paseo, with a worktree per task.

Start with [Use cases and CLI usage](docs/usage.md#use-cases). The guide covers [host setup](docs/usage.md#host-setup), [choosing tools](docs/usage.md#choose-tools), [sign-in](docs/usage.md#sign-in-to-the-agents), [GitHub access](docs/usage.md#connect-to-github), and [sandbox recreation](docs/usage.md#resume-and-manage).

## Design principles

- **Minimize operational ownership.** Self-host only when a specific need justifies the maintenance cost. The baseline should require no always-on AgentFoundry service.
- **Compose before building.** Keep native commands usable even when a script or Taskfile wraps them.
- **Keep the workspace at the center.** Project files, services and handoffs should outlive individual sessions.
- **Isolate by trust boundary.** Only mutually trusted agents share a sandbox. Worktrees separate edits. Use separate VMs when access must differ.
- **Stay local-first and remote-ready.** Start on one workstation and use SSH so the workspace can move later.
- **Keep tools replaceable.** Choose the editor, agent and model independently where possible. Connect directly to providers by default.

## Use cases

| Mode | Workflow |
|---|---|
| `local` | `af create local <dir>` mounts the folder you already work in. You and the agents edit the same files; agents use a worktree per task. |
| `clone` | `af create clone <url>` clones the repository inside the sandbox, into a folder `af` manages. |
| `empty` | `af create empty <name>` starts without a repository, for research and planning. |

Every sandbox has the same layout, and its folders stay on the host after the sandbox is removed. Sandboxes of the same project share a folder for handoffs and plans.

## Explore the design

- [Workspace architecture](docs/architecture.md) explains mounts, isolation, credentials, and session boundaries.
- [Contributing](docs/contributing.md) describes the workflow, tests and commit messages.
- [Backlog](docs/backlog.md) tracks open work.

## License

[PolyForm Noncommercial License 1.0.0](LICENSE) (`PolyForm-Noncommercial-1.0.0`). You may use, change and share AgentFoundry for any noncommercial purpose. Keep the license and the notice below with every copy.

Required Notice: Copyright 2026 Sebastian Fiß (https://github.com/sfiss)
