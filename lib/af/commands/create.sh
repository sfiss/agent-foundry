# shellcheck shell=bash
# af create local|clone|empty <source>: create a sandbox, or reuse it.
# af create --recreate <sandbox>: replace a recorded sandbox.

# Set by cmd_create from the arguments or the record.
create_mode=''
create_source=''
create_branch=''

# Print the command that repeats this create.
retry_command() {
    if [[ -n $sandbox_arg ]]; then
        printf 'af create --recreate %s' "$sandbox_arg"
    else
        printf 'af create %s %q' "$mode" "$source_arg"
        if [[ -n $opt_name ]]; then printf ' --name %s' "$opt_name"; fi
        if [[ -n $opt_project ]]; then printf ' --project %s' "$opt_project"; fi
        if [[ -n $opt_branch ]]; then printf ' --branch %q' "$opt_branch"; fi
    fi
    if [[ $with_given == true ]]; then printf ' --with %s' "${requested_tools:-''}"; fi
}

check_kits() {
    local tool
    [[ -f $af_root/kits/foundry-mounts/foundry-mounts.yaml ]] ||
        fail "Missing kit: $af_root/kits/foundry-mounts. Keep af and kits/ together in the AgentFoundry checkout."
    for tool in ${1//,/ }; do
        [[ -f $af_root/kits/$("tool_${tool}_kit")/$("tool_${tool}_kit").yaml ]] ||
            fail "Missing kit: $af_root/kits/$("tool_${tool}_kit"). Keep af and kits/ together in the AgentFoundry checkout."
    done
}

# Print "<variable>=<folder>" for each selected tool that keeps data in the data directory.
tool_exports() {
    local tool
    for tool in ${1//,/ }; do
        if declare -F "tool_${tool}_export" >/dev/null; then "tool_${tool}_export"; printf '\n'; fi
    done
}

prepare_host_folders() {
    local entry
    "workdir_${create_mode}_prepare" "$workdir"
    mkdir -p -- "$shared" "$worktrees" "$data"
    while IFS= read -r entry; do
        if [[ -n $entry ]]; then mkdir -p -- "$data/${entry#*=}"; fi
    done < <(tool_exports "$1")
}

create_sandbox() {
    local tools=$1 tool
    create_kits=("$af_root/kits/foundry-mounts")
    for tool in ${tools//,/ }; do create_kits+=("$af_root/kits/$("tool_${tool}_kit")"); done
    create_kit_args=("foundry-mounts.project=$project")
    create_mounts=()
    while IFS= read -r tool; do create_mounts+=("$tool"); done < <(expected_mounts)
    # Record first, so an interrupted or failed creation keeps the selection.
    write_record "$create_mode" "$create_source" "$create_branch" "$tools"
    provision_create "$sandbox" ||
        fail "Cannot create sandbox $sandbox. Host folders are kept. Retry with: $(retry_command)"
}

# Point the selected tools at their folders in the data directory, in the sandbox's environment
# file, keeping the lines that others wrote: write_exports <tools>
write_exports() {
    local entry exports=''
    while IFS= read -r entry; do
        if [[ -n $entry ]]; then exports="${exports}export ${entry%%=*}=$data_target/${entry#*=}"$'\n'; fi
    done < <(tool_exports "$1")
    # shellcheck disable=SC2016 # The script expands its variables in the sandbox.
    printf '%s' "$exports" | provision_exec "$sandbox" '
        set -eu
        file=/etc/sandbox-persistent.sh
        begin="# >>> agent-foundry >>>"
        end="# <<< agent-foundry <<<"
        new=$(mktemp)
        if [ -f "$file" ]; then
            sed "/^$begin\$/,/^$end\$/d" "$file" > "$new"
        fi
        block=$(cat)
        if [ -n "$block" ]; then
            printf "%s\n%s\n%s\n" "$begin" "$block" "$end" >> "$new"
        fi
        cat "$new" > "$file"
        rm -f "$new"' || fail "Cannot write the agent data exports in $sandbox."
}

# Point the sandbox's GitHub secret at its repository's token, so the sandbox runtime reads it
# from the host's secret store. Prints the summary line.
apply_token() {
    local url repo
    if ! url=$("workdir_${create_mode}_repo_url" "$create_source") || ! repo=$(credential_repo "$url"); then
        printf 'none, no GitHub repository'
    elif ! credential_store_found; then
        printf '%s, no secret store. %s' "$repo" "$(credential_store_hint)"
    elif ! credential_has "$repo"; then
        printf '%s, no token stored. Add one with: af github-token %s' "$repo" "$sandbox"
    else
        provision_set_secret "$sandbox" github "$(credential_command "$repo")" ||
            fail "Cannot set the GitHub token on $sandbox. Retry with: $(retry_command)"
        printf '%s, token from the %s' "$repo" "$secret_store"
    fi
}

# print_summary <tools> <members> <github> <paseo>
print_summary() {
    printf '\nSandbox:   %s (%s)\n' "$sandbox" "$("workdir_${create_mode}_describe" "$create_source")"
    printf 'Project:   %s%s\n' "$project" "${2:+, shared with: $2}"
    printf 'Connect:   %s\n' "$(provision_connect_command "$sandbox")"
    printf 'Workdir:   %s\n' "$(workdir_target "$project")"
    printf 'Shared:    %s\n' "$shared_target"
    printf 'Worktrees: %s\n' "$worktrees_target"
    printf 'Data:      %s\n' "$data_target"
    printf 'On host:   %s\n' "$sandbox_dir"
    printf 'With:      %s\n' "${1:-none}"
    if [[ -n $4 ]]; then printf 'Paseo:     %s\n' "$4"; fi
    printf 'GitHub:    %s\n' "$3"
}

cmd_create() {
    local name project_name tools='' has_record=false exists=false members github paseo=''
    load_config
    provision_check

    if [[ -n $sandbox_arg ]]; then
        check_name sandbox "$sandbox_arg"
        read_record "$sandbox_arg" ||
            fail "There is no sandbox named $sandbox_arg. Create it with af create local <dir>, clone <url> or empty <name>."
        create_mode=$rec_mode create_source=$rec_source create_branch=$rec_branch
        project_name=$rec_project name=$sandbox_arg
    else
        create_mode=$mode create_branch=$opt_branch
        create_source=$("workdir_${mode}_source" "$source_arg")
        project_name=${opt_project:-$("workdir_${mode}_default_project" "$create_source" "$source_arg")}
        [[ -n $project_name ]] || fail "Cannot derive a project name from $source_arg. Pass --project."
        check_project_name "$project_name"
        name=${opt_name:-$project_name}
        check_name sandbox "$name"
    fi
    if [[ $create_mode == local ]]; then
        case "$create_source" in
            *:*|*$'\n'*) fail "SBX mount paths must omit colons and line breaks: $create_source" ;;
        esac
    fi

    set_paths "$name" "$project_name" "$create_mode" "$create_source"
    acquire_lock

    if read_record "$sandbox"; then
        if [[ -z $sandbox_arg ]] &&
            [[ $rec_mode != "$create_mode" || $rec_source != "$create_source" || $rec_project != "$project" ]]; then
            fail "Sandbox $sandbox already exists for $("workdir_${rec_mode}_describe" "$rec_source"), project $rec_project. Choose another name with --name."
        fi
        [[ -z $opt_branch || $opt_branch == "$rec_branch" ]] ||
            fail "Sandbox $sandbox clones ${rec_branch:-the default branch}. Choose another name with --name for $opt_branch."
        create_branch=$rec_branch
        has_record=true
        tools=$rec_tools
    fi
    if provision_exists "$sandbox"; then
        [[ $has_record == true ]] ||
            fail "A sandbox named $sandbox exists, but af has no record of it. Choose another name with --name."
        exists=true
        # --recreate replaces it anyway, for example after afmounts moved.
        if [[ $recreate == false ]]; then
            check_mounts "Replace it with --recreate, which deletes its VM-local state, or choose another name with --name."
        fi
        if [[ $recreate == false && $with_given == true && $requested_tools != "$tools" ]]; then
            fail "Sandbox $sandbox was created with --with '${tools:-none}'. Add --recreate to replace it with '${requested_tools:-none}' and delete its VM-local state."
        fi
    fi
    if [[ $with_given == true ]]; then tools=$requested_tools; fi

    # Check the kits before deleting anything.
    if [[ $exists == false || $recreate == true ]]; then check_kits "$tools"; fi
    prepare_host_folders "$tools"
    members=$(project_members "$project" "$sandbox")

    if [[ $exists == true && $recreate == true ]]; then
        printf 'Replacing %s. This deletes VM-local state and keeps the host folders.\n' "$sandbox"
        provision_remove "$sandbox" || fail "Cannot remove sandbox $sandbox. Nothing else was changed."
        exists=false
    fi
    if [[ $exists == false ]]; then
        create_sandbox "$tools"
    else
        printf 'Reusing sandbox %s.\n' "$sandbox"
    fi

    write_exports "$tools"
    # A failure in the substitution still exits af through set -e.
    github=$(apply_token)
    "workdir_${create_mode}_fill" "$sandbox" "$workdir" "$(workdir_target "$project")" "$create_source" "$create_branch" ||
        fail "Cannot clone $create_source in $sandbox. The sandbox stays; retry with: $(retry_command)"
    if has_tool "$tools" paseo; then
        paseo="$(orchestrator_register "$sandbox" "$(provision_ssh_target "$sandbox")")
           $(orchestrator_add_project "$sandbox" "$(workdir_target "$project")")"
    fi
    print_summary "$tools" "$members" "$github" "$paseo"
}
