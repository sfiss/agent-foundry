# shellcheck shell=bash
# Workdir for local mode: a directory on the host, such as the human's own checkout, mounted as
# it is. af never changes its content.

# Print the absolute directory: workdir_local_source <dir>
workdir_local_source() {
    (cd -P -- "$1" 2>/dev/null && pwd -P) || fail "Cannot open directory: $1"
}

workdir_local_default_project() {
    name_from_text "${1##*/}"
}

# workdir_local_host <source> <sandbox folder>
workdir_local_host() {
    printf '%s' "$1"
}

workdir_local_prepare() {
    [[ -d $1 ]] || fail "The directory $1 is missing."
}

workdir_local_fill() { :; }

# Print the repository URL to fetch credentials for, or return 1: workdir_local_repo_url <source>
workdir_local_repo_url() {
    git -C "$1" remote get-url origin 2>/dev/null
}

# Print how a summary names the source.
workdir_local_describe() {
    printf 'local, %s' "$1"
}
