#!/usr/bin/env bash
# testdb_prepare tool implementation

set -euo pipefail
shopt -s inherit_errexit

# Prepare the test database by forcing a reinstall through a full PHPUnit run.
# Globals:
#   Reads the environment mcp_before_tool_call resolves.
# Arguments:
#   $1 - tool arguments as JSON; only the environment arguments
#        mcp_before_tool_call reads
# Outputs:
#   The command's output on stdout
# Returns:
#   0 when the run succeeded, 1 on a failed command
tool_testdb_prepare() {
    local cmd="FORCE_INSTALL=true vendor/bin/phpunit --group=none --testsuite migration,unit,integration,devops"
    log "INFO" "testdb_prepare: ${cmd}"
    exec_command "${cmd}"
}
