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

tool_codex_signed_out_check() { printf '%s' "grep -Fxq 'Not logged in'"; }
tool_codex_login_hint() {
    printf 'Keep this terminal open until the browser reports the sign-in.'
}

# The browser's callback URL belongs to the sandbox's Codex listener. Pass its query through
# curl's stdin and follow only the CLI's loopback completion redirect, after the exchange.
tool_codex_relay() {
    cat <<'SH'
exec 4</dev/null
relay_response() {
    local callback='^http://(localhost|127\.0\.0\.1):(1455|1457)/auth/callback\?([A-Za-z0-9._~%&=+:-]+)$'
    local redirect origin curl_status
    if [[ ! $1 =~ $callback ]]; then
        echo "Expected the Codex loopback callback URL." >&2
        return 1
    fi
    origin="http://127.0.0.1:${BASH_REMATCH[2]}"
    redirect=$(printf 'url = "%s/auth/callback?%s"\n' "$origin" "${BASH_REMATCH[3]}" |
        curl -q --noproxy '*' --silent --fail --max-time 60 --output /dev/null --write-out '%{redirect_url}' --config -) || {
        curl_status=$?
        echo "Codex did not accept the browser callback." >&2
        # HTTP errors are definite refusals. A transport error may occur after exchange.
        [[ $curl_status -eq 22 ]] && return 1
        return 2
    }
    case "$redirect" in
        "$origin/success"|"$origin/success?"*)
            printf 'url = "%s/success"\n' "$origin" |
                curl -q --noproxy '*' --silent --fail --max-time 10 --output /dev/null --config - || return 2
            ;;
        https://*) ;; # A hosted success page needs no request from af. Codex exits on its own.
        *) echo "Codex did not report sign-in completion." >&2; return 1 ;;
    esac
}
SH
}
