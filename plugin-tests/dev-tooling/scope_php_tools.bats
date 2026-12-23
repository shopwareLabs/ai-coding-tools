#!/usr/bin/env bats
# bats file_tags=dev-tooling,scope,php
bats_require_minimum_version 1.11.0

load 'test_helper/common_setup'

PLUGIN_DIR="${REPO_ROOT}/plugins/dev-tooling"

setup() {
    LINT_CONFIG_FILE="${BATS_TEST_TMPDIR}/.mcp-php-tooling.json"
    cat > "${LINT_CONFIG_FILE}" <<'JSON'
{
  "environment":"native",
  "scopes":{
    "plugin-x":{
      "cwd":"custom/plugins/X",
      "phpstan":{"config":"phpstan.neon","bootstrap":["php tests/phpstan/bootstrap.php"]},
      "rector":{"config":"rector.php","bootstrap":["php tests/phpstan/bootstrap.php"]},
      "phpunit":{"config":"phpunit.xml.dist"},
      "style":{"tool":"php-cs-fixer","config":".php-cs-fixer.dist.php"}
    }
  }
}
JSON
    log() { :; }
    CALLS_FILE="${BATS_TEST_TMPDIR}/calls.log"
    # The per-call directory the SDK gives every tool call; console_run's
    # output_file route keeps the command's stderr there.
    export MCP_CALL_TMPDIR="${BATS_TEST_TMPDIR}/call-tmp"
    mkdir -p "${MCP_CALL_TMPDIR}"
    source "${PLUGIN_DIR}/shared/environment.sh"
    source "${PLUGIN_DIR}/shared/scope.sh"
    # Set AFTER sourcing environment.sh: its module-level initializers ("")
    # clobber these otherwise.
    LINT_ENV="native"
    LINT_WORKDIR="${BATS_TEST_TMPDIR}"
    PROJECT_ROOT="${BATS_TEST_TMPDIR}"
    export PROJECT_ROOT
    # shellcheck source=/dev/null
    source "${PLUGIN_DIR}/shared/worktree.sh"
    worktree_state_init
    # Capture each exec_command invocation for inspection.
    # Defined after environment.sh to override its real implementation.
    exec_command() { echo "[scope=${SCOPE_CWD:-<unscoped>}] $1" >> "${CALLS_FILE}"; echo "$1"; }
    source "${PLUGIN_DIR}/mcp-server-php/lib/phpstan.sh"
    source "${PLUGIN_DIR}/mcp-server-php/lib/rector.sh"
    source "${PLUGIN_DIR}/mcp-server-php/lib/ecs.sh"
    source "${PLUGIN_DIR}/mcp-server-php/lib/phpunit.sh"
    source "${PLUGIN_DIR}/mcp-server-php/lib/console.sh"
    source "${PLUGIN_DIR}/mcp-server-php/lib/phpunit_coverage.sh"
}

teardown() {
    worktree_state_cleanup
    unset LINT_ENV LINT_WORKDIR LINT_CONFIG_FILE SCOPE_NAME SCOPE_CWD CALLS_FILE \
        PROJECT_ROOT DEV_TOOLING_STATE_FILE
}

_declare_string_bootstrap() {
    jq '.scopes["plugin-x"].phpstan.bootstrap = "composer install" | .scopes["plugin-x"].rector.bootstrap = "composer install"' \
        "${LINT_CONFIG_FILE}" > "${LINT_CONFIG_FILE}.new"
    mv "${LINT_CONFIG_FILE}.new" "${LINT_CONFIG_FILE}"
}

# The capturing exec_command stub creates CALLS_FILE on its first call, so the
# file's absence means no command ran at all, bootstrap included.
assert_calls_file_absent() {
    if [[ -e "${CALLS_FILE}" ]]; then
        echo "a command ran:" >&2
        cat "${CALLS_FILE}" >&2
        return 1
    fi
}

php_tool_refuses_string_section() {
    local function_name="$1" section="$2"
    jq --arg section "${section}" '.scopes["plugin-x"][$section] = "invalid"' "${LINT_CONFIG_FILE}" > "${LINT_CONFIG_FILE}.new"
    mv "${LINT_CONFIG_FILE}.new" "${LINT_CONFIG_FILE}"
    run "${function_name}" '{"scope":"plugin-x"}'
    assert_failure
    assert_output --partial 'Config error: jq could not evaluate'
    assert_output --partial 'Cannot index string'
    assert_calls_file_absent
}

bats_test_function --description "phpstan: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_phpstan_analyze phpstan
bats_test_function --description "rector_check: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_rector_check rector
bats_test_function --description "rector_fix: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_rector_fix rector
bats_test_function --description "ecs_check: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_ecs_check style
bats_test_function --description "ecs_fix: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_ecs_fix style
bats_test_function --description "phpunit: a string scope tool section refuses without executing" -- php_tool_refuses_string_section tool_phpunit_run phpunit

@test "style: an unknown backend refuses before running a command" {
    jq '.scopes["plugin-x"].style.tool = "other"' "${LINT_CONFIG_FILE}" > "${LINT_CONFIG_FILE}.new"
    mv "${LINT_CONFIG_FILE}.new" "${LINT_CONFIG_FILE}"
    run tool_ecs_check '{"scope":"plugin-x"}'
    assert_failure
    assert_output --partial "style.tool 'other' must be ecs or php-cs-fixer"
    assert_calls_file_absent
}

@test "phpstan scoped: runs bootstrap before phpstan" {
    run tool_phpstan_analyze '{"scope":"plugin-x"}'
    assert_success
    run cat "${CALLS_FILE}"
    assert_line --index 0 "[scope=custom/plugins/X] php tests/phpstan/bootstrap.php"
    assert_line --index 1 --partial "[scope=custom/plugins/X] composer phpstan"
}

@test "phpstan scoped: applies scope config when no explicit config" {
    run tool_phpstan_analyze '{"scope":"plugin-x"}'
    assert_success
    assert_output --partial '--configuration="phpstan.neon"'
}

@test "phpstan scoped: explicit config arg overrides scope config" {
    run tool_phpstan_analyze '{"scope":"plugin-x","config":"phpstan.custom.neon"}'
    assert_success
    assert_output --partial '--configuration="phpstan.custom.neon"'
}

@test "phpstan scoped: hard error on undeclared scope" {
    run tool_phpstan_analyze '{"scope":"ghost"}'
    assert_failure
    assert_output --partial 'Scope "ghost" is not declared'
}

@test "phpstan unscoped: backward compat, no bootstrap runs" {
    run tool_phpstan_analyze '{}'
    assert_success
    run cat "${CALLS_FILE}"
    refute_line --partial "php tests/phpstan/bootstrap.php"
    assert_line --index 0 --partial "[scope=<unscoped>] composer phpstan"
}

@test "phpstan bootstrap failure: fails whole call" {
    exec_command() {
        if [[ "$1" == "php tests/phpstan/bootstrap.php" ]]; then
            echo "bootstrap fatal error" >&2
            return 3
        fi
        echo "$1"
    }
    run tool_phpstan_analyze '{"scope":"plugin-x"}'
    assert_failure
    assert_output --partial "bootstrap failed"
}

@test "phpstan scoped: a string bootstrap is refused and nothing runs" {
    _declare_string_bootstrap
    run tool_phpstan_analyze '{"scope":"plugin-x"}'
    assert_failure
    assert_output --partial "scopes.plugin-x.phpstan.bootstrap"
    assert_output --partial "an array of commands"
    refute_output --partial "composer phpstan"
    assert_calls_file_absent
}

@test "phpstan scoped: a refused argument runs no bootstrap" {
    run tool_phpstan_analyze '{"scope":"plugin-x","config":"a'"'"'b"}'
    assert_failure
    assert_output --partial "single quote"
    assert_calls_file_absent
}

@test "rector scoped: runs bootstrap before rector" {
    run tool_rector_check '{"scope":"plugin-x"}'
    assert_success
    run cat "${CALLS_FILE}"
    assert_line --index 0 "[scope=custom/plugins/X] php tests/phpstan/bootstrap.php"
}

@test "rector scoped: applies scope config" {
    run tool_rector_check '{"scope":"plugin-x"}'
    assert_success
    assert_output --partial '--config="rector.php"'
}

@test "rector unscoped: no bootstrap runs" {
    run tool_rector_check '{}'
    assert_success
    run cat "${CALLS_FILE}"
    refute_line --partial "php tests/phpstan/bootstrap.php"
}

@test "rector_fix scoped: the scope's own rector-fix script is the one run" {
    mkdir -p "${BATS_TEST_TMPDIR}/custom/plugins/X"
    printf '%s\n' '{"scripts":{"rector-fix":"rector process"}}' > "${BATS_TEST_TMPDIR}/custom/plugins/X/composer.json"
    run tool_rector_fix '{"scope":"plugin-x"}'
    assert_success
    run cat "${CALLS_FILE}"
    assert_line --partial "[scope=custom/plugins/X] composer rector-fix -- "
}

# The bootstrap runner lives once in shared/scope.sh, which setup sources; this
# exercises it through rector's call site.
@test "rector scoped: a string bootstrap is refused and nothing runs" {
    mkdir -p "${BATS_TEST_TMPDIR}/custom/plugins/X"
    printf '%s\n' '{"scripts":{"rector-fix":"rector process"}}' > "${BATS_TEST_TMPDIR}/custom/plugins/X/composer.json"
    _declare_string_bootstrap
    run tool_rector_fix '{"scope":"plugin-x"}'
    assert_failure
    assert_output --partial "scopes.plugin-x.rector.bootstrap"
    assert_calls_file_absent
}

@test "rector_check scoped: a refused argument runs no bootstrap" {
    run tool_rector_check '{"scope":"plugin-x","only":"a'"'"'b"}'
    assert_failure
    assert_output --partial "single quote"
    assert_calls_file_absent
}

@test "rector_fix scoped: a refused argument runs no bootstrap" {
    run tool_rector_fix '{"scope":"plugin-x","only":"a'"'"'b"}'
    assert_failure
    assert_output --partial "single quote"
    assert_calls_file_absent
}

@test "ecs_check scoped: routes to php-cs-fixer with scope style config" {
    run tool_ecs_check '{"scope":"plugin-x"}'
    assert_success
    assert_output --partial "vendor/bin/php-cs-fixer"
    assert_output --partial '--config=".php-cs-fixer.dist.php"'
    refute_output --partial "composer ecs"
}

@test "ecs_fix scoped: style.tool=php-cs-fixer runs fix subcommand" {
    run tool_ecs_fix '{"scope":"plugin-x"}'
    assert_success
    assert_output --partial "vendor/bin/php-cs-fixer fix"
    refute_output --partial "composer ecs-fix"
}

@test "ecs_check unscoped: composer ecs unchanged" {
    run tool_ecs_check '{}'
    assert_success
    assert_output --partial "composer ecs"
    refute_output --partial "php-cs-fixer"
}

@test "phpunit scoped: uses scope config" {
    run tool_phpunit_run '{"scope":"plugin-x"}'
    assert_success
    assert_output --partial '--configuration="phpunit.xml.dist"'
}

@test "phpunit scoped: explicit arg overrides scope" {
    run tool_phpunit_run '{"scope":"plugin-x","config":"phpunit.custom.xml"}'
    assert_success
    assert_output --partial '--configuration="phpunit.custom.xml"'
}

@test "phpunit scoped: runs under scope cwd" {
    run tool_phpunit_run '{"scope":"plugin-x"}'
    assert_success
    run cat "${CALLS_FILE}"
    assert_line --partial "[scope=custom/plugins/X] vendor/bin/phpunit"
}

@test "console scoped: runs under scope cwd" {
    run tool_console_run '{"scope":"plugin-x","command":"debug:container"}'
    assert_success
    assert_output --partial "debug:container"
    run cat "${CALLS_FILE}"
    assert_line --partial "[scope=custom/plugins/X]"
}

@test "console scoped: output_file runs the command in the scoped working directory, not the dispatch cwd" {
    mkdir -p "${BATS_TEST_TMPDIR}/custom/plugins/X"
    wrap_command() { printf '%s\n' 'pwd'; }
    local target="${BATS_TEST_TMPDIR}/dump.txt"
    run tool_console_run "{\"scope\":\"plugin-x\",\"command\":\"debug:container\",\"output_file\":\"${target}\"}"
    assert_success
    run cat "${target}"
    assert_output "${BATS_TEST_TMPDIR}/custom/plugins/X"
}

@test "phpunit_coverage_gaps scoped: runs under scope cwd" {
    run tool_phpunit_coverage_gaps '{"scope":"plugin-x"}'
    assert_success
    run cat "${CALLS_FILE}"
    assert_line --partial "[scope=custom/plugins/X]"
}
