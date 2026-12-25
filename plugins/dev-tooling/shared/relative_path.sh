#!/usr/bin/env bash
# Relative paths between two absolute ones, without an external tool.
# BSD realpath has no --relative-to, so no command computes this portably.
#
# Sourced by worktree.sh and by hooks/scripts/worktree-directives.sh, which both
# name the command that relinks a worktree to a relative gitdir pointer.
#
# Requires: shell_quote_arg() (from environment.sh) for worktree_relink_command.
#
# Public:
#   relative_path_between <from> <to>              - the path <to> relative to the directory <from>
#   worktree_relink_command <worktree> <gitdir>    - the quoted command that relinks <worktree> to <gitdir>

# The path $2 relative to the directory $1. Both must be absolute and
# canonical; the result is only as canonical as they are.
# Pure: both values are arguments.
# Args: $1 = the directory the result is relative to, $2 = the target path
# Stdout: the relative path
# Returns: 0 always
relative_path_between() {
    local from="${1%/}" to="$2"
    local -a from_parts=() to_parts=()
    local IFS='/'
    read -r -a from_parts <<< "${from}"
    read -r -a to_parts <<< "${to}"

    local i=0
    while [[ "${i}" -lt "${#from_parts[@]}" && "${i}" -lt "${#to_parts[@]}" \
             && "${from_parts[${i}]}" == "${to_parts[${i}]}" ]]; do
        i=$((i + 1))
    done

    local -a result=()
    local j
    for (( j = i; j < ${#from_parts[@]}; j++ )); do
        result+=("..")
    done
    for (( j = i; j < ${#to_parts[@]}; j++ )); do
        result+=("${to_parts[${j}]}")
    done

    # `-` default: bash 3.2 (macOS /bin/bash) treats an empty array as unset
    # under set -u, which equal paths produce.
    printf '%s\n' "${result[*]-}"
}

# The command that rewrites a worktree's ".git" file to a relative gitdir
# pointer. It writes the ".git" file only, never the back-pointer, because git
# sets extensions.relativeWorktrees as soon as it writes a relative
# back-pointer. Both values are quoted with shell_quote_arg, so a path carrying
# a substitution cannot run on paste.
# Args: $1 = the worktree directory, $2 = its per-worktree git directory
# Stdout: the command
# Returns: 0 on success, 1 when either directory does not exist
worktree_relink_command() {
    local worktree="$1" gitdir="$2"
    local canonical_worktree canonical_gitdir relative
    canonical_worktree=$(cd "${worktree}" >/dev/null 2>&1 && pwd -P) || return 1
    canonical_gitdir=$(cd "${gitdir}" >/dev/null 2>&1 && pwd -P) || return 1
    relative=$(relative_path_between "${canonical_worktree}" "${canonical_gitdir}")

    local format="'gitdir: %s\\n'"
    printf 'printf %s %s > %s\n' "${format}" "$(shell_quote_arg "${relative}")" "$(shell_quote_arg "${worktree}/.git")"
}
