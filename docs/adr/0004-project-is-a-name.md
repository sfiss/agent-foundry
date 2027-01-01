# 0004. A project is a name

**Status:** Accepted · **Date:** 2026-12-31

## Context

A project groups sandboxes that share a folder for handoffs, plans and artifacts. With three modes and several sandboxes per project, `af` must decide when two sandboxes belong to the same project. A Git remote or an absolute path would identify a project more precisely, but would need repository checks and rules for remotes that change or folders that move.

## Decision

A project is only its name:

| Mode | Name |
|---|---|
| `local <dir>` | The directory's name |
| `clone <url>` | The repository's name, without `.git` |
| `empty <name>` | The given name |

- `--project` overrides the name in every mode.
- Names are lower-cased to letters, digits and hyphens, at most 54 characters, as the mount kit allows for the project. `shared` and `worktrees` are refused, since they would collide in `~/workspace`.
- Sandboxes with the same project name share `projects/<project>/`. `create` prints which sandboxes already share it.

## Alternatives

- **Identity from the Git `origin`:** joins a local checkout and a clone of the same repository reliably, but adds Git checks to `local` mode, a fallback for folders without a remote, and handling for a changed remote.
- **Refuse a name already used by a different source:** safer against accidental sharing, but needs the same identity rules.

## Consequences

- Predictable: the same name always means the same project, and `local ~/src/app` joins `clone …/app.git`.
- Two unrelated folders with the same name share a project unless one uses `--project`. The message printed by `create` is the only guard.
