# shellcheck shell=bash
# Workdir for empty mode: an empty folder in afmounts, for work that starts without a repository.

workdir_empty_source() {
    printf ''
}

# The given name is the project's name, checked as given rather than changed:
# workdir_empty_default_project <source> <argument>
workdir_empty_default_project() {
    printf '%s' "$2"
}

workdir_empty_host() {
    printf '%s/workdir' "$2"
}

workdir_empty_prepare() {
    mkdir -p -- "$1"
}

workdir_empty_fill() { :; }

workdir_empty_repo_url() {
    return 1
}

workdir_empty_describe() {
    printf 'empty'
}
