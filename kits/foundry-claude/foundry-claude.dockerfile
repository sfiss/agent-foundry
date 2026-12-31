FROM scratch AS release-arm64
ADD --chmod=0755 --checksum=sha256:c8cb45c2b0d99c8ff8c8d5c82bee3164a367da500de74635afb656278edf8588 \
    https://downloads.claude.ai/claude-code-releases/2.1.352/linux-arm64/claude /usr/local/bin/claude

FROM scratch AS release-amd64
ADD --chmod=0755 --checksum=sha256:8bc94a846d365351c589c3e249b3c15de0f4fa7b17e32b903ad137d9cfdfa2fa \
    https://downloads.claude.ai/claude-code-releases/2.1.352/linux-x64/claude /usr/local/bin/claude

FROM release-${TARGETARCH} AS binary

FROM scratch
COPY --from=binary /usr/local/bin/claude /usr/local/bin/claude
# The mode also applies to the directories COPY creates, so 0644 would lock out the agent user.
COPY --chmod=0755 managed-settings.json /etc/claude-code/managed-settings.json
ENV DISABLE_AUTOUPDATER=1
