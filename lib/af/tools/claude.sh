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

tool_claude_login_hint() {
    printf 'Paste the browser'"'"'s authorization code here when Claude Code asks for it.'
}
