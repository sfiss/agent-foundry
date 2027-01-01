# Backlog

## Checks not done yet

- **Linux:** `af` with real SBX, using the Secret Service for the GitHub token. Containers cover only the tests.
- **Commit authors:** Codex commits from VS Code and through Paseo name Codex as author.
- **VS Code extensions:** both write logins and sessions to the data directory, and they survive `--recreate`.
- **Clean rebuild:** from a fresh clone, follow only the [usage guide](usage.md) to a working sandbox, and fix the steps it misses.
- **Data mount target:** SBX mounts `~/.agent-data`, outside `~/workspace`. If it refuses, move the target to `~/workspace/.agent-data`.
- **Workspace access:** Claude Code and Codex in the checkout or a worktree write to `~/workspace/shared` without a prompt, through the kits' `additionalDirectories` and `writable_roots`.
- **Moved sessions:** after [moving a sandbox over](usage.md#move-existing-sandboxes-over), Claude Code resumes the renamed sessions, and `codex resume --all` resumes old Codex sessions from the new checkout.

## Paseo hardening

- **Network:** find what Paseo contacts by itself, with `sbx policy log`. Known: its Claude Code update check can query `downloads.claude.ai`.
- **Bundled plugins:** about 20 load at start, including `cloudflared-tunnel` and `tailscale-funnel`. Decide which to switch off.
- **Generated names:** Paseo names agents, worktrees and branches with extra model calls. Decide whether to limit that.
- **Stale hosts in the app:** once Paseo ships the fix for [#8862](https://github.com/getpaseo/paseo/issues/8862), drop the manual **Remove host** step from `af rm` and the docs.
- **Daemon failures:** check whether SBX restarts the kit's daemon when it exits, and stops it cleanly on `sbx stop`.

## Agent profiles and personas

Define Paseo agent profiles for the first personas, then a persona registry in this repository. See the [persona ideas](../.ideas/agent-foundry.paseo-personas.v2.md).

## Orchestrator environment

A sandbox for sessions that need no development environment: research, planning, writing, triage. An `empty` sandbox `--with paseo` covers the basics; open are the parts below.

- It could also serve the Paseo web UI that a browser on the host machine opens, and be the entry point for other clients.
- Network policy: research needs wider web access than a project sandbox, so it needs its own rules. Keep project credentials out of it.
- Open: how its sessions hand results to project sandboxes, given that sandboxes cannot reach each other. See [cross-project delegation](#cross-project-delegation).

## Access from other devices

Let a phone or browser reach the [control daemon](architecture.md#orchestration), through Paseo's relay or Tailscale.

- How does the device authenticate, and what may it do there? Creating and removing sandboxes needs the owner's `daemon.manage` permission today.
- Which client to use in the long term? Paseo Desktop is client and control daemon in one; a client isolated from the host machine may be safer.

## Agent logins in the plugin

Renew a sandbox's agent logins in the Paseo plugin, not only with `af login` on the host. The plugin already shows them, from `af logins --json`. The login stays with each agent's CLI in the sandbox; the plugin only relays the browser step, as T3 Code does ([Codex](https://raw.githubusercontent.com/pingdotgg/t3code/main/docs/user/providers-codex.md), [Claude](https://raw.githubusercontent.com/pingdotgg/t3code/main/docs/user/providers-claude.md)). Paseo itself only reports login status (`paseo provider diagnostic <provider>`) and names the command to run.

| Step | Approach |
|---|---|
| Codex | `codex login` waits for a redirect to `localhost:1455` in the sandbox, which a phone cannot reach. The user pastes the full redirect URL into the plugin, which requests it inside the sandbox. `codex login --device-auth` is not an option: device code sign-in is not enabled for the account. |
| Claude | `claude auth login` prints a URL and reads the code from claude.ai on stdin. Needs an input field that feeds the running job. |

Until then, a Paseo terminal in the sandbox's workspace can run the login commands, also from a phone.

## Full host setup

Let `af setup` also run every [host setup](usage.md#host-setup) step that `af` can own, so a new host needs one command after installing the tools.

- **SBX:** mainly `sbx setup ssh`, plus checking `sbx login`.
- **Paseo:** run [`af setup paseo`](usage.md#paseo) when `paseo` is installed, and skip it otherwise.
- **Safe to rerun:** check everything before changing anything, as `af setup paseo` does.
- **Open:** whether `af` installs missing tools or only names them, and how to handle the browser sign-in of `sbx login`.
- **Other platforms:** document install steps and supported versions as hosts are tested.

## Cross-project delegation

Let agents in one project's sandbox communicate with agents in another project's sandbox. Until then, sandboxes of one project exchange work through their shared directory, and the host machine copies Markdown handoffs between projects.

With Paseo, the mechanism would be [connected hosts](architecture.md#orchestration): daemon A saves daemon B with `paseo host add`, and A's agents pass B's `serverId` to `create_agent` or `send_agent_prompt`. Today `af` registers none between sandboxes, only from the control daemon to each sandbox, so this reverses a deliberate isolation decision.

| Constraint | Consequence |
|---|---|
| Sandboxes cannot reach each other on the network | Daemon A must not live in a project sandbox. It needs a route to B, for example a coordinating daemon outside the project sandboxes, reaching B over `ssh://<sandbox>.sbx`. |
| A connected host is one-way and one hop | A reaches B, but B gets no access back, and A → B → C is refused |
| Routed calls get the intersection of the caller's grants and the link's credential | Scope each link to the actions it needs |
| Agents may not run on the host machine | A coordinating daemon on the host machine must refuse agent launches, or run in its own sandbox with an allowed route |

Start with one one-way link between two trusted projects. Verify the handoff, the destination worktree and the returned result. Then check that B cannot reach A, and that the link is gone after `paseo host rm`.

## Session management

Paseo keeps sessions running and resumes them for sandboxes created `--with paseo`. Without it, closing the connection can end an agent, and `claude --continue` or `codex resume --last` restores the conversation. Open: whether Paseo's `agents.resumeOnStartup` should continue interrupted turns by itself after a daemon restart, or wait for a person.

## Agent GitHub identity

Give agents their own GitHub identity, such as a GitHub App or a machine account, instead of the human's token. Then a ruleset can restrict updates to `main` to the human, so agents cannot merge pull requests even by mistake, and pull requests and pushes show as the agent's. Changes how `af` stores and hands out GitHub tokens.

## Skills for repeated processes

Package processes that agents repeat as skills, so each run follows the same steps without a long prompt.

| Skill | Captures |
|---|---|
| Handover | Write a dated Markdown file to the shared directory with completed work, current state, the next step and future steps. Check claims against Git, and list uncommitted and untested work. First document the format and location under [reviews and handoffs](contributing.md#reviews-and-handoffs): required sections, links to the specs a task needs, open decisions, environment facts and constraints. Then turn it into the skill. |
| Review | Run the checks, reproduce suspected bugs with the test stand-ins and rank findings by impact. Report before changing code. Then fix them using the [testing rules](../AGENTS.md#testing). |
| Retro | Review the session for wrong assumptions, wasted tool calls and slow progress. Propose changes to `AGENTS.md`, docs, checks or skills, and apply only the approved ones. |

Open questions: whether one skill definition can serve both Claude Code and Codex, and whether skills belong in this repository or in a kit that every sandbox can use.

Pick this up once each process has been run by hand a few times and its steps are stable.
