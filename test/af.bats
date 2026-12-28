#!/usr/bin/env bats
# Tests af against stand-ins for sbx, ssh and, off macOS, plutil.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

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
    [[ $output == *"Usage: af [--mode <mode>]"* ]] || false
}

@test "a missing project directory prints usage" {
    af
    [ "$status" -eq 2 ]
    [[ $output == *"Usage:"* ]] || false
}

@test "remote mode is not implemented" {
    af --mode remote ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"Remote mode is not implemented yet."* ]] || false
    [ ! -e "$mounts" ]
}

@test "unknown modes, tools and login agents are rejected" {
    af --mode bogus ./proj
    [[ $status -eq 1 && $output == *"Unknown mode: bogus"* ]] || false
    af --with claude,vim ./proj
    [[ $status -eq 1 && $output == *"Unknown tool: vim"* ]] || false
    af --with claude,,codex ./proj
    [[ $status -eq 1 && $output == *"empty tool name"* ]] || false
    af login vscode ./proj
    [[ $status -eq 1 && $output == *"Unknown agent for login: vscode"* ]] || false
    af --kit foundry-claude ./proj
    [[ $status -eq 1 && $output == *"Unknown option: --kit"* ]] || false
}

@test "collaboration creates the sandbox with the selected kits and data mount" {
    af --mode collaboration --with codex,vscode,claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Data:       $workspace/proj_data"* ]] || false
    [[ $output == *"With:       claude,codex,vscode"* ]] || false
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-claude', 'foundry-codex', 'foundry-vscode']" ]
    run sandbox_field proj-collab host_mounts
    [[ $output == *"'host_path': '$launch/proj', 'container_target': '$workspace/proj_workdir'"* ]] || false
    [[ $output == *"'host_path': '$mounts/proj_persistent', 'container_target': '$workspace/proj_persistentdir'"* ]] || false
    [[ $output == *"'host_path': '$mounts/proj-collab_data', 'container_target': '$workspace/proj_data'"* ]] || false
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
    [[ $output == *"'host_path': '$mounts/proj_workdir', 'container_target': '$workspace/proj_workdir'"* ]] || false
    [[ $output == *"'host_path': '$mounts/proj-delegate_data'"* ]] || false
    [ -d "$mounts/proj-delegate_data/.claude" ]
    [ ! -e "$mounts/proj-delegate_data/.codex" ]
}

@test "a sandbox without agents gets an empty data directory and no exports" {
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"With:       none"* ]] || false
    [ -z "$(ls -A "$mounts/proj-collab_data")" ]
    [ -z "$(exports)" ]
}

@test "reuse keeps the recorded selection" {
    af --mode collaboration --with claude ./proj
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Reusing sandbox proj-collab."* ]] || false
    [[ $output == *"With:       claude"* ]] || false
    [ "$(grep -c '^sbx create' "$AFT_STATE/calls")" -eq 1 ]
    af --mode collaboration --with claude ./proj
    [ "$status" -eq 0 ]
}

@test "a different selection on an existing sandbox requires --recreate" {
    af --mode collaboration --with claude ./proj
    af --mode collaboration --with claude,codex ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"was created with --with 'claude'. Add --recreate"* ]] || false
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
    [[ $output == *"predates the agent data mount"* ]] || false
    [[ $output == *"With:       unrecorded"* ]] || false
    [[ $output != *"Data:"* ]] || false
    [ ! -e "$AFT_STATE/sandbox-persistent.sh" ]
}

@test "a sandbox without a record needs --with to recreate and --recreate to change" {
    legacy_sandbox "$workspace"
    af --mode collaboration --recreate ./proj
    [[ $status -eq 1 && $output == *"no recorded tool selection. Pass --with"* ]] || false
    af --mode collaboration --with claude ./proj
    [[ $status -eq 1 && $output == *"no recorded tool selection. Add --recreate"* ]] || false
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
    af --mode collaboration --recreate --with claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Data:       $workspace/proj_data"* ]] || false
}

@test "a sandbox with mounts under /workspace keeps its paths" {
    legacy_sandbox /workspace
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Workdir:    /workspace/proj_workdir"* ]] || false
}

@test "a sandbox with unexpected mounts is refused" {
    legacy_sandbox "$workspace"
    sed -i.bak 's#proj_persistentdir#elsewhere#' "$AFT_STATE/proj-collab.sandbox.json"
    af --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"has different mounts"* ]] || false
}

@test "login requires an existing sandbox" {
    af login claude --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"Create it with: af --mode collaboration --with claude ./proj"* ]] || false
}

@test "login runs the agent with its data directory" {
    af --mode collaboration --with claude,codex ./proj
    af login claude --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"claude auth login CLAUDE_CONFIG_DIR=$workspace/proj_data/.claude"* ]] || false
    af login codex --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"codex login CODEX_HOME=$workspace/proj_data/.codex"* ]] || false
}

@test "login refuses an agent the sandbox was created without" {
    af --mode collaboration --with claude ./proj
    af login codex --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"--with claude,codex --recreate"* ]] || false
    af login claude --with codex --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"login does not accept --with"* ]] || false
}

@test "a failed recreate keeps the new selection for the retry" {
    af --mode collaboration --with claude ./proj
    AFT_FAIL_CREATE=1 af --mode collaboration --recreate --with codex ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"Retry with: af --mode collaboration --with codex ./proj"* ]] || false
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-codex']" ]
}

@test "missing kits are reported before the sandbox is deleted" {
    af --mode collaboration --with claude ./proj
    mkdir -p "$BATS_TEST_TMPDIR/copy/bin"
    cp "$AF" "$BATS_TEST_TMPDIR/copy/bin/af"
    cd "$launch"
    run "$BATS_TEST_TMPDIR/copy/bin/af" --mode collaboration --recreate ./proj
    [[ $status -eq 1 && $output == *"Missing kit: "* ]] || false
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
    [ -f "$AFT_STATE/proj-collab.sandbox.json" ]
}

@test "af finds its kits through absolute and relative symlinks" {
    mkdir -p "$BATS_TEST_TMPDIR/links/nested"
    ln -s "$AF" "$BATS_TEST_TMPDIR/links/af"
    ln -s ../af "$BATS_TEST_TMPDIR/links/nested/af"
    cd "$launch"
    run "$BATS_TEST_TMPDIR/links/nested/af" --mode collaboration --with claude ./proj
    [ "$status" -eq 0 ]
    grep -q -- "--kit $repo/bin/../kits/foundry-claude " "$AFT_STATE/calls"
}

@test "a missing record keeps the exports and refuses login" {
    af --mode collaboration --with claude ./proj
    before=$(exports)
    rm "$mounts/.proj-collab.config"
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"has no recorded tool selection"* ]] || false
    [[ $output == *"With:       unrecorded"* ]] || false
    [ "$(exports)" = "$before" ]
    af login claude --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"--with claude --recreate ./proj"* ]] || false
    [[ $output != *"claude auth login"* ]] || false
}

@test "a sandbox without the data mount still allows login" {
    legacy_sandbox "$workspace"
    af login claude --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"claude auth login CLAUDE_CONFIG_DIR=unset"* ]] || false
}

@test "an unreadable inspection is not reported as different mounts" {
    legacy_sandbox "$workspace"
    printf '{"mounts": []}\n' > "$AFT_STATE/proj-collab.sandbox.json"
    af --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"Cannot read the mounts of proj-collab"* ]] || false
}

@test "a missing plutil is reported before setup" {
    # Provide only what af needs to reach the check.
    mkdir "$BATS_TEST_TMPDIR/tools"
    ln -s "$repo/test/stubs/sbx" "$BATS_TEST_TMPDIR/tools/sbx"
    cd "$launch"
    PATH="$BATS_TEST_TMPDIR/tools" run /bin/bash "$AF" ./proj
    [[ $status -eq 1 && $output == *"plutil is missing"* ]] || false
    [ ! -e "$mounts" ]
}

@test "an early failure leaves no af-mounts directory" {
    af login claude ./proj
    [ "$status" -eq 1 ]
    [ ! -e "$mounts" ]
    mkdir "$launch/plain"
    af ./plain
    [[ $status -eq 1 && $output == *"requires a local Git checkout"* ]] || false
    [ ! -e "$mounts" ]
}

@test "an exported CDPATH does not redirect the project path" {
    mkdir -p "$BATS_TEST_TMPDIR/other/proj"
    CDPATH="$BATS_TEST_TMPDIR/other" af --mode collaboration proj
    [ "$status" -eq 0 ]
    [ "$(cat "$mounts/.proj.source")" = "$launch/proj" ]
}

@test "options are accepted after the project directory" {
    af ./proj --mode collaboration --with claude
    [ "$status" -eq 0 ]
    [[ $output == *"With:       claude"* ]] || false
    af ./proj ./other
    [[ $status -eq 2 && $output == *"Unexpected argument: ./other"* ]] || false
}

@test "login --help prints usage" {
    af login --help
    [[ $status -eq 0 && $output == *"Usage: af"* ]] || false
}

@test "a held lock explains how to recover and is kept" {
    mkdir -p "$mounts/.proj.lock"
    af ./proj
    [[ $status -eq 1 && $output == *"remove it with: rmdir "*".proj.lock"* ]] || false
    [ -d "$mounts/.proj.lock" ]
}

@test "the vscode kit uses the same base image as af" {
    image=$(sed -n "s/^readonly base_image='\(.*\)'$/\1/p" "$AF")
    [ -n "$image" ]
    grep -qF "FROM $image AS cache" "$repo/kits/foundry-vscode/foundry-vscode.dockerfile"
}
