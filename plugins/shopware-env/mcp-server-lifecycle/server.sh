#!/usr/bin/env bash
# Shopware Lifecycle MCP Server
# Provides environment lifecycle tools via Model Context Protocol
#
# Tools:
#   - install_dependencies: Install composer and npm dependencies (opt-in update via flag)
#   - database_install: First-time database setup
#   - database_reset: Wipe and rebuild database
#   - testdb_prepare: Prepare test database
#   - frontend_build_admin: Full admin build chain
#   - frontend_build_storefront: Full storefront build chain
#   - plugin_create: Scaffold and activate new plugin
#   - plugin_setup: Register and activate existing plugin
#
# Supports environments: native, docker, docker-compose, vagrant, ddev
#
# Configuration: reads .mcp-php-tooling.json (shared with dev-tooling).
# Config file values override model-passed arguments.

set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED_DIR="$(cd "${SCRIPT_DIR}/../shared" && pwd)"

MCP_CONFIG_FILE="${SCRIPT_DIR}/config.json"
MCP_TOOLS_LIST_FILE="${SCRIPT_DIR}/tools.json"
MCP_LOG_FILE="${SCRIPT_DIR}/server.log"

PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"

# Reuse dev-tooling's config prefix so we read the same .mcp-php-tooling.json
CONFIG_PREFIX="php-tooling"

export SCRIPT_DIR SHARED_DIR MCP_CONFIG_FILE MCP_TOOLS_LIST_FILE MCP_LOG_FILE PROJECT_ROOT CONFIG_PREFIX

source "${SHARED_DIR}/mcpserver_core.sh"
source "${SHARED_DIR}/config.sh"

# A relative override names a file under the project root, which is not this
# process's directory when the host names the root in PROJECT_ROOT.
if [[ -n "${MCP_PHP_TOOLING_CONFIG:-}" && "${MCP_PHP_TOOLING_CONFIG}" != /* ]]; then
    MCP_PHP_TOOLING_CONFIG="${PROJECT_ROOT}/${MCP_PHP_TOOLING_CONFIG}"
fi

# Config is optional for this server — tools accept env args as fallback
LIFECYCLE_HAS_CONFIG="false"
if load_config "${PROJECT_ROOT}" 2>/dev/null; then
    LIFECYCLE_HAS_CONFIG="true"
elif [[ -n "${CONFIG_LOAD_ERROR}" ]]; then
    # Config files are present but unusable; starting without them would run
    # every tool on the environment from its arguments instead.
    printf 'ERROR: %s\n' "${CONFIG_LOAD_ERROR}" >&2
    exit 1
fi
export LIFECYCLE_HAS_CONFIG

source "${SHARED_DIR}/environment.sh"
# Cancel hooks must exist in this dispatch shell; register one per declared tool.
mcp_register_cancel_hooks "${MCP_TOOLS_LIST_FILE}"
source "${SCRIPT_DIR}/lib/resolve_env.sh"
source "${SCRIPT_DIR}/lib/dependencies.sh"
source "${SCRIPT_DIR}/lib/database.sh"
source "${SCRIPT_DIR}/lib/testdb.sh"
source "${SCRIPT_DIR}/lib/frontend.sh"
source "${SCRIPT_DIR}/lib/plugin.sh"

trap 'log "ERROR" "Unexpected error on line ${LINENO}"' ERR

if [[ "${LIFECYCLE_HAS_CONFIG}" == "true" ]]; then
    detect_environment "${PROJECT_ROOT}"
    log_file=$(_get_config_value '.log_file' '') || exit 1
    _configure_extra_log_file "${log_file}"
fi

log "INFO" "======================================"
log "INFO" "Shopware Lifecycle MCP Server starting"
log "INFO" "Script dir: ${SCRIPT_DIR}"
log "INFO" "Project root: ${PROJECT_ROOT}"
log "INFO" "Config available: ${LIFECYCLE_HAS_CONFIG}"
if [[ "${LIFECYCLE_HAS_CONFIG}" == "true" ]]; then
    log "INFO" "Config file: ${LINT_CONFIG_FILE}"
    log "INFO" "Environment: ${LINT_ENV}"
fi
log "INFO" "======================================"

run_mcp_server "$@"
