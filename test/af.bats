#!/usr/bin/env bats
# Tests af against stand-ins for sbx, ssh, paseo, uname and the secret stores.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

setup() {
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
    AF="$repo/bin/af"
    export AFT_STATE="$BATS_TEST_TMPDIR/state"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$AFT_STATE" "$HOME" "$BATS_TEST_TMPDIR/work/proj"
    # af resolves symlinks, as in macOS's /var -> /private/var.
    work=$(cd "$BATS_TEST_TMPDIR/work" && pwd -P)
    export PATH="$repo/test/stubs:$PATH"
    # A clone of a URL that serve did not map fails instead of asking for a login.
    export GIT_TERMINAL_PROMPT=0
    # Never reach a real Paseo daemon, such as the one in an AgentFoundry sandbox.
    without_paseo
    git -C "$work/proj" init -q
    commit "$work/proj" init
    "$AF" setup --mounts "$BATS_TEST_TMPDIR/afmounts" >/dev/null
    mounts=$(cd "$BATS_TEST_TMPDIR/afmounts" && pwd -P)
    workspace=/home/agent/workspace
    agent_data=/home/agent/.agent-data
}

af() {
    cd "$work" || return
    run "$AF" "$@"
}

# Run af with a terminal as its input and output, typing one line: af_tty <line> <af argument>...
af_tty() {
    local line=$1
    shift
    cd "$work" || return
    run python3 -c '
import os, pty, sys
pid, fd = pty.fork()
if pid == 0:
    os.execv(sys.argv[2], sys.argv[2:])
os.write(fd, sys.argv[1].encode() + b"\n")
out = b""
while True:
    try:
        data = os.read(fd, 1024)
    except OSError:
        break
    if not data:
        break
    out += data
sys.stdout.write(out.decode().replace("\r\n", "\n"))
sys.exit(os.waitpid(pid, 0)[1] >> 8)
' "$line" "$AF" "$@"
}

# commit <repository> <message>
commit() {
    git -C "$1" -c user.email=test@example.com -c user.name=test commit -q --allow-empty -m "$2"
}

sandbox_field() {
    python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' \
        "$AFT_STATE/$1.sandbox.json" "$2"
}

# Print a sandbox's mounts as sorted "<host path> -> <sandbox path>" lines.
sandbox_mounts() {
    jq -r '.host_mounts[] | "\(.host_path) -> \(.container_target)"' "$AFT_STATE/$1.sandbox.json" | LC_ALL=C sort
}

# Print a field of a sandbox's record: record_field <sandbox> <jq filter>
record_field() {
    jq -c "$2" "$mounts/sandboxes/$1/sandbox.json"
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
    git -C "$work/proj" remote add origin "$1"
}

# Store a token as `af github-token` would, with the token on stdin: store_token <target> <token>
store_token() {
    cd "$work" || return
    run "$AF" github-token "$1" <<< "$2"
}

# Run the lookup command that af gave sbx for a sandbox.
sandbox_token() {
    local command
    command=$(sed -n "s/^$1 github //p" "$AFT_STATE/secrets" | tail -n 1)
    [ -n "$command" ] || return 1
    sh -c "$command"
}

# Let `git clone <url>` in the sandbox stand-in reach a local repository: serve <url> <repository>
serve() {
    git -C "$HOME" config --global url."$2".insteadOf "$1"
}

@test "runs under the bash the container provides" {
    [[ -z ${AF_EXPECT_BASH:-} ]] && skip "AF_EXPECT_BASH is unset"
    run /bin/bash -c 'echo "${BASH_VERSINFO[0]}.${BASH_VERSINFO[1]}"'
    [ "$status" -eq 0 ]
    [ "$output" = "$AF_EXPECT_BASH" ]
}

@test "--help prints usage for every command" {
    for command in "" setup create ls rm login github-token; do
        # shellcheck disable=SC2086 # An empty command adds no argument.
        af $command --help
        [[ $status -eq 0 && $output == *"af create local <dir>"* ]] || false
    done
    af
    [[ $status -eq 2 && $output == *"Pass a command."* ]] || false
}

@test "every command but setup needs af setup first, and creates nothing without it" {
    rm "$HOME/.agent-foundry/config.json"
    for command in "create local ./proj" "create --recreate proj" "ls --json" "rm proj" "login proj claude" "github-token proj"; do
        # shellcheck disable=SC2086 # Split the command into its arguments.
        af $command
        [[ $status -eq 1 && $output == *"af is not set up. Run: af setup"* ]] || false
    done
    [ -z "$(ls -A "$mounts")" ]
    [ -z "$(ls -A "$AFT_STATE")" ]
}

@test "setup proposes a folder in ~/.agent-foundry and keeps the chosen one on later runs" {
    rm "$HOME/.agent-foundry/config.json"
    af setup < /dev/null
    [ "$status" -eq 0 ]
    [ "$(jq -r .mounts "$HOME/.agent-foundry/config.json")" = "$(cd "$HOME" && pwd -P)/.agent-foundry/afmounts" ]
    [ -d "$HOME/.agent-foundry/afmounts" ]
    af setup --mounts ./elsewhere
    [ "$status" -eq 0 ]
    [ "$(jq -r .mounts "$HOME/.agent-foundry/config.json")" = "$work/elsewhere" ]
    af setup < /dev/null
    [ "$(jq -r .mounts "$HOME/.agent-foundry/config.json")" = "$work/elsewhere" ]
    af setup --mounts "$work/a:b"
    [[ $status -eq 1 && $output == *"omit colons"* ]] || false
}

@test "setup records a projects folder and keeps it, and the afmounts folder, on later runs" {
    mkdir "$work/projects"
    af setup --projects ./projects
    [[ $status -eq 0 && $output == *"Projects: $work/projects"* ]] || false
    af setup < /dev/null
    af setup --mounts ./elsewhere
    [ "$(jq -c '[.mounts, .projects]' "$HOME/.agent-foundry/config.json")" = "[\"$work/elsewhere\",\"$work/projects\"]" ]
    af setup --projects ./missing
    [[ $status -eq 1 && $output == *"$work/missing is not a folder"* ]] || false
    [ "$(jq -r .projects "$HOME/.agent-foundry/config.json")" = "$work/projects" ]
}

@test "dirs lists the projects folder's direct subfolders and marks Git repositories" {
    af dirs --json
    [[ $status -eq 0 && $output == '{"projects":null,"dirs":[]}' ]] || false
    projects="$work/projects"
    mkdir -p "$projects/plain/nested" "$projects/.hidden" "$projects/repo"
    git -C "$projects/repo" init -q
    touch "$projects/file"
    ln -s "$work/proj" "$projects/linked"
    af setup --projects ./projects
    af dirs --json
    [ "$status" -eq 0 ]
    [ "$(jq -r .projects <<< "$output")" = "$projects" ]
    [ "$(jq -r --arg base "$projects" '.dirs[] | "\(.name) \(.path == "\($base)/\(.name)") \(.git)"' <<< "$output")" = "linked true true
plain true false
repo true true" ]
    mv "$projects" "$work/moved"
    af dirs --json
    [[ $status -eq 1 && $output == *"The projects folder $projects is missing"* ]] || false
}

@test "setup does not leave sandboxes behind in the old folder" {
    af create local ./proj
    af setup --mounts ./moved
    [[ $status -eq 1 && $output == *"$mounts holds sandboxes"* ]] || false
    [ "$(jq -r .mounts "$HOME/.agent-foundry/config.json")" = "$mounts" ]
    mv "$mounts"/* "$work/moved/"
    af setup --mounts ./moved
    [ "$status" -eq 0 ]
    af create local ./proj
    [[ $status -eq 1 && $output == *"Replace it with --recreate"* ]] || false
    af create --recreate proj
    [ "$status" -eq 0 ]
    af ls --json
    [ "$(jq -r '.[0].folders.data' <<< "$output")" = "$work/moved/sandboxes/proj/data" ]
}

@test "create requires one mode and its source" {
    af create ./proj
    [[ $status -eq 2 && $output == *"Unknown mode: ./proj. Use local <dir>, clone <url> or empty <name>."* ]] || false
    af create
    [[ $status -eq 2 && $output == *"create requires a mode"* ]] || false
    af create local
    [[ $status -eq 2 && $output == *"create local requires a directory"* ]] || false
    af create local ./proj ./other
    [[ $status -eq 2 && $output == *"Unexpected argument: ./other"* ]] || false
    af ./proj
    [[ $status -eq 2 && $output == *"Unknown command: ./proj"* ]] || false
    af create local ./proj --branch main
    [[ $status -eq 1 && $output == *"--branch works only with clone"* ]] || false
    [ -z "$(ls -A "$AFT_STATE")" ]
}

@test "unknown tools, options and login agents are rejected" {
    af create local ./proj --with claude,vim
    [[ $status -eq 1 && $output == *"Unknown tool: vim"* ]] || false
    af create local ./proj --with claude,,codex
    [[ $status -eq 1 && $output == *"empty tool name"* ]] || false
    af create local ./proj --kit foundry-claude
    [[ $status -eq 1 && $output == *"Unknown option: --kit"* ]] || false
    af login proj vscode
    [[ $status -eq 1 && $output == *"Unknown agent for login: vscode"* ]] || false
}

@test "local mode mounts the directory, the project's shared folder and the sandbox's folders" {
    af create local ./proj --with codex,vscode,claude
    [ "$status" -eq 0 ]
    [[ $output == *"Sandbox:   proj (local, $work/proj)"* ]] || false
    [[ $output == *"Workdir:   $workspace/proj"* ]] || false
    [[ $output == *"With:      claude,codex,vscode"* ]] || false
    [ "$(sandbox_field proj kits)" = "['foundry-mounts', 'foundry-claude', 'foundry-codex', 'foundry-vscode']" ]
    [ "$(sandbox_field proj kit_args)" = "['foundry-mounts.project=proj']" ]
    [ "$(sandbox_mounts proj)" = "$mounts/projects/proj/shared -> $workspace/shared
$mounts/sandboxes/proj/data -> $agent_data
$mounts/sandboxes/proj/worktrees -> $workspace/worktrees
$work/proj -> $workspace/proj" ]
    [ -d "$mounts/sandboxes/proj/data/claude" ]
    [ -d "$mounts/sandboxes/proj/data/codex" ]
    [ "$(record_field proj '[.name, .project, .mode, .source, .tools]')" = "[\"proj\",\"proj\",\"local\",\"$work/proj\",[\"claude\",\"codex\",\"vscode\"]]" ]
    run exports
    [ "$output" = "# >>> agent-foundry >>>
export CLAUDE_CONFIG_DIR=$agent_data/claude
export CODEX_HOME=$agent_data/codex
# <<< agent-foundry <<<" ]
}

@test "the project is named after the folder and the sandbox after the project, unless given" {
    mkdir "$work/My Proj_2"
    af create local "./My Proj_2"
    [ "$status" -eq 0 ]
    [ "$(record_field my-proj-2 .project)" = '"my-proj-2"' ]
    af create local ./proj --project app --name app-review
    [ "$status" -eq 0 ]
    [[ $output == *"Workdir:   $workspace/app"* ]] || false
    [ "$(record_field app-review .project)" = '"app"' ]
    [ -d "$mounts/projects/app/shared" ]
}

@test "invalid and reserved names are refused before anything is created" {
    af create local ./proj --name Bad_Name
    [[ $status -eq 1 && $output == *"Invalid sandbox name: 'Bad_Name'"* ]] || false
    af create empty My-Notes
    [[ $status -eq 1 && $output == *"Invalid project name: 'My-Notes'"* ]] || false
    mkdir "$work/shared"
    af create local ./shared
    [[ $status -eq 1 && $output == *"'shared' is reserved"* ]] || false
    af create local ./proj --project worktrees
    [[ $status -eq 1 && $output == *"'worktrees' is reserved"* ]] || false
    af create local ./missing
    [[ $status -eq 1 && $output == *"Cannot open directory: ./missing"* ]] || false
    [ -z "$(ls -A "$mounts")" ]
    [ -z "$(ls -A "$AFT_STATE")" ]
}

@test "sandboxes of the same project share its folder, and create names the others" {
    af create local ./proj
    af create empty notes --project proj --name proj-notes
    [ "$status" -eq 0 ]
    [[ $output == *"Project:   proj, shared with: proj"* ]] || false
    [[ $(sandbox_mounts proj-notes) == *"$mounts/projects/proj/shared -> $workspace/shared"* ]] || false
    [[ $(sandbox_mounts proj) == *"$mounts/projects/proj/shared -> $workspace/shared"* ]] || false
}

@test "clone mode clones inside the sandbox on create, from the default branch or --branch" {
    git -C "$work/proj" switch -qc feature
    commit "$work/proj" feature
    git -C "$work/proj" switch -q -
    serve https://github.com/acme/widget.git "$work/proj"
    af create clone https://github.com/acme/widget.git --with claude
    [ "$status" -eq 0 ]
    [[ $output == *"Sandbox:   widget (clone, https://github.com/acme/widget.git)"* ]] || false
    clone="$mounts/sandboxes/widget/workdir"
    [ "$(git -C "$clone" log -1 --format=%s)" = init ]
    [[ $(sandbox_mounts widget) == *"$clone -> $workspace/widget"* ]] || false
    af create clone https://github.com/acme/widget.git --name widget-feature --branch feature
    [ "$status" -eq 0 ]
    [ "$(git -C "$mounts/sandboxes/widget-feature/workdir" branch --show-current)" = feature ]
    [ "$(record_field widget-feature .branch)" = '"feature"' ]
}

@test "a failed clone keeps the sandbox, and create clones again only into an empty workdir" {
    serve https://github.com/acme/later.git "$work/later"
    af create clone https://github.com/acme/later.git
    [ "$status" -eq 1 ]
    [[ $output == *"Cannot clone https://github.com/acme/later.git in later. The sandbox stays; retry with: af create clone https://github.com/acme/later.git"* ]] || false
    [ -f "$AFT_STATE/later.sandbox.json" ]
    git clone -q "$work/proj" "$work/later"
    af create clone https://github.com/acme/later.git
    [ "$status" -eq 0 ]
    [ "$(git -C "$mounts/sandboxes/later/workdir" log -1 --format=%s)" = init ]
    git -C "$mounts/sandboxes/later/workdir" switch -qc agent
    echo agent > "$mounts/sandboxes/later/workdir/work"
    for option in '' --recreate; do
        # shellcheck disable=SC2086 # Without quotes, no option means a plain reuse.
        af create clone https://github.com/acme/later.git $option
        [ "$status" -eq 0 ]
        [ "$(git -C "$mounts/sandboxes/later/workdir" branch --show-current)" = agent ]
        [ "$(cat "$mounts/sandboxes/later/workdir/work")" = agent ]
    done
}

@test "empty mode starts with an empty workdir and no repository" {
    platform Darwin
    af create empty notes --with claude
    [ "$status" -eq 0 ]
    [[ $output == *"Sandbox:   notes (empty)"* ]] || false
    [[ $output == *"GitHub:    none, no GitHub repository"* ]] || false
    [ -d "$mounts/sandboxes/notes/workdir" ]
    [ -z "$(ls -A "$mounts/sandboxes/notes/workdir")" ]
    [ "$(record_field notes '[.mode, .source]')" = '["empty",null]' ]
    [ ! -e "$AFT_STATE/secrets" ]
}

@test "a name in use for another source, or by a sandbox af did not create, is refused" {
    af create local ./proj
    git clone -q "$work/proj" "$work/other/proj"
    af create local ./other/proj
    [[ $status -eq 1 && $output == *"Sandbox proj already exists for local, $work/proj, project proj. Choose another name with --name."* ]] || false
    af create clone https://github.com/acme/proj.git
    [[ $status -eq 1 && $output == *"Sandbox proj already exists"* ]] || false
    printf '{"host_mounts": []}' > "$AFT_STATE/foreign.sandbox.json"
    af create empty foreign
    [[ $status -eq 1 && $output == *"A sandbox named foreign exists, but af has no record of it."* ]] || false
    [ ! -e "$mounts/sandboxes/foreign" ]
}

@test "reuse keeps the recorded selection, and a different one requires --recreate" {
    af create local ./proj --with claude
    af create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Reusing sandbox proj."* ]] || false
    [[ $output == *"With:      claude"* ]] || false
    af create local ./proj --with claude
    [ "$status" -eq 0 ]
    af create local ./proj --with claude,codex
    [[ $status -eq 1 && $output == *"was created with --with 'claude'. Add --recreate"* ]] || false
    [ "$(grep -c '^sbx create' "$AFT_STATE/calls")" -eq 1 ]
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
}

@test "recreate replaces kits, record and exports, and keeps host folders and other env lines" {
    af create local ./proj --with claude,codex
    echo login > "$mounts/sandboxes/proj/data/claude/login"
    printf 'export USER_LINE=keep\n' >> "$AFT_STATE/sandbox-persistent.sh"
    af create local ./proj --recreate --with codex,vscode
    [ "$status" -eq 0 ]
    [ "$(sandbox_field proj kits)" = "['foundry-mounts', 'foundry-codex', 'foundry-vscode']" ]
    [ "$(record_field proj .tools)" = '["codex","vscode"]' ]
    run exports
    [ "$output" = "export USER_LINE=keep
# >>> agent-foundry >>>
export CODEX_HOME=$agent_data/codex
# <<< agent-foundry <<<" ]
    [ "$(cat "$mounts/sandboxes/proj/data/claude/login")" = login ]
    af create --recreate proj
    [ "$status" -eq 0 ]
    [ "$(sandbox_field proj kits)" = "['foundry-mounts', 'foundry-codex', 'foundry-vscode']" ]
    [ "$(grep -c '^sbx rm --force proj$' "$AFT_STATE/calls")" -eq 2 ]
}

@test "create --recreate <sandbox> needs a recorded sandbox and accepts only --with" {
    af create --recreate proj
    [[ $status -eq 1 && $output == *"There is no sandbox named proj."* ]] || false
    af create local ./proj
    af create --recreate proj --name other
    [[ $status -eq 1 && $output == *"accepts only --with"* ]] || false
    af create --recreate proj --with claude
    [ "$status" -eq 0 ]
    [ "$(record_field proj .tools)" = '["claude"]' ]
}

@test "a failed recreate keeps the new selection for the retry" {
    af create local ./proj --with claude
    AFT_FAIL_CREATE=1 af create local ./proj --recreate --with codex
    [ "$status" -eq 1 ]
    [[ $output == *"Retry with: af create local ./proj --with codex"* ]] || false
    af create local ./proj
    [ "$status" -eq 0 ]
    [ "$(sandbox_field proj kits)" = "['foundry-mounts', 'foundry-codex']" ]
}

@test "missing kits are reported before the sandbox is deleted" {
    af create local ./proj --with claude
    mkdir -p "$BATS_TEST_TMPDIR/copy"
    cp -R "$repo/bin" "$repo/lib" "$BATS_TEST_TMPDIR/copy/"
    cd "$work"
    run "$BATS_TEST_TMPDIR/copy/bin/af" create local ./proj --recreate
    [[ $status -eq 1 && $output == *"Missing kit: "* ]] || false
    [ "$(grep -c '^sbx rm' "$AFT_STATE/calls")" -eq 0 ]
    [ -f "$AFT_STATE/proj.sandbox.json" ]
}

@test "af finds its modules and kits through absolute and relative symlinks" {
    mkdir -p "$BATS_TEST_TMPDIR/links/nested"
    ln -s "$AF" "$BATS_TEST_TMPDIR/links/af"
    ln -s ../af "$BATS_TEST_TMPDIR/links/nested/af"
    cd "$work"
    run "$BATS_TEST_TMPDIR/links/nested/af" create local ./proj --with claude
    [ "$status" -eq 0 ]
    grep -q -- "--kit $repo/kits/foundry-claude " "$AFT_STATE/calls"
}

@test "a sandbox whose mounts differ from its record is reused or removed only after --recreate" {
    af create local ./proj
    sed -i.bak "s#$work/proj#$work/elsewhere#" "$AFT_STATE/proj.sandbox.json"
    af create local ./proj
    [[ $status -eq 1 && $output == *"Sandbox proj has other mounts than af recorded for it."* ]] || false
    af rm proj
    [[ $status -eq 1 && $output == *"other mounts"* ]] || false
    [ -e "$AFT_STATE/proj.sandbox.json" ]
    af create local ./proj --recreate
    [ "$status" -eq 0 ]
    [[ $(sandbox_mounts proj) == *"$work/proj -> $workspace/proj"* ]] || false
    printf '{"mounts": []}\n' > "$AFT_STATE/proj.sandbox.json"
    af create local ./proj
    [[ $status -eq 1 && $output == *"Cannot read the mounts of proj"* ]] || false
}

@test "paseo starts its daemon with fixed paths and points SSH sessions at it" {
    af create local ./proj --with paseo,claude
    [ "$status" -eq 0 ]
    [[ $output == *"With:      claude,paseo"* ]] || false
    [[ $output == *"Paseo:     Register with: paseo host add ssh://proj.sbx --label proj"* ]] || false
    [ "$(sandbox_field proj kits)" = "['foundry-mounts', 'foundry-claude', 'foundry-paseo']" ]
    [ "$(sandbox_field proj kit_args)" = "['foundry-mounts.project=proj']" ]
    [ -d "$mounts/sandboxes/proj/data/paseo" ]
    run exports
    [ "$output" = "# >>> agent-foundry >>>
export CLAUDE_CONFIG_DIR=$agent_data/claude
export PASEO_HOME=$agent_data/paseo
# <<< agent-foundry <<<" ]
}

@test "paseo registers the sandbox on the host's Paseo daemon once" {
    with_paseo
    af create local ./proj --with paseo
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:     Registered proj on the local Paseo daemon."* ]] || false
    grep -qx 'paseo host add ssh://proj.sbx --label proj' "$AFT_STATE/calls"
    af create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:     Registered proj on the local Paseo daemon."* ]] || false
    [ "$(paseo_hosts)" = "proj" ]
}

# Print a sandbox's Paseo projects as "<host path> <kind>" lines: paseo_projects <sandbox>
paseo_projects() {
    jq -r '.[] | "\(.path) \(.kind)"' "$AFT_STATE/$1.paseo-projects.json"
}

@test "paseo adds the checkout as a project on the sandbox's daemon once it starts, after the clone" {
    AFT_SANDBOX_PASEO_DOWN=3 af create local ./proj --with paseo
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:     Register with: paseo host add ssh://proj.sbx --label proj"$'\n'"           Added $workspace/proj as a project on the sandbox's Paseo daemon."* ]] || false
    [ "$(paseo_projects proj)" = "$work/proj git" ]
    # Registers once the daemon answers, instead of retrying the registration.
    [ "$(grep -c '^sandbox paseo project create' "$AFT_STATE/calls")" -eq 1 ]
    serve https://github.com/acme/widget.git "$work/proj"
    af create clone https://github.com/acme/widget.git --with paseo
    [ "$status" -eq 0 ]
    [ "$(paseo_projects widget)" = "$mounts/sandboxes/widget/workdir git" ]
}

@test "a sandbox daemon that does not start, or refuses the project, does not fail af" {
    AFT_SANDBOX_PASEO_DOWN=always af create empty notes --with paseo
    [ "$status" -eq 0 ]
    [[ $output == *"The sandbox's Paseo daemon did not start within a minute. Add $workspace/notes in the app, or run in the sandbox: paseo project create $workspace/notes"* ]] || false
    [ "$(grep -c '^sandbox paseo project create' "$AFT_STATE/calls")" -eq 0 ]
    [ ! -e "$AFT_STATE/notes.paseo-projects.json" ]
    AFT_SANDBOX_PASEO_ERROR='Directory is busy' af create empty notes
    [ "$status" -eq 0 ]
    [[ $output == *"Cannot add $workspace/notes as a project on the sandbox's Paseo daemon: Error: Directory is busy. Add it in the app, or run in the sandbox: paseo project create $workspace/notes"* ]] || false
    [ "$(grep -c '^sandbox paseo project create' "$AFT_STATE/calls")" -eq 1 ]
}

@test "a sandbox without paseo is not registered, and a stopped daemon does not fail af" {
    with_paseo
    af create local ./proj --with claude
    [ "$status" -eq 0 ]
    [ "$(grep -c '^paseo host add' "$AFT_STATE/calls")" -eq 0 ]
    [ "$(grep -c '^sandbox paseo' "$AFT_STATE/calls")" -eq 0 ]
    AFT_PASEO_DOWN=1 af create local ./proj --recreate --with paseo
    [ "$status" -eq 0 ]
    [[ $output == *"Paseo:     Cannot reach the local Paseo daemon. Register with: paseo host add ssh://proj.sbx --label proj"* ]] || false
}

# Print every folder under afmounts and the project, and every file with its checksum.
host_files() {
    find "$mounts" "$work/proj" -type d -print -o -type f -exec cksum {} + | LC_ALL=C sort
}

@test "rm removes the sandbox and its Paseo host, and nothing else" {
    with_paseo
    af create empty other --with paseo
    af create local ./proj --name proj-review --with paseo
    af create local ./proj --with claude,paseo
    echo login > "$mounts/sandboxes/proj/data/claude/login"
    before=$(host_files)
    af rm proj
    [ "$status" -eq 0 ]
    [ ! -e "$AFT_STATE/proj.sandbox.json" ]
    [ -e "$AFT_STATE/other.sandbox.json" ]
    [ -e "$AFT_STATE/proj-review.sandbox.json" ]
    [ "$(paseo_hosts)" = "other proj-review" ]
    [ "$(host_files)" = "$before" ]
    [[ $output == *"Kept on this machine:"*"$mounts/sandboxes/proj"* ]] || false
    # The Paseo app keeps its own copy of the host, and only the app can remove it.
    [[ $output == *"remove proj in the app on each device: Settings, the host, Remove host"* ]] || false
    # SBX's own message stays hidden.
    [ "$(grep -c 'Removed sandbox' <<< "$output")" -eq 1 ]
    # The kept record restores the sandbox.
    af create local ./proj
    [[ $status -eq 0 && $output == *"With:      claude,paseo"* ]] || false
}

@test "rm leaves a sandbox af did not create alone" {
    printf '{"host_mounts": []}' > "$AFT_STATE/foreign.sandbox.json"
    af rm foreign
    [[ $status -eq 1 && $output == *"af has no record of sandbox foreign"* ]] || false
    [ -e "$AFT_STATE/foreign.sandbox.json" ]
    af rm absent
    [[ $status -eq 1 && $output == *"Sandbox absent does not exist."* ]] || false
}

@test "rm clears every leftover Paseo host of a sandbox that is gone" {
    with_paseo
    af create local ./proj --with paseo
    paseo host add ssh://proj.sbx --label renamed
    paseo host add ssh://proj.sbx.example --label unrelated
    rm "$AFT_STATE/proj.sandbox.json"
    af rm proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "unrelated" ]
    af rm proj
    [[ $status -eq 1 && $output == *"proj does not exist"* ]] || false
}

@test "rm works without Paseo and finishes once its daemon runs" {
    with_paseo
    af create local ./proj --with paseo
    AFT_PASEO_DOWN=1 af rm proj
    [ "$status" -eq 0 ]
    [ ! -e "$AFT_STATE/proj.sandbox.json" ]
    [[ $output == *"start Paseo and run: af rm proj"* ]] || false
    af rm proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "" ]
    without_paseo
    af create local ./proj --with claude --recreate
    af rm proj
    [[ $status -eq 0 && $output != *Paseo* ]] || false
}

@test "rm reports a failure and keeps what it did not remove" {
    with_paseo
    af create local ./proj --with paseo
    AFT_FAIL_RM=1 af rm proj
    [[ $status -eq 1 && $output == *"sbx stub: rm failed"* ]] || false
    [ "$(paseo_hosts)" = "proj" ]
    AFT_FAIL_HOST_RM=1 af rm proj
    [[ $status -eq 1 && $output == *"Retry with: af rm proj"* ]] || false
    af rm proj
    [ "$status" -eq 0 ]
    [ "$(paseo_hosts)" = "" ]
}

@test "rm and login accept only a sandbox name" {
    af create local ./proj --with claude
    af rm proj --recreate
    [[ $status -eq 1 && $output == *"rm accepts only a sandbox name"* ]] || false
    af rm
    [[ $status -eq 1 && $output == *"rm requires a sandbox name"* ]] || false
    af login proj
    [[ $status -eq 1 && $output == *"login requires a sandbox name and an agent"* ]] || false
    [ -e "$AFT_STATE/proj.sandbox.json" ]
}

# Print a field of each sandbox that af lists: listed <jq filter>
listed() {
    (cd "$work" && "$AF" ls --json) | jq -r "[.[] | $1 | tostring] | join(\" \")"
}

@test "ls describes the recorded sandboxes in af's own format" {
    with_paseo
    platform Darwin
    af create local ./proj --with claude,paseo
    serve https://github.com/acme/widget.git "$work/proj"
    af create clone https://github.com/acme/widget.git --project proj --name widget
    af ls --json
    [ "$status" -eq 0 ]
    # The whole object is a contract with the plugin.
    expected=$(jq -S . <<EOF
{
  "name": "proj",
  "project": "proj",
  "mode": "local",
  "source": "$work/proj",
  "status": "running",
  "created": "2026-12-31T08:31:44Z",
  "tools": ["claude", "paseo"],
  "paseo": "online",
  "github": null,
  "folders": {
    "workdir": "$work/proj",
    "shared": "$mounts/projects/proj/shared",
    "worktrees": "$mounts/sandboxes/proj/worktrees",
    "data": "$mounts/sandboxes/proj/data"
  },
  "connect": "env -u SSH_AUTH_SOCK ssh -a proj.sbx"
}
EOF
)
    [ "$(jq -S '.[0]' <<< "$output")" = "$expected" ]
    [ "$(listed '(.name, .mode, .paseo, .tools)')" = 'proj local online ["claude","paseo"] widget clone none []' ]
    [ "$(listed .folders.workdir)" = "$work/proj $mounts/sandboxes/widget/workdir" ]
    [ "$(jq -c '.[1].github' <<< "$output")" = '{"repo":"github.com/acme/widget","token":"missing"}' ]
}

@test "ls shows whether the host stores a token for the sandbox's GitHub repository" {
    platform Darwin
    origin https://github.com/acme/proj.git
    af create local ./proj
    af create empty notes
    store_token proj tok-ls
    af ls --json
    [ "$status" -eq 0 ]
    [ "$(listed '(.name, .github)')" = 'notes null proj {"repo":"github.com/acme/proj","token":"stored"}' ]
    [[ $output != *tok-ls* ]] || false
    platform FreeBSD
    af ls --json
    [ "$(jq -c '.[1].github' <<< "$output")" = '{"repo":"github.com/acme/proj","token":"unknown"}' ]
}

@test "ls translates the status and shows a leftover Paseo host as missing until rm" {
    with_paseo
    af create local ./proj --with paseo
    sandbox=$AFT_STATE/proj.sandbox.json
    for state in stopped:stopped hibernating:unknown; do
        jq --arg status "${state%:*}" '.status = $status' "$sandbox" > "$sandbox.new"
        mv "$sandbox.new" "$sandbox"
        [ "$(listed .status)" = "${state#*:}" ]
    done
    [ "$(AFT_PASEO_DOWN=1 listed .paseo)" = "unknown" ]
    rm "$sandbox"
    [ "$(listed '(.name, .status, .created)')" = "proj missing null" ]
    af rm proj
    af ls --json
    [[ $status -eq 0 && $output == "[]" ]] || false
}

@test "ls leaves out a same-named sandbox that af did not create" {
    af create local ./proj
    af rm proj
    printf '{"host_mounts": [{"host_path": "/elsewhere", "container_target": "/x", "read_only": false}]}' \
        > "$AFT_STATE/proj.sandbox.json"
    af ls --json
    [[ $status -eq 0 && $output == "[]" ]] || false
}

@test "ls without sandboxes prints an empty list, and refuses a list it cannot read" {
    af ls --json
    [[ $status -eq 0 && $output == "[]" ]] || false
    af create local ./proj
    for empty in '' null '[]'; do
        AFT_SBX_LS=$empty af ls --json
        [[ $status -eq 0 && $output == "[]" ]] || false
    done
    for list in '{"sandboxes": []}' '[{"id": "x"}]' 'No sandboxes'; do
        AFT_SBX_LS=$list af ls --json
        [[ $status -eq 1 && $output == *"Cannot read the sandbox list"* ]] || false
    done
    af ls
    [[ $status -eq 1 && $output == *"ls requires --json"* ]] || false
}

# Print a field of the af plugin's config, as the plugin reads it: paseo_af_config <field>
paseo_af_config() {
    jq -r ".$1" "$AFT_STATE/paseo-home/plugin-data/af/af.json"
}

@test "setup paseo makes the local daemon refuse launches and manage sandboxes through af" {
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
    [ "$(jq -c 'keys' "$AFT_STATE/paseo-home/plugin-data/af/af.json")" = '["afPath","path"]' ]
    [ "$(paseo_af_config afPath)" = "$repo/bin/af" ]
    path=$(paseo_af_config path)
    for tool in sbx jq git ssh paseo; do
        # shellcheck disable=SC2016 # $1 expands in the inner shell.
        [ "$(env PATH="$path" sh -c 'command -v "$1"' sh "$tool")" = "$(command -v "$tool")" ]
    done
    [[ :$path: != *":$BATS_TEST_TMPDIR/unrelated:"* ]] || false
    # The plugin runs af from another folder, which still finds the sandboxes.
    af create local ./proj
    cd /
    run env PATH="$path" "$(paseo_af_config afPath)" ls --json
    [[ $status -eq 0 && $(jq -r '.[0].name' <<< "$output") == proj ]] || false
}

@test "setup paseo again reloads the plugin" {
    with_paseo
    af setup paseo
    [ "$status" -eq 0 ]
    af setup paseo
    [ "$status" -eq 0 ]
    grep -qx 'paseo plugin reload af' "$AFT_STATE/calls"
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
    rm "$HOME/.agent-foundry/config.json"
    af setup paseo
    [[ $status -eq 1 && $output == *"af is not set up"* ]] || false
    without_command sbx
    af setup paseo
    [ "$status" -eq 1 ]
    [[ $output == *"Install SBX"* ]] || false
    [ ! -e "$AFT_STATE/paseo-config.json" ]
    [ ! -e "$AFT_STATE/paseo-home" ]
}

@test "setup offers to set up Paseo when it is installed" {
    af setup < /dev/null
    [[ $status -eq 0 && $output != *paseo* ]] || false
    with_paseo
    # Without a terminal, as when a program runs it, setup only names the command.
    af setup < /dev/null
    [[ $status -eq 0 && $output == *"To use the Paseo app, run: af setup paseo"* ]] || false
    [ ! -e "$AFT_STATE/paseo-plugins.json" ]
    af_tty n setup
    [[ $status -eq 0 && $output == *"To use the Paseo app, run: af setup paseo"* ]] || false
    [ ! -e "$AFT_STATE/paseo-plugins.json" ]
    af_tty '' setup
    [[ $status -eq 0 && $output == *"af from $repo/paseo-plugin, required"* ]] || false
    [ "$(jq -r '.[0].id' "$AFT_STATE/paseo-plugins.json")" = af ]
}

@test "setup accepts only --mounts or paseo" {
    af setup ./proj
    [[ $status -eq 1 && $output == *"setup accepts only --mounts <dir>, --projects <dir>, or paseo"* ]] || false
    af setup paseo ./proj
    [[ $status -eq 1 && $output == *"setup paseo accepts no arguments"* ]] || false
}

@test "login runs the agent with its data directory" {
    af create local ./proj --with claude,codex
    af login proj claude
    [ "$status" -eq 0 ]
    [[ $output == *"claude auth login CLAUDE_CONFIG_DIR=$agent_data/claude"* ]] || false
    af login proj codex
    [ "$status" -eq 0 ]
    [[ $output == *"codex login CODEX_HOME=$agent_data/codex"* ]] || false
    grep -qx 'ssh -a -t -o ExitOnForwardFailure=yes -L localhost:1455:127.0.0.1:1455 proj.sbx' "$AFT_STATE/calls"
}

@test "login requires a sandbox with the agent" {
    af login proj claude
    [[ $status -eq 1 && $output == *"There is no sandbox named proj."* ]] || false
    af create local ./proj --with claude
    af login proj codex
    [[ $status -eq 1 && $output == *"Add it with: af create --recreate proj --with claude,codex"* ]] || false
    rm "$AFT_STATE/proj.sandbox.json"
    af login proj claude
    [[ $status -eq 1 && $output == *"Create it again with: af create --recreate proj"* ]] || false
}

@test "relayed Claude login takes the browser code on stdin in the sandbox" {
    af create local ./proj --with claude
    export AFT_RELAY_LOGIN=1
    af login --relay proj claude <<< 'synthetic-code#synthetic-state'
    [ "$status" -eq 0 ]
    [[ $output == *"https://claude.ai/oauth/authorize?"* ]] || false
    [[ $output != *"synthetic-code"* ]] || false
    af logins --json proj
    [ "$output" = '{"claude":"signed-in"}' ]
}

@test "relayed Codex login sends the callback and completes inside the sandbox" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1
    af login --relay proj codex <<< 'http://localhost:1455/auth/callback?code=synthetic-code&state=synthetic-state'
    [ "$status" -eq 0 ]
    [[ $output == *"https://auth.openai.com/oauth/authorize?"* ]] || false
    [[ $output != *"synthetic-code"* ]] || false
    af logins --json proj
    [ "$output" = '{"codex":"signed-in"}' ]
    grep -qx 'ssh -a -T -o BatchMode=yes -o ClearAllForwardings=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=2 proj.sbx' "$AFT_STATE/calls"
}

@test "relayed Codex login accepts the CLI's fallback loopback port" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1 AFT_CODEX_PORT=1457
    af login --relay proj codex <<< 'http://127.0.0.1:1457/auth/callback?code=synthetic-code&state=synthetic-state'
    [ "$status" -eq 0 ]
    af logins --json proj
    [ "$output" = '{"codex":"signed-in"}' ]
}

@test "relayed Codex login refuses a callback outside the loopback endpoint" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1
    af login --relay proj codex <<< 'http://localhost:1455@other.test/auth/callback?code=synthetic-code'
    [ "$status" -ne 0 ]
    [[ $output == *"Expected the Codex loopback callback URL"* ]] || false
    [ ! -e "$AFT_STATE/codex-callback" ]
    af logins --json proj
    [ "$output" = '{"codex":"signed-out"}' ]
}

@test "relayed Codex login reports a rejected callback as a definite failure" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1
    af login --relay proj codex <<< 'http://127.0.0.1:1455/auth/callback?error=access_denied&state=synthetic-state'
    [ "$status" -eq 1 ]
    [[ $output == *"Codex did not report sign-in completion"* ]] || false
    af logins --json proj
    [ "$output" = '{"codex":"signed-out"}' ]
    af login --relay proj codex <<< 'http://127.0.0.1:1455/auth/callback?code=synthetic-code&state=synthetic-state'
    [ "$status" -eq 0 ]
}

@test "relayed Codex login lets the CLI finish after a callback transport loss" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1
    af login --relay proj codex <<< 'http://127.0.0.1:1455/auth/callback?code=synthetic-timeout&state=synthetic-state'
    [ "$status" -eq 255 ]
    [[ $output == *"Codex did not accept the browser callback"* ]] || false
    af logins --json proj
    [ "$output" = '{"codex":"signed-in"}' ]
}

@test "relayed Codex login ends when its browser input closes" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1
    af login --relay proj codex < /dev/null
    [ "$status" -ne 0 ]
    [[ $output == *"Sign-in input closed"* ]] || false
    [ ! -e "$AFT_STATE/codex-callback" ]
    af logins --json proj
    [ "$output" = '{"codex":"signed-out"}' ]
}

@test "relayed sign-in refuses to renew either agent with an existing login" {
    af create local ./proj --with claude,codex
    printf '%s\n' claude codex > "$AFT_STATE/proj.logins"
    export AFT_RELAY_LOGIN=1
    for agent in claude codex; do
        af login --relay proj "$agent" </dev/null
        [ "$status" -eq 76 ]
        [[ $output != *"/oauth/authorize"* ]] || false
    done
    af logins --json proj
    [ "$output" = '{"claude":"signed-in","codex":"signed-in"}' ]
}

@test "relayed sign-in refuses to start when the CLI cannot read its login status" {
    af create local ./proj --with codex
    export AFT_RELAY_LOGIN=1 AFT_LOGIN_STATUS_ERROR=1
    af login --relay proj codex </dev/null
    [ "$status" -eq 1 ]
    [[ $output == *"Could not verify"* && $output != *"/oauth/authorize"* ]] || false
}

@test "terminal sign-in cannot replace an app sign-in already waiting in the same sandbox" {
    af create local ./proj --with claude
    export AFT_RELAY_LOGIN=1 AFT_LOGIN_TEST_TIMEOUT=5
    cd "$work"
    run python3 - "$AF" <<'PYTEST'
import subprocess
import sys

af = sys.argv[1]
with subprocess.Popen([af, "login", "--relay", "proj", "claude"],
                      stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True) as relay:
    try:
        assert relay.stdout.readline().startswith("https://claude.ai/oauth/authorize?")
        terminal = subprocess.run([af, "login", "proj", "claude"],
                                  input="", capture_output=True, text=True, timeout=5)
        assert terminal.returncode == 75, terminal.returncode
        assert "Sign-in is already running" in terminal.stderr, terminal.stderr
        assert "https://claude.ai/oauth/authorize?" not in terminal.stdout
    finally:
        relay.communicate(timeout=6)
    assert relay.returncode != 0
    status = subprocess.check_output([af, "logins", "--json", "proj"], text=True)
    assert '"claude":"signed-out"' in status
    retry = subprocess.run([af, "login", "--relay", "proj", "claude"],
                           input="synthetic-code#synthetic-state\n", text=True, timeout=5)
    assert retry.returncode == 0
PYTEST
    [ "$status" -eq 0 ]
    af logins --json proj
    [ "$output" = '{"claude":"signed-in"}' ]
}

@test "relayed login rejects a browser response longer than its input limit" {
    af create local ./proj --with claude
    export AFT_RELAY_LOGIN=1
    af login --relay proj claude <<< "$(python3 -c 'print("x" * 8193)')"
    [ "$status" -ne 0 ]
    [[ $output == *"Sign-in response is too long"* ]] || false
    af logins --json proj
    [ "$output" = '{"claude":"signed-out"}' ]
}

@test "relayed login leaves a stopped sandbox stopped" {
    af create local ./proj --with claude
    jq '.status = "stopped"' "$AFT_STATE/proj.sandbox.json" > "$BATS_TEST_TMPDIR/s.json"
    mv "$BATS_TEST_TMPDIR/s.json" "$AFT_STATE/proj.sandbox.json"
    : > "$AFT_STATE/calls"
    af login --relay proj claude
    [[ $status -eq 1 && $output == *"Sandbox proj is not running."* ]] || false
    ! grep -q '^ssh' "$AFT_STATE/calls" || false
}

@test "logins reports whether each agent in a running sandbox is signed in" {
    af create local ./proj --with claude,codex,vscode
    echo claude > "$AFT_STATE/proj.logins"
    af logins --json proj
    [ "$status" -eq 0 ]
    [ "$output" = '{"claude":"signed-in","codex":"signed-out"}' ]
    # An agent missing from the sandbox, as when its kit failed to install.
    jq '.kits -= ["foundry-codex"]' "$AFT_STATE/proj.sandbox.json" > "$BATS_TEST_TMPDIR/s.json"
    mv "$BATS_TEST_TMPDIR/s.json" "$AFT_STATE/proj.sandbox.json"
    af logins --json proj
    [ "$output" = '{"claude":"signed-in","codex":"unknown"}' ]
    af create empty other --with vscode
    af logins --json other
    [[ $status -eq 0 && $output == '{}' ]] || false
}

@test "logins leaves a stopped sandbox stopped" {
    af logins --json proj
    [[ $status -eq 1 && $output == *"There is no sandbox named proj."* ]] || false
    af create local ./proj --with claude
    jq '.status = "stopped"' "$AFT_STATE/proj.sandbox.json" > "$BATS_TEST_TMPDIR/s.json"
    mv "$BATS_TEST_TMPDIR/s.json" "$AFT_STATE/proj.sandbox.json"
    : > "$AFT_STATE/calls"
    af logins --json proj
    [[ $status -eq 1 && $output == *"Sandbox proj is not running."* ]] || false
    ! grep -q '^ssh' "$AFT_STATE/calls" || false
    af logins proj
    [[ $status -eq 1 && $output == *"logins requires --json and a sandbox name"* ]] || false
}

@test "a missing jq is reported first" {
    # Provide only what af needs to reach the check.
    mkdir "$BATS_TEST_TMPDIR/tools"
    ln -s "$repo/test/stubs/sbx" "$BATS_TEST_TMPDIR/tools/sbx"
    cd "$work"
    PATH="$BATS_TEST_TMPDIR/tools" run /bin/bash "$AF" create local ./proj
    [[ $status -eq 1 && $output == *"jq is missing"* ]] || false
    [ -z "$(ls -A "$mounts")" ]
}

@test "an exported CDPATH does not redirect the directory" {
    mkdir -p "$BATS_TEST_TMPDIR/other/proj"
    CDPATH="$BATS_TEST_TMPDIR/other" af create local proj
    [ "$status" -eq 0 ]
    [ "$(record_field proj .source)" = "\"$work/proj\"" ]
}

@test "options are accepted after the mode and its source" {
    af create local ./proj --with claude --name app
    [ "$status" -eq 0 ]
    [[ $output == *"With:      claude"* ]] || false
    [ -f "$AFT_STATE/app.sandbox.json" ]
}

@test "a held lock explains how to recover and is kept" {
    mkdir -p "$mounts/sandboxes/proj/.lock"
    af create local ./proj
    [[ $status -eq 1 && $output == *"remove it with: rmdir "*"/sandboxes/proj/.lock"* ]] || false
    [ -d "$mounts/sandboxes/proj/.lock" ]
}

@test "the vscode kit uses the same base image as af" {
    image=$(sed -n "s/^readonly base_image='\(.*\)'$/\1/p" "$repo/lib/af/provision/sbx.sh")
    [ -n "$image" ]
    grep -qF "FROM $image AS cache" "$repo/kits/foundry-vscode/foundry-vscode.dockerfile"
}

@test "github-token stores the token in the Keychain for a URL or a sandbox's origin" {
    platform Darwin
    store_token https://github.com/acme/widget.git tok-url
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/widget in the macOS Keychain"* ]] || false
    [[ $output != *tok-url* ]] || false
    [ "$(security find-generic-password -s af-github -a github.com/acme/widget -w)" = tok-url ]
    origin git@github.com:acme/proj.git
    af create local ./proj
    store_token proj tok-mac
    [ "$status" -eq 0 ]
    [ "$(security find-generic-password -s af-github -a github.com/acme/proj -w)" = tok-mac ]
}

@test "create points the sandbox's GitHub secret at the Keychain, on create and reuse" {
    platform Darwin
    origin git@github.com:acme/proj.git
    store_token https://github.com/acme/proj tok-mac
    af create local ./proj --with claude
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:    github.com/acme/proj, token from the macOS Keychain"* ]] || false
    [[ $output != *tok-mac* ]] || false
    [ "$(sandbox_token proj)" = tok-mac ]
    grep -q '^sbx secret set github --sandbox proj --force --no-input --command /' "$AFT_STATE/calls"
    af create local ./proj
    [ "$status" -eq 0 ]
    [ "$(grep -c '^proj github ' "$AFT_STATE/secrets")" -eq 2 ]
}

@test "a clone's GitHub secret comes from its URL and is set before the clone" {
    platform Darwin
    store_token https://github.com/acme/widget.git tok-clone
    serve https://github.com/acme/widget.git "$work/proj"
    af create clone https://github.com/acme/widget.git
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:    github.com/acme/widget, token from the macOS Keychain"* ]] || false
    [ "$(sandbox_token widget)" = tok-clone ]
    # A private repository needs the secret first. The clone is the last command in the sandbox.
    [ "$(grep -n '^sbx secret set' "$AFT_STATE/calls" | cut -d: -f1)" -lt "$(grep -n '^ssh -a widget.sbx' "$AFT_STATE/calls" | tail -n 1 | cut -d: -f1)" ]
}

@test "a rotated token reaches the sandbox without rerunning af" {
    platform Darwin
    origin https://github.com/acme/proj
    store_token https://github.com/acme/proj tok-old
    af create local ./proj
    store_token proj tok-new
    [ "$(sandbox_token proj)" = tok-new ]
}

@test "on Linux the token lives in the Secret Service" {
    platform Linux
    origin ssh://git@github.com/acme/proj.git
    store_token https://github.com/acme/proj tok-linux
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/proj in the Secret Service"* ]] || false
    [ "$(secret-tool lookup service af-github repo github.com/acme/proj)" = tok-linux ]
    af create local ./proj --with claude
    [ "$status" -eq 0 ]
    [[ $output == *"token from the Secret Service"* ]] || false
    [ "$(sandbox_token proj)" = tok-linux ]
}

@test "without a stored token create explains how to add one and sets no secret" {
    platform Darwin
    origin https://github.com/acme/proj.git
    af create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:    github.com/acme/proj, no token stored. Add one with: af github-token proj"* ]] || false
    [ ! -e "$AFT_STATE/secrets" ]
}

@test "a sandbox without a GitHub repository gets no GitHub secret" {
    platform Darwin
    af create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"GitHub:    none, no GitHub repository"* ]] || false
    store_token proj tok
    [[ $status -eq 1 && $output == *"$work/proj has no Git origin. Add one with: git -C"* ]] || false
    origin https://gitlab.com/acme/proj.git
    af create local ./proj
    [[ $output == *"GitHub:    none, no GitHub repository"* ]] || false
    [ ! -e "$AFT_STATE/secrets" ]
    store_token proj tok
    [[ $status -eq 1 && $output == *"https://gitlab.com/acme/proj.git is not a GitHub repository"* ]] || false
    af create empty notes
    store_token notes tok
    [[ $status -eq 1 && $output == *"Sandbox notes has no repository"* ]] || false
}

@test "a host without a secret store keeps working and explains the token setup" {
    platform Linux
    PATH=$(printf '%s' "$PATH" | sed "s#$repo/test/stubs-secrets:##")
    export PATH
    command -v secret-tool >/dev/null && skip "secret-tool is installed on this host"
    origin https://github.com/acme/proj.git
    af create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"github.com/acme/proj, no secret store. Install secret-tool"* ]] || false
    store_token proj tok
    [[ $status -eq 1 && $output == *"Install secret-tool"* ]] || false
}

@test "a failed secret update names the retry" {
    platform Darwin
    origin https://github.com/acme/proj.git
    store_token https://github.com/acme/proj.git tok
    AFT_FAIL_SECRET=1 af create local ./proj
    [[ $status -eq 1 && $output == *"Cannot set the GitHub token on proj. Retry with: af create local ./proj"* ]] || false
}

@test "github-token accepts only one sandbox or URL" {
    af github-token --name proj
    [[ $status -eq 1 && $output == *"github-token accepts only a sandbox name or a repository URL"* ]] || false
    af github-token proj other
    [[ $status -eq 1 && $output == *"github-token requires a sandbox name or a repository URL"* ]] || false
}
