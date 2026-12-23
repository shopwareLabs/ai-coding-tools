#!/usr/bin/env bash
# Storefront JavaScript Tooling MCP Server
# Provides ESLint, Stylelint, Jest, and Webpack build tools
# for Shopware 6 Storefront (vanilla JS/Webpack)
#
# Note: Prettier and TypeScript tools are NOT available for Storefront
# as the Shopware 6 Storefront package.json does not include these scripts.
#
# Tools:
#   - eslint_check: Run ESLint linting (dry-run)
#   - eslint_fix: Auto-fix ESLint violations
#   - stylelint_check: Run Stylelint on SCSS (dry-run)
#   - stylelint_fix: Auto-fix Stylelint violations
#   - jest_run: Run Jest tests (app/storefront package suite)
#   - vitest_run: Run Vitest tests (views/components component suite)
#   - ludtwig_check: Run ludtwig on Storefront Twig templates
#   - ludtwig_fix: Auto-fix ludtwig violations
#   - webpack_build: Build with Webpack
#   - set_project_root: Bind the project root of an unbound server, or set or
#     clear the sticky project root
#   - cwd: Report the project root, working directory and config in use
#
# Supports environments: native, docker, docker-compose, vagrant, ddev
#
# Configuration (in priority order):
#   1. MCP_JS_TOOLING_CONFIG environment variable (absolute path)
#   2. Config file discovery (merged if multiple exist):
#      - .mcp-js-tooling.json (project root, base)
#      - .claude/.mcp-js-tooling.json (higher priority, overrides)

set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true  # Bash 4.4+

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARED_DIR="$(cd "${SCRIPT_DIR}/../shared" && pwd)"

MCP_CONFIG_FILE="${SCRIPT_DIR}/config.json"
MCP_TOOLS_LIST_FILE="${SCRIPT_DIR}/tools.json"
MCP_LOG_FILE="${SCRIPT_DIR}/server.log"

# Project root detection
# When Claude Code starts the MCP server, PWD is typically the project root
# This can be overridden via PROJECT_ROOT environment variable
PROJECT_ROOT="${PROJECT_ROOT:-$(pwd)}"

# Set config prefix for JS tooling (shared by admin and storefront servers)
CONFIG_PREFIX="js-tooling"

# Set JS context for workdir determination (storefront uses Storefront path)
JS_CONTEXT="storefront"

export SCRIPT_DIR SHARED_DIR MCP_CONFIG_FILE MCP_TOOLS_LIST_FILE MCP_LOG_FILE PROJECT_ROOT CONFIG_PREFIX JS_CONTEXT

# Source core first (provides log function)
source "${SHARED_DIR}/mcpserver_core.sh"

# Source config module and load configuration
source "${SHARED_DIR}/config.sh"
# A launch in this plugin's own directory starts unbound and skips every
# project-dependent startup step below; set_project_root performs them later.
source "${SHARED_DIR}/launch.sh"
if launch_is_bound; then
    if ! load_config "${PROJECT_ROOT}"; then
        exit 1
    fi
fi

# Source remaining modules
source "${SHARED_DIR}/environment.sh"
# Cancel hooks must exist in this dispatch shell; register one per declared tool.
mcp_register_cancel_hooks "${MCP_TOOLS_LIST_FILE}"
source "${SHARED_DIR}/js_paths.sh"
source "${SHARED_DIR}/scope.sh"
if launch_is_bound; then
    if ! scope_validate; then
        exit 1
    fi
fi
source "${SHARED_DIR}/worktree.sh"
if ! worktree_state_init; then
    exit 1
fi
if launch_is_bound; then
    worktree_launch_common_init
fi

# One EXIT trap doing both jobs. A second `trap ... EXIT` would replace the one
# config.sh installs at source time, leaving the merged-config temp file behind.
trap 'worktree_state_cleanup; config_cleanup' EXIT

source "${SCRIPT_DIR}/lib/eslint.sh"
source "${SCRIPT_DIR}/lib/stylelint.sh"
source "${SCRIPT_DIR}/lib/jest.sh"
source "${SCRIPT_DIR}/lib/vitest.sh"
source "${SCRIPT_DIR}/lib/ludtwig.sh"
source "${SCRIPT_DIR}/lib/build.sh"
source "${SCRIPT_DIR}/lib/prepare.sh"

trap 'log "ERROR" "Unexpected error on line ${LINENO}"' ERR

if launch_is_bound; then
    detect_environment "${PROJECT_ROOT}"
    log_file=$(_get_config_value '.log_file' '') || exit 1
    _configure_extra_log_file "${log_file}"

    log "INFO" "======================================"
    log "INFO" "Storefront Tooling MCP Server starting"
    log "INFO" "Script dir: ${SCRIPT_DIR}"
    log "INFO" "Project root: ${PROJECT_ROOT}"
    log "INFO" "Config file: ${LINT_CONFIG_FILE}"
    log "INFO" "Environment: ${LINT_ENV}"
    log "INFO" "Working dir: ${LINT_WORKDIR}"
    log "INFO" "Extra log: ${MCP_EXTRA_LOG_FILE:-<none>}"
    log "INFO" "======================================"
fi

source "${SHARED_DIR}/server_run.sh"
