#!/usr/bin/env bash
# Relative paths between two absolute ones, without an external tool.
# BSD realpath has no --relative-to, so no command computes this portably.
#
# Sourced by worktree.sh and by hooks/scripts/worktree-directives.sh, which both
# name the command that relinks a worktree to a relative gitdir pointer.
#
# Public:
#   relative_path_between <from> <to> - the path <to> relative to the directory <from>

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

    printf '%s\n' "${result[*]}"
}
