# shellcheck shell=bash
# Facade: the commands, their flags, help and exit codes. Parses the arguments into the
# variables below and hands over to one command in commands/. Holds no other logic.

# Set by parse_args.
command_name=''      # setup, setup-paseo, create, ls, dirs, rm, login, logins or github-token
opt_mounts=''        # setup --mounts
opt_projects=''      # setup --projects
mode=''              # create: local, clone or empty
source_arg=''        # create: the directory, URL or name after the mode
opt_name=''
opt_project=''
opt_branch=''
requested_tools=''
with_given=false
recreate=false
sandbox_arg=''       # create --recreate, rm, login, logins
login_agent=''
login_relay=false
token_arg=''         # github-token: a sandbox or a repository URL

usage() {
    cat <<EOF
Usage: af setup [--mounts <dir>] [--projects <dir>]
       af setup paseo
       af create local <dir> [<options>]
       af create clone <url> [--branch <branch>] [<options>]
       af create empty <name> [<options>]
       af create --recreate <sandbox> [--with <tool>[,<tool>...]]...
       af ls --json
       af dirs --json
       af rm <sandbox>
       af login [--relay] <sandbox> <agent>
       af logins --json <sandbox>
       af github-token <sandbox | repository URL>

Modes, one is required:
  local <dir>        Mount the directory, such as your own checkout, as the workdir.
  clone <url>        Clone the repository inside the sandbox, into a workdir in afmounts.
  empty <name>       Start with an empty workdir in afmounts.

Options:
  --name <sandbox>   Name the sandbox. Defaults to the project name.
  --project <name>   Name the project, or join an existing one. Defaults to the directory's,
                     the repository's or the given name. A project's sandboxes share a folder.
  --with <tool>      Install $(join_or "${all_tools[@]}"). Repeat the flag or separate tools
                     with commas. Defaults to the recorded selection; changing it needs --recreate.
  --branch <branch>  Clone this branch instead of the repository's default branch.
  --recreate         Replace the sandbox, deleting its VM-local state. Host folders, including
                     agent logins and sessions, are kept.
  -h, --help         Show this help.

Commands:
  setup              Record where af keeps its host folders, in ~/.agent-foundry/config.json.
                     Proposes ~/.agent-foundry/afmounts. --projects names the folder that
                     holds your projects, whose subfolders af dirs lists. With Paseo
                     installed, offers to run setup paseo too.
  setup paseo        Make the local Paseo daemon the control daemon: switch off its providers,
                     install the required af plugin from this checkout, and record how to run af.
  create             Create a sandbox, or reuse it when the same command runs again.
  ls --json          List the sandboxes, for programs.
  dirs --json        List the subfolders of the projects folder, for programs.
  rm                 Remove a sandbox and its host on the local Paseo daemon, without a prompt.
                     Keeps its folders and record, so the same create brings it back.
  login              Run an agent's browser login in the sandbox: $(join_or "${agents[@]}").
                     With --relay, read the browser response on stdin for a running sandbox.
  logins --json      Show whether each agent in a running sandbox is signed in, for programs.
  github-token       Store a GitHub token for a repository in this host's secret store.
                     create points the sandbox's GitHub secret at it.
EOF
}

fail() {
    printf 'af: %s\n' "$*" >&2
    exit 1
}

usage_fail() {
    printf 'af: %s\n\n' "$*" >&2
    usage >&2
    exit 2
}

# Print the arguments as "a, b or c".
join_or() {
    local out=$1
    shift
    if [[ $# -eq 0 ]]; then printf '%s' "$out"; return; fi
    while [[ $# -gt 1 ]]; do
        out="$out, $1"
        shift
    done
    printf '%s or %s' "$out" "$1"
}

is_one_of() {
    local wanted=$1 item
    shift
    for item in "$@"; do
        if [[ $item == "$wanted" ]]; then return 0; fi
    done
    return 1
}

# --- Tool selections: comma-separated strings in canonical order ---

# has_tool <selection> <tool>
has_tool() {
    case ",$1," in
        *",$2,"*) return 0 ;;
    esac
    return 1
}

# Print a selection in canonical order, without duplicates.
normalize_tools() {
    local tool out=''
    for tool in "${all_tools[@]}"; do
        if has_tool "$1" "$tool"; then out="$out${out:+,}$tool"; fi
    done
    printf '%s' "$out"
}

add_requested_tools() {
    local tool tool_refs
    case "$1" in
        ,*|*,|*,,*) fail "--with contains an empty tool name." ;;
    esac
    IFS=, read -r -d '' -a tool_refs < <(printf '%s\0' "$1")
    for tool in "${tool_refs[@]}"; do
        is_one_of "$tool" "${all_tools[@]}" || fail "Unknown tool: $tool. Use $(join_or "${all_tools[@]}")."
        requested_tools="$requested_tools,$tool"
    done
    with_given=true
}

# --- Parsing ---

# Fail unless an option has a non-empty value: need_value <option> <remaining argument count> <value>
need_value() {
    [[ $2 -ge 2 && -n $3 ]] || fail "$1 requires a value."
}

parse_setup() {
    case "${1:-}" in
        -h|--help) usage; exit 0 ;;
        paseo)
            [[ $# -eq 1 ]] || fail "setup paseo accepts no arguments."
            command_name=setup-paseo
            return
            ;;
    esac
    command_name=setup
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --mounts) need_value "$1" $# "${2:-}"; opt_mounts=$2; shift 2 ;;
            --projects) need_value "$1" $# "${2:-}"; opt_projects=$2; shift 2 ;;
            *) fail "setup accepts only --mounts <dir>, --projects <dir>, or paseo." ;;
        esac
    done
}

parse_create() {
    local positionals=() options_done=false
    command_name=create
    while [[ $# -gt 0 ]]; do
        if [[ $options_done == true ]]; then positionals+=("$1"); shift; continue; fi
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --name) need_value "$1" $# "${2:-}"; opt_name=$2; shift 2 ;;
            --project) need_value "$1" $# "${2:-}"; opt_project=$2; shift 2 ;;
            --branch) need_value "$1" $# "${2:-}"; opt_branch=$2; shift 2 ;;
            --with) need_value "$1" $# "${2:-}"; add_requested_tools "$2"; shift 2 ;;
            --recreate) recreate=true; shift ;;
            --) options_done=true; shift ;;
            -*) fail "Unknown option: $1" ;;
            *) positionals+=("$1"); shift ;;
        esac
    done
    requested_tools=$(normalize_tools "$requested_tools")

    set -- ${positionals[@]+"${positionals[@]}"}
    case "${1:-}" in
        local|clone|empty)
            mode=$1
            [[ -n ${2:-} ]] || usage_fail "create $mode requires $(mode_argument "$mode")."
            [[ $# -eq 2 ]] || usage_fail "Unexpected argument: $3."
            source_arg=$2
            [[ -z $opt_branch || $mode == clone ]] || fail "--branch works only with clone."
            ;;
        *)
            if [[ $recreate == true && $# -eq 1 ]]; then
                [[ -z $opt_name && -z $opt_project && -z $opt_branch ]] ||
                    fail "create --recreate <sandbox> accepts only --with. The mode, source and names stay as recorded."
                sandbox_arg=$1
            elif [[ $# -eq 0 ]]; then
                usage_fail "create requires a mode: local <dir>, clone <url> or empty <name>."
            else
                usage_fail "Unknown mode: $1. Use local <dir>, clone <url> or empty <name>."
            fi
            ;;
    esac
}

mode_argument() {
    case "$1" in
        local) printf 'a directory' ;;
        clone) printf 'a repository URL' ;;
        empty) printf 'a name' ;;
    esac
}

# Parse a command that takes only positional arguments: parse_plain <name> <count> <description> <arg>...
parse_plain() {
    local name=$1 count=$2 description=$3 arg
    shift 3
    for arg in "$@"; do
        case "$arg" in
            -h|--help) usage; exit 0 ;;
            -*) fail "$name accepts only $description." ;;
        esac
    done
    [[ $# -eq $count ]] || fail "$name requires $description."
}

parse_args() {
    [[ $# -gt 0 ]] || usage_fail "Pass a command."
    local name=$1
    shift
    case "$name" in
        -h|--help) usage; exit 0 ;;
        setup) parse_setup "$@" ;;
        create) parse_create "$@" ;;
        ls)
            case "${1:-}" in -h|--help) usage; exit 0 ;; esac
            [[ $# -eq 1 && $1 == --json ]] || fail "ls requires --json."
            command_name='ls'
            ;;
        dirs)
            case "${1:-}" in -h|--help) usage; exit 0 ;; esac
            [[ $# -eq 1 && $1 == --json ]] || fail "dirs requires --json."
            command_name=dirs
            ;;
        rm)
            parse_plain rm 1 'a sandbox name' "$@"
            command_name=rm sandbox_arg=$1
            ;;
        login)
            if [[ ${1:-} == --relay ]]; then login_relay=true; shift; fi
            parse_plain login 2 "a sandbox name and an agent: $(join_or "${agents[@]}")" "$@"
            is_one_of "$2" "${agents[@]}" || fail "Unknown agent for login: $2. Use $(join_or "${agents[@]}")."
            command_name=login sandbox_arg=$1 login_agent=$2
            ;;
        logins)
            case "${1:-}" in -h|--help) usage; exit 0 ;; esac
            [[ $# -eq 2 && $1 == --json ]] || fail "logins requires --json and a sandbox name."
            command_name=logins sandbox_arg=$2
            ;;
        github-token)
            parse_plain github-token 1 'a sandbox name or a repository URL' "$@"
            command_name=github-token token_arg=$1
            ;;
        *) usage_fail "Unknown command: $name." ;;
    esac
    readonly command_name opt_mounts opt_projects mode source_arg opt_name opt_project opt_branch \
        requested_tools with_given recreate sandbox_arg login_agent login_relay token_arg
}

check_jq() {
    command -v jq >/dev/null || fail "jq is missing from PATH. macOS 15 and later include it. On Linux, install the jq package."
}

main() {
    register_tools
    parse_args "$@"
    check_jq
    case "$command_name" in
        setup) cmd_setup ;;
        setup-paseo) cmd_setup_paseo ;;
        create) cmd_create ;;
        ls) cmd_ls ;;
        dirs) cmd_dirs ;;
        rm) cmd_rm ;;
        login) cmd_login ;;
        logins) cmd_logins ;;
        github-token) cmd_github_token ;;
    esac
}
