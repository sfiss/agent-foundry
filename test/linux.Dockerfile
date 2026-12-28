# Runs the af tests on Linux with Debian's bash and a real Secret Service.
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update && apt-get install -y --no-install-recommends \
        bats ca-certificates dbus-daemon git gnome-keyring jq libsecret-tools python3 && \
    rm -rf /var/lib/apt/lists/*
# Start a session bus and an unlocked keyring, then run the given command.
COPY --chmod=0755 <<'SH' /usr/local/bin/with-keyring
#!/bin/sh
exec dbus-run-session -- sh -c 'printf test | gnome-keyring-daemon --unlock --components=secrets >/dev/null && exec "$@"' sh "$@"
SH
