# 0006. Clone mode clones inside the sandbox

**Status:** Accepted · **Date:** 2026-12-31

## Context

`clone` mode starts from a Git URL. The clone can run on the host before the sandbox starts, or inside the sandbox once it runs. Private repositories need credentials either way. `af` already gives each sandbox a per-repository GitHub token through an SBX secret, which SBX adds to the sandbox's GitHub requests without the token entering the VM.

## Decision

- `af create clone <url>` creates the sandbox, sets its GitHub secret, then runs `git clone` inside it into the mounted workdir. It checks out the default branch, or `--branch`.
- If the clone fails, the sandbox stays. Running `create` again retries while the workdir is empty and never touches a workdir with content.
- Later runs leave the checkout as it is.

## Alternatives

- **Clone on the host:** the host's own Git credentials would reach any repository the human can, and the host would handle code meant only for the sandbox.
- **Clone on first use:** leaves a sandbox without its code after `create` reports success.

## Consequences

- The host never touches the repository's content, and the sandbox's network policy applies to the clone.
- Private GitHub repositories need `af github-token <url>` before `create`. Private repositories on other hosts are not supported.
