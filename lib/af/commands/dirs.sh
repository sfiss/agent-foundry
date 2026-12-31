# shellcheck shell=bash
# af dirs --json: list the direct subfolders of the projects folder that af setup --projects
# recorded, for choosing a local mode directory. The Paseo plugin reads it; docs/usage.md
# describes the format.

cmd_dirs() {
    local projects entry entries=''
    load_config
    projects=$(configured_projects)
    if [[ -z $projects ]]; then
        jq -nc '{projects: null, dirs: []}'
        return
    fi
    [[ -d $projects ]] || fail "The projects folder $projects is missing. Choose another with: af setup --projects <dir>"
    # The glob leaves out hidden folders, and a trailing slash keeps folders and links to them.
    for entry in "$projects"/*/; do
        [[ -d $entry ]] || continue
        entry=${entry%/}
        entries="$entries$(jq -nc --arg name "${entry##*/}" --arg path "$entry" \
            --argjson git "$(if [[ -e $entry/.git ]]; then echo true; else echo false; fi)" \
            '{name: $name, path: $path, git: $git}')"$'\n'
    done
    jq -c --arg projects "$projects" '{projects: $projects, dirs: .}' <<< "$(jq -s . <<< "$entries")"
}
