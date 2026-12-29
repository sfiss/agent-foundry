# Implementation plan

**AgentFoundry is its own first project.** Bootstrap one workspace from the host, develop the setup inside it, then use the resulting commit to create a second workspace from scratch.

## 1. Bootstrap the first workspace

- [x] Document the tested runtime and [macOS setup](usage.md#host-setup).
- [x] Create the first Collaborative sandbox with two mounts. Verify SSH and access to the working checkout.
- [x] Install Codex and Claude Code in one sandbox and exercise native browser sign-in for each agent.
- [x] Verify VS Code Remote SSH. Add the `foundry-vscode` kit for its prerequisites.
- [x] Complete the [isolation, network and credential checks](validation-plan.md#before-dogfooding).

**Start dogfooding here.** Make the next AgentFoundry change inside this workspace. Keep sandbox creation, policy enforcement and recovery on the trusted host.

## 2. Build the daily workflow inside AgentFoundry

- [x] Set up per-task Git worktrees and shared Markdown handoffs. Use one session to implement a setup improvement and another to review it locally. See [agent workflow](usage.md#agent-workflow).
- [x] Exercise the private Docker engine with a small Compose test service and a loopback-only forwarded port. See [run project services](usage.md#run-project-services).
- [x] Add a local Conventional Commits hook and a GitHub Actions check for new commits.
- [x] Add the GitHub ruleset that blocks force pushes and deletion of `main`. See [GitHub enforcement](contributing.md#github-enforcement).
- [x] Add local ShellCheck and bash 3.2 `af` tests, with linting enforced by a pre-commit hook. See [contributing](contributing.md#tests-and-linting).
- [x] Add GitHub Actions checks for scripts on GitHub-hosted Linux and macOS runners. See [workflow](contributing.md#workflow).
- [x] Add a documentation check for relative links and anchors. See [tests and linting](contributing.md#tests-and-linting).

## Orchestration proof of concept

Run agent sessions through Paseo, one daemon per sandbox, before continuing with phases 3 and 4. The [Paseo spec](paseo.spec.md#4-implementation-plan) owns the tasks and the [validation checklist](paseo.spec.md#5-validation-checklist).

## 3. Capture the working setup in Git

Automate the steps repeated during dogfooding. Keep the native commands in the setup guide.

| Runs from | Deliverable | Responsibility |
|---|---|---|
| Host | Thin `af` CLI and native SBX configuration | Prepare project directories, seed Delegated workdirs with Git and create or reuse sandboxes through SBX. |
| Sandbox image | Dockerfile and SBX kits | Package pinned agent and development tools. Evaluate sharing dependencies with a Dev Container. |
| Workspace | Rerunnable bootstrap script | Prepare worktrees and shared directories while preserving local changes. |
| Sandbox Docker engine | Compose configuration | Run project services in containers. Package optional browser interfaces in the sandbox if adopted. |

- [ ] Separate versioned defaults from machine-specific settings and credentials. Document required inputs and manual sign-ins.
- [x] Implement `af --mode collaboration <projectdir>` and `af [--mode delegation] <projectdir>` with a required project directory argument. Resolve it from the launch directory and create `./af-mounts/` there. Follow the [mount layout](architecture.md#environment-management).
- [x] Prepare host directories before creating the sandbox. Seed the Delegated workdir on first start, check both kit mount targets on reuse and print the SSH address and workdir.
- [x] Select bundled kits with `--mode` and `--with claude,codex,vscode` instead of passing SBX kit references through. Record the selection on the host.
- [x] Keep each sandbox's agent logins and sessions in a host data mount, pointed at with `CLAUDE_CONFIG_DIR` and `CODEX_HOME`.
- [x] Move the first workspace's VM-local agent data into its data directory and recreate it with the data mount.
- [ ] Implement `--mode remote`.
- [x] Add `--recreate` and the `af login claude|codex` helpers. Document the [use cases and CLI](usage.md#use-cases).
- [ ] Reuse the same host provisioning when adding a control interface.
- [ ] Keep host helpers runnable with the documented prerequisites. Use an optional Taskfile or run extra tooling inside the workspace.
- [ ] Add host recipes as platforms are tested. Each recipe should list supported OS versions and architectures, install commands, runtime prerequisites and cleanup steps. Reuse the same workspace bootstrap. Where local SBX is unavailable, document a remote host or evaluate another runtime against the same validation plan.

## 4. Rebuild alongside the original

- [ ] Commit the setup from inside the first workspace. Use that commit from the host checkout. Review host-side scripts and policy changes before running them.
- [ ] From a clean host checkout of that commit, follow only the setup guide to start a separately named Delegated environment with its own workdir at the same commit.
- [ ] Run the [validation plan](validation-plan.md). Capture missing steps in the scripts or guide and repeat from a clean workspace.

Keep the original workspace intact until the replacement passes validation and all unfinished work is accounted for.
