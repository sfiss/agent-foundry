# Paseo under root-owned /opt/paseo, so a client's "update daemon" action cannot change it.
# Bump the Node digest, package.json and package-lock.json together. Generate the lockfile with
# this image: npm install --package-lock-only
FROM docker.io/library/node:24.24.0-trixie-slim@sha256:fc3d17e5f2086c620cceb5410af6a7b1e44e6e3079865fbd991101784c896fe6 AS build
WORKDIR /opt/paseo/app
COPY package.json package-lock.json ./
# --ignore-scripts: node-pty and msgpackr-extract ship prebuilt binaries, and esbuild's postinstall
# only checks its own. Paseo runs claude from PATH (foundry-claude), so drop the Agent SDK's
# bundled binary. The base image has no Node; it has the libraries Node links against.
RUN set -eu; \
    npm ci --omit=dev --ignore-scripts --no-fund --no-audit --no-update-notifier; \
    rm -rf node_modules/@anthropic-ai/claude-agent-sdk-*; \
    mkdir -p /opt/paseo/node/bin; \
    cp /usr/local/bin/node /opt/paseo/node/bin/node

FROM scratch
COPY --from=build /opt/paseo /opt/paseo
COPY --chmod=0755 paseo.sh /usr/local/bin/paseo
