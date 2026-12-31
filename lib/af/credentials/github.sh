# shellcheck shell=bash
# Credentials adapter: one GitHub token per repository in the host's secret store, the macOS
# Keychain or a Secret Service. The only module that runs security and secret-tool.

# The secret store entry that holds a repository's token, keyed by github.com/<owner>/<name>.
readonly github_service=af-github

# Set by credential_store_found.
secret_store=''
secret_cli=''

# Print a GitHub repository URL as github.com/<owner>/<name>. Returns 1 for other URLs:
# credential_repo <url>
credential_repo() {
    local url=$1 path pattern='^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
    case "$url" in
        https://github.com/*) path=${url#https://github.com/} ;;
        git@github.com:*) path=${url#git@github.com:} ;;
        ssh://git@github.com/*) path=${url#ssh://git@github.com/} ;;
        *) return 1 ;;
    esac
    path=${path%/}
    path=${path%.git}
    [[ $path =~ $pattern ]] || return 1
    printf 'github.com/%s' "$path"
}

# Set secret_store and secret_cli for this host. Returns 1 without a supported store.
credential_store_found() {
    case "$(uname -s)" in
        Darwin) secret_store='macOS Keychain'; secret_cli=$(command -v security) || return 1 ;;
        Linux) secret_store='Secret Service'; secret_cli=$(command -v secret-tool) || return 1 ;;
        *) return 1 ;;
    esac
}

credential_store_hint() {
    case "$(uname -s)" in
        Darwin) printf 'security is missing from PATH. macOS includes it in /usr/bin.' ;;
        Linux) printf 'Install secret-tool (libsecret-tools on Debian and Ubuntu) and run a Secret Service such as GNOME Keyring.' ;;
        *) printf 'af stores GitHub tokens on macOS and Linux only.' ;;
    esac
}

# Print the host command that prints a repository's token: credential_command <repo>
credential_command() {
    case "$secret_store" in
        'macOS Keychain') printf '%q find-generic-password -s %q -a %q -w' "$secret_cli" "$github_service" "$1" ;;
        'Secret Service') printf '%q lookup service %q repo %q' "$secret_cli" "$github_service" "$1" ;;
    esac
}

# credential_has <repo>
credential_has() {
    case "$secret_store" in
        'macOS Keychain') "$secret_cli" find-generic-password -s "$github_service" -a "$1" >/dev/null 2>&1 ;;
        'Secret Service') "$secret_cli" lookup service "$github_service" repo "$1" >/dev/null 2>&1 ;;
    esac
}

# Prompt for a repository's token and save it, replacing an older one: credential_save <repo>
credential_save() {
    local label="af GitHub token for $1"
    case "$secret_store" in
        'macOS Keychain') "$secret_cli" add-generic-password -U -s "$github_service" -a "$1" -l "$label" -w ;;
        'Secret Service') "$secret_cli" store --label="$label" service "$github_service" repo "$1" ;;
    esac
}

# Print the folder of the secret store's command, for a PATH that must reach it.
credential_tool_dir() {
    if credential_store_found; then dirname -- "$secret_cli"; fi
}
