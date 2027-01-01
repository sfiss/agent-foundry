# shellcheck shell=bash
# af rm <sandbox>: remove a sandbox and its host on the local Paseo daemon. Keeps every host
# folder and the record, so the same create brings it back.

cmd_rm() {
    local has_record=false exists=false hosts ids='' note='' target path again="af rm $sandbox_arg"
    load_config
    provision_check
    check_name sandbox "$sandbox_arg"
    if read_record "$sandbox_arg"; then
        has_record=true
        set_paths "$sandbox_arg" "$rec_project" "$rec_mode" "$rec_source"
        acquire_lock
    else
        sandbox=$sandbox_arg
    fi
    target=$(provision_ssh_target "$sandbox")

    if provision_exists "$sandbox"; then
        [[ $has_record == true ]] || fail "af has no record of sandbox $sandbox, so it leaves it alone."
        check_mounts "af leaves it alone. If afmounts or the local directory moved, first run: af create --recreate $sandbox"
        exists=true
    fi
    if hosts=$(orchestrator_hosts); then
        ids=$(orchestrator_host_ids "$hosts" "$sandbox" "$target") || fail "Cannot read the hosts of the local Paseo daemon."
    elif [[ $has_record == true ]] && has_tool "$rec_tools" paseo; then
        note="Cannot reach the local Paseo daemon. To remove the sandbox's host there, start Paseo and run: $again"
    fi
    if [[ $exists == false && -z $ids ]]; then
        fail "Sandbox $sandbox does not exist.${note:+ $note}"
    fi

    if [[ $exists == true ]]; then
        provision_remove "$sandbox" || fail "Cannot remove sandbox $sandbox. Nothing else was changed."
        printf 'Removed sandbox %s.\n' "$sandbox"
    fi
    if [[ -n $ids ]]; then
        # shellcheck disable=SC2086 # One registration ID per word.
        orchestrator_unregister $ids || fail "Cannot remove $sandbox from the local Paseo daemon. Retry with: $again"
        printf 'Removed %s from the local Paseo daemon.\n' "$sandbox"
        # The app keeps its own copy of each host, with its projects, until removed there:
        # https://github.com/getpaseo/paseo/issues/8862
        printf 'The Paseo app keeps showing it and its projects, which it cannot remove. To clear it, remove %s in the app on each device: Settings, the host, Remove host.\n' "$sandbox"
    fi
    if [[ -n $note ]]; then printf '%s\n' "$note"; fi

    if [[ $has_record == true ]]; then
        printf '\nKept on this machine:\n'
        for path in "$workdir" "$shared" "$sandbox_dir"; do
            if [[ -e $path ]]; then printf '  %s\n' "$path"; fi
        done
    fi
}
