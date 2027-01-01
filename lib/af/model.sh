# shellcheck shell=bash
# Model: the global config, sandbox records, names, host and sandbox paths, locks and the tool
# registry. Calls no adapter.

readonly config_dir="${HOME:?HOME is unset}/.agent-foundry"
readonly config_file="$config_dir/config.json"
readonly default_mounts="$config_dir/afmounts"

# Paths inside every sandbox. See docs/architecture.md#environment-management.
readonly workspace=/home/agent/workspace
readonly shared_target=$workspace/shared
readonly worktrees_target=$workspace/worktrees
readonly data_target=/home/agent/.agent-data

# Names that would collide with the fixed folders in $workspace.
readonly reserved_projects=(shared worktrees)

# Set by register_tools.
all_tools=()
agents=()

# Set by load_config.
mounts=''

# Set by set_paths.
sandbox=''
project=''
sandbox_dir=''
record=''
data=''
worktrees=''
shared=''
workdir=''

# Set by read_record.
rec_project=''
rec_mode=''
rec_source=''
rec_branch=''
rec_tools=''

# --- Tools ---

# Fill all_tools and agents from the tool modules: a tool defines tool_<name>_kit, and an agent
# also tool_<name>_login. Canonical order is alphabetical, as declare -F lists functions.
register_tools() {
    local line name
    all_tools=()
    agents=()
    while IFS= read -r line; do
        name=${line##* }
        case "$name" in
            tool_*_kit)
                name=${name#tool_}
                name=${name%_kit}
                all_tools+=("$name")
                if declare -F "tool_${name}_login" >/dev/null; then agents+=("$name"); fi
                ;;
        esac
    done < <(declare -F)
}

# --- Config ---

load_config() {
    [[ -f $config_file ]] || fail "af is not set up. Run: af setup"
    mounts=$(jq -er '.mounts | strings' "$config_file" 2>/dev/null) ||
        fail "Cannot read $config_file. Run af setup again."
    [[ -d $mounts ]] || fail "The afmounts directory $mounts is missing. Create it with: af setup --mounts $(printf '%q' "$mounts")"
}

# Print the configured afmounts directory, or nothing without a config.
configured_mounts() {
    if [[ -f $config_file ]]; then jq -r '.mounts // empty' "$config_file" 2>/dev/null || true; fi
}

# The folder that holds the user's projects, or nothing when none is set.
configured_projects() {
    if [[ -f $config_file ]]; then jq -r '.projects // empty' "$config_file" 2>/dev/null || true; fi
}

save_config() {
    local new
    mkdir -p -- "$config_dir"
    new=$(mktemp "$config_dir/.config.XXXXXX")
    jq -n --arg mounts "$1" --arg projects "${2:-}" \
        '{mounts: $mounts} + (if $projects == "" then {} else {projects: $projects} end)' > "$new"
    mv -- "$new" "$config_file"
}

# --- Names ---

# Print text as a sandbox-safe name: lowercase letters, digits and hyphens, at most 54 characters.
name_from_text() {
    local name
    name=$(printf '%s' "$1" |
        LC_ALL=C tr '[:upper:]' '[:lower:]' |
        LC_ALL=C sed -E 's/[^a-z0-9]+/-/g; s/^-//; s/-$//')
    name=${name:0:54}
    printf '%s' "${name%-}"
}

# Fail unless a name is sandbox-safe: check_name <kind> <name>
check_name() {
    local pattern='^[a-z0-9]([a-z0-9-]{0,52}[a-z0-9])?$'
    [[ $2 =~ $pattern ]] ||
        fail "Invalid $1 name: '$2'. Use lowercase letters, digits and hyphens, at most 54 characters."
}

check_project_name() {
    check_name project "$1"
    if is_one_of "$1" "${reserved_projects[@]}"; then
        fail "The project name '$1' is reserved. Choose another with --project."
    fi
}

# --- Paths ---

# Set the host paths of a sandbox: set_paths <sandbox> <project> <mode> <source>
set_paths() {
    sandbox=$1
    project=$2
    sandbox_dir="$mounts/sandboxes/$sandbox"
    record="$sandbox_dir/sandbox.json"
    data="$sandbox_dir/data"
    worktrees="$sandbox_dir/worktrees"
    shared="$mounts/projects/$project/shared"
    workdir=$("workdir_${3}_host" "$4" "$sandbox_dir")
}

workdir_target() {
    printf '%s/%s' "$workspace" "$1"
}

# --- Records ---

# Read a sandbox's record into rec_*. Returns 1 without one: read_record <sandbox>
read_record() {
    local file="$mounts/sandboxes/$1/sandbox.json"
    [[ -f $file ]] || return 1
    {
        IFS= read -r -d '' rec_project &&
            IFS= read -r -d '' rec_mode &&
            IFS= read -r -d '' rec_source &&
            IFS= read -r -d '' rec_branch &&
            IFS= read -r -d '' rec_tools
    } < <(jq -j '.project, "\u0000", .mode, "\u0000", (.source // ""), "\u0000",
            (.branch // ""), "\u0000", (.tools | join(",")), "\u0000"' "$file" 2>/dev/null) ||
        fail "Cannot read the record $file."
    case "$rec_mode" in
        local|clone|empty) ;;
        *) fail "Cannot read the record $file: unknown mode '$rec_mode'." ;;
    esac
    rec_tools=$(normalize_tools "$rec_tools")
}

# Write the record of the sandbox set_paths chose: write_record <mode> <source> <branch> <tools>
write_record() {
    local new
    new=$(mktemp "$sandbox_dir/.sandbox.XXXXXX")
    jq -n --arg name "$sandbox" --arg project "$project" --arg mode "$1" --arg source "$2" \
        --arg branch "$3" --arg tools "$4" '{
            name: $name,
            backend: "sbx",
            project: $project,
            mode: $mode,
            source: (if $source == "" then null else $source end),
            branch: (if $branch == "" then null else $branch end),
            tools: ($tools | split(",") | map(select(. != "")))
        }' > "$new"
    mv -- "$new" "$record"
}

# Print the names of sandboxes with a record, one per line.
recorded_sandboxes() {
    local file name
    for file in "$mounts"/sandboxes/*/sandbox.json; do
        [[ -f $file ]] || continue
        name=${file%/sandbox.json}
        printf '%s\n' "${name##*/}"
    done
}

# Print the other sandboxes of a project as "a, b": project_members <project> <sandbox>
project_members() {
    local name out=''
    for name in $(recorded_sandboxes); do
        [[ $name != "$2" ]] || continue
        if [[ $(jq -r .project "$mounts/sandboxes/$name/sandbox.json" 2>/dev/null) == "$1" ]]; then
            out="$out${out:+, }$name"
        fi
    done
    printf '%s' "$out"
}

# --- Locks ---

lock=''
created_sandbox_dir=false

cleanup() {
    if [[ -n $lock ]]; then rmdir -- "$lock" 2>/dev/null || true; fi
    # Leave no empty sandbox folder behind when create fails early.
    if [[ $created_sandbox_dir == true ]]; then rmdir -- "$sandbox_dir" 2>/dev/null || true; fi
}

# Lock the sandbox folder that set_paths chose, creating it.
acquire_lock() {
    if [[ ! -d $sandbox_dir ]]; then
        mkdir -p -- "$mounts/sandboxes"
        mkdir -- "$sandbox_dir"
        created_sandbox_dir=true
    fi
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    if ! mkdir -- "$sandbox_dir/.lock" 2>/dev/null; then
        [[ -d $sandbox_dir/.lock ]] || fail "Cannot create the lock: $sandbox_dir/.lock"
        fail "Sandbox $sandbox is locked by $sandbox_dir/.lock. If no other af process is using it, remove it with: rmdir $(printf '%q' "$sandbox_dir/.lock")"
    fi
    lock="$sandbox_dir/.lock"
}

release_lock() {
    trap - EXIT INT TERM
    cleanup
    lock=''
}
