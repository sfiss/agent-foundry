# Use AgentFoundry

`af` creates a sandbox for a project, mounts the project and its data into it, and installs the selected agents. This guide covers setup and each command. [Architecture](architecture.md) explains the design.

## Host setup

| Requirement | Notes |
|---|---|
| [Docker SBX](https://docs.docker.com/sandboxes-cli/install/) | Tested with v0.57.0 on Apple silicon macOS. `af` also runs on Linux, untested with real SBX. |
| Git, OpenSSH, jq | macOS 15 and later include jq. |
| [Paseo Desktop](https://paseo.sh/) and its `paseo` command | Optional, for [`--with paseo`](#paseo). |

After installing SBX, sign in and set up SSH access:

```sh
sbx login
sbx setup ssh
```

Add the checkout's `bin` directory to PATH, in `~/.zshrc` or `~/.bashrc` to keep it:

```sh
export PATH="/path/to/agent-foundry/bin:$PATH"
```

Keep `af` and the kits together in the checkout. A symlink to `bin/af` also works.

### Paseo

Install the version the [kit](../kits/foundry-paseo/package.json) pins or a later patch release. With Paseo Desktop open, run this from the directory where `af` should create `af-mounts/`:

```sh
af setup paseo
```

It makes the local Paseo daemon the [control daemon](architecture.md#orchestration), which runs no agents:

- **Providers:** switches off every provider, replacing other provider settings.
- **Plugin:** installs the [`af` plugin](../paseo-plugin/) from this checkout as required. After Paseo updates to a new minor version, the daemon does not start until this checkout supports it.
- **Launch directory:** the app's **Sandboxes** screen lists and creates sandboxes in the current directory.

It checks everything before changing anything. Run it again after pulling plugin changes, to change the directory, or after moving `af` or a tool it uses.

## Use cases

Run `af` from the directory that should contain `af-mounts/`, preferably outside the project:

| Mode | When to use it | Command |
|---|---|---|
| Collaborative | Work side by side. The sandbox mounts your folder, so both sides see pending edits. | `af --mode collaboration ./project-a` |
| Delegated (default) | Give the agent its own clone, made on first start from your current branch and commit. Pending edits stay in your folder. | `af ./project-a` |
| Remote | Planned | — |

Each mode gets its own sandbox, `project-a-collab` or `project-a-delegate`. `af` prints the command to connect and these paths:

| In the sandbox, under `~/workspace` | On the host | Holds |
|---|---|---|
| `project-a_workdir` | Your folder, or `af-mounts/project-a_workdir` | The project |
| `project-a_persistentdir` | `af-mounts/project-a_persistent` | Worktrees and files shared by both modes |
| `project-a_data` | `af-mounts/<sandbox>_data` | Agent logins and sessions |

`af --help` lists all options.

## Choose tools

Select the bundled [kits](../kits/) with `--with`, repeated or comma-separated:

| `--with` | Adds |
|---|---|
| `claude` | Claude Code CLI |
| `codex` | Codex CLI |
| `paseo` | A Paseo daemon, started at boot. `af` registers it with the host's Paseo, or prints the command when Paseo is not running. |
| `vscode` | What VS Code Server needs to start |

```sh
af --mode collaboration --with claude,codex,vscode ./project-a
```

`af` remembers the selection, so later runs can omit `--with`. Changing it requires [`--recreate`](#resume-and-manage).

Commits an agent makes name [its harness as author](architecture.md#system-wide-agent-configuration) and you as committer.

**VS Code:** connect Remote SSH to the sandbox, such as `project-a-collab.sbx`, and open the printed workdir. To install the agent extensions in every sandbox, add this to your **User** settings:

```json
"remote.SSH.defaultExtensions": ["anthropic.claude-code", "openai.chatgpt"]
```

## Sign in to the agents

Run the login for each agent from the launch directory, with the sandbox's mode:

```sh
af login claude --mode collaboration ./project-a
af login codex --mode collaboration ./project-a
```

Open the printed URL in a browser on the host. For Claude Code, paste the code back into the terminal. For Codex, keep the terminal open until the browser finishes, which uses local port `1455`.

Then run `claude` or `codex` in the sandbox's workdir. Logins survive `--recreate`.

## Connect to GitHub

SBX adds a token to the sandbox's GitHub requests, so the token never enters the sandbox. `af` keeps one per repository in the host's secret store: the macOS Keychain, or on Linux a Secret Service such as GNOME Keyring, through `secret-tool`.

1. Create a [fine-grained token](https://github.com/settings/personal-access-tokens/new) for only the project's `origin` repository, with read and write access to contents and pull requests, and to workflows if agents change CI.
2. Store it. `af` prompts for the token. Run this again to replace it.
   ```sh
   af github-token ./project-a
   ```
3. Run `af` for the project again. Its summary shows where the token comes from.

To remove a token, delete it from the secret store, then remove the sandbox's secret with `sbx secret rm`:

```sh
security delete-generic-password -s af-github -a github.com/<owner>/<name>      # macOS
secret-tool clear service af-github repo github.com/<owner>/<name>             # Linux
```

Avoid a global SBX `github` secret, since every sandbox receives it.

## Resume and manage

Run the same `af` command from the same launch directory to reuse a sandbox. SSH starts a stopped one, and `sbx stop <sandbox>` stops it.

`--recreate` replaces the sandbox, for example to change its tools:

```sh
af --mode collaboration --recreate --with claude,codex ./project-a
```

It does not ask first. It ends running sessions and deletes everything stored only in the sandbox. The project, the persistent directory, and logins and saved sessions stay.

If an interrupted run left a lock, `af` prints the command that removes it. Check first that no other `af` is running.

### Remove a sandbox

```sh
af rm --mode collaboration ./project-a
```

| Removed, without a prompt | Kept |
|---|---|
| The sandbox, its running sessions, files stored only in it and its secrets | The project and everything in `af-mounts/`, so the next `af` run restores the same sandbox |
| Its host on the local Paseo daemon | |

- If Paseo is not running, run the same command again later to remove the host. This also clears a host left over from `sbx rm`.
- It works after the project directory is deleted, and refuses a sandbox of the same name from another launch directory.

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

## Use the Paseo app

- **Manage sandboxes:** open **Sandboxes** in the sidebar to list, create and remove them. New ones always include `paseo`.
- **Start an agent:** select the sandbox's host, add `/home/agent/workspace/<project>_workdir` as a project, and launch **Chat**. For a separate task, create a workspace with **Isolation** set to **New worktree**.

The host's own Paseo host offers no agents. Quitting Paseo Desktop can interrupt a create or remove; run it again.

## Run project services

Run services on the sandbox's own Docker engine, published on all interfaces, such as `8080:8080`. Then forward the port from the host, where it binds to `127.0.0.1` only:

```sh
sbx port publish project-a-collab 8080:8080
```

[`test/compose-smoke.yaml`](../test/compose-smoke.yaml) is an example.
