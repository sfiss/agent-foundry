# Use AgentFoundry

`af` creates a sandbox for a project, mounts the project and its data into it, and installs the selected agents. This guide covers setup and each command. [Architecture](architecture.md) explains the design and owns the [sandbox layout](architecture.md#sandbox-layout).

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

Then choose where `af` keeps its host folders, `afmounts`. It proposes `~/.agent-foundry/afmounts`, or takes `--mounts <dir>`:

```sh
af setup
```

It records the choice in `~/.agent-foundry/config.json`. Every other command needs it, and works from any directory. To move `afmounts` later, move its content first, then run `af setup --mounts <dir>` again.

Name the folder that holds your projects. In `local` mode, the Paseo app mounts only its direct subfolders; the `af` command line accepts any folder:

```sh
af setup --projects ~/src
```

### Paseo

Install the version the [kit](../kits/foundry-paseo/package.json) pins or a later patch release, and open Paseo Desktop before `af setup`. When `paseo` is installed, `af setup` asks whether to set it up too. Without a terminal, it only names the command. To run this step alone:

```sh
af setup paseo
```

It makes the local Paseo daemon the [control daemon](architecture.md#orchestration), which runs no agents:

- **Providers:** switches off every provider, replacing other provider settings.
- **Plugin:** installs the [`af` plugin](../paseo-plugin/) from this checkout as required. After Paseo updates to a new minor version, the daemon does not start until this checkout supports it.
- **Sandboxes:** the app's **Sandboxes** screen lists, creates, recreates and removes sandboxes through `af`.

It checks everything before changing anything. Run it again after pulling plugin changes, or after moving `af` or a tool it uses.

## Use cases

Every sandbox needs a mode, which decides where its checkout comes from:

| Mode | When to use it | Command |
|---|---|---|
| `local` | Work side by side. The sandbox mounts your folder, so both sides see pending edits. Agents keep away from yours by working in [task worktrees](../AGENTS.md#parallel-work). | `af create local ~/src/project-a` |
| `clone` | Give agents their own checkout, or work on a repository you have no local copy of. The sandbox clones it while `af` creates it. | `af create clone https://github.com/<owner>/project-a.git` |
| `empty` | Research, planning or coordination without a repository. | `af create empty notes` |

The sandbox and its project take the folder's, the repository's or the given name, here `project-a`. Options:

| Option | Effect |
|---|---|
| `--name <sandbox>` | Another sandbox for the same project, such as `project-a-review` |
| `--project <name>` | Join or name a project. Sandboxes with the same project name share `~/workspace/shared`. |
| `--branch <branch>` | `clone` only: clone this branch instead of the default one |
| `--with <tool>` | See [choose tools](#choose-tools) |

`af create` prints the command to connect and each folder on both sides. Inside, every sandbox has the [same layout](architecture.md#sandbox-layout): the checkout in `~/workspace/<project>`, the project's `~/workspace/shared`, the sandbox's `~/workspace/worktrees`, and agent data in `~/.agent-data`.

A clone of a private GitHub repository needs a [token](#connect-to-github) first. If a clone fails, the sandbox stays; run the same command again to retry while the workdir is empty.

`af --help` lists every command and option.

## Choose tools

Select the bundled [kits](../kits/) with `--with`, repeated or comma-separated:

| `--with` | Adds |
|---|---|
| `claude` | Claude Code CLI |
| `codex` | Codex CLI |
| `paseo` | A Paseo daemon, started at boot, with the checkout as its project. `af` registers it with the host's Paseo, or prints the command when Paseo is not running. |
| `vscode` | What VS Code Server needs to start |

```sh
af create local --with claude,codex,vscode ~/src/project-a
```

`af` remembers the selection, so later runs can omit `--with`. Changing it requires [`--recreate`](#resume-and-manage), or **Recreate** on the sandbox's details in the [Paseo app](#use-the-paseo-app).

Commits an agent makes name [its harness as author](architecture.md#system-wide-agent-configuration) and you as committer.

**VS Code:** connect Remote SSH to the sandbox, such as `project-a.sbx`, and open `/home/agent/workspace/project-a`. To install the agent extensions in every sandbox, add this to your **User** settings:

```json
"remote.SSH.defaultExtensions": ["anthropic.claude-code", "openai.chatgpt"]
```

## Sign in to the agents

```sh
af login project-a claude
af login project-a codex
```

Open the printed URL in a browser on the host. For Claude Code, paste the code back into the terminal. For Codex, keep the terminal open until the browser finishes, which uses local port `1455`.

Then run `claude` or `codex` in the checkout. Logins survive `--recreate`. The [Paseo app](#sign-in-from-paseo) can also sign in and shows each running sandbox’s status.

## Connect to GitHub

SBX adds a token to the sandbox's GitHub requests, so the token never enters the sandbox. `af` keeps one per repository in the host's secret store: the macOS Keychain, or on Linux a Secret Service such as GNOME Keyring, through `secret-tool`.

1. Create a [fine-grained token](https://github.com/settings/personal-access-tokens/new) for only the project's repository, with read and write access to contents and pull requests, and to workflows if agents change CI.
2. Store it by repository URL or by sandbox. A sandbox's repository is its clone URL, or its local folder's `origin`. `af` prompts for the token. Run this again to replace it.
   ```sh
   af github-token https://github.com/<owner>/project-a.git
   af github-token project-a
   ```
3. Run `af create` for the sandbox, or store the token before creating it. Its summary shows where the token comes from, and so do the sandbox's details in the [Paseo app](#use-the-paseo-app). An `empty` sandbox has no repository and gets none.

To remove a token, delete it from the secret store, then remove the sandbox's secret with `sbx secret rm`:

```sh
security delete-generic-password -s af-github -a github.com/<owner>/<name>      # macOS
secret-tool clear service af-github repo github.com/<owner>/<name>             # Linux
```

Avoid a global SBX `github` secret, since every sandbox receives it.

## Resume and manage

Run the same `af create` command again to reuse a sandbox; it rewrites the agents' paths and the GitHub secret, and keeps the checkout as it is. SSH starts a stopped sandbox, and `sbx stop <sandbox>` stops it.

`--recreate` replaces the sandbox with its recorded mode, source and tools, for example to change its tools:

```sh
af create --recreate project-a --with claude,codex
```

It does not ask first. It ends running sessions and deletes everything stored only in the sandbox. Every host folder stays, including logins and saved sessions.

If an interrupted run left a lock, `af` prints the command that removes it. Check first that no other `af` is running.

### Remove a sandbox

```sh
af rm project-a
```

| Removed, without a prompt | Kept |
|---|---|
| The sandbox, its running sessions, files stored only in it and its secrets | Its folders and record in `afmounts`, so the same `af create` restores it |
| Its host on the local Paseo daemon | |

- If Paseo is not running, run the same command again later to remove the host. This also clears a host left over from `sbx rm`.
- The Paseo app keeps its own copy of the host and its projects, and fails to remove those projects with "Transport not connected". Remove the host in the app on each device: **Settings**, the host, **Remove host**. Paseo's fix is pending ([#8862](https://github.com/getpaseo/paseo/issues/8862)).
- It refuses a sandbox of the same name that `af` did not create.
- To delete the data too, remove `afmounts/sandboxes/<sandbox>/` by hand, and `afmounts/projects/<project>/` once no sandbox uses it.

### List sandboxes for programs

`af ls --json` prints an array of every recorded sandbox. The format is `af`'s own and hides the sandbox runtime:

| Field | Value |
|---|---|
| `name`, `project` | Sandbox and project name |
| `mode`, `source` | `local`, `clone` or `empty`, and the folder, the URL or `null` |
| `status` | `running`, `stopped`, `unknown`, or `missing` when only its Paseo host is left |
| `created` | Timestamp, or `null` when missing |
| `tools` | Recorded selection |
| `paseo` | `online`, `offline`, `none` when it is not a host, or `unknown` when Paseo cannot be reached |
| `github` | `null` without a GitHub repository, otherwise `repo` as `github.com/<owner>/<name>` and `token`: `stored` or `missing` in this host's secret store, or `unknown` without one. `af` checks only that a token exists, never reads it. |
| `folders` | Host paths of `workdir`, `shared`, `worktrees` and `data` |
| `connect` | Command that opens a shell in the sandbox |

### List project folders for programs

`af dirs --json` prints the direct subfolders of the projects folder, leaving out hidden ones:

| Field | Value |
|---|---|
| `projects` | The projects folder, or `null` when none is set |
| `dirs` | One entry per subfolder: `name`, absolute `path`, and `git`, whether it is a Git repository |

### Check logins for programs

`af logins --json <sandbox>` prints whether each agent in a running sandbox is signed in, such as `{"claude":"signed-in","codex":"signed-out"}`. An agent the sandbox lacks, or whose check fails, is `unknown`. It refuses a stopped sandbox, since connecting would start it.

## Use the Paseo app

After [`af setup paseo`](#paseo), the app reaches every sandbox created `--with paseo` as a host named after it.

| Step | Where | How |
|---|---|---|
| 1. Create a sandbox | App: **Sandboxes → New**, or a terminal | Mode with a subfolder of your [projects folder](#host-setup), a URL or a name; optional sandbox name, project and branch; tools. The app always adds `paseo`; in a terminal, pass `--with paseo`. |
| 2. Sign in to the agents | App or host terminal | [Sign in from Paseo](#sign-in-from-paseo) or use [`af login`](#sign-in-to-the-agents). |
| 3. Work in the checkout | App: the sandbox's host, its project, **Chat** | `af` added `/home/agent/workspace/<project>` as the project. Agents start there; in `local` mode, their edits show in your folder on the host. |
| 4. One task, one worktree | App: new workspace with **Isolation: New worktree** | Lands in `~/workspace/worktrees`, on the host in `afmounts/sandboxes/<sandbox>/worktrees/`. |
| 5. Hand off and review | App: a second workspace, or a sandbox with `--name` and the same project | Agents write handoffs to `~/workspace/shared/handoffs/`, which the project's sandboxes and the host see. A reviewer works in its own worktree. |
| 6. Publish | Agent, or a terminal in the sandbox | Push and open a pull request, with the [GitHub token](#connect-to-github). |
| 7. Change tools or start fresh | App: **Sandboxes →** the sandbox **→ Recreate**, or `af create --recreate <sandbox>` | Replaces the sandbox with the selected tools; every folder, including logins and sessions, stays. |
| 8. Remove | App: **Sandboxes →** the sandbox **→ Remove**, or `af rm <sandbox>` | Removes the sandbox and its host, and keeps every folder. |

Limits:

- The host's own Paseo host offers no agents.
- Quitting Paseo Desktop can interrupt a create or remove; run it again.
- Sandboxes cannot reach each other, so work moves between them only through a project's shared folder, or a handoff the host copies.

### Sign in from Paseo

Open **Sandboxes**, select a running sandbox and choose **Sign in** for a signed-out agent under **Agent sign-in**. Signed-in agents show their status. Open the provider link.

- **Claude Code:** paste the authorization code from the browser into Paseo and select **Submit**.
- **Codex:** use a browser on a device with nothing listening on ports 1455 or 1457. When the browser reaches the local callback and shows a connection error, copy the full URL from its address bar into Paseo and select **Submit**.

You have up to five minutes to submit the browser response and can cancel while Paseo is waiting. If Paseo disconnects while the browser is open, return to **Agent sign-in** and select the same agent to resume. After submitting, Paseo waits for the CLI and refreshes the agent’s status. If it reports **Sign-in result unknown**, the CLI may still finish. Check the current sign-in status before retrying.

You can also use `af login <sandbox> <agent>` on the execution host. Codex clears its existing login when terminal sign-in starts, so cancelling a replacement can leave Codex signed out. Sign-ins started with `af` and Paseo share a lock for each agent and sandbox. The CLI saves the login in its usual data folder.

## Run project services

Run services on the sandbox's own Docker engine, published on all interfaces, such as `8080:8080`. Then forward the port from the host, where it binds to `127.0.0.1` only:

```sh
sbx port publish project-a 8080:8080
```

[`test/compose-smoke.yaml`](../test/compose-smoke.yaml) is an example.

## Move existing sandboxes over

`af` no longer reads `af-mounts/` or the `-collab` and `-delegate` sandboxes. Move each sandbox you keep by hand, on the host. In the commands, `old` is its launch directory's `af-mounts/`, `new` the configured `afmounts`, and the example moves `agent-foundry-collab` to `agent-foundry`:

```sh
old=/path/to/launch/af-mounts
new=~/.agent-foundry/afmounts
```

1. Run `af setup`, then stop the old sandbox:
   ```sh
   sbx stop agent-foundry-collab
   ```
2. Move the shared folder, then the old sandbox's worktrees out of it:
   ```sh
   mkdir -p "$new/projects/agent-foundry" "$new/sandboxes/agent-foundry"
   mv "$old/agent-foundry_persistent" "$new/projects/agent-foundry/shared"
   mv "$new/projects/agent-foundry/shared/worktrees/agent-foundry-collab" "$new/sandboxes/agent-foundry/worktrees"
   ```
3. Move the agent data, dropping the leading dots. Skip a folder the sandbox never had:
   ```sh
   data="$new/sandboxes/agent-foundry/data"
   mv "$old/agent-foundry-collab_data" "$data"
   mv "$data/.claude" "$data/claude"
   mv "$data/.codex" "$data/codex"
   mv "$data/.paseo" "$data/paseo"
   ```
4. Point Claude Code's saved sessions at the new checkout path. Sessions from worktrees move the same way, from `…-agent-foundry-persistentdir-worktrees-agent-foundry-collab-<task>` to `…-worktrees-<task>`:
   ```sh
   mv "$data/claude/projects/-home-agent-workspace-agent-foundry-workdir" "$data/claude/projects/-home-agent-workspace-agent-foundry"
   ```
   Codex keeps each session's old directory; find them with `codex resume --all`. Paseo keeps old project and worktree paths; step 5 adds the new project.
5. Create the sandbox, then repair the moved worktrees in it:
   ```sh
   af create local --with claude,codex,paseo,vscode ~/src/agent-foundry
   env -u SSH_AUTH_SOCK ssh agent-foundry.sbx 'cd ~/workspace/agent-foundry && git worktree repair ~/workspace/worktrees/*'
   ```
6. Check the new sandbox, then remove the old one and its Paseo host:
   ```sh
   sbx rm agent-foundry-collab
   paseo host ls
   paseo host rm <id of agent-foundry-collab>
   ```
