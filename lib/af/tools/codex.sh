# shellcheck shell=bash
# Codex: the foundry-codex kit, its data folder and its browser login.

tool_codex_kit() { printf 'foundry-codex'; }

tool_codex_export() { printf 'CODEX_HOME=codex'; }

tool_codex_label() { printf 'Codex'; }

# Codex's browser callback reaches the login on this loopback port.
tool_codex_login() { printf 'codex login'; }
tool_codex_login_port() { printf '1455'; }
# Succeeds when signed in, fails with 1 when not.
tool_codex_login_status() { printf 'codex login status'; }

tool_codex_login_hint() {
    printf 'Keep this terminal open until the browser reports the sign-in.'
}
