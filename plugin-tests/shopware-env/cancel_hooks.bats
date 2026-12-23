#!/usr/bin/env bats
# bats file_tags=shopware-env,lifecycle,cancel
# End-to-end hook wiring for the lifecycle server: a real server process
# dispatches a container-wrapped tool call, receives notifications/cancelled,
# and its tool_install_dependencies_cancel hook invokes docker with the
# recorded kill script. The docker CLI is a stub that records its argv and
# sleeps for the wrapped command, so no container is needed or started.
bats_require_minimum_version 1.11.0

load 'test_helper/common_setup'

setup() {
    unset MCP_PHP_TOOLING_CONFIG MCP_JS_TOOLING_CONFIG

    PROJECT_ROOT_DIR="${BATS_TEST_TMPDIR}/project"
    mkdir -p "${PROJECT_ROOT_DIR}"
    printf '{"environment":"docker","docker":{"container":"fake-container"}}\n' \
        > "${PROJECT_ROOT_DIR}/.mcp-php-tooling.json"

    DOCKER_LOG="${BATS_TEST_TMPDIR}/docker-calls.log"
    : > "${DOCKER_LOG}"
    local bin_dir="${BATS_TEST_TMPDIR}/bin"
    mkdir -p "${bin_dir}"
    cat > "${bin_dir}/docker" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${FAKE_DOCKER_LOG}"
if [[ "$*" == *'pidfile="'* ]]; then
    printf 'KILL-HOOK\n' >> "${FAKE_DOCKER_LOG}"
    exit 0
fi
sleep 5
STUB
    chmod +x "${bin_dir}/docker"
    PATH="${bin_dir}:${PATH}"
    export PATH
}

teardown() {
    unset MCP_PHP_TOOLING_CONFIG MCP_JS_TOOLING_CONFIG FAKE_DOCKER_LOG
}

@test "lifecycle server cancel hook: notifications/cancelled runs tool_install_dependencies_cancel for a docker command" {
    local call cancel out="${BATS_TEST_TMPDIR}/out" err="${BATS_TEST_TMPDIR}/err"
    call=$(jq -cn '{jsonrpc:"2.0",id:1,method:"tools/call",params:{name:"install_dependencies",arguments:{composer:true}}}')
    cancel=$(jq -cn '{jsonrpc:"2.0",method:"notifications/cancelled",params:{requestId:1}}')

    {
        printf '%s\n' "${call}"
        sleep 0.5
        printf '%s\n' "${cancel}"
        sleep 0.5
    } | (
        cd "${PROJECT_ROOT_DIR}" || exit 1
        PROJECT_ROOT="${PROJECT_ROOT_DIR}" \
        TMPDIR="${BATS_TEST_TMPDIR}" \
        FAKE_DOCKER_LOG="${DOCKER_LOG}" \
        bash "${PLUGIN_DIR}/mcp-server-lifecycle/server.sh"
    ) >"${out}" 2>"${err}"

    run cat "${DOCKER_LOG}"
    assert_success
    assert_output --partial "exec -i fake-container bash -c"
    assert_output --partial "echo \$\$ > /tmp/mcp-cancel-"
    assert_output --partial "KILL-HOOK"
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'kill -TERM -- "-$pid"'
    # shellcheck disable=SC2016  # literal remote script text, not expanded here
    assert_output --partial 'kill -KILL -- "-$pid"'

    local pids
    pids=$(grep -o '/tmp/mcp-cancel-[A-Za-z0-9._-]*\.pid' "${DOCKER_LOG}" | sort -u | wc -l | tr -d ' ')
    assert_equal "${pids}" "1"
}
