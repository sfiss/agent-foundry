# shellcheck shell=bash
# af ls --json: list the recorded sandboxes in af's own format, which the Paseo plugin reads and
# docs/usage.md describes. It hides the sandbox runtime's format.

# Print a sandbox's GitHub repository and whether this host stores a token for it, without
# reading the token, as JSON, or null without a GitHub repository: github_status <mode> <source>
github_status() {
    local url repo token=unknown
    if ! url=$("workdir_${1}_repo_url" "$2") || ! repo=$(credential_repo "$url"); then
        printf 'null'
        return
    fi
    if credential_store_found; then
        if credential_has "$repo"; then token=stored; else token=missing; fi
    fi
    jq -nc --arg repo "$repo" --arg token "$token" '{repo: $repo, token: $token}'
}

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
            --arg connect "$(provision_connect_command "$name")" \
            --argjson github "$(github_status "$rec_mode" "$rec_source")" '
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
                github: $github,
                folders: {workdir: $workdir, shared: $shared, worktrees: $worktrees, data: $data},
                connect: $connect
            }')"$'\n'
    done
    jq -s . <<< "$entries"
}
