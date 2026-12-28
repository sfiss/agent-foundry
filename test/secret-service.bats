#!/usr/bin/env bats
# Tests af's GitHub token against a real Secret Service. Runs in test/linux.Dockerfile.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

setup() {
    [[ -z ${AF_REAL_SECRET_SERVICE:-} ]] && skip "AF_REAL_SECRET_SERVICE is unset"
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
    AF="$repo/bin/af"
    export AFT_STATE="$BATS_TEST_TMPDIR/state"
    launch="$BATS_TEST_TMPDIR/launch"
    mkdir -p "$AFT_STATE" "$launch/proj"
    export PATH="$repo/test/stubs:$PATH"
    git -C "$launch/proj" init -q
    git -C "$launch/proj" -c user.email=test@example.com -c user.name=test \
        commit -q --allow-empty -m init
    git -C "$launch/proj" remote add origin "https://github.com/acme/proj-$BATS_TEST_NUMBER.git"
    cd "$launch" || return
}

@test "the token round-trips through the Secret Service to the sandbox's secret command" {
    run "$AF" github-token ./proj <<< tok-real
    [ "$status" -eq 0 ]
    [[ $output == *"in the Secret Service"* ]] || false
    run "$AF" --mode collaboration ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"token from the Secret Service"* ]] || false
    command=$(sed -n 's/^proj-collab github //p' "$AFT_STATE/secrets")
    [[ $command == "$(command -v secret-tool) lookup service af-github repo github.com/acme/proj-$BATS_TEST_NUMBER" ]] || false
    # SBX runs the command from an empty directory with a minimal environment.
    run env -i DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" sh -c "cd / && $command"
    [ "$output" = tok-real ]
}

@test "storing again replaces the token" {
    run "$AF" github-token ./proj <<< tok-old
    run "$AF" github-token ./proj <<< tok-new
    run secret-tool lookup service af-github repo "github.com/acme/proj-$BATS_TEST_NUMBER"
    [ "$output" = tok-new ]
}
