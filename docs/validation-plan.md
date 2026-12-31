# Workspace validation plan

Use AgentFoundry itself to test the [implementation plan](implementation-plan.md). Record the commit, host OS, SBX version and any manual fixes for each run. The [real-system checks](contributing.md#real-system-checks) automate the isolation, network, credential, `--recreate`, VS Code prerequisite and port checks.

## Verified local baseline

The working tree based on `7adc6b9` was exercised on Apple silicon macOS 26.6.2 with SBX v0.57.0.

| Area | Observed result |
|---|---|
| Workspace | Collaborative opened the host checkout. Delegated seeded the local commit without source edits and preserved its own branch and edits on reuse. Both modes saw the shared persistent file. |
| Agents | Codex 0.180.0 and Claude Code 2.1.352 loaded together. Codex's background server started from the complete package. Both browser sign-in flows were exercised. |
| Replacement | A disposable sandbox was recreated with a different kit. Its workdir and persistent files survived, and the replacement loaded the requested kit. |
| VS Code | Remote SSH opened the Collaborative workdir and ran the Claude Code extension in the VM. VS Code Server's prerequisite check first failed because the base image lacks `/etc/ld.so.cache`; running `ldconfig` in the VM fixed it. The `foundry-vscode` kit packages that fix. |
| Isolation checks | SSH opened the intended VM. The sandbox reported its own Docker engine and no forwarded SSH agent socket. The active network policy used a deny fallback with development and provider allow rules. |

The restructured `af` on `fix/af-review` (`3c659f7`) was then exercised with real SBX on the same macOS host. Delegated mode was not rerun.

| Area | Observed result |
|---|---|
| Collaborative | `af` created and reused `agent-foundry-collab` with a data mount. Claude Code and Codex data live in the data directory. |
| Replacement | After `--recreate` with a different selection, the Claude Code login survived. |
| VS Code | A sandbox created with the VS Code kit connected without a manual fix. |
| Isolation | The Docker socket served the sandbox's own engine. Only the workdir, persistent and data directories were mounted from the host. The VM sat on a point-to-point `/31` link with the gateway as its only neighbor; reaching another project's VM was not tried. |
| Network | The policy allowed 200 hosts with a deny fallback. GitHub, npm, PyPI and the Anthropic API worked. Other domains and raw IPs returned 403, and direct connections, DNS and host ports carried no traffic. No SSH agent socket was present. `sbx port publish` bound the host side to `127.0.0.1` only and reached a server in the sandbox. |
| Credentials | No cloud, cluster, registry or Git credentials were present apart from the agent logins in the data directory. `GH_TOKEN` was a placeholder that GitHub rejected, and the proxy injected no GitHub credential. Set a repository-scoped token with `sbx secret set github` before pushing. |
| GitHub token | After `af github-token` stored a repository-scoped token in the Keychain, the sandbox pushed to `origin`, and GitHub denied a push to another repository of the same account. `GH_TOKEN` in the VM stayed a placeholder. |

The Paseo PoC (`3e9a6e4` to `8dad25c`) was exercised with Paseo Desktop 0.23.0 on an Apple silicon macOS host, using a throwaway Collaborative sandbox. Kit and refusal details were also checked in local containers. Open items stay in the [Paseo validation checklist](paseo.spec.md#5-validation-checklist).

| Area | Observed result |
|---|---|
| Boot | The kit's daemon started on create, `--recreate` and an SSH start after `sbx stop`. It listened on `127.0.0.1:6767` only, with the relay off and no connected hosts. In the kit image, `/opt/paseo` was not writable by the agent user. |
| Registration | `af --with paseo` registered the sandbox on the Desktop daemon once. It came online with the sandbox's own server ID, and the app listed it as a host with Claude Code and Codex. |
| Refusal | With every provider off and the `af` plugin required, `paseo run` on the control daemon was refused, but it still created a project. In containers, each layer refused on its own, and so did sending to an existing agent. Routed launches were not blocked. |
| Sessions | After `af login … --mode collaboration`, Codex and Claude Code sessions ran in the sandbox. Two worktree workspaces landed in `<project>_persistentdir/worktrees/<sandbox>/`. |
| Persistence | Sessions, worktrees and the registration survived closing the app, restarting either daemon and `--recreate`. Sessions resumed with their history. |
| Create | After `af setup paseo` (`f949fca`), a Collaborative sandbox with Claude Code and Codex was created from the plugin's Sandboxes screen. The `af` output streamed into the app and ended with the registration on the Desktop daemon. |

The [commit authors](usage.md#commit-authors) (`d6d2d79`) were exercised in a throwaway Collaborative sandbox on the macOS host, checked with `git log --all --format='%an <%ae> | %cn <%ce>'`.

| Area | Observed result |
|---|---|
| Claude Code | Commits from a shell, VS Code and Paseo had Claude Code as author and the human as committer. |
| Codex | A commit from a shell had Codex as author and the human as committer. VS Code and Paseo were not tried. |
| Human | A commit from a sandbox shell, without an agent, had the human as author and committer. |

Listing and removing sandboxes (`2785068`) was exercised on the macOS host with SBX and Paseo Desktop 0.23.0.

| Area | Observed result |
|---|---|
| `test/host-smoke` | Passed. `af ls` showed the sandbox as running, then as stopped after `sbx stop`. `af rm` removed it and its Paseo host and kept the agent data. |
| Terminal | `af ls` listed the launch directory's sandboxes and left out one from another directory. Without `--mode`, `af rm` removed nothing and named the right command. A removal left the other sandboxes, their hosts and all folders and records in place. |
| App | A sandbox was created, shown in the overview and details, kept after a cancelled removal and removed after a confirmed one. After `sbx rm --force`, the overview showed it as missing and **Remove** cleared its host. |

## Before dogfooding

- [ ] Setup uses only the documented host prerequisites and changes. Agent backends, project dependencies and services run inside the sandbox.

- [x] Open the Collaborative workdir with VS Code Remote SSH and verify round-trip edits.
- [x] Create a sandbox with `--with vscode` and confirm VS Code connects without a manual fix.
- [ ] Confirm the CLIs and VS Code extensions write logins and sessions to the data directory, and that both survive `--recreate`.
- [x] The sandbox cannot access the host Docker socket, unrelated host files or another project’s VM.
- [x] Allowed endpoints work, denied destinations stay blocked, forwarded ports bind only to loopback and host SSH agent forwarding is disabled.
- [x] Only project-scoped credentials are available. Master keys and deployment credentials stay outside the VM.

- [x] Store a GitHub token with `af github-token` on macOS. Confirm that the sandbox can push to the origin repository but not to another one, and that the token is absent from the VM.

## Daily workflow

- [x] Make a real change to AgentFoundry’s setup inside the sandbox.
- [x] A second agent reviews the local commit and Markdown handoff in another worktree without a remote push.
- [x] Start the Compose test service on the private engine and reach it through the forwarded port.
- [ ] Restart the sandbox. Confirm working files persist and resume the documented sessions.
- [x] GitHub Actions checks each push to `main` independently on GitHub-hosted runners.
- [x] Commit once from Claude Code, started from a shell, VS Code and Paseo, and once from Codex in a shell. Confirm the [harness as author](usage.md#commit-authors) and the human as committer.
- [ ] Do the same from Codex in VS Code and through Paseo.

## Clean rebuild

- [ ] Run `af` without a project target and confirm it returns a usage error without creating directories. Then pass a target in a subdirectory and verify `af-mounts/` is created in the launch directory.
- [ ] Use `af` from a clean host checkout of the setup commit to start a separately named Delegated environment. Confirm it mounts only the managed workdir and persistent directory.
- [ ] Use a local branch with an unpushed commit and an uncommitted edit to verify Delegated first-start behavior. Confirm the managed workdir starts on the same branch and commit, and the pending edit stays in the source directory.
- [ ] Compare both modes against the [mount layout](architecture.md#environment-management). Verify a file in the persistent directory is visible in both modes while workdir edits stay with their respective host directories.
- [ ] Confirm the image supplies the pinned tools. Compare tool versions and workspace layout. Repeat the isolation and local workflow checks in the new sandbox.
- [ ] With the Codex kit selected, run `codex app-server daemon start` in the fresh sandbox and verify it starts without a separate install.
- [ ] Start each environment again with an uncommitted edit. Confirm each reuses its own sandbox and both mounts. Check that the Delegated workdir keeps its branch and edits after the host switches branches.
- [ ] Run `af` on a Linux host with SBX, using the Secret Service for the GitHub token. Containers cover only the tests: bash 3.2 on Alpine and a real GNOME Keyring on Debian.
- [ ] Complete the baseline without a gateway, telemetry backend, browser IDE, custom daemon or self-hosted runner.

## Recovery and cleanup

- [ ] Use `af --recreate` to replace a disposable sandbox with a different kit and the same host mounts. Verify local commits, staged and unstaged edits, untracked files, and persistent files survive. Check that host directory deletion is explicit and unrelated host configuration is intact.

## Optional integrations

- [ ] For browser access, check extensions, workspace paths, agent execution and port forwarding.
- [ ] For a pass-through gateway, test native authentication, API compatibility and streaming with each harness.
