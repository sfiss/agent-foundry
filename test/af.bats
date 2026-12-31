#!/usr/bin/env bats
# Tests af against stand-ins for sbx, ssh, uname and the secret stores.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

setup() {
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
    AF="$repo/bin/af"
    export AFT_STATE="$BATS_TEST_TMPDIR/state"
    mkdir -p "$AFT_STATE" "$BATS_TEST_TMPDIR/launch/proj"
    # af resolves symlinks, as in macOS's /var -> /private/var.
    launch=$(cd "$BATS_TEST_TMPDIR/launch" && pwd -P)
    export PATH="$repo/test/stubs:$PATH"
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

# Pretend to run on a host OS, with stand-ins for its secret store: platform <uname -s>
platform() {
    mkdir -p "$BATS_TEST_TMPDIR/platform"
    printf '#!/bin/sh\necho %s\n' "$1" > "$BATS_TEST_TMPDIR/platform/uname"
    chmod +x "$BATS_TEST_TMPDIR/platform/uname"
    export PATH="$BATS_TEST_TMPDIR/platform:$repo/test/stubs-secrets:$PATH"
}

# Put a stand-in for the host's Paseo CLI on PATH.
with_paseo() {
    export PATH="$repo/test/stubs-paseo:$PATH"
}

# Drop every PATH entry that holds a command: without_command <name>
without_command() {
    local dir rest=$PATH out=''
    while [[ -n $rest ]]; do
        dir=${rest%%:*}
        if [[ $rest == *:* ]]; then rest=${rest#*:}; else rest=''; fi
        if [[ ! -x $dir/$1 ]]; then out="$out${out:+:}$dir"; fi
    done
    export PATH=$out
}

# Drop paseo from PATH, including one installed by Paseo Desktop.
without_paseo() {
    without_command paseo
}

paseo_hosts() {
    python3 -c 'import json, sys; print(" ".join(h["label"] for h in json.load(open(sys.argv[1]))))' \
        "$AFT_STATE/paseo-hosts.json"
}

origin() {
    git -C "$launch/proj" remote add origin "$1"
}

# Store a token as `af github-token` would, with the token on stdin.
store_token() {
    cd "$launch" || return
    run "$AF" github-token ./proj <<< "$1"
}

# Run the lookup command that af gave sbx for a sandbox.
sandbox_token() {
    local command
    command=$(sed -n "s/^$1 github //p" "$AFT_STATE/secrets" | tail -n 1)
    [ -n "$command" ] || return 1
    sh -c "$command"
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

@test "--help prints usage for every command" {
    for command in "" login github-token; do
        # shellcheck disable=SC2086 # An empty command adds no argument.
        af $command --help
        [[ $status -eq 0 && $output == *"af github-token <projectdir>"* ]] || false
    done
}

@test "a missing project directory prints usage" {
    af
    [ "$status" -eq 2 ]
    [[ $output == *"Usage:"* ]] || false
    [ ! -e "$mounts" ]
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

@test "paseo starts its daemon for this project and points SSH sessions at it" {
    without_paseo
    af --mode collaboration --with paseo,claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"With:       claude,paseo"* ]] || false
    [[ $output == *"Paseo:      Register with: paseo host add ssh://proj-collab.sbx --label proj-collab"* ]] || false
    [ "$(sandbox_field proj-collab kits)" = "['foundry-mounts', 'foundry-claude', 'foundry-paseo']" ]
    run sandbox_field proj-collab kit_args
    [[ $output == *"'foundry-paseo.project=proj'"* ]] || false
    [[ $output == *"'foundry-paseo.sandbox=proj-collab'"* ]] || false
    run exports
    [ "$output" = "# >>> agent-foundry >>>
export CLAUDE_CONFIG_DIR=$workspace/proj_data/.claude
export PASEO_HOME=$workspace/proj_data/.paseo
# <<< agent-foundry <<<" ]
}

@test "paseo registers the sandbox on the host's Paseo daemon once" {
    with_paseo
    af --mode collaboration --with paseo ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:      Registered proj-collab on the local Paseo daemon."* ]] || false
    grep -qx 'paseo host add ssh://proj-collab.sbx --label proj-collab' "$AFT_STATE/calls"
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:      Registered proj-collab on the local Paseo daemon."* ]] || false
    [ "$(paseo_hosts)" = "proj-collab" ]
}

@test "a sandbox without paseo is not registered, and a stopped daemon does not fail af" {
    with_paseo
    af --mode collaboration --with claude ./proj
    [ "$status" -eq 0 ]
    [ "$(grep -c '^paseo' "$AFT_STATE/calls")" -eq 0 ]
    AFT_PASEO_DOWN=1 af --mode collaboration --recreate --with paseo ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:      Cannot reach the local Paseo daemon. Register with: paseo host add ssh://proj-collab.sbx --label proj-collab"* ]] || false
}

# Print every folder under af-mounts/ and the project, and every file with its checksum.
host_files() {
    find "$mounts" "$launch/proj" -type d -print -o -type f -exec cksum {} + | LC_ALL=C sort
}

@test "rm removes the sandbox and its Paseo host, and nothing else" {
    with_paseo
    git clone -q "$launch/proj" "$launch/other"
    af --mode collaboration --with paseo ./other
    af --mode delegation --with paseo ./proj
    af --mode collaboration --with claude,paseo ./proj
    echo login > "$mounts/proj-collab_data/.claude/login"
    before=$(host_files)
    af rm --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ ! -e "$AFT_STATE/proj-collab.sandbox.json" ]
    [ -e "$AFT_STATE/other-collab.sandbox.json" ]
    [ -e "$AFT_STATE/proj-delegate.sandbox.json" ]
    [ "$(paseo_hosts)" = "other-collab proj-delegate" ]
    [ "$(host_files)" = "$before" ]
    [[ $output == *"$mounts/proj-collab_data"* ]] || false
    # SBX's own message stays hidden.
    [ "$(grep -c 'Removed sandbox' <<< "$output")" -eq 1 ]
    # The kept record restores the tools.
    af --mode collaboration ./proj
    [[ $status -eq 0 && $output == *"With:       claude,paseo"* ]] || false
}

@test "rm clears every leftover Paseo host of a sandbox that is gone" {
    with_paseo
    af --mode collaboration --with paseo ./proj
    paseo host add ssh://proj-collab.sbx --label renamed
    paseo host add ssh://proj-collab.sbx.example --label unrelated
    rm "$AFT_STATE/proj-collab.sandbox.json"
    af rm --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "unrelated" ]
    af rm --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"proj-collab does not exist"* ]] || false
}

@test "rm works without Paseo and finishes once its daemon runs" {
    with_paseo
    af --mode collaboration --with paseo ./proj
    AFT_PASEO_DOWN=1 af rm --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ ! -e "$AFT_STATE/proj-collab.sandbox.json" ]
    [[ $output == *"af rm --mode collaboration ./proj"* ]] || false
    af rm --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "" ]
    without_paseo
    af --mode collaboration --with claude ./proj
    af rm --mode collaboration ./proj
    [[ $status -eq 0 && $output != *Paseo* ]] || false
}

@test "rm refuses a sandbox that another launch directory created" {
    with_paseo
    mkdir "$launch/elsewhere"
    git clone -q "$launch/proj" "$launch/elsewhere/proj"
    af --mode collaboration --with paseo ./proj
    cd "$launch/elsewhere"
    run "$AF" rm --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"has different mounts"* ]] || false
    [ -e "$AFT_STATE/proj-collab.sandbox.json" ]
    [ "$(paseo_hosts)" = "proj-collab" ]
    [ ! -e "$launch/elsewhere/af-mounts" ]
}

@test "rm works after the project directory is deleted, but only for the recorded path" {
    af --mode collaboration --with claude ./proj
    rm -r "$launch/proj"
    af rm --mode collaboration ./elsewhere/proj
    [ "$status" -eq 1 ]
    [ -e "$AFT_STATE/proj-collab.sandbox.json" ]
    af rm --mode collaboration ./proj/
    [ "$status" -eq 0 ]
    [ ! -e "$AFT_STATE/proj-collab.sandbox.json" ]
}

@test "rm does not guess the mode" {
    af --mode collaboration --with claude ./proj
    af rm ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"af rm --mode collaboration ./proj"* ]] || false
    [ -e "$AFT_STATE/proj-collab.sandbox.json" ]
}

@test "rm reports a failure and keeps what it did not remove" {
    with_paseo
    af --mode collaboration --with paseo ./proj
    AFT_FAIL_RM=1 af rm --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"sbx stub: rm failed"* ]] || false
    [ "$(paseo_hosts)" = "proj-collab" ]
    AFT_FAIL_HOST_RM=1 af rm --mode collaboration ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"af rm --mode collaboration ./proj"* ]] || false
    af rm --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "" ]
}

@test "rm accepts only a mode and a project directory" {
    af --mode collaboration --with claude ./proj
    af rm --mode collaboration --recreate ./proj
    [[ $status -eq 1 && $output == *"rm does not accept --recreate"* ]] || false
    af rm --mode collaboration --with claude ./proj
    [[ $status -eq 1 && $output == *"rm does not accept --with"* ]] || false
    [ -e "$AFT_STATE/proj-collab.sandbox.json" ]
}

# Print a field of each sandbox that af lists for the launch directory: listed <jq filter>
listed() {
    (cd "$launch" && "$AF" ls --json) | jq -r "[.[] | $1 | tostring] | join(\" \")"
}

@test "ls describes this launch directory's sandboxes in af's own format" {
    with_paseo
    af --mode collaboration --with claude,paseo ./proj
    af --mode delegation ./proj
    mkdir "$launch/elsewhere"
    git clone -q "$launch/proj" "$launch/elsewhere/other"
    cd "$launch/elsewhere"
    run "$AF" --mode collaboration --with paseo ./other
    af ls --json
    [ "$status" -eq 0 ]
    # The whole object is a contract with the plugin.
    expected=$(jq -S . <<EOF
{
  "name": "proj-collab",
  "project": "$launch/proj",
  "mode": "collaboration",
  "status": "running",
  "created": "2026-12-31T08:31:44Z",
  "tools": ["claude", "paseo"],
  "paseo": "online",
  "folders": {
    "workdir": "$launch/proj",
    "persistent": "$mounts/proj_persistent",
    "data": "$mounts/proj-collab_data"
  },
  "connect": "env -u SSH_AUTH_SOCK ssh -a proj-collab.sbx"
}
EOF
)
    [ "$(jq -S '.[0]' <<< "$output")" = "$expected" ]
    [ "$(listed .name)" = "proj-collab proj-delegate" ]
    [ "$(listed .paseo)" = "online none" ]
    [ "$(listed .folders.workdir)" = "$launch/proj $mounts/proj_workdir" ]
}

@test "ls translates the status and shows a leftover Paseo host as missing until rm" {
    with_paseo
    af --mode collaboration --with paseo ./proj
    sandbox=$AFT_STATE/proj-collab.sandbox.json
    for state in stopped:stopped hibernating:unknown; do
        jq --arg status "${state%:*}" '.status = $status' "$sandbox" > "$sandbox.new"
        mv "$sandbox.new" "$sandbox"
        [ "$(listed .status)" = "${state#*:}" ]
    done
    [ "$(AFT_PASEO_DOWN=1 listed .paseo)" = "unknown" ]
    rm "$sandbox"
    [ "$(listed '(.name, .status, .created)')" = "proj-collab missing null" ]
    af rm --mode collaboration ./proj
    af ls --json
    [[ $status -eq 0 && $output == "[]" ]] || false
}

@test "ls leaves out a same-named sandbox of another launch directory" {
    with_paseo
    mkdir "$launch/elsewhere"
    git clone -q "$launch/proj" "$launch/elsewhere/proj"
    af --mode collaboration --with paseo ./proj
    af rm --mode collaboration ./proj
    cd "$launch/elsewhere"
    run "$AF" --mode collaboration --with paseo ./proj
    [ "$status" -eq 0 ]
    af ls --json
    [ "$output" = "[]" ]
}

@test "ls includes a sandbox from before the recorded selection" {
    legacy_sandbox /workspace
    [ "$(listed '(.name, .tools)')" = "proj-collab null" ]
}

@test "ls without sandboxes prints an empty list and creates nothing" {
    af ls --json
    [[ $status -eq 0 && $output == "[]" ]] || false
    [ ! -e "$mounts" ]
    af --mode collaboration --with claude ./proj
    for empty in '' null '[]'; do
        AFT_SBX_LS=$empty af ls --json
        [[ $status -eq 0 && $output == "[]" ]] || false
    done
}

@test "ls refuses a sandbox list it cannot read" {
    af --mode collaboration --with claude ./proj
    for list in '{"sandboxes": []}' '[{"id": "x"}]' 'No sandboxes'; do
        AFT_SBX_LS=$list af ls --json
        [[ $status -eq 1 && $output == *"Cannot read the sandbox list"* ]] || false
    done
    af ls
    [[ $status -eq 1 && $output == *"ls requires --json"* ]] || false
}

# Print a field of the af plugin's config, as the plugin reads it: paseo_af_config <field>
paseo_af_config() {
    python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' \
        "$AFT_STATE/paseo-home/plugin-data/af/af.json" "$1"
}

@test "setup paseo makes the local daemon refuse launches and create sandboxes through af" {
    with_paseo
    mkdir "$BATS_TEST_TMPDIR/unrelated"
    PATH="$BATS_TEST_TMPDIR/unrelated:$PATH" af setup paseo
    [ "$status" -eq 0 ]
    python3 - "$AFT_STATE" "$repo/paseo-plugin" <<'EOF'
import json, sys
state, plugin = sys.argv[1:]
config = json.load(open(state + "/paseo-config.json"))
assert config["agents.providers"] == {p: {"enabled": False} for p in ("claude", "codex", "opencode")}, config
assert config["pluginsEnabled"] is True, config
plugins = json.load(open(state + "/paseo-plugins.json"))
assert [(p["id"], p["path"], p["required"]) for p in plugins] == [("af", plugin, True)], plugins
EOF
    [ "$(paseo_af_config afPath)" = "$repo/bin/af" ]
    [ "$(paseo_af_config launchDir)" = "$launch" ]
    path=$(paseo_af_config path)
    for tool in sbx jq git ssh paseo; do
        # shellcheck disable=SC2016 # $1 expands in the inner shell.
        [ "$(env PATH="$path" sh -c 'command -v "$1"' sh "$tool")" = "$(command -v "$tool")" ]
    done
    [[ :$path: != *":$BATS_TEST_TMPDIR/unrelated:"* ]] || false
}

@test "setup paseo again reloads the plugin and records the new launch directory" {
    with_paseo
    af setup paseo
    [ "$status" -eq 0 ]
    mkdir "$launch/other"
    cd "$launch/other" || return
    run "$AF" setup paseo
    [ "$status" -eq 0 ]
    grep -qx 'paseo plugin reload af' "$AFT_STATE/calls"
    [ "$(paseo_af_config launchDir)" = "$launch/other" ]
}

# Print the Paseo version the kit pins.
paseo_pin() {
    jq -r '.dependencies["@getpaseo/cli"]' "$repo/kits/foundry-paseo/package.json"
}

@test "setup paseo accepts a later patch release than the kit's" {
    with_paseo
    pin=$(paseo_pin)
    # Two digits, so a comparison as text would fail.
    AFT_PASEO_VERSION=${pin%.*}.$((${pin##*.} + 10)) af setup paseo
    [ "$status" -eq 0 ]
}

@test "the paseo kit and the af plugin name the version the kit installs" {
    pin=$(paseo_pin)
    grep -qxF "provides: [\"paseo@$pin\"]" "$repo/kits/foundry-paseo/foundry-paseo.yaml"
    [ "$(jq -r .requirements.paseo "$repo/paseo-plugin/paseo-plugin.json")" = "~$pin" ]
    [ "$(jq -r '.devDependencies["@getpaseo/plugin"]' "$repo/paseo-plugin/package.json")" = "$pin" ]
}

@test "setup paseo changes nothing without a matching running daemon or with another plugin source" {
    without_paseo
    af setup paseo
    [ "$status" -eq 1 ]
    [[ $output == *"Install Paseo"* ]] || false
    with_paseo
    AFT_PASEO_DOWN=1 af setup paseo
    [ "$status" -eq 1 ]
    [[ $output == *"Start Paseo"* ]] || false
    pin=$(paseo_pin)
    minor=${pin%.*}
    for version in "${minor%.*}.$((${minor#*.} + 1)).${pin##*.}" "$minor.$((${pin##*.} - 1))" "$pin-nightly.1"; do
        AFT_PASEO_VERSION=$version af setup paseo
        [ "$status" -eq 1 ]
        [[ $output == *"runs $version"*"$pin"* ]] || false
    done
    printf '[{"id": "af", "path": "/elsewhere/paseo-plugin", "required": true}]' > "$AFT_STATE/paseo-plugins.json"
    af setup paseo
    [ "$status" -eq 1 ]
    [[ $output == *"/elsewhere/paseo-plugin"* ]] || false
    rm "$AFT_STATE/paseo-plugins.json"
    without_command sbx
    af setup paseo
    [ "$status" -eq 1 ]
    [[ $output == *"Install SBX"* ]] || false
    [ ! -e "$AFT_STATE/paseo-config.json" ]
    [ ! -e "$AFT_STATE/paseo-home" ]
}

@test "setup accepts only paseo" {
    af setup
    [ "$status" -eq 1 ]
    [[ $output == *"setup requires paseo"* ]] || false
    af setup paseo ./proj
    [ "$status" -eq 1 ]
    [[ $output == *"setup paseo accepts no arguments"* ]] || false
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

@test "delegation starts from the local commit and keeps the sandbox's own work" {
    git -C "$launch/proj" switch -qc feature
    echo committed > "$launch/proj/file"
    git -C "$launch/proj" add file
    git -C "$launch/proj" -c user.email=test@example.com -c user.name=test commit -qm unpushed
    commit=$(git -C "$launch/proj" rev-parse HEAD)
    echo pending > "$launch/proj/file"
    af --with claude ./proj
    [ "$status" -eq 0 ]
    [ "$(git -C "$mounts/proj_workdir" branch --show-current)" = feature ]
    [ "$(git -C "$mounts/proj_workdir" rev-parse HEAD)" = "$commit" ]
    [ "$(cat "$mounts/proj_workdir/file")" = committed ]
    [ "$(cat "$launch/proj/file")" = pending ]
    git -C "$mounts/proj_workdir" switch -qc agent
    echo agent > "$mounts/proj_workdir/file"
    git -C "$launch/proj" switch -qc other
    # Without quotes, no option means a plain reuse.
    for option in '' --recreate; do
        # shellcheck disable=SC2086
        af $option ./proj
        [ "$status" -eq 0 ]
        [ "$(git -C "$mounts/proj_workdir" branch --show-current)" = agent ]
        [ "$(cat "$mounts/proj_workdir/file")" = agent ]
    done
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

@test "a missing jq is reported before setup" {
    # Provide only what af needs to reach the check.
    mkdir "$BATS_TEST_TMPDIR/tools"
    ln -s "$repo/test/stubs/sbx" "$BATS_TEST_TMPDIR/tools/sbx"
    cd "$launch"
    PATH="$BATS_TEST_TMPDIR/tools" run /bin/bash "$AF" ./proj
    [[ $status -eq 1 && $output == *"jq is missing"* ]] || false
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

@test "github-token stores the token in the Keychain for the origin repository" {
    platform Darwin
    origin https://github.com/acme/proj.git
    store_token tok-mac
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/proj in the macOS Keychain"* ]] || false
    [[ $output != *tok-mac* ]] || false
    [ "$(security find-generic-password -s af-github -a github.com/acme/proj -w)" = tok-mac ]
    [ ! -e "$mounts" ]
}

@test "af points the sandbox's GitHub secret at the Keychain on create and reuse" {
    platform Darwin
    origin git@github.com:acme/proj.git
    store_token tok-mac
    af --mode collaboration --with claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:     github.com/acme/proj, token from the macOS Keychain"* ]] || false
    [[ $output != *tok-mac* ]] || false
    [ "$(sandbox_token proj-collab)" = tok-mac ]
    grep -q '^sbx secret set github --sandbox proj-collab --force --no-input --command /' "$AFT_STATE/calls"
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [ "$(grep -c '^proj-collab github ' "$AFT_STATE/secrets")" -eq 2 ]
}

@test "a rotated token reaches the sandbox without rerunning af" {
    platform Darwin
    origin https://github.com/acme/proj
    store_token tok-old
    af --mode collaboration ./proj
    store_token tok-new
    [ "$(sandbox_token proj-collab)" = tok-new ]
}

@test "on Linux the token lives in the Secret Service" {
    platform Linux
    origin ssh://git@github.com/acme/proj.git
    store_token tok-linux
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/proj in the Secret Service"* ]] || false
    [ "$(secret-tool lookup service af-github repo github.com/acme/proj)" = tok-linux ]
    af --with claude ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"token from the Secret Service"* ]] || false
    [ "$(sandbox_token proj-delegate)" = tok-linux ]
}

@test "without a stored token af explains how to add one and sets no secret" {
    platform Darwin
    origin https://github.com/acme/proj.git
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:     github.com/acme/proj, no token stored. Add one with: af github-token ./proj"* ]] || false
    [ ! -e "$AFT_STATE/secrets" ]
}

@test "a project without a GitHub origin gets no GitHub secret" {
    platform Darwin
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:     none, no GitHub origin"* ]] || false
    origin https://gitlab.com/acme/proj.git
    af --mode collaboration ./proj
    [[ $output == *"GitHub:     none, no GitHub origin"* ]] || false
    [ ! -e "$AFT_STATE/secrets" ]
    store_token tok
    [[ $status -eq 1 && $output == *"has no GitHub origin"* ]] || false
}

@test "a host without a secret store keeps working and explains the token setup" {
    platform Linux
    PATH=$(printf '%s' "$PATH" | sed "s#$repo/test/stubs-secrets:##")
    export PATH
    command -v secret-tool >/dev/null && skip "secret-tool is installed on this host"
    origin https://github.com/acme/proj.git
    af --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/proj, no secret store. Install secret-tool"* ]] || false
    store_token tok
    [[ $status -eq 1 && $output == *"Install secret-tool"* ]] || false
}

@test "a failed secret update names the retry" {
    platform Darwin
    origin https://github.com/acme/proj.git
    store_token tok
    AFT_FAIL_SECRET=1 af --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"Cannot set the GitHub token on proj-collab. Retry with: af --mode collaboration ./proj"* ]] || false
}

@test "github-token accepts only a project directory" {
    af github-token --mode collaboration ./proj
    [[ $status -eq 1 && $output == *"github-token accepts only a project directory"* ]] || false
}
