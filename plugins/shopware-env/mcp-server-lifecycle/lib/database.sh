#!/usr/bin/env bash
# database_install and database_reset tool implementations

set -euo pipefail
shopt -s inherit_errexit

# Drop and recreate the database with the basic setup applied.
# Globals:
#   Reads the environment mcp_before_tool_call resolves.
# Outputs:
#   The command's output on stdout
# Returns:
#   0 when the setup succeeded, 1 on a failed command
_run_database_setup() {
    local cmd="bin/console system:install --drop-database --basic-setup --force --no-assign-theme"
    log "INFO" "database setup: ${cmd}"
    exec_command "${cmd}"
}

# Set up the database for the first time.
# Arguments:
#   $1 - tool arguments as JSON; only the environment arguments
#        mcp_before_tool_call reads
# Outputs:
#   The command's output on stdout
# Returns:
#   0 when the setup succeeded, 1 otherwise
tool_database_install() {
    _run_database_setup
}

# Wipe an existing database and rebuild it to a clean state.
# Arguments:
#   $1 - tool arguments as JSON; only the environment arguments
#        mcp_before_tool_call reads
# Outputs:
#   The command's output on stdout
# Returns:
#   0 when the reset succeeded, 1 otherwise
tool_database_reset() {
    _run_database_setup
}
