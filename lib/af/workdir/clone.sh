# shellcheck shell=bash
# Workdir for clone mode: a folder in afmounts that the sandbox fills with git clone on create.
# The clone runs inside the sandbox, so the host never handles the repository's content.

workdir_clone_source() {
    printf '%s' "$1"
}

# Print the repository's name from its URL, without .git.
workdir_clone_default_project() {
    local name=${1%/}
    name=${name%.git}
    name=${name##*/}
    name=${name##*:}
    name_from_text "$name"
}

workdir_clone_host() {
    printf '%s/workdir' "$2"
}

workdir_clone_prepare() {
    mkdir -p -- "$1"
}

# Clone into an empty workdir; leave one with content alone. Returns nonzero when the clone fails.
# workdir_clone_fill <sandbox> <host workdir> <sandbox workdir> <url> <branch>
workdir_clone_fill() {
    local script
    if [[ -n $(ls -A -- "$2") ]]; then return 0; fi
    script=". /etc/sandbox-persistent.sh 2>/dev/null; git clone"
    if [[ -n $5 ]]; then script="$script --branch $(printf '%q' "$5")"; fi
    script="$script -- $(printf '%q %q' "$4" "$3")"
    printf 'Cloning %s into %s.\n' "$4" "$3"
    provision_exec "$1" "$script" < /dev/null
}

workdir_clone_repo_url() {
    printf '%s' "$1"
}

workdir_clone_describe() {
    printf 'clone, %s' "$1"
}
