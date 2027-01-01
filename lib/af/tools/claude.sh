# shellcheck shell=bash
# Claude Code: the foundry-claude kit, its data folder and its browser login.

tool_claude_kit() { printf 'foundry-claude'; }

# The variable that points the agent at its folder in the data directory.
tool_claude_export() { printf 'CLAUDE_CONFIG_DIR=claude'; }

tool_claude_label() { printf 'Claude Code'; }

# The login command and the loopback port its browser callback needs, if any.
tool_claude_login() { printf 'claude auth login'; }
tool_claude_login_port() { printf ''; }
# Succeeds when signed in, fails with 1 when not.
tool_claude_login_status() { printf 'claude auth status'; }

tool_claude_signed_out_check() { printf '%s' "jq -e '.loggedIn == false'"; }
tool_claude_login_hint() {
    printf 'Paste the browser'"'"'s authorization code here when Claude Code asks for it.'
}

# Give Claude a pipe with a single authorization code. A separate reader lets af stop Claude when
# the client closes stdin before submitting, even though Claude itself can keep waiting on EOF.
tool_claude_relay() {
    cat <<'SH'
input_dir=$(mktemp -d) || exit 1
if ! mkfifo "$input_dir/code"; then
    rmdir "$input_dir"
    exit 1
fi
exec 4<>"$input_dir/code"
unlink "$input_dir/code"
rmdir "$input_dir"
relay_response() {
    case "$1" in
        "") echo "Paste the Claude authorization code." >&2; return 1 ;;
        *) printf '%s\n' "$1" >&4 ;;
    esac
}
SH
}
