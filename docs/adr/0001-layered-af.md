# 0001. A layered `af` with one adapter per product

**Status:** Accepted · **Date:** 2026-12-31

## Context

`bin/af` had grown to about 1,000 lines in one script. Calls to `sbx`, `paseo`, the OS secret stores and Git were mixed with the command logic, so:

- Replacing Docker SBX, for example with OpenShell, would mean rewriting most of `af`.
- Adding an agent meant edits in several unrelated functions.
- The Paseo plugin, the Paseo host registration and the Paseo kit were three separate concerns with no visible boundary.

The [modularized architecture idea](../../.ideas/agent-foundry.modularized-architecture-openshell-alternative.md) sets the target: AgentFoundry owns its model and lifecycle, and products sit behind explicit adapters. Its acceptance test: removing Paseo must not remove the infrastructure, and replacing SBX must not change the interface.

## Decision

Split `af` into layers inside one program, a modular monolith:

| Layer | Owns | Must not |
|---|---|---|
| Clients: terminal, Paseo plugin | Presentation | Call products or read `afmounts` directly |
| Facade: `af` CLI | Commands, flags, exit codes, `--json` output | Contain logic beyond parsing and output |
| Use cases | One file per command; the order of steps | Name a product |
| Model | Config, sandbox records, names, host paths, locks | Call adapters |
| Adapters | Wrapping exactly one product behind an interface | Call another adapter except through its interface |

- **Interfaces:** provisioning (SBX), orchestration (Paseo on the host), tools (agents, Paseo and VS Code kits), workdir (one per mode), credentials (GitHub token store).
- **Paseo** appears in three places and they stay apart: the plugin is a client of the facade, the host-side registration is the orchestration adapter, and the in-sandbox daemon is a tool.
- **Enforcement:** `make lint` fails when a product's command is called outside its adapter.

## Alternatives

- **Keep one script:** cheapest now, but every backend or tool change stays a cross-cutting edit.
- **Separate services or a control plane,** as the idea doc sketches for later: adds operations and trust boundaries before any need for them.
- **Make Paseo the platform:** couples provisioning and identity to one session engine, which the idea doc rejects.

## Consequences

- An agent or tool is one adapter file plus its kit; another backend is one provisioning adapter, and `sandbox.json` records the backend.
- The facade's contract, the commands and `af ls --json`, is the only thing clients may rely on, so it is documented and kept stable.
- More files to read for a single command; the layer table above is the map.
