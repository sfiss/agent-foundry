# Workspace validation plan

Use AgentFoundry itself to test the [implementation plan](implementation-plan.md). Record the commit, host OS, SBX version and any manual fixes for each run.

## Verified local baseline

The working tree based on `e6e471a` was exercised on Apple silicon macOS 26.6.2 with SBX v0.57.0.

| Area | Observed result |
|---|---|
| Workspace | Collaborative opened the host checkout. Delegated seeded the local commit without source edits and preserved its own branch and edits on reuse. Both modes saw the shared persistent file. |
| Agents | Codex 0.180.0 and Claude Code 2.1.352 loaded together. Codex's background server started from the complete package. Both browser sign-in flows were exercised. |
| Replacement | A disposable sandbox was recreated with a different kit. Its workdir and persistent files survived, and the replacement loaded the requested kit. |
| VS Code | Remote SSH opened the Collaborative workdir and ran the Claude Code extension in the VM. VS Code Server's prerequisite check first failed because the base image lacks `/etc/ld.so.cache`; running `ldconfig` in the VM fixed it. The `foundry-vscode` kit packages that fix. |
| Isolation checks | SSH opened the intended VM. The sandbox reported its own Docker engine and no forwarded SSH agent socket. The active network policy used a deny fallback with development and provider allow rules. |

## Before dogfooding

- [ ] Setup uses only the documented host prerequisites and changes. Agent backends, project dependencies and services run inside the sandbox.

- [x] Open the Collaborative workdir with VS Code Remote SSH and verify round-trip edits.
- [ ] Create a sandbox with the `foundry-vscode` kit and confirm VS Code connects without a manual fix.
- [ ] The sandbox cannot access the host Docker socket, unrelated host files or another project’s VM.
- [ ] Allowed endpoints work, denied destinations stay blocked, forwarded ports bind only to loopback and host SSH agent forwarding is disabled.
- [ ] Only project-scoped credentials are available. Master keys and deployment credentials stay outside the VM.

## Daily workflow

- [ ] Make a real change to AgentFoundry’s setup inside the sandbox.
- [ ] Confirm VS Code and T3 Code see the mounted workdir and T3 Code can start, monitor and steer both agents.
- [ ] A second agent reviews the local commit and Markdown handoff in another worktree without a remote push.
- [ ] Start the Compose test service on the private engine and reach it through the forwarded port.
- [ ] Restart the sandbox. Confirm working files persist and resume the documented sessions.
- [ ] GitHub Actions checks the pull request independently on a GitHub-hosted runner.

## Clean rebuild

- [ ] Run `af` without a project target and confirm it returns a usage error without creating directories. Then pass a target in a subdirectory and verify `af-mounts/` is created in the launch directory.
- [ ] Use `af` from a clean host checkout of the setup commit to start a separately named Delegated environment. Confirm it mounts only the managed workdir and persistent directory.
- [ ] Use a local branch with an unpushed commit and an uncommitted edit to verify Delegated first-start behavior. Confirm the managed workdir starts on the same branch and commit, and the pending edit stays in the source directory.
- [ ] Compare both modes against the [mount layout](architecture.md#environment-management). Verify a file in the persistent directory is visible in both modes while workdir edits stay with their respective host directories.
- [ ] Confirm the image supplies the pinned tools. Compare tool versions and workspace layout. Repeat the isolation and local workflow checks in the new sandbox.
- [ ] With the Codex kit selected, run `codex app-server daemon start` in the fresh sandbox and verify it starts without a separate install.
- [ ] Start each environment again with an uncommitted edit. Confirm each reuses its own sandbox and both mounts. Check that the Delegated workdir keeps its branch and edits after the host switches branches.
- [ ] Complete the baseline without a gateway, telemetry backend, browser IDE, custom daemon or self-hosted runner.

## Recovery and cleanup

- [ ] Use `af --recreate` to replace a disposable sandbox with a different kit and the same host mounts. Verify local commits, staged and unstaged edits, untracked files, and persistent files survive. Check that host directory deletion is explicit and unrelated host configuration is intact.
- [ ] Restore an independent backup into a disposable workspace. Compare branches, worktrees, uncommitted changes and persistent files. Verify recovery separately for any sandbox-only state covered by the backup.

## Optional integrations

- [ ] For browser access, check extensions, workspace paths, agent execution and port forwarding.
- [ ] For a pass-through gateway, test native authentication, API compatibility and streaming with each harness.
