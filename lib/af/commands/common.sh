# shellcheck shell=bash
# Helpers that several commands share.

# Print the expected "<host path>:<sandbox path>" mounts of the sandbox, one per line.
expected_mounts() {
    printf '%s:%s\n' "$workdir" "$(workdir_target "$project")" "$shared" "$shared_target" \
        "$worktrees" "$worktrees_target" "$data" "$data_target"
}

# Refuse a sandbox whose mounts differ from its record, such as one replaced outside af, or one
# left from before afmounts or the local directory moved: check_mounts <what to do instead>
check_mounts() {
    local actual
    actual=$(provision_mounts "$sandbox" | LC_ALL=C sort)
    [[ $actual == "$(expected_mounts | LC_ALL=C sort)" ]] ||
        fail "Sandbox $sandbox has other mounts than af recorded for it. $1"
}
