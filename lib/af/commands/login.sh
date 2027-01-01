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
    if $login_relay; then
        script="$script
$("tool_${login_agent}_relay")
$(login_relay_driver "$login_command")"
        provision_relay "$sandbox_arg" "$script"
    else
        printf '\nOpen the sign-in link in a browser on this machine when %s prints it.\n' "$label"
        printf '%s\n' "$("tool_${login_agent}_login_hint")"
        provision_attach "$sandbox_arg" "$("tool_${login_agent}_login_port")" "$script exec $login_command"
    fi
}

# The sandbox shell owns both processes. EOF cancels while waiting for browser input, and the CLI
# has a deadline even if its SSH client disappears. The per-tool fragment defines relay_response.
login_relay_driver() {
    printf 'exec 3<&0; export BROWSER=/bin/false; timeout 300 %s <&4 3<&- 4<&- & login_pid=$!\n' "$1"
    cat <<'SH'
(
    if ! IFS= read -r response <&3; then
        echo "Sign-in input closed." >&2
    elif relay_response "$response"; then
        exit 0
    fi
    kill "$login_pid" 2>/dev/null
) &
relay_pid=$!
trap 'kill "$login_pid" "$relay_pid" 2>/dev/null || true' EXIT
trap 'exit 1' HUP INT TERM
wait "$login_pid"
SH
}
