# shellcheck shell=bash
# af login <sandbox> <agent>: run an agent's browser login in the sandbox. Logins land in the
# data directory, so they survive --recreate.

cmd_login() {
    local label script login_command
    load_config
    provision_check
    check_name sandbox "$sandbox_arg"
    read_record "$sandbox_arg" ||
        fail "There is no sandbox named $sandbox_arg. Create it with af create local <dir>, clone <url> or empty <name>, adding --with $login_agent."
    has_tool "$rec_tools" "$login_agent" ||
        fail "Sandbox $sandbox_arg was created without $login_agent. Add it with: af create --recreate $sandbox_arg --with $(normalize_tools "$rec_tools,$login_agent")"
    provision_exists "$sandbox_arg" ||
        fail "Sandbox $sandbox_arg does not exist. Create it again with: af create --recreate $sandbox_arg"
    if $login_relay; then
        [[ $(provision_status "$sandbox_arg") == running ]] || fail "Sandbox $sandbox_arg is not running."
    fi
    label=$("tool_${login_agent}_label")
    login_command=$("tool_${login_agent}_login")
    script=". /etc/sandbox-persistent.sh; if ! command -v $login_agent >/dev/null; then echo \"$label is missing from this sandbox. Recreate it with --with $login_agent.\" >&2; exit 127; fi;"
    # Both af entry points share a VM-local lock. Keep it in the parent shell so the
    # native login cannot pass the descriptor on to a background browser.
    script="$script
$(login_lock_script "$login_agent")"
    if $login_relay; then
        script="$script
$("tool_${login_agent}_relay")
$(login_relay_driver "$login_command")"
        provision_relay "$sandbox_arg" "$script"
    else
        printf '\nOpen the sign-in link in a browser on this machine when %s prints it.\n' "$label"
        printf '%s\n' "$("tool_${login_agent}_login_hint")"
        provision_attach "$sandbox_arg" "$("tool_${login_agent}_login_port")" "$script
$login_command 9>&-; exit \$?"
    fi
}

login_lock_script() {
    cat <<'SH'
login_locks="$HOME/.cache/agent-foundry"
mkdir -p -m 700 -- "$login_locks" || exit 1
SH
    # shellcheck disable=SC2016 # Expanded inside the sandbox.
    printf 'exec 9>"$login_locks/%s-login.lock" || exit 1\n' "$1"
    cat <<'SH'
if ! flock -n 9; then
    echo "Sign-in is already running for this agent in this sandbox." >&2
    exit 1
fi
SH
}

# The sandbox shell owns both processes. EOF cancels while waiting for browser input, and the CLI
# has a deadline even if its SSH client disappears. The per-tool fragment defines relay_response.
login_relay_driver() {
    printf 'exec 3<&0; export BROWSER=/bin/false; timeout --kill-after=2s 300 %s <&4 3<&- 4<&- 9>&- & login_pid=$!\n' "$1"
    cat <<'SH'
(
    if ! IFS= read -r -n 8193 response <&3; then
        echo "Sign-in input closed." >&2
    elif [[ ${#response} -gt 8192 ]]; then
        echo "Sign-in response is too long." >&2
    elif relay_response "$response"; then
        exit 0
    fi
    kill "$login_pid" 2>/dev/null
) 9>&- &
relay_pid=$!
trap 'kill "$relay_pid" 2>/dev/null || true' EXIT
trap 'kill "$login_pid" 2>/dev/null || true; wait "$login_pid" 2>/dev/null || true; exit 1' HUP INT TERM
wait "$login_pid"
SH
}
