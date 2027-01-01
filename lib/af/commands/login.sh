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
    script="$script
$(login_lock_path "$login_agent")"
    if $login_relay; then
        script="$script
$(login_relay_lock)
$(login_relay_status_check "$login_agent")
$("tool_${login_agent}_relay")
$(login_relay_driver "$login_command")"
        provision_relay "$sandbox_arg" "$script"
    else
        printf '\nOpen the sign-in link in a browser on this machine when %s prints it.\n' "$label"
        printf '%s\n' "$("tool_${login_agent}_login_hint")"
        provision_attach "$sandbox_arg" "$("tool_${login_agent}_login_port")" "$script
flock -n -E 75 -o \"\$login_lock\" $login_command
code=\$?
if [[ \$code == 75 ]]; then echo 'Sign-in is already running for this agent in this sandbox.' >&2; fi
exit \$code"
    fi
}

login_lock_path() {
    cat <<'SH'
login_locks="$HOME/.cache/agent-foundry"
mkdir -p -m 700 -- "$login_locks" || exit 1
SH
    # shellcheck disable=SC2016 # Expanded inside the sandbox.
    printf 'login_lock="$login_locks/%s-login.lock"\n' "$1"
}

login_relay_lock() {
    cat <<'SH'
exec 9>"$login_lock" || exit 1
if ! flock -n 9; then
    echo "Sign-in is already running for this agent in this sandbox." >&2
    exit 75
fi
SH
}

# Check under the same lock as the login. A status exit code of 1 can also mean a CLI error,
# so require the provider's explicit signed-out response before starting a relay.
login_relay_status_check() {
    local agent=$1
    # shellcheck disable=SC2016 # Expanded inside the sandbox.
    printf 'login_status=$(timeout 20 %s 2>&1)\n' "$("tool_${agent}_login_status")"
    cat <<'SH'
case $? in
    0) echo "This agent is already signed in." >&2; exit 76 ;;
    1) ;;
    *) echo "Could not verify that this agent is signed out." >&2; exit 1 ;;
esac
SH
    # shellcheck disable=SC2016 # Expanded inside the sandbox.
    printf 'if ! %s <<< "$login_status" >/dev/null 2>&1; then\n' "$("tool_${agent}_signed_out_check")"
    cat <<'SH'
    echo "Could not verify that this agent is signed out." >&2
    exit 1
fi
SH
}

# The sandbox shell owns both processes. EOF cancels while waiting for browser input, and the CLI
# has a deadline even if its SSH client disappears. The per-tool fragment defines relay_response.
login_relay_driver() {
    # timeout keeps the lock if the remote shell dies. Its child closes the descriptor
    # before exec so a browser or another descendant cannot hold it after the CLI exits.
    # shellcheck disable=SC2016 # Expanded by the shell launched by timeout.
    local run_cli='exec 9>&-; exec "$@"'
    printf 'exec 3<&0; export BROWSER=/bin/false; timeout --kill-after=2s 360 bash -c %q af-login %s <&4 3<&- 4<&- & login_pid=$!\n' "$run_cli" "$1"
    cat <<'SH'
# The reader signals a known rejection or an uncertain result back to this shell.
abort_login() {
    kill "$login_pid" 2>/dev/null || true
    wait "$login_pid" 2>/dev/null || true
    exit "$1"
}
trap 'abort_login 1' USR1
# A callback transport error can leave the native exchange in progress.
trap 'wait "$login_pid" 2>/dev/null || true; exit 255' USR2
trap 'abort_login 255' HUP INT TERM
(
    if ! IFS= read -r -n 8193 response <&3; then
        echo "Sign-in input closed." >&2
    elif [[ ${#response} -gt 8192 ]]; then
        echo "Sign-in response is too long." >&2
    elif relay_response "$response"; then
        exit 0
    elif [[ $? -eq 2 ]]; then
        kill -USR2 "$$" 2>/dev/null
        exit
    fi
    kill -USR1 "$$" 2>/dev/null
) 9>&- &
relay_pid=$!
trap 'kill "$relay_pid" 2>/dev/null || true' EXIT
wait "$login_pid"
SH
}
