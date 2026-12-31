# Use AgentFoundry

## Host setup

The host runs Docker SBX, Git, OpenSSH and jq, plus Paseo for [`--with paseo`](#paseo). The sandbox runs the agents. The tested host is Apple silicon macOS with SBX v0.57.0. `af` also runs on Linux, which is untested with real SBX.

macOS 15 and later include jq. On Linux, install Git, OpenSSH and jq with the package manager and follow the SBX install guide below.

On macOS, if Git or Homebrew is missing, install the Apple Command Line Tools with `xcode-select --install` and follow the [Homebrew installation guide](https://brew.sh/). Then install SBX and set up SSH:

```sh
brew trust docker/tap
brew install docker/tap/sbx
sbx version
sbx login
sbx setup ssh
```

Follow the browser sign-in if prompted. For SSH cleanup, `sbx setup ssh remove` removes the SBX-managed SSH configuration. See the [SBX install guide](https://docs.docker.com/sandboxes-cli/install/) and [SSH setup](https://docs.docker.com/sandboxes-cli/integrations/).

### Paseo

Optional, for `--with paseo`. Install [Paseo Desktop](https://paseo.sh/) and its `paseo` command, at the version the [kit](../kits/foundry-paseo/package.json) pins or a later patch release. Check it with `paseo --version`. Its daemon is the control daemon that reaches each sandbox's daemon over `sbx setup ssh`. See the [Paseo spec](paseo.spec.md).

When `paseo` is on PATH, `af` registers each sandbox created with `--with paseo` as a connected host of the local daemon, once. Otherwise, and when the daemon is not running, it prints the `paseo host add` command.

With Paseo Desktop open, run this once from the directory where `af` should create `af-mounts/`, in a shell whose PATH reaches `sbx`, `jq`, `git`, `ssh` and `paseo`:

```sh
af setup paseo
```

It turns the local daemon into the control daemon, which runs no agents:

- **Providers:** every provider is switched off, replacing any other provider settings.
- **Plugin:** installs the [`af` plugin](../paseo-plugin/) from this checkout and marks it required, so the daemon does not start without it. The plugin refuses every launch, including providers a Paseo update adds. It accepts the Paseo version the kit pins and later patch releases. After an update to a new minor version, the daemon does not start until this checkout has a kit and plugin for it.
- **Sandbox creation:** records `af`'s path, the current directory and a PATH for the plugin. Paseo Desktop starts with a minimal PATH, so this one holds the folders of `sbx`, `jq`, `git`, `ssh`, `paseo` and the secret store tool, then the system folders.

`af setup paseo` checks the tools, the daemon, its version and any installed `af` plugin before changing anything. Run it again after pulling plugin changes, which reloads the plugin, to change the directory, or after moving one of those tools. Check the result with `paseo provider ls` and `paseo plugin ls`.

**Sandboxes** in the Paseo sidebar lists the sandboxes of that directory. **Details** shows one with its folders and tools, and [removes](#remove-a-sandbox) it after a confirmation.

To create one, select **New**, enter a project directory, choose the mode and tools, and select **Create**. The plugin runs `af --with paseo` with the chosen tools and streams its output. `af` registers the new sandbox, which then appears as a host. A run continues when you leave the screen, and **Runs** shows its output again. Quitting Paseo Desktop stops its daemon and can interrupt a running `af`; run the same create again. A plugin reload or daemon restart forgets past runs, not their sandboxes.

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

Open a new terminal or run `source ~/.zshrc`. Keep the script and kits together in the checkout. A symlink to `bin/af` from a directory already on PATH also works.

## Use cases

Run `af` from the directory that should contain `af-mounts/`. Choose a launch directory outside the project tree if you want the workdir and persistent data to be reachable only through their individual mounts.

| Mode | When to use it | Command |
|---|---|---|
| Collaborative | Work side by side with an agent. The sandbox mounts your folder read-write, so both sides see pending edits. | `af --mode collaboration ./projects/project-a` |
| Delegated (default) | Give an agent a separate workdir. On first start, `af` clones from the local Git checkout at its current branch and commit. Pending source edits stay in the original folder. | `af ./projects/project-a` or `af --mode delegation ./projects/project-a` |
| Remote | Planned. `af` accepts `--mode remote` and reports that it is not implemented yet. | — |

Both modes require a project directory. Sandbox names use the normalized directory name plus `-collab` or `-delegate`, for example `project-a-collab`.

Each mode gets its own sandbox. The SBX terminal opens in `~/workspace`, where both modes expose `project-a_workdir`, `project-a_persistentdir` and `project-a_data`. The persistent directory shares `./af-mounts/project-a_persistent/` across modes. The data directory holds the sandbox's agent logins and sessions in `./af-mounts/project-a-collab_data/` or `./af-mounts/project-a-delegate_data/`. See [environment management](architecture.md#environment-management) for the full layout.

Run `af --help` for the CLI options. Start an agent in the printed workdir from the SBX terminal or use the printed SSH command. Before signing in, check the [host policy](architecture.md#host-policy).

For VS Code Remote SSH, create the sandbox with `--with vscode`, connect to the printed hostname, such as `project-a-collab.sbx`, and open the printed workdir. Install agent extensions in the remote window so they run in the sandbox. To install them on every sandbox automatically, add their IDs to `remote.SSH.defaultExtensions` in your VS Code **User** settings on the host:

```json
"remote.SSH.defaultExtensions": ["anthropic.claude-code", "openai.chatgpt"]
```

Settings in the **Remote** tab are stored in the VM and are lost when the sandbox is recreated.

## Choose tools

AgentFoundry is opinionated: `af` installs only its bundled kits. Select them with `--with`, repeated or comma-separated. `foundry-mounts` is always added.

| `--with` | Kit | Adds |
|---|---|---|
| `claude` | [foundry-claude](../kits/foundry-claude/foundry-claude.yaml) | The native Claude Code CLI. |
| `codex` | [foundry-codex](../kits/foundry-codex/foundry-codex.yaml) | The complete Codex package. |
| `paseo` | [foundry-paseo](../kits/foundry-paseo/foundry-paseo.yaml) | The pinned Paseo CLI and a daemon on `127.0.0.1:6767`, started at boot, with its state in the data directory. `af` registers it with the host's [Paseo](#paseo). |
| `vscode` | [foundry-vscode](../kits/foundry-vscode/foundry-vscode.dockerfile) | The linker cache that VS Code Server's prerequisite check requires; the base image omits it. |

To create a sandbox with both agents and VS Code support, run this from the parent directory of the AgentFoundry checkout:

```sh
af --mode collaboration --with claude,codex,vscode ./agent-foundry
```

`af` records the selection in `af-mounts/.<sandbox>.config`. Later runs reuse it, so `--with` can be omitted. SBX fixes the kits at creation, so a different selection requires `--recreate`.

For each selected agent, `af` creates `.claude` or `.codex` in the data directory and points the agent at it with `CLAUDE_CONFIG_DIR` or `CODEX_HOME` in `/etc/sandbox-persistent.sh`. With `paseo`, it also exports `PASEO_HOME`, so the `paseo` CLI reaches the kit's daemon. Shells, SSH sessions and VS Code extensions pick up the setting. Use an agent's VS Code extension only when that agent is selected, so its data also lands in the data directory.

## Sign in to the agents

From the same launch directory on the host, run the login for each installed agent:

```sh
af login codex --mode collaboration ./agent-foundry
af login claude --mode collaboration ./agent-foundry
```

| Agent | Browser step |
|---|---|
| Codex | Open the printed URL in a browser on the host. Keep the terminal open while SSH forwards the browser callback on local port `1455`. |
| Claude Code | Open the printed URL in a browser on the host. Paste the browser's authorization code back into the terminal when prompted. |

Omit `--mode` for a Delegated sandbox. The sandbox must exist and include the agent. Logins are stored in the data directory and survive `--recreate`.

After signing in, open the SBX terminal and check both CLIs from the mounted workdir:

```sh
cd ~/workspace/agent-foundry_workdir
codex --version
claude --version
```

Run `codex` or `claude` to start a session. Use `codex resume --last` or `claude --continue` to continue a saved session.

## Connect to GitHub

SBX adds the project's GitHub token to the sandbox's GitHub requests, so the token never enters the VM. `af` keeps one token per repository in the host's secret store and points the project's sandboxes at it.

1. Add the project's GitHub `origin`.
2. Create a [fine-grained token](https://github.com/settings/personal-access-tokens/new) for only that repository, with read and write access to contents and pull requests, and to workflows if agents change CI.
3. From the launch directory, store it. `af` prompts for the token:
   ```sh
   af github-token ./agent-foundry
   ```
4. Run `af` for the project. The summary shows `GitHub: github.com/<owner>/<name>, token from the macOS Keychain`.

| Host | Secret store | Entry |
|---|---|---|
| macOS | Keychain, through `security` | Service `af-github`, account `github.com/<owner>/<name>` |
| Linux | A Secret Service such as GNOME Keyring, through `secret-tool` from `libsecret-tools` | Attributes `service=af-github`, `repo=github.com/<owner>/<name>` |

Each `af` run sets the sandbox's `github` secret to a host command that reads the entry, with `sbx secret set github --sandbox <sandbox> --command …`. SBX runs the command when it needs the token and refreshes it hourly by default. To rotate the token, run `af github-token` again. Checkouts of the same repository share the entry. Projects without a GitHub `origin` get no GitHub secret.

To remove a token, delete the entry with `security delete-generic-password -s af-github -a github.com/<owner>/<name>` or `secret-tool clear service af-github repo github.com/<owner>/<name>`, and remove the sandbox's secret with `sbx secret rm`.

Avoid a global SBX `github` secret. Every sandbox receives it, including those of other projects.

## Resume and manage

Run the same command from the same launch directory to reuse the mounts. Delegated mode preserves the managed checkout's current branch and edits. When the sandbox is stopped, SSH starts it. Older sandboxes created with mounts under `/workspace` retain those paths, which `af` prints on reuse. Sandboxes created before the data directory keep logins and sessions in the VM until recreated.

```sh
sbx ls
sbx inspect project-a-collab
sbx stop project-a-collab
```

To replace a sandbox, pass `--recreate`. Without `--with`, the replacement uses the recorded selection. To change it, run this from the same launch directory:

```sh
af --mode collaboration --recreate --with claude,codex,vscode ./agent-foundry
```

`--recreate` removes the existing VM without another prompt, including its running sessions and other VM-local files. The host workdir, persistent directory and data directory survive, so agent logins and saved sessions carry over. Sandboxes without a recorded selection require `--with`. If creating the replacement fails, `af` keeps the new selection and prints the command to retry. If the sandbox is absent, `af` creates it normally.

### Remove a sandbox

Run this from the same launch directory, with the mode it was created with:

```sh
af rm --mode collaboration ./project-a
```

| Removed, without a prompt | Kept |
|---|---|
| The sandbox, its running sessions, VM-local files and sandbox-scoped secrets | The project directory and everything in `af-mounts/`, with worktrees, logins and sessions |
| Its host on the local Paseo daemon | The recorded tool selection, so the next `af` run restores the same sandbox |

- If Paseo is not running, `af` removes the sandbox and asks for another run later, which removes the host. The same command clears a host left over from `sbx rm`.
- `af` refuses a sandbox of the same name from another launch directory.
- It also works after the project directory is deleted.

### List sandboxes for programs

`af ls --json` prints an array of the sandboxes created from the current directory. The format is `af`'s own and hides the sandbox runtime:

| Field | Value |
|---|---|
| `name`, `project`, `mode` | Sandbox name, absolute project directory, and `collaboration` or `delegation` |
| `status` | `running`, `stopped`, `unknown`, or `missing` when only its Paseo host is left |
| `created` | Timestamp, or `null` when missing |
| `tools` | Recorded selection, or `null` without a record |
| `paseo` | `online`, `offline`, `none` when it is not a host, or `unknown` when Paseo cannot be reached |
| `folders` | Host paths of `workdir`, `persistent` and `data` |
| `connect` | Command that opens a shell in the sandbox |

### Stale locks

If a setup was interrupted and reports a stale lock, check that no `af` process is using the reported directory, then remove the empty lock with `rmdir` and retry.

## Agent workflow

How agents and orchestrators run parallel work inside one AgentFoundry sandbox. Sessions in one sandbox must trust each other; see [workspace and collaboration](architecture.md#workspace-and-collaboration). Give each task its own worktree.

### One worktree per task

Create task worktrees in the persistent directory, in a folder per sandbox. They stay out of the project checkout, survive `--recreate` and keep each mode's worktrees apart: a worktree belongs to the repository of the sandbox that created it.

```sh
wt=~/workspace/project-a_persistentdir/worktrees/$SANDBOX_NAME
cd ~/workspace/project-a_workdir
git worktree add "$wt/<task>" -b <branch>                # implement
git worktree add --detach "$wt/review-<task>" <branch>   # review the same commit
```

Run one session per worktree. After the review, push the branch and open a pull request for a human to merge, as the [workflow](contributing.md#workflow) describes. Once it is merged, remove both worktrees with `git worktree remove`, then delete the branch as in step 5.

In Collaborative mode, Git records the worktrees in the host checkout's `.git` under sandbox paths. On the host, `git worktree list` marks them prunable and Git commands inside them fail. Manage worktrees in the sandbox, and do not run `git worktree prune` on the host while they are in use.

### Commit authors

Commits an agent makes name its harness as author. The committer stays the identity in the Git configuration, and commits made in a normal terminal are unaffected.

| Agent | Author |
|---|---|
| Claude Code | `Claude Code <noreply@anthropic.com>` |
| Codex | `Codex <noreply@openai.com>` |

Check with `git log --format='%an <%ae> | %cn <%ce>'`. Amending or rebasing a commit keeps its original author. The author does not name the model, since one harness can switch models. Existing sandboxes need `--recreate` to pick this up.

### Run agents through Paseo

For a sandbox created `--with paseo`, after the [Paseo setup](#paseo), in Paseo Desktop:

1. Select the sandbox's host, named after the sandbox. The host machine's own host offers no providers.
2. Add `/home/agent/workspace/<project>_workdir` as a project on that host.
3. Launch **Chat** for an agent session. **Terminal** opens a shell in the sandbox.
4. For a task, create a workspace with **Isolation** set to **New worktree** and **Branch off**. Paseo creates it under `<project>_persistentdir/worktrees/<sandbox>/<id>/<slug>`, with a generated branch name.

The host machine's `paseo` CLI acts on the local daemon. Commands such as `paseo run` register the current directory as a project there before the launch is refused; remove it under the project's right-click menu, **Remove project**.

### Hand off through the persistent directory

Write each handoff as `~/workspace/<project>_persistentdir/handoffs/<date>-<task>.md`, with the branch, commit, worktree, change, verification and review requests. The reviewing session reads it and writes its findings beside it. Both modes and the host see the directory. Delete a task's handoff files once its branch is merged; the commits keep the record.

### Run project services

Run services on the sandbox's own Docker engine, for example with Compose. Publish container ports on all VM interfaces, such as `8080:8080`, because SBX forwards host ports to the VM's `eth0`. Then publish the port from the host:

```sh
sbx port publish project-a-collab 8080:8080
```

The host side binds to `127.0.0.1` only. [`test/compose-smoke.yaml`](../test/compose-smoke.yaml) is a minimal example. Remove the forward with `sbx port unpublish`.
