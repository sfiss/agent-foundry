# 0007. `af` stays in bash 3.2

**Status:** Accepted · **Date:** 2026-12-31

## Context

The rework splits `af` into layers ([0001](0001-layered-af.md)) and adds JSON records, and rewrites most of `af` anyway, which makes it the cheapest moment to change language. A typed language would express interfaces and data better. `af` runs on the host, straight from the checkout, which needs only bash, Git, OpenSSH and jq; macOS ships bash 3.2. The Bats tests run `af` as a program, so they would carry over to any language.

## Decision

Keep `af` in bash 3.2. Interfaces are sets of function names that adapter files define; JSON is read and written with `jq`.

## Alternatives

- **TypeScript:** shares the `ls --json` types with the plugin, but adds Node to the host and a build step or runner.
- **Go:** one binary with real interfaces, but adds a build and release step; `af` could no longer run from the checkout.
- **Python:** readable, but not guaranteed on macOS without the developer tools.

## Consequences

- No new host requirement and no build step; CI keeps testing bash 3.2.
- Interfaces are conventions, not types; `make lint` and the tests enforce them. Bash 3.2 has no associative arrays, so structured data lives in JSON.
- Revisit when `af` grows toward the control plane of the [idea doc](../../.ideas/agent-foundry.modularized-architecture-openshell-alternative.md), such as a task registry, a policy resolver or several backends in use. The Bats tests then serve as the specification for a rewrite.
