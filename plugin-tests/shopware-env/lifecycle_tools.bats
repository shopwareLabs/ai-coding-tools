#!/usr/bin/env bats
# bats file_tags=shopware-env,lifecycle
bats_require_minimum_version 1.11.0

load 'test_helper/common_setup'

# ============================================================================
# install_dependencies
# ============================================================================

setup_deps_env() {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/dependencies.sh"
}

# Run tool_install_dependencies with JSON args and assert the emitted command
# contains the given substring.
# Args: $1=description (unused at runtime, documentation only), $2=json args,
#       $3=expected output substring
assert_install_deps_emits() {
    setup_deps_env
    run dispatch_tool_call tool_install_dependencies "$2"
    assert_success
    assert_output --partial "$3"
}

bats_test_function --description "install_dependencies: composer-only runs 'composer install' by default" \
    -- assert_install_deps_emits \
        "composer-install default" \
        '{"composer": true, "administration": false, "storefront": false}' \
        "composer install"

bats_test_function --description "install_dependencies: composer-only with update=true runs 'composer update'" \
    -- assert_install_deps_emits \
        "composer-update flag" \
        '{"composer": true, "administration": false, "storefront": false, "update": true}' \
        "composer update"

bats_test_function --description "install_dependencies: admin+storefront uses 'composer init:js' by default" \
    -- assert_install_deps_emits \
        "admin+storefront default" \
        '{"composer": false, "administration": true, "storefront": true}' \
        "composer init:js"

bats_test_function --description "install_dependencies: admin-only uses 'npm:admin -- clean-install' by default" \
    -- assert_install_deps_emits \
        "admin-only default" \
        '{"composer": false, "administration": true, "storefront": false}' \
        "composer npm:admin -- clean-install"

bats_test_function --description "install_dependencies: admin-only with update=true uses 'npm:admin -- install'" \
    -- assert_install_deps_emits \
        "admin-only update" \
        '{"composer": false, "administration": true, "storefront": false, "update": true}' \
        "composer npm:admin -- install"

bats_test_function --description "install_dependencies: storefront-only uses 'npm:storefront -- clean-install' by default" \
    -- assert_install_deps_emits \
        "storefront-only default" \
        '{"composer": false, "administration": false, "storefront": true}' \
        "composer npm:storefront -- clean-install"

bats_test_function --description "install_dependencies: storefront-only with update=true uses 'npm:storefront -- install'" \
    -- assert_install_deps_emits \
        "storefront-only update" \
        '{"composer": false, "administration": false, "storefront": true, "update": true}' \
        "composer npm:storefront -- install"

@test "install_dependencies: all flags false produces no output" {
    setup_deps_env
    run dispatch_tool_call tool_install_dependencies '{"composer": false, "administration": false, "storefront": false}'
    assert_success
    assert_output ""
}

@test "install_dependencies: a failed composer step stops the run before the npm steps" {
    setup_deps_env
    exec_command() {
        printf '%s\n' "$1"
        if [[ "$1" == "composer install --no-interaction" ]]; then
            return 1
        fi
        return 0
    }
    run dispatch_tool_call tool_install_dependencies '{"composer": true, "administration": true, "storefront": true}'
    assert_failure
    assert_output --partial "install_dependencies failed at step 'composer install --no-interaction' (exit 1)"
    refute_output --partial "composer init:js"
}

@test "install_dependencies: admin+storefront with update=true skips init:js and runs individual installs" {
    setup_deps_env
    run dispatch_tool_call tool_install_dependencies '{"composer": false, "administration": true, "storefront": true, "update": true}'
    assert_success
    refute_output --partial "composer init:js"
    assert_output --partial "composer npm:admin -- install"
    assert_output --partial "composer npm:storefront -- install"
    assert_output --partial "bin/install-extension-npm"
}

# ============================================================================
# database_install / database_reset
# ============================================================================

setup_db_env() {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/database.sh"
}

@test "database_install: runs system:install with correct flags" {
    setup_db_env
    run dispatch_tool_call tool_database_install '{}'
    assert_success
    assert_output --partial "bin/console system:install --drop-database --basic-setup --force --no-assign-theme"
}

@test "database_reset: runs same command as database_install" {
    setup_db_env
    run dispatch_tool_call tool_database_reset '{}'
    assert_success
    assert_output --partial "bin/console system:install --drop-database --basic-setup --force --no-assign-theme"
}

# ============================================================================
# testdb_prepare
# ============================================================================

setup_testdb_env() {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/testdb.sh"
}

@test "testdb_prepare: runs phpunit with FORCE_INSTALL and correct flags" {
    setup_testdb_env
    run dispatch_tool_call tool_testdb_prepare '{}'
    assert_success
    assert_output --partial "vendor/bin/phpunit --group=none --testsuite migration,unit,integration,devops"
}

# ============================================================================
# frontend_build_admin / frontend_build_storefront
# ============================================================================

setup_frontend_env() {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/frontend.sh"
}

@test "frontend_build_admin: runs full admin build chain" {
    setup_frontend_env
    run dispatch_tool_call tool_frontend_build_admin '{}'
    assert_success
    assert_output --partial "bin/console bundle:dump"
    assert_output --partial "bin/console feature:dump"
    assert_output --partial "bin/console framework:schema:dump"
    assert_output --partial "composer build:js:admin"
    assert_output --partial "bin/console assets:install"
}

@test "frontend_build_storefront: runs full storefront build chain" {
    setup_frontend_env
    run dispatch_tool_call tool_frontend_build_storefront '{}'
    assert_success
    assert_output --partial "bin/console bundle:dump"
    assert_output --partial "bin/console feature:dump"
    assert_output --partial "composer build:js:storefront"
    assert_output --partial "bin/console theme:compile"
    assert_output --partial "bin/console assets:install"
}

# ============================================================================
# plugin_create / plugin_setup
# ============================================================================

setup_plugin_env() {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/plugin.sh"
}

@test "plugin_create: runs create + refresh + install --activate" {
    setup_plugin_env
    run dispatch_tool_call tool_plugin_create '{"plugin_name": "SwagExample", "plugin_namespace": "SwagExample"}'
    assert_success
    assert_output --partial "bin/console plugin:create \"SwagExample\" \"SwagExample\""
    assert_output --partial "bin/console plugin:refresh"
    assert_output --partial "bin/console plugin:install \"SwagExample\" --activate"
}

@test "plugin_create: fails without plugin_name" {
    setup_plugin_env
    run dispatch_tool_call tool_plugin_create '{"plugin_namespace": "SwagExample"}'
    assert_failure
    assert_output "Error: 'plugin_name' parameter is required"
}

@test "plugin_create: refuses a plugin_namespace holding a single quote" {
    setup_plugin_env
    local args
    args=$'{"plugin_name": "SwagExample", "plugin_namespace": "Swag\'Example"}'
    run dispatch_tool_call tool_plugin_create "${args}"
    assert_failure
    assert_output --partial "Refusing to run: plugin_namespace"
    assert_output --partial "contains a single quote"
}

@test "plugin_create: a failed plugin:create step stops the run before refresh and install" {
    setup_plugin_env
    exec_command() {
        printf '%s\n' "$1"
        case "$1" in
            *"plugin:create"*) return 1 ;;
        esac
        return 0
    }
    run dispatch_tool_call tool_plugin_create '{"plugin_name": "SwagExample", "plugin_namespace": "SwagExample"}'
    assert_failure
    refute_output --partial "bin/console plugin:refresh"
    refute_output --partial "bin/console plugin:install"
}

@test "plugin_setup: runs refresh + install --activate" {
    setup_plugin_env
    run dispatch_tool_call tool_plugin_setup '{"plugin_name": "SwagCommercial"}'
    assert_success
    assert_output --partial "bin/console plugin:refresh"
    assert_output --partial "bin/console plugin:install \"SwagCommercial\" --activate"
}

@test "plugin_setup: fails without plugin_name" {
    setup_plugin_env
    run dispatch_tool_call tool_plugin_setup '{}'
    assert_failure
    assert_output "Error: 'plugin_name' parameter is required"
}

@test "plugin_setup: refuses a plugin_name that is not PascalCase" {
    setup_plugin_env
    run dispatch_tool_call tool_plugin_setup '{"plugin_name": "SwagExample; id"}'
    assert_failure
    assert_output "Error: plugin_name must be PascalCase (e.g., SwagExample)"
}

# ============================================================================
# before-tool hook, through the vendored SDK's dispatch
# ============================================================================

# Dispatch one tools/call through the vendored SDK's handle_tools_call against
# the lifecycle server's modules, sourced in the order server.sh sources them,
# with no configuration loaded. exec_command is stubbed to print the
# environment the tool runs in instead of running anything.
# Args: $1 = tool name, $2 = arguments JSON
# Outputs (through run): the response's result object as compact JSON
_dispatch_without_config() {
    local script="${BATS_TEST_TMPDIR}/dispatch.sh"
    cat > "${script}" <<'SCRIPT'
set -uo pipefail
plugin_dir="$1" tool="$2" args="$3" work_dir="$4"
set --
SCRIPT_DIR="${plugin_dir}/mcp-server-lifecycle"
SHARED_DIR="${plugin_dir}/shared"
MCP_CONFIG_FILE="${SCRIPT_DIR}/config.json"
MCP_TOOLS_LIST_FILE="${SCRIPT_DIR}/tools.json"
MCP_LOG_FILE="${work_dir}/server.log"
PROJECT_ROOT="${work_dir}"
CONFIG_PREFIX="php-tooling"
LIFECYCLE_HAS_CONFIG="false"
export SCRIPT_DIR SHARED_DIR MCP_CONFIG_FILE MCP_TOOLS_LIST_FILE MCP_LOG_FILE PROJECT_ROOT CONFIG_PREFIX LIFECYCLE_HAS_CONFIG
source "${SHARED_DIR}/mcpserver_core.sh"
source "${SHARED_DIR}/config.sh"
source "${SHARED_DIR}/environment.sh"
for lib in "${SCRIPT_DIR}"/lib/*.sh; do
    source "${lib}"
done
exec_command() { printf 'ran in %s: %s\n' "${LINT_ENV}" "$1"; }
params=$(jq -nc --arg name "${tool}" --argjson arguments "${args}" '{name: $name, arguments: $arguments}')
response=$(handle_tools_call 1 "${params}")
jq -c '.result' <<< "${response}"
SCRIPT
    run bash "${script}" "${PLUGIN_DIR}" "$1" "$2" "${BATS_TEST_TMPDIR}"
}

@test "before-tool hook: an unresolvable environment refuses the call before the tool runs" {
    _dispatch_without_config "database_install" '{}'
    assert_success
    assert_output '{"content":[{"type":"text","text":"Error executing database_install: Error: no .mcp-php-tooling.json config found and no '"'"'environment'"'"' argument passed. Provide an environment argument (native, docker, docker-compose, vagrant, ddev) or install the dev-tooling plugin and run its setting-up skill."}],"isError":true}'
}

@test "before-tool hook: the environment it resolves from the arguments reaches the tool" {
    _dispatch_without_config "testdb_prepare" '{"environment": "native"}'
    assert_success
    assert_output '{"content":[{"type":"text","text":"ran in native: FORCE_INSTALL=true vendor/bin/phpunit --group=none --testsuite migration,unit,integration,devops"}],"isError":false}'
}

# ============================================================================
# resolve_lifecycle_env
# ============================================================================

@test "resolve_lifecycle_env: refuses a docker_service holding a single quote" {
    setup_lifecycle_mcp_env "${PLUGIN_DIR}/mcp-server-lifecycle/lib/dependencies.sh"
    LIFECYCLE_HAS_CONFIG="false"
    local args
    args=$'{"environment": "docker", "docker_service": "web\'; id"}'
    run resolve_lifecycle_env "${args}"
    assert_failure
    assert_output --partial "Refusing to run: docker_service"
    assert_output --partial "contains a single quote"
}
