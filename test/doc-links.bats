#!/usr/bin/env bats
# Tests the relative link check for the repository's Markdown files.
# End each `[[ ]]` check with `|| false`: bash 3.2 ignores its failure otherwise.

setup() {
    check="$(cd "$BATS_TEST_DIRNAME" && pwd -P)/doc-links"
    docs="$BATS_TEST_TMPDIR/docs"
    mkdir -p "$docs/sub/dir"
    git -C "$docs" init -q
}

@test "doc-links reports each broken relative link and its anchor" {
    cat > "$docs/README.md" <<'EOF'
# Who’s `af`?

See [usage](sub/usage.md#add-af-to-path), [the top](#whos-af), [a dir](sub/dir/) and [web](https://example.com/x.md).
A [missing file](sub/missing.md) and a [missing anchor](sub/usage.md#nope).

~~~~md
```sh
echo [not a link](fenced.md)
```
~~~~

Inline `[x](inline.md)` is code. [Second](#notes-1), [linked heading](#see-usage), [parens](sub/v_(2).md "T"), [angle](<sub/usage.md>), [root](/sub/usage.md#use-it) and [encoded](sub/my%20file.md).
An [untracked file](sub/untracked.md) and a [titled one](sub/gone.md 'Title').

## Notes

## Notes

  ## See [usage](sub/usage.md)

[ref]: sub/ref-missing.md
[^1]: A footnote, [here](./) and [up](sub/..).
EOF
    cat > "$docs/sub/usage.md" <<'EOF'
# Use it

## Add `af` to PATH

[back](../README.md#whos-af)
EOF
    touch "$docs/sub/dir/file" "$docs/sub/v_(2).md" "$docs/sub/my file.md"
    git -C "$docs" add -A
    touch "$docs/sub/untracked.md"
    cd "$docs"

    run "$check"
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 5 ]
    [ "${lines[0]}" = "README.md:4: sub/missing.md" ]
    [ "${lines[1]}" = "README.md:4: sub/usage.md#nope" ]
    [ "${lines[2]}" = "README.md:13: sub/untracked.md" ]
    [ "${lines[3]}" = "README.md:13: sub/gone.md" ]
    [ "${lines[4]}" = "README.md:21: sub/ref-missing.md" ]

    sed -i.bak -e '/missing/d' -e '/untracked/d' README.md && rm README.md.bak
    run "$check"
    [ "$status" -eq 0 ]
}
