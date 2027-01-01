# shellcheck shell=bash
# af logins --json <sandbox>: whether each agent in a running sandbox is signed in, for the Paseo
# plugin. docs/usage.md describes the format.

cmd_logins() {
    local agent script='' results
    load_config
    provision_check
    check_name sandbox "$sandbox_arg"
    read_record "$sandbox_arg" || fail "There is no sandbox named $sandbox_arg."
    # Connecting would start a stopped sandbox.
    [[ $(provision_status "$sandbox_arg") == running ]] || fail "Sandbox $sandbox_arg is not running."
    for agent in "${agents[@]}"; do
        has_tool "$rec_tools" "$agent" || continue
        script="$script if command -v $agent >/dev/null; then timeout 20 $("tool_${agent}_login_status") >/dev/null 2>&1; echo \"$agent \$?\"; else echo \"$agent 127\"; fi;"
    done
    if [[ -z $script ]]; then
        printf '{}\n'
        return
    fi
    results=$(provision_exec "$sandbox_arg" ". /etc/sandbox-persistent.sh 2>/dev/null;$script") ||
        fail "Cannot reach sandbox $sandbox_arg."
    jq -Rnc '[inputs | split(" ") | {key: .[0], value: (
        if .[1] == "0" then "signed-in" elif .[1] == "1" then "signed-out" else "unknown" end)}] | from_entries' <<< "$results"
}
