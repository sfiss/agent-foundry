# 0003. Host state in a configured `afmounts`; sandboxes selected by name

**Status:** Accepted · **Date:** 2026-12-31

## Context

`af` kept its host folders and records in `./af-mounts/` under whichever directory it ran from. A sandbox was identified by launch directory, project directory and mode. As a result:

- Every later command had to run from the same directory.
- `af-mounts/` appeared wherever `af` happened to run.
- The Paseo plugin had to record a launch directory.
- `af rm` had to refuse same-named sandboxes from other directories.

Records were dotfiles: `.<sandbox>.config` and `.<project>.source`.

## Decision

- **Global config:** `~/.agent-foundry/config.json` names the `afmounts` directory. `af setup` writes it and proposes `~/.agent-foundry/afmounts`. Other commands fail without it.
- **Layout:** `afmounts/projects/<project>/` holds what a project's sandboxes share; `afmounts/sandboxes/<sandbox>/` holds one sandbox's folders and its `sandbox.json` record. [Architecture](../architecture.md#host-layout) owns the details.
- **Selection:** every command after `create` takes the sandbox name and works from any directory.
- **Sandbox name:** the project name; `--name` adds more sandboxes for one project.

## Alternatives

- **Keep the launch directory:** the cause of the problems above.
- **Records outside `afmounts`,** in `~/.agent-foundry`: splits one sandbox's state over two places.
- **A mode suffix in the name:** only needed while each mode had its own sandbox.

## Consequences

- One known place to back up, inspect or move.
- Records sit next to the mounted folders but are never mounted, so a sandbox cannot change its own record.
- Existing sandboxes and `./af-mounts/` folders are not read; they are moved by hand once, as the usage guide describes.
