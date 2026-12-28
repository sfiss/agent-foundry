# AgentFoundry

An opinionated, reproducible setup for secure, local-first, multi-agent software development.

AgentFoundry describes how developers and AI agents can share a persistent project workspace, resume sessions and review changes locally before pushing to GitHub. The setup uses existing tools, shared conventions and lightweight automation.

## Project status

**Design stage.** The architecture is documented. Implementation and [end-to-end validation](docs/validation-plan.md) are still pending.

## Design principles

- **Minimize operational ownership.** Self-host only when a specific need justifies the maintenance cost. The baseline should require no always-on AgentFoundry service.
- **Compose before building.** Keep native commands usable even when a script or Taskfile wraps them.
- **Keep the workspace at the center.** Project files, services and handoffs should outlive individual sessions.
- **Isolate by trust boundary.** Only mutually trusted agents share a sandbox. Worktrees separate edits. Use separate VMs when access must differ.
- **Stay local-first and remote-ready.** Start on one workstation and use SSH so the workspace can move later.
- **Keep tools replaceable.** Choose the editor, agent and model independently where possible. Connect directly to providers by default.

## Example workflow

One agent implements a feature in a Git worktree and shares the local commit ID and test results. A second agent reviews the commit in another worktree. A developer inspects the diff in VS Code before opening a pull request for GitHub Actions to test.

## Explore the design

- [Workspace architecture](docs/architecture.md) covers the host, project sandbox, optional browser interfaces and local collaboration.
- [Model access and observability](docs/architecture.md#model-access-and-observability) shows where an optional pass-through gateway and telemetry could fit.
- [Technology choices](docs/architecture.md#technology-choices) explains the starting stack and which parts can wait.
