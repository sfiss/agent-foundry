#!/usr/bin/env bats
# Tests af's GitHub token against a real Secret Service. Runs in test/linux.Dockerfile.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

setup() {
    [[ -z ${AF_REAL_SECRET_SERVICE:-} ]] && skip "AF_REAL_SECRET_SERVICE is unset"
    repo=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
    AF="$repo/bin/af"
    export AFT_STATE="$BATS_TEST_TMPDIR/state"
    export HOME="$BATS_TEST_TMPDIR/home"
    work="$BATS_TEST_TMPDIR/work"
    mkdir -p "$AFT_STATE" "$HOME" "$work/proj"
    export PATH="$repo/test/stubs:$PATH"
    git -C "$work/proj" init -q
    git -C "$work/proj" -c user.email=test@example.com -c user.name=test \
        commit -q --allow-empty -m init
    url="https://github.com/acme/proj-$BATS_TEST_NUMBER.git"
    git -C "$work/proj" remote add origin "$url"
    "$AF" setup --mounts "$BATS_TEST_TMPDIR/afmounts" >/dev/null
    cd "$work" || return
}

@test "the token round-trips through the Secret Service to the sandbox's secret command" {
    run "$AF" github-token "$url" <<< tok-real
    [ "$status" -eq 0 ]
    [[ $output == *"in the Secret Service"* ]] || false
    run "$AF" create local ./proj
    [ "$status" -eq 0 ]
    [[ $output == *"token from the Secret Service"* ]] || false
    command=$(sed -n 's/^proj github //p' "$AFT_STATE/secrets")
    # SBX runs the command from an empty directory with a minimal environment.
    run env -i DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" sh -c "cd / && $command"
    [ "$output" = tok-real ]
}

@test "storing again replaces the token" {
    run "$AF" github-token "$url" <<< tok-old
    run "$AF" create local ./proj
    run "$AF" github-token proj <<< tok-new
    run secret-tool lookup service af-github repo "github.com/acme/proj-$BATS_TEST_NUMBER"
    [ "$output" = tok-new ]
}
