# Architecture decision records

Each record explains one decision: its context, the choice, the alternatives and the consequences. [Architecture](../architecture.md) describes the current design; the records explain why it looks that way.

| # | Decision | Status |
|---|---|---|
| [0001](0001-layered-af.md) | A layered `af` with one adapter per product | Accepted |
| [0002](0002-local-clone-empty-modes.md) | `local`, `clone` and `empty` modes; Delegated mode dropped | Accepted |
| [0003](0003-configured-afmounts.md) | Host state in a configured `afmounts`; sandboxes selected by name | Accepted |
| [0004](0004-project-is-a-name.md) | A project is a name | Accepted |
| [0005](0005-fixed-sandbox-layout.md) | The same fixed layout in every sandbox | Accepted |
| [0006](0006-clone-inside-sandbox.md) | Clone mode clones inside the sandbox | Accepted |
| [0007](0007-stay-with-bash.md) | `af` stays in bash 3.2 | Accepted |

Add a record for each decision that shapes components, boundaries or the user's interface. Number records in order and never renumber them. To change a decision, add a new record and set the old one's status to `Superseded by NNNN`.

Template:

```markdown
# NNNN. Title

**Status:** Accepted · **Date:** YYYY-MM-DD

## Context
## Decision
## Alternatives
## Consequences
```
