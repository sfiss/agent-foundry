# 0002. `local`, `clone` and `empty` modes; Delegated mode dropped

**Status:** Accepted · **Date:** 2026-12-31

## Context

`af` had two modes, each with its own sandbox per project:

- **Collaborative:** mounts the human's checkout.
- **Delegated:** a managed clone, seeded from the host checkout's local commit.

A planned `remote` mode had no definition. The mode decided both where the workdir comes from and which sandbox it is (`-collab`, `-delegate`). Delegated mode's purpose, keeping agents away from the human's pending edits, is also met by per-task worktrees, which agents create anyway. Projects without a local checkout had no mode at all.

## Decision

Three modes. Every `create` names one:

| Mode | Workdir on the host | Filled by |
|---|---|---|
| `local <dir>` | The given directory | The human; edited from both sides |
| `clone <url>` | A folder in `afmounts` | `git clone` in the sandbox on create ([0006](0006-clone-inside-sandbox.md)) |
| `empty <name>` | A folder in `afmounts` | Nothing |

The mode only decides the host side of the workdir. The sandbox looks the same in every mode ([0005](0005-fixed-sandbox-layout.md)). Delegated mode and seeding from a local commit are removed.

## Alternatives

- **Keep Delegated mode:** a second sandbox per project for a benefit that worktrees already give.
- **Call the clone mode `remote`:** "remote" also means running sandboxes on another machine, which is a separate future topic.
- **A default mode:** hides whether the human's own files are mounted; an explicit mode makes that visible in every command.

## Consequences

- Agents in a `local` sandbox can change and delete files in the human's checkout. Worktrees keep their tasks apart, not safe from each other.
- Starting from unpushed local commits without a push is no longer possible; push the branch and use `clone`, or use `local`.
- `empty` gives a project-less or scratch sandbox, which covers part of the orchestrator environment in the backlog.
- No mode leaves the host without mounts; untrusted code needs a new decision.
