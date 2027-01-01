# shellcheck shell=bash
# af github-token <sandbox | URL>: store a GitHub token for a repository in this host's secret
# store. create points each sandbox of that repository at it.

cmd_github_token() {
    local url repo
    case "$token_arg" in
        *:*|*/*|*@*) url=$token_arg ;;
        *)
            load_config
            check_name sandbox "$token_arg"
            read_record "$token_arg" || fail "There is no sandbox named $token_arg. Pass a sandbox or a repository URL."
            if ! url=$("workdir_${rec_mode}_repo_url" "$rec_source"); then
                [[ $rec_mode == local ]] || fail "Sandbox $token_arg has no repository."
                fail "$rec_source has no Git origin. Add one with: git -C $(printf '%q' "$rec_source") remote add origin https://github.com/<owner>/<name>.git"
            fi
            ;;
    esac
    repo=$(credential_repo "$url") || fail "$url is not a GitHub repository."
    credential_store_found || fail "No secret store for the GitHub token. $(credential_store_hint)"
    printf 'Paste a fine-grained token limited to %s.\n' "$repo" >&2
    credential_save "$repo" || fail "Cannot store the GitHub token in the $secret_store."
    printf 'Stored the GitHub token for %s in the %s.\n' "$repo" "$secret_store"
    printf 'af create points sandboxes at it. Running sandboxes pick up a replaced token within an hour.\n'
}
