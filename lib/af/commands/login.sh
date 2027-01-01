# shellcheck shell=bash
# af login <sandbox> <agent>: run an agent's browser login in the sandbox. Logins land in the
# data directory, so they survive --recreate.

cmd_login() {
    local label script
    load_config
    provision_check
    check_name sandbox "$sandbox_arg"
    read_record "$sandbox_arg" ||
        fail "There is no sandbox named $sandbox_arg. Create it with af create local <dir>, clone <url> or empty <name>, adding --with $login_agent."
    has_tool "$rec_tools" "$login_agent" ||
        fail "Sandbox $sandbox_arg was created without $login_agent. Add it with: af create --recreate $sandbox_arg --with $(normalize_tools "$rec_tools,$login_agent")"
    provision_exists "$sandbox_arg" ||
        fail "Sandbox $sandbox_arg does not exist. Create it again with: af create --recreate $sandbox_arg"
    label=$("tool_${login_agent}_label")
    printf '\nOpen the sign-in link in a browser on this machine when %s prints it.\n' "$label"
    printf '%s\n' "$("tool_${login_agent}_login_hint")"
    script=". /etc/sandbox-persistent.sh; if ! command -v $login_agent >/dev/null; then echo \"$label is missing from this sandbox. Recreate it with --with $login_agent.\" >&2; exit 127; fi; exec $("tool_${login_agent}_login")"
    provision_attach "$sandbox_arg" "$("tool_${login_agent}_login_port")" "$script"
}
