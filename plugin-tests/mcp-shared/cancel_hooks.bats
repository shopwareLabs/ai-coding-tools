#!/usr/bin/env bats
# bats file_tags=mcp-core,environment
# Tests the shared cancellation support: the per-call cancel record written by
# the container/VM wrappers, the remote PID capture in the wrapped command, the
# kill script, the tool_<name>_cancel hook lookup, and hook registration from a
# tools.json list. Sources the template source of truth, so one suite covers all
# consuming plugins.
bats_require_minimum_version 1.11.0

load "${BATS_TEST_DIRNAME}/../test_helper/common_setup"

TEMPLATE_DIR="${REPO_ROOT}/templates/mcp-shared"

setup() {
    log() { :; }
    PROJECT_ROOT="${BATS_TEST_TMPDIR}"
    export MCP_CALL_TMPDIR="${BATS_TEST_TMPDIR}/mcp-call.test/tmp"
    mkdir -p "${MCP_CALL_TMPDIR}"
    LINT_ENV=""
    LINT_WORKDIR="/var/www/html"
    container_cli_refuse_real
    source "${TEMPLATE_DIR}/environment.sh"
    source "${TEMPLATE_DIR}/docker-compose.sh"
}

teardown() {
    unset LINT_ENV LINT_WORKDIR DOCKER_CONTAINER SCOPE_CWD LINT_CONFIG_FILE
    unset PROJECT_ROOT WORKTREE_EFFECTIVE_ROOT COMPOSE_SERVICE
    unset COMPOSE_WORKDIR_OVERRIDE COMPOSE_FILE_OVERRIDE MCP_CALL_TMPDIR
}

# Read the four NUL-separated fields of the current cancel record into RECORD_FIELDS.
_read_cancel_record() {
    RECORD_FIELDS=()
    mapfile -d '' -t RECORD_FIELDS < "${MCP_CALL_TMPDIR}/cancel-target"
}

# --- The record and the wrapped command ---

@test "wrap_command docker: records the cancel target and emits the PID capture" {
    cd "${BATS_TEST_TMPDIR}"
    LINT_ENV="docker"
    DOCKER_CONTAINER="shopware_app"
    LINT_WORKDIR="/var/www/html"

    run wrap_command "vendor/bin/phpunit"
    assert_success
    assert_output "docker exec -i \"shopware_app\" bash -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid; trap \"rm -f /tmp/mcp-cancel-mcp-call.test.pid\" EXIT; cd /var/www/html && vendor/bin/phpunit'"

    _read_cancel_record
    assert_equal "${#RECORD_FIELDS[@]}" 4
    assert_equal "${RECORD_FIELDS[0]}" "docker"
    assert_equal "${RECORD_FIELDS[1]}" "shopware_app"
    assert_equal "${RECORD_FIELDS[2]}" "${BATS_TEST_TMPDIR}"
    assert_equal "${RECORD_FIELDS[3]}" "/tmp/mcp-cancel-mcp-call.test.pid"
}

@test "wrap_npm_command docker: records the cancel target and emits the PID capture" {
    cd "${BATS_TEST_TMPDIR}"
    LINT_ENV="docker"
    DOCKER_CONTAINER="shopware_app"
    LINT_WORKDIR="/var/www/html"
    JS_CONTEXT="admin"

    run wrap_npm_command "npm run lint"
    assert_success
    assert_output "docker exec -i \"shopware_app\" bash -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid; trap \"rm -f /tmp/mcp-cancel-mcp-call.test.pid\" EXIT; cd /var/www/html/src/Administration/Resources/app/administration && npm run lint'"

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[0]}" "docker"
    assert_equal "${RECORD_FIELDS[1]}" "shopware_app"
    assert_equal "${RECORD_FIELDS[3]}" "/tmp/mcp-cancel-mcp-call.test.pid"
}

@test "_compose_wrap_command: records the resolved container as the cancel target" {
    cd "${BATS_TEST_TMPDIR}"
    _compose_check_prerequisites() { return 0; }
    _compose_resolve_container() { echo "shopware-web-1"; }
    _compose_resolve_workdir() { echo "/var/www/html"; }

    run _compose_wrap_command "vendor/bin/phpstan analyse"
    assert_success
    assert_output "docker exec -i \"shopware-web-1\" bash -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid; trap \"rm -f /tmp/mcp-cancel-mcp-call.test.pid\" EXIT; cd /var/www/html && vendor/bin/phpstan analyse'"

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[0]}" "docker-compose"
    assert_equal "${RECORD_FIELDS[1]}" "shopware-web-1"
    assert_equal "${RECORD_FIELDS[3]}" "/tmp/mcp-cancel-mcp-call.test.pid"
}

@test "_compose_wrap_npm_command: records the resolved container as the cancel target" {
    cd "${BATS_TEST_TMPDIR}"
    _compose_check_prerequisites() { return 0; }
    _compose_resolve_container() { echo "shopware-web-1"; }
    _compose_resolve_workdir() { echo "/var/www/html"; }
    JS_CONTEXT="admin"

    run _compose_wrap_npm_command "npm run lint"
    assert_success
    assert_output --partial "docker exec -i \"shopware-web-1\" bash -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid"
    assert_output --partial "cd /var/www/html/src/Administration/Resources/app/administration && npm run lint'"

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[0]}" "docker-compose"
    assert_equal "${RECORD_FIELDS[1]}" "shopware-web-1"
}

@test "wrap_command vagrant: records the host cwd and emits the PID capture" {
    cd "${BATS_TEST_TMPDIR}"
    LINT_ENV="vagrant"
    LINT_WORKDIR="/vagrant"

    run wrap_command "vendor/bin/phpunit"
    assert_success
    assert_output "vagrant ssh -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid; trap \"rm -f /tmp/mcp-cancel-mcp-call.test.pid\" EXIT; cd /vagrant && vendor/bin/phpunit'"

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[0]}" "vagrant"
    assert_equal "${RECORD_FIELDS[1]}" ""
    assert_equal "${RECORD_FIELDS[2]}" "${BATS_TEST_TMPDIR}"
    assert_equal "${RECORD_FIELDS[3]}" "/tmp/mcp-cancel-mcp-call.test.pid"
}

@test "wrap_command ddev: runs raw bash -c and records the host cwd" {
    cd "${BATS_TEST_TMPDIR}"
    LINT_ENV="ddev"
    LINT_WORKDIR="/var/www/html"

    run wrap_command "composer install"
    assert_success
    assert_output "ddev exec --raw -d \"/var/www/html\" -- bash -c 'echo \$\$ > /tmp/mcp-cancel-mcp-call.test.pid; trap \"rm -f /tmp/mcp-cancel-mcp-call.test.pid\" EXIT; composer install'"

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[0]}" "ddev"
    assert_equal "${RECORD_FIELDS[1]}" ""
    assert_equal "${RECORD_FIELDS[2]}" "${BATS_TEST_TMPDIR}"
    assert_equal "${RECORD_FIELDS[3]}" "/tmp/mcp-cancel-mcp-call.test.pid"
}

@test "wrap_command: a second wrapped command replaces the cancel record" {
    LINT_ENV="docker"
    LINT_WORKDIR="/var/www/html"

    DOCKER_CONTAINER="first"
    run wrap_command "vendor/bin/phpunit"
    assert_success
    DOCKER_CONTAINER="second"
    run wrap_command "vendor/bin/phpstan analyse"
    assert_success

    _read_cancel_record
    assert_equal "${RECORD_FIELDS[1]}" "second"
    local count
    count=$(find "${MCP_CALL_TMPDIR}" -maxdepth 1 -name 'cancel-target*' | wc -l | tr -d ' ')
    assert_equal "${count}" "1"
}

@test "wrap_command: refuses when the cancel record cannot be created" {
    cd "${BATS_TEST_TMPDIR}"
    LINT_ENV="docker"
    DOCKER_CONTAINER="shopware_app"
    LINT_WORKDIR="/var/www/html"
    MCP_CALL_TMPDIR="${BATS_TEST_TMPDIR}/missing/tmp"

    run wrap_command "vendor/bin/phpunit"
    assert_failure 1
    assert_output --partial "cancel-target file could not be created"
}

@test "wrap_command: without MCP_CALL_TMPDIR writes no record and uses the manual token" {
    cd "${BATS_TEST_TMPDIR}"
    unset MCP_CALL_TMPDIR
    LINT_ENV="docker"
    DOCKER_CONTAINER="shopware_app"
    LINT_WORKDIR="/var/www/html"

    run wrap_command "vendor/bin/phpunit"
    assert_success
    assert_output "docker exec -i \"shopware_app\" bash -c 'echo \$\$ > /tmp/mcp-cancel-manual.pid; trap \"rm -f /tmp/mcp-cancel-manual.pid\" EXIT; cd /var/www/html && vendor/bin/phpunit'"
}

# --- Hook registration ---

@test "mcp_register_cancel_hooks: defines a cancel hook for every declared tool in all four servers" {
    mcp_register_cancel_hooks \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-php/tools.json" \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-js-admin/tools.json" \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-js-storefront/tools.json" \
        "${REPO_ROOT}/plugins/shopware-env/mcp-server-lifecycle/tools.json"

    local tools_file tool_name
    for tools_file in \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-php/tools.json" \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-js-admin/tools.json" \
        "${REPO_ROOT}/plugins/dev-tooling/mcp-server-js-storefront/tools.json" \
        "${REPO_ROOT}/plugins/shopware-env/mcp-server-lifecycle/tools.json"; do
        while IFS= read -r tool_name; do
            declare -F "tool_${tool_name}_cancel" >/dev/null || {
                printf 'missing hook for %s\n' "${tool_name}"
                return 1
            }
        done < <(jq -r '.tools[].name' "${tools_file}")
    done
}

@test "mcp_register_cancel_hooks: each hook forwards its single arguments argument" {
    mcp_register_cancel_hooks "${REPO_ROOT}/plugins/dev-tooling/mcp-server-php/tools.json"
    _env_cancel_tool_call() { printf '%s\n' "$1"; }

    run tool_console_run_cancel '{"command":"cache:clear"}'
    assert_success
    assert_output '{"command":"cache:clear"}'
}

@test "mcp_register_cancel_hooks: refuses a missing tools list" {
    log() { printf '%s\n' "$2" >&2; }
    run mcp_register_cancel_hooks "${BATS_TEST_TMPDIR}/absent-tools.json"
    assert_failure 1
    assert_output --partial "does not exist"
}

# --- The cancel helper ---

@test "_env_cancel_kill_script: TERM then KILL the process group and removes the PID file" {
    run _env_cancel_kill_script "/tmp/mcp-cancel-test.pid"
    assert_success
    assert_output --partial 'pidfile="/tmp/mcp-cancel-test.pid"'
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'kill -TERM -- "-$pid"'
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'kill -KILL -- "-$pid"'
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'rm -f -- "$pidfile"'
    refute_output --partial "'"
}

@test "_env_cancel_tool_call: docker signals the recorded container" {
    _env_cancel_record "docker" "shopware_app" "${BATS_TEST_TMPDIR}" "/tmp/mcp-cancel-test.pid"
    docker() { printf '%s\n' "$*" > "${BATS_TEST_TMPDIR}/docker-call"; }

    _env_cancel_tool_call '{}'

    run cat "${BATS_TEST_TMPDIR}/docker-call"
    assert_success
    assert_output --partial "exec shopware_app bash -c"
    assert_output --partial 'pidfile="/tmp/mcp-cancel-test.pid"'
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'kill -TERM -- "-$pid"'
}

@test "_env_cancel_tool_call: docker-compose signals the resolved container" {
    _env_cancel_record "docker-compose" "shopware-web-1" "${BATS_TEST_TMPDIR}" "/tmp/mcp-cancel-test.pid"
    docker() { printf '%s\n' "$*" > "${BATS_TEST_TMPDIR}/docker-call"; }

    _env_cancel_tool_call '{}'

    run cat "${BATS_TEST_TMPDIR}/docker-call"
    assert_success
    assert_output --partial "exec shopware-web-1 bash -c"
}

@test "_env_cancel_tool_call: ddev runs the raw kill command from the recorded cwd" {
    _env_cancel_record "ddev" "" "${BATS_TEST_TMPDIR}" "/tmp/mcp-cancel-test.pid"
    ddev() { printf 'cwd=%s args=%s\n' "${PWD}" "$*" > "${BATS_TEST_TMPDIR}/ddev-call"; }

    _env_cancel_tool_call '{}'

    run cat "${BATS_TEST_TMPDIR}/ddev-call"
    assert_success
    assert_output --partial "cwd=${BATS_TEST_TMPDIR} args=exec --raw -- bash -c"
    assert_output --partial 'pidfile="/tmp/mcp-cancel-test.pid"'
}

@test "_env_cancel_tool_call: vagrant runs the kill command from the recorded cwd" {
    _env_cancel_record "vagrant" "" "${BATS_TEST_TMPDIR}" "/tmp/mcp-cancel-test.pid"
    vagrant() { printf 'cwd=%s args=%s\n' "${PWD}" "$*" > "${BATS_TEST_TMPDIR}/vagrant-call"; }

    _env_cancel_tool_call '{}'

    run cat "${BATS_TEST_TMPDIR}/vagrant-call"
    assert_success
    assert_output --partial "cwd=${BATS_TEST_TMPDIR} args=ssh -c"
    assert_output --partial 'pidfile="/tmp/mcp-cancel-test.pid"'
}

@test "_env_cancel_tool_call: no record means nothing is signalled" {
    docker() { printf 'called\n' > "${BATS_TEST_TMPDIR}/docker-call"; }
    ddev() { printf 'called\n' > "${BATS_TEST_TMPDIR}/ddev-call"; }
    vagrant() { printf 'called\n' > "${BATS_TEST_TMPDIR}/vagrant-call"; }

    run _env_cancel_tool_call '{}'
    assert_success

    refute [ -e "${BATS_TEST_TMPDIR}/docker-call" ]
    refute [ -e "${BATS_TEST_TMPDIR}/ddev-call" ]
    refute [ -e "${BATS_TEST_TMPDIR}/vagrant-call" ]
}

@test "_env_cancel_tool_call: without MCP_CALL_TMPDIR returns silently" {
    unset MCP_CALL_TMPDIR
    docker() { printf 'called\n' > "${BATS_TEST_TMPDIR}/docker-call"; }

    run _env_cancel_tool_call '{}'
    assert_success
    refute [ -e "${BATS_TEST_TMPDIR}/docker-call" ]
}

@test "_env_cancel_tool_call: a malformed record is ignored" {
    printf '%s\0' "docker" > "${MCP_CALL_TMPDIR}/cancel-target"
    docker() { printf 'called\n' > "${BATS_TEST_TMPDIR}/docker-call"; }

    run _env_cancel_tool_call '{}'
    assert_success
    refute [ -e "${BATS_TEST_TMPDIR}/docker-call" ]
}
