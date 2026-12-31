# 0007. `af` stays in bash 3.2

**Status:** Accepted · **Date:** 2026-12-31

## Context

The rework splits `af` into layers ([0001](0001-layered-af.md)) and adds JSON records. A rewrite in TypeScript, as the Paseo plugin uses, or in Python would make interfaces and data easier to express. `af` runs on the host, which needs only bash, Git, OpenSSH and jq today; macOS ships bash 3.2. The tests already run `af` under bash 3.2 in CI.

## Decision

Keep `af` in bash 3.2. Interfaces are sets of function names that adapter files define; JSON is read and written with `jq`.

## Alternatives

- **TypeScript:** shares types with the plugin, but adds Node to the host's requirements and rewrites the whole test suite.
- **Python:** present on most hosts, but not guaranteed on macOS without the developer tools, and also a full rewrite.

## Consequences

- No new host requirement, and the existing tests and CI carry over.
- Interfaces are conventions, not types; `make lint` and the tests enforce them.
- Revisit when the model needs more than `jq` can handle cleanly.
