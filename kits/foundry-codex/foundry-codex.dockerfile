FROM debian:trixie-slim AS release-arm64
ADD --checksum=sha256:bb96fb69894e0047233cb116a231cb14048c48245dd3a78cc4133925e5c580d8 \
    https://github.com/openai/codex/releases/download/rust-v0.180.0/codex-package-aarch64-unknown-linux-musl.tar.gz /codex.tar.gz

FROM debian:trixie-slim AS release-amd64
ADD --checksum=sha256:2cb8bcc392ab7d5a18e767bbd7350fbd88d499ada25d6ba7baaf33dc10b70cb2 \
    https://github.com/openai/codex/releases/download/rust-v0.180.0/codex-package-x86_64-unknown-linux-musl.tar.gz /codex.tar.gz

FROM release-${TARGETARCH} AS unpack
RUN set -eu; \
    mkdir -p /kit/opt/agent-foundry/codex /kit/usr/local/bin; \
    tar -xzf /codex.tar.gz -C /kit/opt/agent-foundry/codex; \
    test -f /kit/opt/agent-foundry/codex/codex-package.json; \
    test -x /kit/opt/agent-foundry/codex/bin/codex; \
    ln -s /opt/agent-foundry/codex/bin/codex /kit/usr/local/bin/codex

FROM scratch
COPY --from=unpack /kit/ /
# The mode also applies to the directories COPY creates, so 0644 would lock out the agent user.
COPY --chmod=0755 config.toml /etc/codex/config.toml
