# Use AgentFoundry

## Host setup

The host runs Docker SBX, Git, and OpenSSH. The sandbox runs the agents. The tested host is Apple silicon macOS with SBX v0.57.0.

If Git or Homebrew is missing, install the Apple Command Line Tools with `xcode-select --install` and follow the [Homebrew installation guide](https://brew.sh/). Then install SBX and set up SSH:

```sh
brew trust docker/tap
brew install docker/tap/sbx
sbx version
sbx login
sbx setup ssh
```

Follow the browser sign-in if prompted. For SSH cleanup, `sbx setup ssh remove` removes the SBX-managed SSH configuration. See the [SBX install guide](https://docs.docker.com/sandboxes-cli/install/) and [SSH setup](https://docs.docker.com/sandboxes-cli/integrations/).

### Add `af` to PATH

From the root of a trusted AgentFoundry checkout, add its `bin` directory to the current shell:

```sh
export PATH="$(pwd -P)/bin:$PATH"
af --help
```

For future macOS terminal sessions, add the following line to `~/.zshrc`, replacing the example with the absolute path to the checkout:

```sh
export PATH="/path/to/agent-foundry/bin:$PATH"
```

Open a new terminal or run `source ~/.zshrc`. Keep the script and kits together in the checkout.

## Use cases

Run `af` from the directory that should contain `af-mounts/`. Choose a launch directory outside the project tree if you want the workdir and persistent data to be reachable only through their individual mounts.

| Mode | When to use it | Command |
|---|---|---|
| Collaborative | Work side by side with an agent. The sandbox mounts your folder read-write, so both sides see pending edits. | `af --collab ./projects/project-a` |
| Delegated (default) | Give an agent a separate workdir. On first start, `af` clones from the local Git checkout at its current branch and commit. Pending source edits stay in the original folder. | `af ./projects/project-a` or `af --delegate ./projects/project-a` |

Both modes require a project directory. Sandbox names use the normalized directory name plus `-collab` or `-delegate`, for example `project-a-collab`.

Each mode gets its own sandbox. The SBX terminal opens in `~/workspace`, where both modes expose `project-a_workdir` and `project-a_persistentdir`. The latter shares `./af-mounts/project-a_persistent/` on the host. See [environment management](architecture.md#environment-management) for the full layout.

Run `af --help` for the CLI options. Start an agent in the printed workdir from the SBX terminal or use the printed SSH command. Before signing in, check the [host policy](architecture.md#host-policy).

For VS Code Remote SSH, create the sandbox with the `foundry-vscode` kit, connect to the printed hostname, such as `project-a-collab.sbx`, and open the printed workdir. Install agent extensions in the remote window so they run in the sandbox. To install them on every sandbox automatically, add their IDs to `remote.SSH.defaultExtensions` in your VS Code **User** settings on the Mac:

```json
"remote.SSH.defaultExtensions": ["anthropic.claude-code", "openai.chatgpt"]
```

Settings in the **Remote** tab are stored in the VM and are lost when the sandbox is recreated.

## Add a tool kit

Pass `--kit <ref>` when creating a sandbox. A bare name looks for a directory with that name in AgentFoundry's bundled `kits/`. Use an explicit path such as `./my-kit` to load a local kit from the launch directory. Absolute paths and SBX Git or OCI references also work. Combine mixins with commas or repeated `--kit` flags. AgentFoundry adds `foundry-mounts` automatically.

To install both agents in one new sandbox, run this from the parent directory of the AgentFoundry checkout:

```sh
af --collab --kit foundry-codex,foundry-claude ./agent-foundry
```

Pass one kit name for a single agent. The [Codex kit](../kits/foundry-codex/foundry-codex.yaml) bundles the complete Codex package. The [Claude Code kit](../kits/foundry-claude/foundry-claude.yaml) bundles the native Claude CLI. The [VS Code kit](../kits/foundry-vscode/foundry-vscode.dockerfile) adds the linker cache that VS Code Server's prerequisite check requires; the base image omits it.

SBX fixes the kit composition at creation. Reopen an existing sandbox with `af` and the project target. Use `--recreate` to change its kits.

## Sign in to the agents

From the same launch directory on your Mac, run the login for each installed agent:

```sh
af --collab --codex-login ./agent-foundry
af --collab --claude-login ./agent-foundry
```

| Agent | Browser step |
|---|---|
| Codex | Open the printed URL on your Mac. Keep the terminal open while SSH forwards the browser callback on local port `1455`. |
| Claude Code | Open the printed URL on your Mac. Paste the browser's authorization code back into the terminal when prompted. |

Use `--delegate` or omit the mode flag for a Delegated sandbox. Login flags also work during creation alongside the corresponding `--kit` flags.

After signing in, open the SBX terminal and check both CLIs from the mounted workdir:

```sh
cd ~/workspace/agent-foundry_workdir
codex --version
claude --version
```

Run `codex` or `claude` to start a session. Use `codex resume --last` or `claude --continue` to continue a saved session.

## Resume and manage

Run the same command from the same launch directory to reuse the mounts. Delegated mode preserves the managed checkout's current branch and edits. When the sandbox is stopped, SSH starts it. Older sandboxes created with mounts under `/workspace` retain those paths, which `af` prints on reuse.

```sh
sbx ls
sbx inspect project-a-collab
sbx stop project-a-collab
```

To replace a sandbox, pass `--recreate` and list the kits you want in the replacement. To include both agents, run this from the same launch directory:

```sh
af --collab --recreate --kit foundry-codex,foundry-claude ./agent-foundry
```

`--recreate` removes the existing VM without another prompt, including its running sessions and VM-local files such as provider logins. Save any sandbox-only data you want to keep before running it. The host workdir and persistent directory survive. If the sandbox is absent, `af` creates it normally.

If a setup was interrupted and reports a stale lock, check that no `af` process is using the reported directory, then remove the empty lock with `rmdir` and retry.
