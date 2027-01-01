# shellcheck shell=bash
# af setup [--mounts <dir>] [--projects <dir>]: record where af keeps its host folders, and
# where the user's projects are.
# af setup paseo: make the local Paseo daemon the control daemon.

# Print a folder typed by the user as an absolute path, with a leading ~ expanded: expand_folder <path>
expand_folder() {
    # An answer typed at a prompt, or a quoted argument, may start with a literal ~.
    # shellcheck disable=SC2088
    case "$1" in
        '~') printf '%s' "$HOME" ;;
        '~/'*) printf '%s' "$HOME/${1#\~/}" ;;
        *) printf '%s' "$1" ;;
    esac
}

cmd_setup() {
    local current target answer projects
    current=$(configured_mounts)
    if [[ -n $opt_mounts ]]; then
        target=$opt_mounts
    elif [[ -n $current ]]; then
        target=$current
    elif [[ -t 0 ]]; then
        printf 'Folder for af'"'"'s host files [%s]: ' "$default_mounts"
        IFS= read -r answer || answer=''
        target=${answer:-$default_mounts}
    else
        target=$default_mounts
    fi
    target=$(expand_folder "$target")
    case "$target" in
        *:*|*$'\n'*) fail "SBX mount paths must omit colons and line breaks: $target" ;;
    esac
    mkdir -p -- "$target" 2>/dev/null || fail "Cannot create $target."
    target=$(cd -P -- "$target" && pwd -P)
    if [[ -n $current && $current != "$target" ]] && holds_sandboxes "$current"; then
        fail "$current holds sandboxes. Move its content to $target first, then run af setup --mounts $(printf '%q' "$target") again."
    fi
    projects=$(configured_projects)
    if [[ -n $opt_projects ]]; then
        projects=$(expand_folder "$opt_projects")
        case "$projects" in /*) ;; *) projects="$PWD/${projects#./}" ;; esac
        [[ -d $projects ]] || fail "$projects is not a folder."
        projects=$(cd -P -- "$projects" && pwd -P)
    fi
    save_config "$target" "$projects"
    printf 'Config:   %s\n' "$config_file"
    printf 'afmounts: %s\n' "$target"
    if [[ -n $projects ]]; then printf 'Projects: %s\n' "$projects"; fi
    offer_setup_paseo
}

# With Paseo installed, ask whether to set it up too; without a terminal, only name the command.
offer_setup_paseo() {
    local answer=n
    orchestrator_installed || return 0
    if [[ -t 0 ]]; then
        printf '\nSet up Paseo Desktop as the control daemon too? This runs af setup paseo. [Y/n]: '
        IFS= read -r answer || answer=n
    fi
    case "$answer" in
        ''|[Yy]|[Yy][Ee][Ss])
            printf '\n'
            cmd_setup_paseo
            ;;
        *) printf '\nTo use the Paseo app, run: af setup paseo\n' ;;
    esac
}

# holds_sandboxes <afmounts directory>
holds_sandboxes() {
    local file
    for file in "$1"/sandboxes/*/sandbox.json; do
        if [[ -f $file ]]; then return 0; fi
    done
    return 1
}

# Print a PATH with only the folders of the commands af runs, then the system folders. Paseo
# Desktop starts with a minimal PATH, so the plugin runs af with this one.
af_path() {
    local tool found dir out='' store_dir
    store_dir=$(credential_tool_dir)
    for tool in sbx jq git ssh paseo; do
        found=$(command -v "$tool") || fail "$tool is missing from PATH."
        dir=$(dirname -- "$found")
        case ":$out:" in *":$dir:"*) ;; *) out="$out${out:+:}$dir" ;; esac
    done
    for dir in ${store_dir:+"$store_dir"} /usr/bin /bin /usr/sbin /sbin; do
        case ":$out:" in *":$dir:"*) ;; *) out="$out:$dir" ;; esac
    done
    printf '%s' "$out"
}

cmd_setup_paseo() {
    local pin path plugin_dir="$af_root/paseo-plugin"
    orchestrator_setup_check
    provision_check
    load_config
    path=$(af_path)
    [[ -d $plugin_dir ]] || fail "Cannot find the af plugin in $plugin_dir."
    pin=$(jq -r '.dependencies["@getpaseo/cli"]' "$af_root/kits/foundry-paseo/package.json") ||
        fail "Cannot read the Paseo version the kit pins."
    orchestrator_setup "$af_root/bin/af" "$plugin_dir" "$pin" "$path"
    printf 'af:           %s\n' "$af_root/bin/af"
    printf 'af PATH:      %s\n' "$path"
    printf '\nCreate sandboxes under Sandboxes in Paseo. Run af setup paseo again after moving this checkout,\n'
    printf 'sbx, jq, git, ssh or paseo.\n'
}
