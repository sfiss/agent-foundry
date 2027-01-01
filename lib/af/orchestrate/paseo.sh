# shellcheck shell=bash
# Orchestration adapter for Paseo. The only module that runs paseo: on the host, it saves sandboxes
# as connected hosts of the local daemon and sets that daemon up as the control daemon; in a
# sandbox, through provisioning, it registers the checkout with the kit's daemon. Every function
# copes with Paseo being absent, since Paseo is optional.

# Whether Paseo is installed on this host.
orchestrator_installed() {
    command -v paseo >/dev/null
}

# Print the local daemon's connected hosts as JSON. Returns 1 when Paseo is absent or down.
orchestrator_hosts() {
    command -v paseo >/dev/null || return 1
    paseo host ls --json 2>/dev/null
}

# Print the registration IDs of a sandbox in the output of orchestrator_hosts:
# orchestrator_host_ids <hosts> <sandbox> <ssh target>
orchestrator_host_ids() {
    jq -r --arg label "$2" --arg target "$3 " \
        '.[] | select(.label == $label or ((.targetDescription // "") | startswith($target))) | .registrationId' \
        <<< "$1"
}

# Print "online", "offline" or "none" for a sandbox: orchestrator_link <hosts> <ids>
orchestrator_link() {
    jq -r --arg ids "$2" '($ids | split("\n")) as $ids |
        [.[] | select(.registrationId | IN($ids[])) | .status] |
        if . == [] then "none" elif any(.[]; . == "online") then "online" else "offline" end' <<< "$1"
}

# Save a sandbox's daemon as a connected host of the local daemon, once. Paseo keeps a repeated
# add as another registration. Prints the summary line: orchestrator_register <sandbox> <ssh target>
orchestrator_register() {
    local hosts command="paseo host add $2 --label $1"
    if ! command -v paseo >/dev/null; then
        printf 'Register with: %s' "$command"
    elif ! hosts=$(paseo host ls --json 2>/dev/null); then
        printf 'Cannot reach the local Paseo daemon. Register with: %s' "$command"
    elif [[ -n $(orchestrator_host_ids "$hosts" "$1" "$2" 2>/dev/null) ]] ||
        paseo host add "$2" --label "$1" >/dev/null 2>&1; then
        printf 'Registered %s on the local Paseo daemon.' "$1"
    else
        printf 'Cannot register on the local Paseo daemon. Register with: %s' "$command"
    fi
}

# Register a directory as a project on the sandbox's own daemon. First waits until the daemon,
# which starts in the background at boot, answers, for at most a minute. Paseo returns the existing
# project for a known directory, so running it again is safe.
# Prints the summary line: orchestrator_add_project <sandbox> <directory in the sandbox>
orchestrator_add_project() {
    local hint="run in the sandbox: paseo project create $2" error status=0
    # shellcheck disable=SC2016 # Expanded in the sandbox.
    error=$(provision_exec "$1" '. /etc/sandbox-persistent.sh 2>/dev/null
        timeout 60 sh -c '"'"'until paseo daemon status --json 2>/dev/null |
            grep -q "\"connectedDaemon\": *\"reachable\""; do sleep 1; done'"'"' || exit 124
        paseo project create '"$(printf '%q' "$2")"' 2>&1 >/dev/null' 2>&1) || status=$?
    if [[ $status -eq 0 ]]; then
        printf 'Added %s as a project on the sandbox'"'"'s Paseo daemon.' "$2"
    elif [[ $status -eq 124 ]]; then
        printf 'The sandbox'"'"'s Paseo daemon did not start within a minute. Add %s in the app, or %s' "$2" "$hint"
    else
        printf 'Cannot add %s as a project on the sandbox'"'"'s Paseo daemon: %s. Add it in the app, or %s' \
            "$2" "${error%%$'\n'*}" "$hint"
    fi
}

# Remove registrations from the local daemon. Returns nonzero on failure: orchestrator_unregister <id>...
orchestrator_unregister() {
    local id
    for id in "$@"; do
        paseo host rm "$id" >/dev/null || return 1
    done
}

# Whether a release has the same minor version as the pin and the same or a later patch, as the
# plugin's requirement of ~<pin> does: later_patch <version> <pin>
later_patch() {
    [[ $1 =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && ${1%.*} == "${2%.*}" && ${1##*.} -ge ${2##*.} ]]
}

orchestrator_setup_check() {
    command -v paseo >/dev/null ||
        fail "Install Paseo Desktop and its paseo command from Settings > Integrations > Command line."
}

# Make the local daemon the control daemon: no providers, the required af plugin, and the config
# the plugin runs af with. Checks everything before changing anything.
# orchestrator_setup <af path> <plugin dir> <pinned version> <PATH for af>
orchestrator_setup() {
    local af_path=$1 plugin_dir=$2 pin=$3 path=$4 status version home plugins installed providers config
    orchestrator_setup_check
    status=$(paseo daemon status --json) || fail "Cannot read the local Paseo daemon's status."
    [[ $(jq -r '.localDaemon' <<< "$status") == running ]] || fail "Start Paseo Desktop, then run af setup paseo again."
    version=$(jq -r '.daemonVersion' <<< "$status")
    later_patch "$version" "$pin" ||
        fail "The local Paseo daemon runs $version, but the kit pins $pin. Install Paseo $pin or a later ${pin%.*} release."
    home=$(jq -r '.home' <<< "$status")
    plugins=$(paseo plugin ls --json) || fail "Cannot list the local Paseo daemon's plugins."
    installed=$(jq -r '.[] | select(.id == "af") | .path' <<< "$plugins")
    [[ -z $installed || $installed == "$plugin_dir" ]] ||
        fail "The af plugin is installed from $installed. Remove it with paseo plugin remove af, then run af setup paseo again."
    providers=$(paseo provider ls --json | jq -c 'map({key: .provider, value: {enabled: false}}) | from_entries') ||
        fail "Cannot list the local Paseo daemon's providers."

    # The plugin reads this at every use, from its own data directory.
    config="$home/plugin-data/af/af.json"
    mkdir -p "${config%/*}"
    jq -n --arg afPath "$af_path" --arg path "$path" '{afPath: $afPath, path: $path}' > "$config"
    paseo daemon config set agents.providers "$providers" >/dev/null || fail "Cannot switch off the providers."
    paseo daemon config set pluginsEnabled true >/dev/null || fail "Cannot enable plugins on the local Paseo daemon."
    paseo reload --json >/dev/null || fail "Cannot reload the local Paseo daemon's config."
    if [[ -n $installed ]]; then
        paseo plugin reload af >/dev/null || fail "Cannot reload the af plugin. Read its log with: paseo plugin logs af"
    else
        paseo plugin install "$plugin_dir" >/dev/null || fail "Cannot install the af plugin from $plugin_dir."
    fi
    paseo plugin require af >/dev/null || fail "Cannot mark the af plugin as required."

    printf 'Paseo daemon: %s, version %s\n' "$home" "$version"
    printf 'Providers:    all switched off\n'
    printf 'Plugin:       af from %s, required\n' "$plugin_dir"
}
