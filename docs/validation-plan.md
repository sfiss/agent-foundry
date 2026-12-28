# Workspace validation plan

Validate the [target architecture](architecture.md) on one real project using the installed SBX version.

## Baseline workflow

- [ ] Connect VS Code and T3 Code to the same sandbox files.
- [ ] Exchange a local commit and a Markdown handoff between two agents without pushing.
- [ ] Start project services and run tests using the sandbox Docker engine.
- [ ] Complete the workflow without a gateway, telemetry backend, browser IDE, custom daemon or self-hosted runner.

## Isolation and recovery

- [ ] Confirm the sandbox cannot access the host Docker socket, unrelated host files or another project’s VM.
- [ ] Verify allowed and denied destinations, forwarded ports, credential scope and disabled SSH agent forwarding.
- [ ] Restart the sandbox and resume sessions with working files intact.
- [ ] Restore worktrees, uncommitted changes and session state from an independent backup.
- [ ] Run pull request checks on GitHub-hosted runners and confirm deployment credentials stay outside the sandbox.

## Optional integrations

- [ ] For browser access, check extensions, workspace paths, agent execution and port forwarding.
- [ ] For a pass-through gateway, test native authentication, API compatibility and streaming with each harness.
