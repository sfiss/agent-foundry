# shellcheck shell=bash
# af ls --json: list the recorded sandboxes in af's own format, which the Paseo plugin reads and
# docs/usage.md describes. It hides the sandbox runtime's format.

cmd_ls() {
    local sandboxes hosts name ids entries=''
    load_config
    provision_check
    sandboxes=$(provision_list)
    hosts=$(orchestrator_hosts) || hosts=null
    for name in $(recorded_sandboxes); do
        read_record "$name"
        set_paths "$name" "$rec_project" "$rec_mode" "$rec_source"
        ids=''
        if [[ $hosts != null ]]; then ids=$(orchestrator_host_ids "$hosts" "$name" "$(provision_ssh_target "$name")"); fi
        entries="$entries$(jq -nc --argjson sandboxes "$sandboxes" \
            --arg link "$(if [[ $hosts == null ]]; then echo unknown; else orchestrator_link "$hosts" "$ids"; fi)" \
            --arg name "$name" --arg project "$project" --arg mode "$rec_mode" --arg source "$rec_source" \
            --arg tools "$rec_tools" --arg workdir "$workdir" --arg shared "$shared" \
            --arg worktrees "$worktrees" --arg data "$data" \
            --arg connect "$(provision_connect_command "$name")" '
            # A sandbox of the same name that af did not create has other mounts.
            ($sandboxes | map(select(.name == $name and (.paths | index($data) != null)))[0]) as $found |
            select($found != null or $link == "online" or $link == "offline") |
            {
                name: $name, project: $project, mode: $mode,
                source: (if $source == "" then null else $source end),
                status: ($found.status // "missing"),
                created: ($found.created // null),
                tools: ($tools | split(",") | map(select(. != ""))),
                paseo: $link,
                folders: {workdir: $workdir, shared: $shared, worktrees: $worktrees, data: $data},
                connect: $connect
            }')"$'\n'
    done
    jq -s . <<< "$entries"
}
