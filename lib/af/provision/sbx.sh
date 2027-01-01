# shellcheck shell=bash
# Provisioning adapter for Docker SBX. The only module that runs sbx and ssh; everything else
# uses the provision_* functions, so another runtime replaces only this file.

# Keep in sync with kits/foundry-vscode/foundry-vscode.dockerfile. The tests compare them.
readonly base_image='docker.io/sbx/shell@sha256:897303c25b0eef2a4464a99efccb1d65bb3083d7180041c045aadeaa5022f0b2'

# Inputs of provision_create, set by the caller: kit folders, "<kit>.<arg>=<value>" kit
# arguments, and "<host path>:<sandbox path>" mounts.
create_kits=()
create_kit_args=()
create_mounts=()

provision_check() {
    command -v sbx >/dev/null || fail "Install SBX and add it to PATH."
}

# provision_exists <sandbox>
provision_exists() {
    local sandboxes
    sandboxes=$(sbx ls --quiet) || fail "Cannot list local sandboxes."
    grep -Fxq -- "$1" <<< "$sandboxes"
}

# provision_create <sandbox>. Returns nonzero on failure.
provision_create() {
    local options=() item
    for item in ${create_kits[@]+"${create_kits[@]}"}; do options+=(--kit "$item"); done
    for item in ${create_kit_args[@]+"${create_kit_args[@]}"}; do options+=(--kit-arg "$item"); done
    for item in ${create_mounts[@]+"${create_mounts[@]}"}; do options+=(--mount "$item"); done
    env -u SSH_AUTH_SOCK sbx create --name "$1" --skills off --static-mcp none \
        ${options[@]+"${options[@]}"} "$base_image"
}

# Print one "<host path>:<sandbox path>" line per writable mount, and "ro:<sandbox path>" per
# read-only one: provision_mounts <sandbox>
provision_mounts() {
    local inspection
    inspection=$(sbx inspect --json "$1") || fail "Cannot inspect $1."
    jq -r '.host_mounts | if type == "array" then .[] else error("no mounts") end |
        if .read_only == null or .container_target == null or .host_path == null then error("incomplete mount")
        elif .read_only then "ro:\(.container_target)" else "\(.host_path):\(.container_target)" end' \
        <<< "$inspection" 2>/dev/null ||
        fail "Cannot read the mounts of $1. This SBX version may use a different format. Review it with: sbx inspect --json $1"
}

# Print every sandbox on the host as [{name, status, created, paths}], where paths are the host
# paths of its mounts. Only this function reads SBX's list format.
provision_list() {
    local sandboxes
    sandboxes=$(sbx ls --json) || fail "Cannot list local sandboxes."
    jq -cs '(.[0] // []) | if type == "array" then . else error("no list") end | map({
        name: (.name // error("no name")),
        status: (if .status == "running" or .status == "stopped" then .status else "unknown" end),
        created: .created_at,
        paths: [(.mounts // [])[] | split(":")[0]]
    })' <<< "$sandboxes" 2>/dev/null ||
        fail "Cannot read the sandbox list. This SBX version may use a different format. Review it with: sbx ls --json"
}

# Print a sandbox's status from provision_list: running, stopped, unknown or missing.
# provision_status <sandbox>
provision_status() {
    jq -r --arg name "$1" 'map(select(.name == $name))[0].status // "missing"' <<< "$(provision_list)"
}

# Remove a sandbox. Prints SBX's messages only on failure: provision_remove <sandbox>
provision_remove() {
    local removal
    removal=$(sbx rm --force "$1" 2>&1) || {
        printf '%s\n' "$removal" >&2
        return 1
    }
}

# Run a shell script in the sandbox, with stdin passed through: provision_exec <sandbox> <script>
provision_exec() {
    env -u SSH_AUTH_SOCK ssh -a "$1.sbx" "$2"
}

# Replace this process with an interactive command in the sandbox, forwarding a loopback port
# to the host when given: provision_attach <sandbox> <port or empty> <script>
provision_attach() {
    local options=(-a -t)
    if [[ -n $2 ]]; then options+=(-o ExitOnForwardFailure=yes -L "localhost:$2:127.0.0.1:$2"); fi
    exec env -u SSH_AUTH_SOCK ssh "${options[@]}" "$1.sbx" "$3"
}

# Replace this process with a sandbox login relay. Keep stdin and disable PTYs and port forwards.
provision_relay() {
    exec env -u SSH_AUTH_SOCK ssh -a -T -o BatchMode=yes -o ClearAllForwardings=yes \
        -o ServerAliveInterval=15 -o ServerAliveCountMax=2 "$1.sbx" "$2"
}

# Point a sandbox's secret for a service at a host command that prints it:
# provision_set_secret <sandbox> <service> <command>
provision_set_secret() {
    sbx secret set "$2" --sandbox "$1" --force --no-input --command "$3" >/dev/null
}

# Print the command that opens a shell in the sandbox.
provision_connect_command() {
    printf 'env -u SSH_AUTH_SOCK ssh -a %s.sbx' "$1"
}

# Print the address that the host's tools, such as Paseo, reach the sandbox at.
provision_ssh_target() {
    printf 'ssh://%s.sbx' "$1"
}
