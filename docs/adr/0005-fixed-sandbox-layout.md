# 0005. The same fixed layout in every sandbox

**Status:** Accepted · **Date:** 2026-12-31

## Context

Sandboxes mounted `~/workspace/<project>_workdir`, `<project>_persistentdir` and `<project>_data`. Agent instructions, the Paseo kit and skills had to know the project name to find handoffs and worktrees. "Persistent" did not say what set the folder apart, since every mount persists. Task worktrees sat in the shared folder under `worktrees/<sandbox>/`, so each sandbox saw the others' worktrees. Agent data sat inside the workspace that editors and Paseo show.

## Decision

| Sandbox path | Host source | Shared with |
|---|---|---|
| `~/workspace/<project>` | The local directory, or `sandboxes/<sandbox>/workdir/` | The host |
| `~/workspace/shared` | `projects/<project>/shared/` | The project's sandboxes and the host |
| `~/workspace/worktrees` | `sandboxes/<sandbox>/worktrees/` | The host |
| `~/.agent-data` | `sandboxes/<sandbox>/data/` | No one; it holds credentials |

- The same paths in every mode and every sandbox.
- Agent data in `claude/`, `codex/` and `paseo/`, pointed at by `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `PASEO_HOME`.
- Paths change freely; nothing is kept for compatibility with the old layout.

## Alternatives

- **Keep the old names:** existing instructions and sessions keep working, but the naming problems stay.
- **Worktrees in the shared folder:** one mount fewer, but needs the per-sandbox subfolder rule and exposes worktrees across sandboxes.

## Consequences

- `AGENTS.md`, skills and the Paseo kit use fixed paths; the Paseo kit needs no project or sandbox argument.
- The workdir folder carries the project's name, which Paseo, VS Code and the terminal show.
- Agents store sessions by working directory, so moving an existing sandbox over needs its saved sessions' paths renamed.
- An SBX mount target outside `~/workspace` must work; otherwise the data mount moves to `~/workspace/.agent-data`.
