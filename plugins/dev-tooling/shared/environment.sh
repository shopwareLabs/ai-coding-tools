#!/usr/bin/env bash
# Environment configuration and command wrapping for the MCP servers that consume this template
# Supports: native, docker, docker-compose, vagrant, ddev
# Supports both PHP (composer) and JS (npm/yarn/pnpm) command execution
# Requires config file with "environment" field
# LINT_CONFIG_FILE must be set by server.sh before sourcing this file

set -euo pipefail
shopt -s inherit_errexit

LINT_ENV=""
LINT_WORKDIR=""
DOCKER_CONTAINER=""

# Environment noise patterns to filter from tool output.
# Each entry is a sed BRE expression that matches a full line to remove.
# Only add patterns for noise that is NEVER useful in MCP context.
# NEVER add patterns that could match errors or failures.
ENV_NOISE_PATTERNS=(
    '/^Xdebug: \[Step Debug\] Could not connect to debugging client\./d'
)

# Filter known environment noise from command output.
# Reads from stdin, writes filtered output to stdout.
_filter_env_noise() {
    if [[ ${#ENV_NOISE_PATTERNS[@]} -eq 0 ]]; then
        cat
        return
    fi

    local sed_args=()
    for pattern in "${ENV_NOISE_PATTERNS[@]}"; do
        sed_args+=(-e "${pattern}")
    done
    sed "${sed_args[@]}"
}

_get_config_value() {
    local path="$1"
    local default="${2:-}"

    _config_value_from "${LINT_CONFIG_FILE:-}" "${path}" "${default}"
}

# Read one value out of a named configuration file, or the default when the
# file or the key is absent.
# Parameterized by file rather than reading LINT_CONFIG_FILE, so a caller
# deriving a second configuration does not have to rebind the global first.
# Args: $1 = config file, $2 = jq path, $3 = default
# Stdout: the value, or the default
# Returns: 1 when jq cannot evaluate the field
_config_value_from() {
    local config_file="$1"
    local path="$2"
    local default="${3:-}"

    [[ -f "${config_file}" ]] || { echo "${default}"; return 0; }

    local value
    if ! value=$(jq -r "${path} // empty" "${config_file}" 2>&1); then
        printf '%s\n' "Config error: jq could not evaluate ${path} against ${config_file}: ${value}" >&2
        return 1
    fi
    [[ -n "${value}" ]] && echo "${value}" || echo "${default}"
}

# Load environment from config (required)
# Sets LINT_ENV to: native|docker|docker-compose|vagrant|ddev
# Exits with error if config missing or invalid
detect_environment() {
    local project_root="$1"

    if [[ ! -f "${LINT_CONFIG_FILE}" ]]; then
        log "ERROR" "Missing config file: ${LINT_CONFIG_FILE}"
        log "ERROR" "Create .mcp-php-tooling.json with 'environment' field"
        exit 1
    fi

    local config_label
    config_label=$(_config_label "${LINT_CONFIG_FILE}")

    local env_value
    env_value=$(jq -r '.environment // empty' "${LINT_CONFIG_FILE}" 2>/dev/null || echo "")
    if [[ -z "${env_value}" ]]; then
        log "ERROR" "Missing 'environment' field in ${config_label}"
        exit 1
    fi

    # _set_workdir_from_config refuses an unknown name too, but only on stderr;
    # this refusal goes through log, so the server log names the value as well.
    if [[ "${env_value}" != "native" ]] && ! _env_is_container_environment "${env_value}"; then
        log "ERROR" "${config_label} declares environment \"${env_value}\", which this server does not recognize. Known environments: native, docker, docker-compose, vagrant, ddev."
        exit 1
    fi

    LINT_ENV="${env_value}"

    # This call is deliberately NOT wrapped in a command substitution: the
    # assignments have to reach this shell. Its refusals reach stderr, which is
    # not the JSON-RPC stream, so the exit below is what stops the server with a
    # log line rather than with a malformed protocol frame.
    if ! _set_workdir_from_config "${project_root}" "${LINT_CONFIG_FILE}" "${LINT_ENV}"; then
        log "ERROR" "Could not derive the environment from ${config_label}: a field it needs is missing or empty. The refusal above names it."
        exit 1
    fi

    log "INFO" "Environment from config: ${LINT_ENV}"
    return 0
}

# How a refusal names a configuration file. A merged configuration is a temp
# file removed on exit, so it is named by the files it was merged from.
# Args: $1 = config file
# Stdout: the label
_config_label() {
    local config_file="$1"

    if [[ -n "${_CONFIG_TEMP_FILE:-}" && "${config_file}" == "${_CONFIG_TEMP_FILE}" ]]; then
        printf '%s\n' "the configuration merged from ${_FOUND_CONFIGS[*]:-}"
        return 0
    fi

    printf '%s\n' "${config_file}"
}

# The container name the docker environment runs commands in.
# A refusal goes to stderr rather than stdout: the caller captures stdout as the
# container name.
# Args: $1 = config file
# Stdout: the container name on success
# Returns: 0 on success, 1 when the field is missing or empty
_get_docker_container() {
    local config_file="$1"

    local container
    container=$(jq -r '.docker.container // empty' "${config_file}" 2>/dev/null || echo "")

    if [[ -z "${container}" ]]; then
        printf '%s\n' "Refusing to run: the \"docker\" environment requires a container name in $(_config_label "${config_file}"), and the field \".docker.container\" is missing or empty." >&2
        return 1
    fi

    printf '%s\n' "${container}"
}

# Derive the environment scalars from one configuration file, into the globals
# every command wrapper reads.
#
# It reads neither LINT_ENV nor LINT_CONFIG_FILE — both arrive as arguments — so
# the values it writes are those of the file it was handed. That is what makes
# it usable for a second configuration: startup derives the launch values once,
# and a tool call that selected another configuration re-derives them inside its
# own dispatch subshell, where the assignments die with that subshell and the
# server process keeps the values it started with.
#
# Every scalar is assigned on every path, empty when the environment does not
# use it, so a caller that re-derives never reads a value left over from the
# environment it is leaving.
# Args:
#   $1 = the project root the scalars are derived for
#   $2 = the configuration file to read
#   $3 = the environment name from that file
# Stdout: nothing on success
# Stderr: the sentence naming the failure otherwise, matching
#         _get_docker_container's refusal below; detect_environment leaves it
#         on the server's stderr, and the worktree derivation folds it into
#         the refusal it returns
# Returns: 0 on success, 1 when the config file or the environment is unusable
_set_workdir_from_config() {
    local project_root="$1"
    local config_file="$2"
    local environment="$3"

    if [[ ! -f "${config_file}" ]]; then
        printf '%s\n' "Refusing to run: the config file \"${config_file}\" does not exist, so the \"${environment}\" environment cannot be derived from it." >&2
        return 1
    fi

    if [[ -z "${environment}" ]]; then
        printf '%s\n' "Refusing to run: the \"environment\" field is missing or empty in \"${config_file}\", so no environment can be derived from it." >&2
        return 1
    fi

    local workdir=""
    local container=""
    local compose_service=""
    local compose_workdir=""
    local compose_file=""

    case "${environment}" in
        docker)
            workdir=$(_config_value_from "${config_file}" ".docker.workdir" "/var/www/html") || return 1
            if ! container=$(_get_docker_container "${config_file}"); then
                return 1
            fi
            ;;
        docker-compose)
            _ensure_compose_module || return 1
            # Read config values — no CLI calls at startup
            compose_service=$(_config_value_from "${config_file}" '."docker-compose".service' "web") || return 1
            compose_workdir=$(_config_value_from "${config_file}" '."docker-compose".workdir' "") || return 1
            compose_file=$(_config_value_from "${config_file}" '."docker-compose".file' "") || return 1
            workdir="(resolved at call time)"
            ;;
        vagrant)
            workdir=$(_config_value_from "${config_file}" ".vagrant.workdir" "/vagrant") || return 1
            ;;
        ddev)
            workdir=$(_config_value_from "${config_file}" ".ddev.workdir" "/var/www/html") || return 1
            ;;
        native)
            workdir="${project_root}"
            ;;
        *)
            # The name selects how every later command is wrapped, and one no
            # wrapper knows would run them on the host as though it were native.
            printf '%s\n' "Refusing to run: $(_config_label "${config_file}") declares environment \"${environment}\", which this server does not recognize. Known environments: native, docker, docker-compose, vagrant, ddev." >&2
            return 1
            ;;
    esac

    LINT_WORKDIR="${workdir}"
    DOCKER_CONTAINER="${container}"
    COMPOSE_SERVICE="${compose_service}"
    COMPOSE_WORKDIR_OVERRIDE="${compose_workdir}"
    COMPOSE_FILE_OVERRIDE="${compose_file}"

    return 0
}

# Source the docker-compose module, once, when it is not loaded yet. Both the
# docker-compose derivation above and resolve_env_workdir below reach the
# compose resolver, and the module is only ever loaded for that environment.
# Stdout: nothing on success, the sentence naming the failure otherwise
# Returns: 0 when the module is available, 1 otherwise
_ensure_compose_module() {
    if declare -f _compose_resolve_workdir_for &>/dev/null; then
        return 0
    fi

    local shared_dir
    shared_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [[ ! -f "${shared_dir}/docker-compose.sh" ]]; then
        printf '%s\n' "Refusing to run: docker-compose.sh was not found next to environment.sh, so the docker-compose workdir cannot be resolved."
        return 1
    fi

    source "${shared_dir}/docker-compose.sh"
}

# The suffix of a host path below a project root.
# Pure: both values are arguments and nothing else is read.
# A trailing slash is ignored on either side, so one directory has one suffix
# whichever way it is spelled and a suffix never ends in an empty segment.
# Args: $1 = host root, $2 = project root
# Stdout: the suffix, empty when the two name the same directory, or the
#         sentence naming the value that lies outside the project root
# Returns: 0 when the host root is the project root or below it, 1 otherwise
_env_relative_suffix() {
    local host_root="$1"
    local project_root="$2"

    if [[ -z "${host_root}" || -z "${project_root}" ]]; then
        printf '%s\n' "Refusing to run: a host root and a project root are both required to map one onto the other."
        return 1
    fi

    if [[ "${host_root}" != /* || "${project_root}" != /* ]]; then
        printf '%s\n' "Refusing to run: \"${host_root}\" cannot be mapped onto \"${project_root}\": both must be absolute paths."
        return 1
    fi

    while [[ "${project_root}" != "/" && "${project_root}" == */ ]]; do
        project_root="${project_root%/}"
    done
    while [[ "${host_root}" != "/" && "${host_root}" == */ ]]; do
        host_root="${host_root%/}"
    done

    if [[ "${project_root}" == "/" ]]; then
        printf '%s\n' "${host_root#/}"
        return 0
    fi

    if [[ "${host_root}" == "${project_root}" ]]; then
        printf '%s\n' ""
        return 0
    fi

    if [[ "${host_root}" == "${project_root}"/* ]]; then
        printf '%s\n' "${host_root#"${project_root}"/}"
        return 0
    fi

    printf '%s\n' "Refusing to run: \"${host_root}\" is not inside the project root \"${project_root}\", so the environment has no path that reaches it."
    return 1
}

# Join a base directory to a relative suffix.
# Pure: both values are arguments and nothing else is read.
# Args: $1 = base directory, $2 = suffix, empty when the base is the answer
# Stdout: the joined path, without a doubled separator
_env_join_workdir() {
    local base="$1"
    local suffix="$2"

    while [[ "${base}" != "/" && "${base}" == */ ]]; do
        base="${base%/}"
    done

    if [[ -z "${suffix}" ]]; then
        printf '%s\n' "${base}"
        return 0
    fi

    # The root is the one base whose trailing separator is the separator:
    # "${base}/${suffix}" would emit "//x", a path that names the same directory
    # but is not the spelling any other component produced.
    if [[ "${base}" == "/" ]]; then
        printf '%s\n' "/${suffix}"
        return 0
    fi

    printf '%s\n' "${base}/${suffix}"
}

# The workdir one configured-workdir environment declares.
#
# While the launch configuration is the one in force, this answers from the
# value the server bound at startup rather than from the file. LINT_WORKDIR is
# where _set_workdir_from_config put the configured workdir for docker, vagrant
# and ddev, and the mapping is a launch-root fact either way — so reading the
# file again let an edit of the launch configuration move the directory a
# running server's calls map into, while a launch-root call kept running under
# the workdir the server started with. The two must answer alike or a worktree
# call and a launch-root call disagree about the same server.
#
# A call carrying a configuration of its own has re-derived the scalars for
# that file, so its selected config differs from the launch config and it reads
# the file — the re-derivation path. So does every server that has no worktree
# module: those globals are unset and the plain read below is the whole
# behavior.
# Args: $1 = environment name
# Globals: reads LINT_WORKDIR, WORKTREE_SELECTED_CONFIG_FILE,
#          WORKTREE_LAUNCH_CONFIG_FILE; reads LINT_CONFIG_FILE through
#          _get_config_value
# Stdout: the configured workdir, or the default
_env_configured_workdir() {
    if [[ -n "${LINT_WORKDIR:-}" && -n "${WORKTREE_LAUNCH_CONFIG_FILE:-}" \
       && "${WORKTREE_SELECTED_CONFIG_FILE:-}" == "${WORKTREE_LAUNCH_CONFIG_FILE}" ]]; then
        printf '%s\n' "${LINT_WORKDIR}"
        return 0
    fi

    case "$1" in
        docker) _get_config_value ".docker.workdir" "/var/www/html" ;;
        vagrant) _get_config_value ".vagrant.workdir" "/vagrant" ;;
        ddev) _get_config_value ".ddev.workdir" "/var/www/html" ;;
        *) printf '%s\n' "" ;;
    esac
}

# Collapse ".", ".." and repeated slashes without touching the filesystem, so
# a containment test cannot be defeated by spelling alone.
# Args: $1 = absolute path
# Stdout: the normalized path, "/" when every segment cancels
# Returns: 0 always
_env_lexical_normalize() {
    local rest="$1"
    local normalized="" segment

    while [[ -n "${rest}" ]]; do
        segment="${rest%%/*}"
        if [[ "${rest}" == */* ]]; then
            rest="${rest#*/}"
        else
            rest=""
        fi

        case "${segment}" in
            ""|.)
                ;;
            ..)
                # Already at the root: ".." there is the root, as in the kernel.
                normalized="${normalized%/*}"
                ;;
            *)
                normalized="${normalized}/${segment}"
                ;;
        esac
    done

    printf '%s\n' "${normalized:-/}"
}

# _env_canonical_path <absolute path>
# The spelling the filesystem would actually reach for an absolute path,
# whether or not every component exists yet. The deepest existing ancestor is
# resolved with realpath, which follows every symlink including the leaf; the
# segments below it are collapsed lexically.
#
# Both sides of a mapping comparison go through this before they are compared.
# A bind mount's source is whatever the compose file spelled — on macOS often
# the shell's own logical "/var/..." where the filesystem reaches
# "/private/var/..." — and the call's root is a host path the caller spelled.
# Compared raw, one spelling of one directory reads as outside the other.
#
# Trailing components that do not exist resolve rather than fail: a bind mount
# source may name a directory that is not present on this host, and the mount
# still decides where a path below it lands. A deepest EXISTING component that
# cannot be resolved fails instead, because its location cannot be established
# and a pass would be a guess.
# Args: $1 = absolute path
# Stdout: the resolved path
# Returns: 0 when the path resolved, 1 when it did not, or when the argument is
#          not absolute — the ancestor walk has no root to stop at
_env_canonical_path() {
    local path="$1"

    if [[ "${path}" != /* ]]; then
        return 1
    fi

    # -L is tested alongside -e so a dangling symlink stops the walk at itself,
    # and realpath below then fails on it — refused rather than measured by its
    # spelling.
    local head="${path}" tail="" segment parent
    while [[ "${head}" != "/" && ! -e "${head}" && ! -L "${head}" ]]; do
        segment="${head##*/}"
        parent="${head%/*}"
        [[ -z "${parent}" ]] && parent="/"
        if [[ -z "${tail}" ]]; then
            tail="${segment}"
        else
            tail="${segment}/${tail}"
        fi
        head="${parent}"
    done

    local resolved rc=0
    resolved=$(realpath -- "${head}" 2>/dev/null) || rc=$?
    if [[ "${rc}" -ne 0 || -z "${resolved}" ]]; then
        return 1
    fi

    if [[ -z "${tail}" ]]; then
        printf '%s\n' "${resolved}"
        return 0
    fi

    _env_lexical_normalize "${resolved}/${tail}"
}

# Map a host path onto the path the active environment reaches it by.
# Thin wrapper: the environment and the configured workdir are read here; the
# mapping itself is the pure pair above and the compose matcher.
#
# The launch-side base is an argument rather than always PROJECT_ROOT. A caller
# whose root has already been resolved — the worktree module canonicalizes the
# call's root and the launch root together, so that containment and the mapping
# measure the same two paths — hands that resolved launch root in, and the
# mapping must not substitute the raw spelling for it. Callers that pass no
# base get PROJECT_ROOT unchanged, which is the whole behavior for every
# caller that never resolved anything.
# Args: $1 = the host path, $2 = the launch-side base (default PROJECT_ROOT)
# Globals: reads LINT_ENV, PROJECT_ROOT and, through _get_config_value,
#          LINT_CONFIG_FILE
# Stdout: the environment-side path, or the sentence naming why none exists
# Returns: 0 on success, 1 when the environment has no path for this root
resolve_env_workdir() {
    local host_root="${1:-}"
    local launch_base="${2:-${PROJECT_ROOT:-}}"

    if [[ -z "${host_root}" ]]; then
        printf '%s\n' "resolve_env_workdir: a host path is required."
        return 1
    fi

    local base suffix
    case "${LINT_ENV}" in
        docker|vagrant|ddev)
            base=$(_env_configured_workdir "${LINT_ENV}") || return 1
            if ! suffix=$(_env_relative_suffix "${host_root}" "${launch_base}"); then
                printf '%s\n' "${suffix}"
                return 1
            fi
            _env_join_workdir "${base}" "${suffix}"
            return 0
            ;;
        docker-compose)
            if ! _ensure_compose_module; then
                return 1
            fi
            _compose_resolve_workdir_for "${host_root}" "${launch_base}"
            return $?
            ;;
        *)
            # native, and every name detect_environment assigned without an
            # allowlist: those wrappers emit a command that runs locally, so
            # the host path is already the path the command reaches.
            printf '%s\n' "${host_root}"
            return 0
            ;;
    esac
}

# _env_is_container_environment <environment>
# True when the named environment runs commands inside a container or guest —
# the names wrap_command routes away from the host. Every guard that asks
# "does this command leave the host" reads THIS predicate instead of restating
# the name list, so an environment added here is picked up by containment,
# charset and the existence probe in the same edit that teaches the wrappers
# about it.
# Pure: the environment name is the only input.
# Args: $1 = environment name
# Returns: 0 for docker, docker-compose, vagrant and ddev, 1 otherwise
_env_is_container_environment() {
    case "${1:-}" in
        docker|docker-compose|vagrant|ddev) return 0 ;;
    esac

    return 1
}

# True when this call targets a root other than the one the server was launched
# in. The worktree module sets WORKTREE_EFFECTIVE_ROOT and rebinds it per call;
# a server that has no worktree module — shopware-env — leaves it unset, and
# PROJECT_ROOT is then the answer, so the launch behavior applies unchanged.
# Globals: reads WORKTREE_EFFECTIVE_ROOT, PROJECT_ROOT
# Returns: 0 when the call targets another root, 1 otherwise
_env_targets_worktree() {
    local effective="${WORKTREE_EFFECTIVE_ROOT:-${PROJECT_ROOT:-}}"

    [[ "${effective}" != "${PROJECT_ROOT:-}" ]]
}

# The base working directory the active environment runs commands in.
# LINT_WORKDIR carries that path directly for native, docker, vagrant and ddev.
# Under docker-compose it carries the literal sentinel "(resolved at call time)"
# because the container path is read from the compose config at call time, so a
# caller reading LINT_WORKDIR there builds a path out of the sentinel text.
# This function only dispatches: docker-compose.sh's _compose_resolve_workdir
# stays the single resolver, and that module is sourced only when the
# environment is docker-compose — which is why the accessor lives here, in the
# module every server sources, and not beside the resolver.
# SCOPE_CWD is NOT applied, matching what LINT_WORKDIR means elsewhere;
# wrap_command and get_js_workdir compose it onto this base themselves.
# Stdout: the working directory, or the resolver's message when it fails
# Returns: 0 on success, 1 when the docker-compose workdir cannot be resolved
get_workdir() {
    if [[ "${LINT_ENV}" != "docker-compose" ]]; then
        printf '%s\n' "${LINT_WORKDIR}"
        return 0
    fi

    if ! declare -f _compose_resolve_workdir &>/dev/null; then
        printf '%s\n' "get_workdir: docker-compose support is not loaded; detect_environment must run first."
        return 1
    fi

    local workdir
    workdir=$(_compose_resolve_workdir) || { printf '%s\n' "${workdir}"; return 1; }

    printf '%s\n' "${workdir}"
}

# --- Cancellation support ---
#
# The SDK stops a cancelled tool call by signalling the call's host process
# group. A container or VM command's host client (docker exec, ddev exec,
# vagrant ssh) dies with that group while the remote command keeps running, so
# inside a tool call every wrapped remote command records where its remote
# process is and how to stop it, and the tool's tool_<name>_cancel hook calls
# _env_cancel_tool_call to signal it before the host group is torn down.

# The token naming one call's remote PID file. The SDK's call directory is
# <call-root>/tmp, so the call root's basename is unique per call. Outside a
# tool call MCP_CALL_TMPDIR is unset and a fixed token is used because no cancel
# hook can run there.
# Globs: reads MCP_CALL_TMPDIR
# Stdout: the token
_env_cancel_token() {
    local tmpdir="${MCP_CALL_TMPDIR:-}"
    if [[ -z "${tmpdir}" ]]; then
        printf '%s\n' "manual"
        return 0
    fi

    local base
    base=$(basename -- "$(dirname -- "${tmpdir%/}")")
    base="${base//[^A-Za-z0-9._-]/_}"
    if [[ -z "${base}" || "${base}" == "." || "${base}" == ".." ]]; then
        base="call"
    fi

    printf '%s\n' "${base}"
}

# Write the call's cancel record: the environment, its target container (empty
# for environments that name none), the call's host working directory, and the
# remote PID file path. Fields are NUL-separated so no value can split another;
# the reader in _env_cancel_tool_call reads them with mapfile -d ''.
# Replaces the previous record atomically so the latest command is the one a
# cancel stops.
# Args: $1 = environment, $2 = container or empty, $3 = host cwd, $4 = pidfile
# Globals: reads MCP_CALL_TMPDIR through call_temp_file
# Stdout: the refusal sentence when the record cannot be written
# Returns: 0 on success (and when MCP_CALL_TMPDIR is unset, outside a call), 1
#          when the record cannot be written
_env_cancel_record() {
    local environment="$1"
    local target="${2:-}"
    local cwd="${3:-}"
    local pidfile="$4"

    [[ -n "${MCP_CALL_TMPDIR:-}" ]] || return 0

    local record_tmp
    if ! record_tmp=$(call_temp_file cancel-target); then
        printf '%s\n' "${record_tmp}"
        return 1
    fi

    if ! printf '%s\0' "${environment}" "${target}" "${cwd}" "${pidfile}" > "${record_tmp}"; then
        rm -f -- "${record_tmp}" 2>/dev/null || true
        printf '%s\n' "Refusing to run: the cancel record could not be written to ${record_tmp}."
        return 1
    fi

    if ! mv -f -- "${record_tmp}" "${MCP_CALL_TMPDIR}/cancel-target" 2>/dev/null; then
        rm -f -- "${record_tmp}" 2>/dev/null || true
        printf '%s\n' "Refusing to run: the cancel record could not be replaced at ${MCP_CALL_TMPDIR}/cancel-target."
        return 1
    fi

    return 0
}

# Build the wrapped command for a container or VM environment and record its
# cancel target in MCP_CALL_TMPDIR when the call has one (outside a tool call no
# cancel hook can run). The remote shell writes its PID to a per-call file
# before starting the command, traps EXIT to remove that file on normal
# completion, and the cancel hook signals the process group led by that PID.
# The injected script adds no quoting wrapper: the pidfile contains only
# [A-Za-z0-9._-] and the trap body is double-quoted inside the wrapper's
# existing single-quoted remote string.
# Args:
#   $1 = environment (docker, docker-compose, vagrant or ddev)
#   $2 = container name, empty for vagrant and ddev
#   $3 = host working directory
#   $4 = in-container or in-guest working directory
#   $5 = command
# Globals: reads PWD, MCP_CALL_TMPDIR
# Stdout: the wrapped command, or the refusal sentence on failure
# Returns: 0 when the command was built and recorded, 1 on a refusal
_env_cancel_remote_command() {
    local environment="$1"
    local target="$2"
    local cwd="$3"
    local workdir="$4"
    local cmd="$5"

    local token pidfile
    token=$(_env_cancel_token)
    pidfile="/tmp/mcp-cancel-${token}.pid"

    _env_cancel_record "${environment}" "${target}" "${cwd}" "${pidfile}" || return 1

    case "${environment}" in
        docker|docker-compose)
            printf '%s\n' "docker exec -i $(shell_quote_arg "${target}") bash -c 'echo \$\$ > ${pidfile}; trap \"rm -f ${pidfile}\" EXIT; cd ${workdir} && ${cmd}'"
            ;;
        vagrant)
            printf '%s\n' "vagrant ssh -c 'echo \$\$ > ${pidfile}; trap \"rm -f ${pidfile}\" EXIT; cd ${workdir} && ${cmd}'"
            ;;
        ddev)
            printf '%s\n' "ddev exec --raw -d \"${workdir}\" -- bash -c 'echo \$\$ > ${pidfile}; trap \"rm -f ${pidfile}\" EXIT; ${cmd}'"
            ;;
    esac
}

# The remote shell script that stops the process recorded in the call's PID
# file: TERM the process group led by that PID, wait out a bounded grace, then
# KILL it, with a direct-PID fallback for a shell that is not its group leader.
# The wait for the PID file covers a cancel that arrives between the record
# being written and the remote shell reaching its first statement. The script's
# own waits total at most 1.4 s, leaving room inside the cancel hook's 2 s
# grace.
# Args: $1 = remote PID file path
# Stdout: the script
_env_cancel_kill_script() {
    local pidfile="$1"
    local script

    script=$(cat <<'SCRIPT'
pidfile="@PIDFILE@"
i=0
while [ ! -s "$pidfile" ] && [ "$i" -lt 5 ]; do
    sleep 0.1
    i=$((i + 1))
done
pid=$(cat "$pidfile" 2>/dev/null)
case "$pid" in
    ""|*[!0-9]*) exit 0 ;;
esac
kill -TERM -- "-$pid" 2>/dev/null
i=0
while kill -0 -- "-$pid" 2>/dev/null && [ "$i" -lt 8 ]; do
    sleep 0.1
    i=$((i + 1))
done
kill -KILL -- "-$pid" 2>/dev/null
kill -TERM -- "$pid" 2>/dev/null
sleep 0.1
kill -KILL -- "$pid" 2>/dev/null
rm -f -- "$pidfile"
SCRIPT
)

    printf '%s\n' "${script//@PIDFILE@/${pidfile}}"
}

# Stop the remote command recorded for the current tool call. Runs as the
# tool_<name>_cancel hook: the SDK exports the call's MCP_CALL_TMPDIR, and the
# wrapper's record names the environment, target container, host working
# directory (for ddev and vagrant project discovery) and remote PID file.
# No record means no wrapped remote command was started for this call, so
# there is nothing to stop. Without MCP_CALL_TMPDIR this returns at once.
# Args: $1 = the call's arguments JSON (unused; the record is authoritative)
# Globals: reads MCP_CALL_TMPDIR
# Returns: 0 always; a failed kill is ignored because the SDK still stops the
#          host client and the call's own process group
_env_cancel_tool_call() {
    [[ -n "${MCP_CALL_TMPDIR:-}" ]] || return 0
    local record="${MCP_CALL_TMPDIR}/cancel-target"
    [[ -f "${record}" && -r "${record}" ]] || return 0

    local -a fields=()
    mapfile -d '' -t fields 2>/dev/null < "${record}" || return 0
    [[ ${#fields[@]} -eq 4 ]] || return 0

    local environment="${fields[0]}"
    local target="${fields[1]}"
    local cwd="${fields[2]}"
    local pidfile="${fields[3]}"

    [[ "${pidfile}" =~ ^/tmp/mcp-cancel-[A-Za-z0-9._-]+\.pid$ ]] || return 0

    local script
    script=$(_env_cancel_kill_script "${pidfile}")

    case "${environment}" in
        docker|docker-compose)
            [[ -n "${target}" ]] || return 0
            docker exec "${target}" bash -c "${script}" >/dev/null 2>&1 || true
            ;;
        ddev)
            [[ -n "${cwd}" ]] || return 0
            ( cd -- "${cwd}" && ddev exec --raw -- bash -c "${script}" ) >/dev/null 2>&1 || true
            ;;
        vagrant)
            [[ -n "${cwd}" ]] || return 0
            ( cd -- "${cwd}" && vagrant ssh -c "${script}" ) >/dev/null 2>&1 || true
            ;;
    esac

    return 0
}

# Define a tool_<name>_cancel hook for every tool declared in each given
# tools.json file. The vendored SDK looks a cancel hook up with
# `declare -F "tool_${tool_name}_cancel"` in the dispatch shell, so the hooks
# must be defined in the shell that calls run_mcp_server, which is where each
# server entry point calls this function. Registering every declared tool means
# a tool that runs no container command still has a hook; it finds no record
# and returns immediately.
# Args: $1.. = tools.json paths
# Returns: 0 when every hook was defined, 1 when a list cannot be read or
#          declares a name that is not an identifier
mcp_register_cancel_hooks() {
    local tools_file
    for tools_file in "$@"; do
        if [[ ! -f "${tools_file}" ]]; then
            log "ERROR" "Cannot register cancel hooks: tools list ${tools_file} does not exist"
            return 1
        fi

        local names
        if ! names=$(jq -r '.tools[].name' "${tools_file}" 2>&1); then
            log "ERROR" "Cannot register cancel hooks: could not read tool names from ${tools_file}: ${names}"
            return 1
        fi

        local tool_name
        while IFS= read -r tool_name; do
            if [[ -z "${tool_name}" ]]; then
                continue
            fi
            if [[ ! "${tool_name}" =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]; then
                log "ERROR" "Cannot register cancel hooks: tool name \"${tool_name}\" in ${tools_file} is not an identifier"
                return 1
            fi
            eval "tool_${tool_name}_cancel() { _env_cancel_tool_call \"\$1\"; }"
        done <<< "${names}"
    done
    return 0
}

# Wrap command for execution in detected environment.
# Honors SCOPE_CWD (relative to LINT_WORKDIR) when set; empty means unscoped.
# Usage: wrap_command "composer phpstan"
wrap_command() {
    local cmd="$1"
    local workdir="${LINT_WORKDIR}"
    local scoped="${SCOPE_CWD:-}"

    # Compute the effective workdir once.
    if [[ -n "${scoped}" ]]; then
        workdir="${LINT_WORKDIR}/${scoped}"
    fi

    case "${LINT_ENV}" in
        native)
            # No cd, and therefore no working directory anywhere in the emitted
            # string. A caller that executes this output enters the directory
            # itself — exec_command does, handing the path to cd as a quoted
            # argument rather than as program text — so a path holding a space,
            # a "$", a quote or any other metacharacter is never parsed as
            # shell. Inlining it here is what no quoting can make safe: double
            # quotes leave "$", a backtick and a backslash live, and the value
            # reaches the eval in exec_command as program text either way.
            # The container branches below keep their cd because the directory
            # they name exists only inside the container or guest, which the
            # local process cannot enter.
            printf '%s\n' "${cmd}"
            ;;
        docker)
            _env_cancel_remote_command "docker" "${DOCKER_CONTAINER}" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        docker-compose)
            _compose_wrap_command "${cmd}"
            ;;
        vagrant)
            _env_cancel_remote_command "vagrant" "" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        ddev)
            # Every ddev call uses --raw with an explicit bash -c script so the
            # PID capture reaches the container and the original command is
            # parsed once inside the container. -d names the resolved workdir
            # for a scoped call, a worktree call and a configured ddev.workdir
            # alike; `ddev composer` (the old default-directory shortcut) takes
            # no -d and cannot carry the capture, so the composer binary is run
            # directly in the same directory instead.
            _env_cancel_remote_command "ddev" "" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        *)
            log "ERROR" "Unknown environment: ${LINT_ENV}"
            echo "${cmd}"
            ;;
    esac
}

# _enter_command_workdir <directory>
# Enter the directory a native command runs in, so that directory never has to
# appear inside the command string where a shell would parse it.
#
# A no-op under docker, docker-compose, vagrant and ddev: the directory those
# wrap into the command is inside the container or guest, the local process
# cannot enter it, and their wrappers place it in the container or guest command
# (a `cd`, or ddev's `-d`).
#
# The gate names those four rather than testing for "native", because a caller
# that sets LINT_ENV without going through detect_environment — which refuses
# any name outside native and the container environments — can hand it a name
# such as "podman" that falls through both wrappers to a command that runs
# locally, against the host path _set_workdir_from_config gave it. Testing for
# "native" would leave exactly that case with no directory entered, which is the
# one shape that would force a workdir back into a command string.
#
# Call it from inside the command substitution exec_command and
# exec_npm_command run their body in. A function body is not a subshell, so the
# change reaches the caller — and that caller is the substitution, which ends
# when the command does, so neither the server process nor a later call sees it.
# Globals:
#   LINT_ENV - read, to decide whether this environment runs commands locally
# Arguments:
#   $1 - the directory the command runs in
# Outputs:
#   Nothing on success; on stdout the sentence naming the directory it could not
#   enter, which the caller's substitution captures as the command's output
# Returns:
#   0 when the directory is current, or the environment runs the command
#   elsewhere; 1 when the directory is empty or could not be entered
_enter_command_workdir() {
    local workdir="$1"

    case "${LINT_ENV}" in
        docker|docker-compose|vagrant|ddev)
            return 0
            ;;
    esac

    # `cd ""` succeeds and stays put, so an empty value would silently run the
    # command wherever the server process happens to sit.
    if [[ -z "${workdir}" ]]; then
        printf '%s\n' "Refusing to run: the working directory is empty, so the command has no known directory to run in."
        return 1
    fi

    # cd's own diagnostic is replaced rather than passed through: it would land
    # on the server's stderr, separated from the text this call returns.
    if ! cd -- "${workdir}" >/dev/null 2>&1; then
        printf '%s\n' "Refusing to run: the working directory \"${workdir}\" could not be entered."
        return 1
    fi

    return 0
}

# Execute command in detected environment
# Usage: exec_command "composer phpstan"
# Returns: command output on stdout, exit code
# Note: eval is used here because wrapped commands may contain pipes, redirects,
# or other shell constructs, so the wrapped string must survive exactly one
# local shell parse. Not every value in it is config-sourced — shopware-env's
# lifecycle tools take the container or service name from a tool argument — so
# the container and service names, which land at the local level, are quoted by
# shell_quote_arg at construction. How many parses a value inside the command
# then survives differs per wrap_command branch, and shell_quote_arg escapes for
# exactly one:
#   docker, docker-compose, vagrant: the workdir and command sit inside the
#     single-quoted remote script, so the local eval passes them through
#     literally and the container or guest shell is the parse the double quotes
#     are written for. Only a single quote would terminate that string locally,
#     which is what assert_no_shell_hostile_chars refuses for tool-supplied
#     values.
#   ddev: the command sits inside the single-quoted `bash -c` script and the
#     workdir is a double-quoted `-d` argument to `ddev exec`; the local eval
#     passes both through, and the container shell is the parse the double
#     quotes are written for. The ddev branch also keeps the stricter
#     metacharacter refusal described at assert_no_shell_hostile_chars.
#   native: no remote shell — the local eval is the only parse, and the working
#     directory is not in the string at all, because _enter_command_workdir
#     entered it before the eval ran.
# A workdir taken from the config file is trusted at the same level as the
# config itself; the container branches are the only place a workdir still
# reaches a command string at all.
exec_command() {
    local cmd="$1"
    local wrapped_cmd

    wrapped_cmd=$(wrap_command "${cmd}") || {
        echo "${wrapped_cmd}"
        return 1
    }

    log "INFO" "Executing: ${wrapped_cmd}"

    local output
    local exit_code=0

    # The child must not inherit the server's stdin: it is the client's
    # JSON-RPC protocol pipe, and a stdin-reading tool child would block on
    # it forever instead of seeing EOF.
    #
    # The scoped suffix is composed here rather than read back from
    # wrap_command, which no longer emits it: it is the same value that
    # function computes for the container branches.
    output=$(_enter_command_workdir "${LINT_WORKDIR}${SCOPE_CWD:+/${SCOPE_CWD}}" && eval "${wrapped_cmd}" </dev/null 2>&1) || exit_code=$?
    output=$(printf '%s' "${output}" | _filter_env_noise)

    log "INFO" "Command exit code: ${exit_code}"

    echo "${output}"
    return "${exit_code}"
}

# =============================================================================
# JavaScript/Node.js Support Functions
# =============================================================================

# Quote one value so that a single shell parse yields the original literal.
# Single quotes are not usable here: the docker, docker-compose, vagrant and
# ddev wrappers embed the whole command inside a single-quoted script, so a
# single quote in generated output terminates that string. Double quotes survive
# every wrapper; backslash, double quote, dollar and backtick are escaped so the
# one parse cannot substitute or execute anything.
# Args: $1 = value
# Stdout: the quoted value
shell_quote_arg() {
    local value="${1:-}"

    value="${value//\\/\\\\}"
    value="${value//\"/\\\"}"
    value="${value//\$/\\\$}"
    value="${value//\`/\\\`}"

    printf '%s\n' "\"${value}\""
}

# Every character a shell acts on inside a command string: substitution,
# quoting, command separation and grouping. One source, read by the guard below
# and by the worktree module's root charset check, so the two cannot drift into
# different answers for the same value.
#
# A space is absent from the set: a tool value sits inside the wrapper's
# single-quoted script, while a worktree root reaching an unquoted container
# workdir is split by it — that caller tests whitespace separately for exactly
# that reason.
# Glob characters are absent deliberately: the container shell expands them,
# which changes which files a tool sees but cannot execute anything the caller
# wrote.
SHELL_HOSTILE_METACHARS='$`\";&|<>(){}'

# Reject values that cannot be embedded in a wrapped command at all.
# A single quote would terminate the single-quoted script the docker,
# docker-compose, vagrant and ddev wrappers embed the command in, and a line
# break would break the compound-command shape the path probes build. Both are
# legitimate to refuse in a file path or a pattern.
#
# Under ddev the guard also refuses every character the container shell would
# act on. The ddev wrapper carries the command in a single-quoted `bash -c`
# script inside the container, so a tool-supplied value reaches that shell as
# program text; keeping the stricter class means no value can become live shell
# syntax there, and it is what has always kept the ddev wrapper safe.
# Globals: LINT_ENV, read to decide whether the metacharacter class applies.
# Args: $1 = label naming what the values are, $2.. = values
# Stdout: a message naming the offending value
# Returns: 0 when every value is embeddable, 1 otherwise
assert_no_shell_hostile_chars() {
    if [[ $# -lt 2 ]]; then
        printf '%s\n' "assert_no_shell_hostile_chars: a label and at least one value are required"
        return 1
    fi

    local label="$1"
    shift

    local ddev_metachars="${SHELL_HOSTILE_METACHARS}"

    local value
    for value in "$@"; do
        case "${value}" in
            *"'"*)
                printf '%s\n' "Refusing to run: ${label} \"${value}\" contains a single quote, which cannot be quoted safely for the command wrappers."
                return 1
                ;;
            *$'\n'*|*$'\r'*)
                printf '%s\n' "Refusing to run: ${label} \"${value}\" contains a line break, which cannot be embedded in a single command."
                return 1
                ;;
        esac

        if [[ "${LINT_ENV:-}" == "ddev" && "${value}" == *["${ddev_metachars}"]* ]]; then
            printf '%s\n' "Refusing to run: ${label} \"${value}\" contains a shell metacharacter, which the ddev environment refuses in tool-supplied values. Remove it, or use the docker, docker-compose, vagrant or native environment."
            return 1
        fi
    done

    return 0
}

# Parse paths JSON array into a space-separated string of quoted paths.
# Distinguishes "paths" absent (or an empty array) from "paths" malformed: the
# schema does not enforce that "paths" is an array of non-empty strings, so a
# caller that sends a bare string, or an array holding an empty string or a
# non-string entry, would otherwise fall through to the empty-array default
# and run the tool's own baked target set instead of the narrow scope asked
# for — a wide run reported back as if it had honored the request.
# Args: $1 = JSON array string (e.g., '["path1", "path with spaces"]')
#       $2 = default value if array is empty
# Stdout: the quoted paths, the default when the array is empty/absent, or the
#         message naming why "paths" was refused
# Returns: 0 on success, 1 when "paths" is malformed or a path cannot be
#          embedded in a command
# Usage: paths=$(parse_paths_json "$paths_json" ".") || { printf '%s\n' "$paths"; return 1; }
parse_paths_json() {
    local paths_json="$1"
    local default="${2:-}"

    if [[ -z "${paths_json}" || "${paths_json}" == "[]" ]]; then
        printf '%s\n' "${default}"
        return 0
    fi

    if ! echo "${paths_json}" | jq -e 'type == "array"' >/dev/null 2>&1; then
        printf '%s\n' "Refusing to run: \"paths\" must be an array of strings, received: ${paths_json}"
        return 1
    fi

    if echo "${paths_json}" | jq -e 'any(.[]; type != "string" or . == "")' >/dev/null 2>&1; then
        printf '%s\n' "Refusing to run: \"paths\" must be an array of non-empty strings, received: ${paths_json}"
        return 1
    fi

    # A line break inside one element has to be refused here, before the decoded
    # array is read back line by line: after that split it is indistinguishable
    # from the separator between two elements, so one path arrives as two and
    # the per-value guard below inspects two line-break-free fragments and
    # passes both. A fabricated second element such as "." widens a narrow
    # request to the whole tree on the tools that write. assert_no_shell_hostile_chars
    # refuses a line break in a path anyway, so nothing embeddable is lost.
    if echo "${paths_json}" | jq -e 'any(.[]; (index("\n") != null) or (index("\r") != null))' >/dev/null 2>&1; then
        printf '%s\n' "Refusing to run: \"paths\" must not contain a line break, received: ${paths_json}"
        return 1
    fi

    local raw_output
    if ! raw_output=$(echo "${paths_json}" | jq -r '.[]' 2>&1); then
        printf '%s\n' "Refusing to run: could not read \"paths\": ${raw_output}"
        return 1
    fi

    local -a raw_paths=()
    local p
    while IFS= read -r p; do
        raw_paths+=("${p}")
    done <<< "${raw_output}"

    local guard
    if ! guard=$(assert_no_shell_hostile_chars "path" "${raw_paths[@]}"); then
        printf '%s\n' "${guard}"
        return 1
    fi

    local -a path_array=()
    for p in "${raw_paths[@]}"; do
        path_array+=("$(shell_quote_arg "${p}")")
    done

    printf '%s\n' "${path_array[*]}"
}

# Returns: full working directory path.
# Scoped call (SCOPE_CWD set): LINT_WORKDIR/SCOPE_CWD[/SCOPE_JS_SUBDIR]
#   JS_CONTEXT is ignored in this path by design — plugin layouts place
#   their JS configs directly in the plugin root, not under the top-level
#   src/Administration or src/Storefront subtree.
# Unscoped call: LINT_WORKDIR[/src/<context>/Resources/app/<context>]
get_js_workdir() {
    local base_workdir="${LINT_WORKDIR}"

    if [[ -n "${SCOPE_CWD:-}" ]]; then
        local path="${base_workdir}/${SCOPE_CWD}"
        [[ -n "${SCOPE_JS_SUBDIR:-}" ]] && path="${path}/${SCOPE_JS_SUBDIR}"
        echo "${path}"
        return
    fi

    local context_path=""
    case "${JS_CONTEXT:-}" in
        "admin")
            context_path="src/Administration/Resources/app/administration"
            ;;
        "storefront")
            context_path="src/Storefront/Resources/app/storefront"
            ;;
        *)
            echo "${base_workdir}"
            return
            ;;
    esac

    echo "${base_workdir}/${context_path}"
}

# Wrap npm command for execution in detected environment
# Args: $1 = command
wrap_npm_command() {
    local cmd="$1"
    local workdir
    workdir=$(get_js_workdir)

    case "${LINT_ENV}" in
        native)
            # No cd, for the reason wrap_command's native branch gives: the JS
            # working directory is handed to cd as a quoted argument by
            # exec_npm_command instead of being inlined here, where this branch
            # used to emit it entirely unquoted.
            printf '%s\n' "${cmd}"
            ;;
        docker)
            _env_cancel_remote_command "docker" "${DOCKER_CONTAINER}" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        docker-compose)
            _compose_wrap_npm_command "${cmd}"
            ;;
        vagrant)
            _env_cancel_remote_command "vagrant" "" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        ddev)
            # The JS working directory is a container path, so it is named to
            # ddev (-d is how ddev's exec takes one) for a launch-root call and
            # a worktree call alike. A host-side `cd` into it would enter a
            # directory that does not exist on the host.
            _env_cancel_remote_command "ddev" "" "${PWD:-}" "${workdir}" "${cmd}"
            ;;
        *)
            log "ERROR" "Unknown environment: ${LINT_ENV}"
            # Bare, matching wrap_command's own unknown-environment branch and
            # the native branch above. detect_environment refuses an unknown
            # name, so this branch is reachable only from a caller that sets
            # LINT_ENV itself, and the command it emits runs locally — which
            # makes the workdir exec_npm_command enters the right one. Emitting `cd "${workdir}"`
            # here instead would not be safe merely by being quoted: a "$" or a
            # backtick stays live inside double quotes, and the string reaches
            # an eval.
            printf '%s\n' "${cmd}"
            ;;
    esac
}

# Execute npm command in detected environment
# With $2 stderr goes to that file, so a caller that parses the output sees stdout alone.
# Args: $1 = command
#       $2 = optional file that receives the command's stderr
exec_npm_command() {
    local cmd="$1"
    local stderr_file="${2:-}"
    local wrapped_cmd
    wrapped_cmd=$(wrap_npm_command "${cmd}") || {
        echo "${wrapped_cmd}"
        return 1
    }

    log "INFO" "Executing JS command: ${wrapped_cmd}"

    local output
    local exit_code=0

    # The child must not inherit the server's stdin: it is the client's
    # JSON-RPC protocol pipe, and a stdin-reading tool child would block on
    # it forever instead of seeing EOF.
    #
    # get_js_workdir is re-read here rather than taken from wrap_npm_command,
    # which no longer emits it. Under a non-native environment the value it
    # returns is a container path and _enter_command_workdir discards it.
    #
    # Without a file, stderr joins stdout: /dev/stdout is the capture pipe here.
    output=$(_enter_command_workdir "$(get_js_workdir)" && eval "${wrapped_cmd}" </dev/null 2>"${stderr_file:-/dev/stdout}") || exit_code=$?
    output=$(printf '%s' "${output}" | _filter_env_noise)

    log "INFO" "Command exit code: ${exit_code}"

    echo "${output}"
    return "${exit_code}"
}

# Create a file in the per-call directory the MCP SDK exports as
# MCP_CALL_TMPDIR. The SDK removes that directory when the call ends — returned,
# failed, cancelled, or killed — so no caller removes the file itself. Outside a
# tool call the variable is unset and the caller is refused rather than handed a
# file that would outlive it.
# Args: $1 = file name prefix
# Globals: reads MCP_CALL_TMPDIR
# Stdout: the file's path, or the sentence naming the failure
# Returns: 0 on success, 1 when MCP_CALL_TMPDIR is unset or the file cannot be
#          created
call_temp_file() {
    local prefix="$1"

    if [[ -z "${MCP_CALL_TMPDIR:-}" ]]; then
        printf '%s\n' "Refusing to run: MCP_CALL_TMPDIR is not set, so there is no per-call directory for the ${prefix} file. The MCP server sets it only while it runs a tool call."
        return 1
    fi

    local path
    if ! path=$(mktemp "${MCP_CALL_TMPDIR}/${prefix}.XXXXXX" 2>&1); then
        printf '%s\n' "Refusing to run: the ${prefix} file could not be created in ${MCP_CALL_TMPDIR}: ${path}"
        return 1
    fi

    printf '%s\n' "${path}"
}

# Read one npm script body from the active JS working directory.
# `npm pkg get` prints `{}` for an undefined key and still exits 0, so its exit
# code is not a usable signal — the output is.
# Args: $1 = npm script name
# Globals: reads MCP_CALL_TMPDIR through call_temp_file
# Stdout: the script body, and nothing else
# Returns: 0 = body printed, 1 = script not defined, 2 = probe unusable — the
#          name is missing, the name cannot be embedded, the stderr file cannot
#          be created, or the probe failed
npm_script_body() {
    local script_name="${1:-}"

    if [[ -z "${script_name}" ]]; then
        log "ERROR" "npm_script_body: script name is required"
        return 2
    fi

    local guard
    if ! guard=$(assert_no_shell_hostile_chars "npm script name" "${script_name}"); then
        log "ERROR" "npm_script_body: ${guard}"
        return 2
    fi

    # stderr is kept apart: an npm or container-client warning would fail the shape check.
    local stderr_file
    if ! stderr_file=$(call_temp_file npm-pkg-get-stderr); then
        log "ERROR" "npm_script_body: ${stderr_file}"
        return 2
    fi

    local raw stderr_text
    local exit_code=0
    raw=$(exec_npm_command "npm pkg get $(shell_quote_arg "scripts.${script_name}")" "${stderr_file}") || exit_code=$?
    stderr_text=$(<"${stderr_file}")

    if [[ "${exit_code}" -ne 0 ]]; then
        log "ERROR" "npm_script_body: probe for \"${script_name}\" failed: ${raw}${raw:+${stderr_text:+ }}${stderr_text}"
        return 2
    fi

    raw="${raw#"${raw%%[![:space:]]*}"}"
    raw="${raw%"${raw##*[![:space:]]}"}"

    if [[ "${raw}" == "{}" ]]; then
        return 1
    fi

    if [[ "${raw}" != '"'*'"' ]]; then
        log "ERROR" "npm_script_body: unexpected npm pkg get output for \"${script_name}\": ${raw}${raw:+${stderr_text:+ }}${stderr_text}"
        return 2
    fi

    raw="${raw#\"}"
    raw="${raw%\"}"
    printf '%s\n' "${raw}"
}

# True when the command segment invokes a package-manager run-script.
# Args: $1 = trimmed command segment
_npm_script_is_run_invocation() {
    local segment="$1"

    case "${segment}" in
        "npm run "*|"yarn run "*|"pnpm run "*) return 0 ;;
        "yarn -"*) return 1 ;;
        "yarn "*) return 0 ;;
    esac

    return 1
}

# True when the command segment carries a standalone `--` token, which forwards
# appended arguments past the run-script's own CLI parser.
# Args: $1 = trimmed command segment
_npm_script_has_double_dash() {
    local padded=" $1 "
    [[ "${padded}" == *" -- "* ]]
}

# Decide whether `npm run <script> -- <args>` places the arguments correctly.
# npm appends them to the end of the whole script string, so a body that closes
# a subshell or group, or that chains further commands, receives them in the
# wrong place. An `&&` chain is safe only when its final command is the tool
# itself: a final segment that is another run-script invocation without a
# standalone `--` hands the appended arguments to npm's own CLI parser, which
# rejects the flag names and leaks their values through as bare positional
# arguments to the inner script — a silently wrong run.
#
# KNOWN GAP, deliberately not closed here: a final segment that is neither the
# tool nor a run-script is accepted. `eslint . && echo done` puts the appended
# flags and paths on `echo`, which ignores them and exits 0, while ESLint runs
# over its own unscoped targets. Nothing in a body's shape separates that from
# a legitimate `export VITE_MODE=production && ts-node -T build.ts`, which is
# the Administration's real `build` script, or from `npm run lint -- --fix`,
# its real `lint:fix`. Requiring the caller to name the expected binary was
# measured against those two and refuses both, so the gate would trade a silent
# wrong run for a loud refusal of scripts that work. Closing it needs a signal
# this function does not have.
# Args: $1 = script body
# Returns: 0 when appending is safe, 1 otherwise
npm_script_append_safe() {
    local body="${1:-}"

    body="${body%"${body##*[![:space:]]}"}"

    if [[ -z "${body}" ]]; then
        return 1
    fi

    local last="${body: -1}"
    if [[ "${last}" == ")" || "${last}" == "}" ]]; then
        return 1
    fi

    if [[ "${body}" == *";"* || "${body}" == *"|"* ]]; then
        return 1
    fi

    local final_segment="${body##*&&}"
    final_segment="${final_segment#"${final_segment%%[![:space:]]*}"}"
    final_segment="${final_segment%"${final_segment##*[![:space:]]}"}"

    if _npm_script_is_run_invocation "${final_segment}" && ! _npm_script_has_double_dash "${final_segment}"; then
        return 1
    fi

    return 0
}

# Resolve one npm script and decide whether arguments may be appended to it.
# Args: $1 = npm script name
# Stdout: the script body (rc 0), or a failure message (rc 1 and rc 2)
# Returns: 0 = safe to append, 1 = script not defined, 2 = defined but unsafe
npm_script_append_gate() {
    local script_name="${1:-}"

    local body
    local exit_code=0
    body=$(npm_script_body "${script_name}") || exit_code=$?

    if [[ "${exit_code}" -eq 1 ]]; then
        printf '%s\n' "npm script \"${script_name}\" is not defined in package.json."
        return 1
    fi

    if [[ "${exit_code}" -ne 0 ]]; then
        printf '%s\n' "Could not read npm script \"${script_name}\" from package.json; see the server log for the failed probe."
        return 2
    fi

    if ! npm_script_append_safe "${body}"; then
        printf '%s\n' "npm script \"${script_name}\" cannot take appended arguments: \"${body}\". npm appends \`--\` arguments to the end of the whole script body, so they would land outside the tool invocation. Path-scoped runs are unavailable until that script is split into a single appendable command."
        return 2
    fi

    printf '%s\n' "${body}"
    return 0
}

# Build the probe command both path assertions run.
# The probe is a plain compound command, so it is parsed exactly once wherever
# it lands: by the host shell on native, and by the container or guest shell
# under the wrappers that embed it in a single-quoted string. Nesting `sh -c`
# inside would make the number of parses differ per environment, and no fixed
# escaping depth is correct for all of them — a caller value would then reach a
# second parse and execute.
# ddev uses the same single-quoted bash -c wrapper as the other container
# environments, so the compound command reaches the container shell intact;
# assert_no_shell_hostile_chars still refuses the metacharacters of a tool value
# under ddev.
# Args: $1 = base directory
#       $2 = space-separated extensions without dots ("" = existence only)
#       $3.. = paths, relative to the base directory
# Stdout: the probe command
_paths_probe_command() {
    local base_dir="$1"
    local extensions="$2"
    shift 2

    local -a ext_list=()
    read -r -a ext_list <<< "${extensions}" || true

    local case_patterns=""
    local find_expr=""
    local ext
    for ext in "${ext_list[@]}"; do
        if [[ -n "${case_patterns}" ]]; then
            case_patterns="${case_patterns}|"
            find_expr="${find_expr} -o"
        fi
        case_patterns="${case_patterns}*.${ext}"
        find_expr="${find_expr} -type f -name $(shell_quote_arg "*.${ext}")"
    done

    local probe
    probe="cd $(shell_quote_arg "${base_dir}") && {"

    local p quoted
    for p in "$@"; do
        quoted=$(shell_quote_arg "${p}")
        if [[ ${#ext_list[@]} -eq 0 ]]; then
            probe="${probe} [ -e ${quoted} ] || printf \"MISSING:%s\\n\" ${quoted};"
            continue
        fi
        probe="${probe} if [ -f ${quoted} ]; then case ${quoted} in ${case_patterns}) ;; *) printf \"UNMATCHED:%s\\n\" ${quoted};; esac;"
        probe="${probe} elif [ -d ${quoted} ]; then [ -n \"\$(find -L ${quoted}${find_expr} 2>/dev/null | head -n 1)\" ] || printf \"UNMATCHED:%s\\n\" ${quoted};"
        probe="${probe} else printf \"MISSING:%s\\n\" ${quoted}; fi;"
    done

    probe="${probe} }"

    printf '%s\n' "${probe}"
}

# Run one path probe from <base_dir> inside the same environment the JS tools
# run in, and report every path it rejected.
# Args: $1 = base directory, $2 = extensions ("" = existence only), $3.. = paths
# Stdout: a message naming every rejected path
# Returns: 0 when every path passed, 1 otherwise
_assert_paths() {
    local base_dir="$1"
    local extensions="$2"
    shift 2

    if [[ -z "${base_dir}" ]]; then
        printf '%s\n' "assert_paths: base directory is required"
        return 1
    fi

    local guard
    if ! guard=$(assert_no_shell_hostile_chars "base directory" "${base_dir}"); then
        printf '%s\n' "${guard}"
        return 1
    fi
    if ! guard=$(assert_no_shell_hostile_chars "path" "$@"); then
        printf '%s\n' "${guard}"
        return 1
    fi

    local probe
    probe=$(_paths_probe_command "${base_dir}" "${extensions}" "$@")

    local output
    local exit_code=0
    output=$(exec_npm_command "${probe}") || exit_code=$?

    if [[ "${exit_code}" -ne 0 ]]; then
        printf '%s\n' "Could not verify paths under \"${base_dir}\": ${output}"
        return 1
    fi

    local -a missing=()
    local -a unmatched=()
    local line
    while IFS= read -r line; do
        case "${line}" in
            MISSING:*) missing+=("${line#MISSING:}") ;;
            UNMATCHED:*) unmatched+=("${line#UNMATCHED:}") ;;
        esac
    done <<< "${output}"

    local failed=0

    if [[ ${#missing[@]} -gt 0 ]]; then
        printf '%s\n' "Refusing to run: these paths do not exist under \"${base_dir}\": ${missing[*]}"
        failed=1
    fi

    if [[ ${#unmatched[@]} -gt 0 ]]; then
        printf '%s\n' "Refusing to run: these paths hold no file the tool reads under \"${base_dir}\": ${unmatched[*]}. Accepted extensions: ${extensions}."
        failed=1
    fi

    return "${failed}"
}

# Assert that every given path exists, from <base_dir> inside the same
# environment the JS tools run in. Storefront lint scripts carry
# --no-error-on-unmatched-pattern, so an unresolvable path lints nothing and
# still exits 0; this turns that into a hard failure.
# Args: $1 = base directory (relative to the JS working directory, or absolute)
#       $2.. = paths to check, relative to the base directory
# Stdout: a message naming every missing path when any is missing
# Returns: 0 when all exist, 1 otherwise
assert_paths_exist() {
    if [[ $# -lt 2 ]]; then
        printf '%s\n' "assert_paths_exist: a base directory and at least one path are required"
        return 1
    fi

    local base_dir="$1"
    shift

    _assert_paths "${base_dir}" "" "$@"
}

# Assert that every given path exists AND can match a file the tool reads:
# a regular file must carry one of the accepted extensions, and a directory
# must hold at least one file with one of them at any depth. Existence alone
# does not prove that — a directory of .scss files handed to ESLint lints
# nothing and still exits 0, which reports success for a run that covered
# nothing.
# Known residual: a lone non-snippet .json file passes the ESLint extension set,
# because the Storefront ESLint config genuinely lints snippet JSON and
# rejecting .json outright would refuse a legitimate target.
# Args: $1 = base directory (relative to the JS working directory, or absolute)
#       $2 = space-separated extensions without dots, e.g. "js ts vue"
#       $3.. = paths to check, relative to the base directory
# Stdout: a message naming every rejected path
# Returns: 0 when every path can match, 1 otherwise
assert_paths_lintable() {
    if [[ $# -lt 3 ]]; then
        printf '%s\n' "assert_paths_lintable: a base directory, an extension list and at least one path are required"
        return 1
    fi

    local base_dir="$1"
    local extensions="$2"
    shift 2

    if [[ -z "${extensions}" ]]; then
        printf '%s\n' "assert_paths_lintable: the extension list is required"
        return 1
    fi

    _assert_paths "${base_dir}" "${extensions}" "$@"
}
