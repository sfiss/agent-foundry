#!/usr/bin/env bats
# Tests af against stand-ins for sbx, ssh and, off macOS, plutil.

setup() {
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
    AF="$repo/bin/af"
    export AFT_STATE="$BATS_TEST_TMPDIR/state"
    launch="$BATS_TEST_TMPDIR/launch"
    mkdir -p "$AFT_STATE" "$launch/proj"
    PATH="$repo/test/stubs:$PATH"
    if ! command -v plutil >/dev/null; then PATH="$repo/test/stubs-linux:$PATH"; fi
    export PATH
    git -C "$launch/proj" init -q
    git -C "$launch/proj" -c user.email=test@example.com -c user.name=test \
        commit -q --allow-empty -m init
    mounts="$launch/af-mounts"
    workspace=/home/agent/workspace
}

af() {
    cd "$launch" || return
    run "$AF" "$@"
}

sandbox_field() {
    python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' \
        "$AFT_STATE/$1.sandbox.json" "$2"
}

exports() {
    cat "$AFT_STATE/sandbox-persistent.sh"
}

# Write a sandbox that predates the data mount and the recorded selection.
legacy_sandbox() {
    local root=$1
    mkdir -p "$mounts/proj_persistent"
    printf '%s\n' "$launch/proj" > "$mounts/.proj.source"
    cat > "$AFT_STATE/proj-collab.sandbox.json" <<EOF
{"host_mounts": [
  {"host_path": "$launch/proj", "container_target": "$root/proj_workdir", "read_only": false},
  {"host_path": "$mounts/proj_persistent", "container_target": "$root/proj_persistentdir", "read_only": false}
]}
EOF
}

@test "runs under the bash the container provides" {
    [[ -z ${AF_EXPECT_BASH:-} ]] && skip "AF_EXPECT_BASH is unset"
    run /bin/bash -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"'
    [ "$output" = "$AF_EXPECT_BASH" ]
}

@test "--help prints usage" {
    af --help
    [ "$status" -eq 0 ]
    [[ $output == *"Usage: af [--mode <mode>]"* ]]
}

@test "a missing project directory prints usage" {
    af
    [ "$status" -eq 2 ]
    [[ $output == *"Usage:"* ]]
}

@test "remote mode is not implemented" {
    af --mode remote ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"Remote mode is not implemented yet."* ]]
    [ ! -e "$mounts" ]
}

@test "unknown modes, tools and login agents are rejected" {
    af --mode bogus ./proj
    [[ $status -eq 1 && $output == *"Unknown mode: bogus"* ]]
    af --with claude,vim ./proj
    [[ $status -eq 1 && $output == *"Unknown tool: vim"* ]]
    af --with claude,,codex ./proj
    [[ $status -eq 1 && $output == *"empty tool name"* ]]
    af login vscode ./proj
    [[ $status -eq 1 && $output == *"Unknown agent for login: vscode"* ]]
    af --kit foundry-claude ./proj
    [[ $status -eq 1 && $output == *"Unknown option: --kit"* ]]
}

@test "collaboration creates the sandbox with the selected kits and data mount" {
    af --mode collaboration --with codex,vscode,claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Data:       $workspace/proj_data"* ]]
    [[ $output == *"With:       claude,codex,vscode"* ]]
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-claude', 'foundry-codex', 'foundry-vscode']" ]
    run sandbox_field proj-collab host_mounts
    [[ $output == *"'host_path': '$launch/proj', 'container_target': '$workspace/proj_workdir'"* ]]
    [[ $output == *"'host_path': '$mounts/proj_persistent', 'container_target': '$workspace/proj_persistentdir'"* ]]
    [[ $output == *"'host_path': '$mounts/proj-collab_data', 'container_target': '$workspace/proj_data'"* ]]
    [ -d "$mounts/proj-collab_data/.claude" ]
    [ -d "$mounts/proj-collab_data/.codex" ]
    grep -qx 'mode=collaboration' "$mounts/.proj-collab.config"
    grep -qx 'with=claude,codex,vscode' "$mounts/.proj-collab.config"
    run exports
    [ "$output" = "# >>> agent-foundry >>>
export CLAUDE_CONFIG_DIR=$workspace/proj_data/.claude
export CODEX_HOME=$workspace/proj_data/.codex
# <<< agent-foundry <<<" ]
}

@test "delegation is the default and seeds a managed workdir" {
    af --with claude ./proj
    [ "$status" -eq 0 ]
    [ -d "$mounts/proj_workdir/.git" ]
    [ -f "$AFT_STATE/proj-delegate.sandbox.json" ]
    run sandbox_field proj-delegate host_mounts
    [[ $output == *"'host_path': '$mounts/proj_workdir', 'container_target': '$workspace/proj_workdir'"* ]]
    [[ $output == *"'host_path': '$mounts/proj-delegate_data'"* ]]
    [ -d "$mounts/proj-delegate_data/.claude" ]
    [ ! -e "$mounts/proj-delegate_data/.codex" ]
}

@test "a sandbox without agents gets an empty data directory and no exports" {
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"With:       none"* ]]
    [ -z "$(ls -A "$mounts/proj-collab_data")" ]
    [ -z "$(exports)" ]
}

@test "reuse keeps the recorded selection" {
    af --mode collaboration --with claude ./proj
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Reusing sandbox proj-collab."* ]]
    [[ $output == *"With:       claude"* ]]
    [ "$(grep -c '^sbx create' "$AFT_STATE/calls")" -eq 1 ]
    af --mode collaboration --with claude ./proj
    [ "$status" -eq 0 ]
}

@test "a different selection on an existing sandbox requires --recreate" {
    af --mode collaboration --with claude ./proj
    af --mode collaboration --with claude,codex ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"was created with --with 'claude'. Add --recreate"* ]]
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
}

@test "recreate replaces kits, record and exports and keeps other env lines" {
    af --mode collaboration --with claude,codex ./proj
    printf 'export USER_LINE=keep\n' >> "$AFT_STATE/sandbox-persistent.sh"
    af --mode collaboration --recreate --with codex,vscode ./proj
    [ "$status" -eq 0 ]
    grep -q '^sbx rm --force proj-collab$' "$AFT_STATE/calls"
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-codex', 'foundry-vscode']" ]
    grep -qx 'with=codex,vscode' "$mounts/.proj-collab.config"
    run exports
    [ "$output" = "export USER_LINE=keep
# >>> agent-foundry >>>
export CODEX_HOME=$workspace/proj_data/.codex
# <<< agent-foundry <<<" ]
    [ -d "$mounts/proj-collab_data/.claude" ]
}

@test "recreate without --with reuses the recorded selection" {
    af --mode collaboration --with codex ./proj
    af --mode collaboration --recreate ./proj
    [ "$status" -eq 0 ]
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-codex']" ]
}

@test "a sandbox from before the data mount is reused without exports" {
    legacy_sandbox "$workspace"
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"predates the agent data mount"* ]]
    [[ $output == *"With:       unrecorded"* ]]
    [[ $output != *"Data:"* ]]
    [ ! -e "$AFT_STATE/sandbox-persistent.sh" ]
}

@test "a sandbox without a record needs --with to recreate and --recreate to change" {
    legacy_sandbox "$workspace"
    af --mode collaboration --recreate ./proj
    [[ $status -eq 1 && $output == *"no recorded tool selection. Pass --with"* ]]
    af --mode collaboration --with claude ./proj
    [[ $status -eq 1 && $output == *"no recorded tool selection. Add --recreate"* ]]
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
    af --mode collaboration --recreate --with claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Data:       $workspace/proj_data"* ]]
}

@test "a sandbox with mounts under /workspace keeps its paths" {
    legacy_sandbox /workspace
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Workdir:    /workspace/proj_workdir"* ]]
}

@test "a sandbox with unexpected mounts is refused" {
    legacy_sandbox "$workspace"
    sed -i.bak 's#proj_persistentdir#elsewhere#' "$AFT_STATE/proj-collab.sandbox.json"
    af --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"has different mounts"* ]]
}

@test "login requires an existing sandbox" {
    af login claude --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"Create it with: af --mode collaboration --with claude ./proj"* ]]
}

@test "login runs the agent with its data directory" {
    af --mode collaboration --with claude,codex ./proj
    af login claude --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"claude auth login CLAUDE_CONFIG_DIR=$workspace/proj_data/.claude"* ]]
    af login codex --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"codex login CODEX_HOME=$workspace/proj_data/.codex"* ]]
}

@test "login refuses an agent the sandbox was created without" {
    af --mode collaboration --with claude ./proj
    af login codex --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"--with claude,codex --recreate"* ]]
    af login claude --with codex --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"login does not accept --with"* ]]
}
