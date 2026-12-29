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

```sh
echo [not a link](fenced.md)
```
EOF
    cat > "$docs/sub/usage.md" <<'EOF'
# Use it

## Add `af` to PATH

[back](../README.md#whos-af)
EOF
    touch "$docs/sub/dir/file"
    git -C "$docs" add -A
    cd "$docs"

    run "$check"
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[0]}" = "README.md:4: sub/missing.md" ]
    [ "${lines[1]}" = "README.md:4: sub/usage.md#nope" ]

    sed -i.bak 's/^A \[missing.*//' README.md && rm README.md.bak
    run "$check"
    [ "$status" -eq 0 ]
}
