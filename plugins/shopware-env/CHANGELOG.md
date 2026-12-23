# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed
- **The hook reads `.mcp-php-tooling.json` the way the servers do.** `load_mcp_config` in the template-synced `hooks/scripts/lib/common.sh` reads the file `MCP_PHP_TOOLING_CONFIG` names, or otherwise every discovered `.mcp-php-tooling.json`, deep-merged in the servers' order. It previously read only `.claude/.mcp-php-tooling.json` or `.mcp-php-tooling.json`, whichever came first. A missing override file, or a discovered file that is empty or does not hold a JSON object, reads as no configuration, so `check-lifecycle-tools.sh` keeps enforcing.
- **Without a config file, `docker` and `docker-compose` calls require `docker_service`.** A call whose `environment` argument is `docker` or `docker-compose` and that passes no `docker_service` is refused. The `docker_service` description on every tool now says it names the container for `docker` and the compose service for `docker-compose`.
- **A relative `MCP_PHP_TOOLING_CONFIG` resolves against `PROJECT_ROOT`.** It was read against the server process's directory, which differs from the project root when the host sets `PROJECT_ROOT`.
- **The schema checks `plugin_name`.** `plugin_create` and `plugin_setup` declare `plugin_name` with the pattern `^[A-Z][a-zA-Z0-9]+(?![\s\S])`, and the vendored handler refuses a value that does not match with `Invalid value(s): plugin_name="<value>" does not match pattern ^[A-Z][a-zA-Z0-9]+(?![\s\S]).` before the tool runs. The tools refused such a value themselves with `Error: plugin_name must be PascalCase (e.g., SwagExample)`, and an empty one with `Error: 'plugin_name' parameter is required`. A value ending in a newline passed both checks, and the tools ran it as the name without the newline. Both checks are removed. The pattern ends in a lookahead instead of `$` because `$` in the handler's `jq` regex also matches before a trailing newline.

### Fixed
- **A broken configuration stops the lifecycle server at startup.** When `MCP_PHP_TOOLING_CONFIG` named a file that does not exist, the server started without a configuration and ran every tool on the environment from its arguments. It now exits, as it does for an override or discovered file that does not hold a JSON object, and the error names the file. With several files merged, the error names the file that does not hold a JSON object.
- **An unknown `environment` name stops the server.** A configuration whose `environment` is not `native`, `docker`, `docker-compose`, `vagrant` or `ddev` ran every command on the host as though it were `native`. The server now refuses to start and names the value.
- **Calls without a config file run in the container's working directory.** Under `docker` and `vagrant` the command ran `cd <host project root>` inside the container; it now uses `/var/www/html` for `docker` and `/vagrant` for `vagrant`. Under `docker-compose` the compose module was never loaded on this path, so the command could not be built; it is now loaded, the working directory comes from the bind mount that covers the project root, and `compose_file` is passed as `-f`.
- **`ddev.workdir` is honored.** Under `ddev` with a config file, a call ran `ddev exec <cmd>` or `ddev composer …` in ddev's default directory whatever `ddev.workdir` said. A `ddev.workdir` other than `/var/www/html` is now passed as `ddev exec -d "<workdir>"`.
- **docker compose warnings no longer break container resolution.** `docker compose ps` and `docker compose config` in the template-synced `shared/docker-compose.sh` had their stderr merged into the JSON they parse. Their stderr is now kept apart and reported only when the command fails.
- **Config values `jq` cannot read stop the server instead of defaulting.** A field read against a value of the wrong type, such as `"docker": "web"` where `.docker.workdir` is read, fell back to the default. The environment fields and `log_file` now refuse at startup with the `jq` error.
- **The merged-config temp file is removed when the server exits.** `_merge_configs` in the template-synced `shared/config.sh` recorded the file inside a command substitution, so the exit cleanup never saw it and a server that merged several configuration files left the temp file behind.

### BREAKING CHANGE
- **Every lifecycle tool refuses a parameter its schema does not declare.** Each `inputSchema` in `mcp-server-lifecycle/tools.json` sets `additionalProperties: false`, so the vendored handler refuses such a call with `Unknown parameter(s): <name>. Allowed parameters: <list>.` before the tool runs. An undeclared parameter was ignored.

## [1.4.1] - 2026-10-07

### Changed
- **The hook's block messages name the tool and its server instead of an MCP tool name.** `block_tool()` in the template-synced `hooks/scripts/lib/common.sh` took one full tool name and embedded it in the message; the name it was given, `mcp__lifecycle-tooling__plugin_setup`, is not the form Claude Code gives a plugin's tools, which it prefixes with `mcp__plugin_<plugin>_`. The function now takes the server name and the tool names, and each call in `hooks/scripts/check-lifecycle-tools.sh` passes them, so the message reads ``Use `plugin_setup` on the `lifecycle-tooling` MCP server instead!``.
- **The hook reads the project's `.mcp-php-tooling.json` from the hook event's `.cwd` when `CLAUDE_PROJECT_DIR` is unset.** `load_mcp_config` looked for `.claude/.mcp-php-tooling.json` and `.mcp-php-tooling.json` only under `CLAUDE_PROJECT_DIR`. It now takes `CLAUDE_PROJECT_DIR` when it is set, so that lookup is unchanged, and the hook event's `.cwd` otherwise.

## [1.4.0] - 2026-09-16

### Changed
- **`docker-compose` workdir resolution accepts an ancestor bind mount.** The template-synced `shared/docker-compose.sh` previously required a bind mount whose source equals the project root exactly and refused otherwise. It now picks the longest bind-mount source that covers the project root and appends the root's position below it, so a compose file mounting a parent directory resolves instead of refusing. An exact match resolves the same path as before.
- **Compose CLI invocations run from the launch project root.** `docker compose ps` and `docker compose config` previously ran in the process's current directory, so compose's project discovery and relative bind-mount sources depended on where the server happened to be. Both are now anchored to the launch project root. For `lifecycle-tooling` the two directories coincide, so behavior is unchanged here; the anchoring matters to consumers that change directory per call.
- **A missing `.docker.container` reports through a refusal instead of terminating the process.** `_get_docker_container` in the template-synced `shared/environment.sh` returned by `exit 1`; it now returns non-zero with a message naming the config file and field. Startup behavior is unchanged: `detect_environment` still refuses to start the server on that failure.

- **`shared/mcpserver_core.sh` moves to bash-mcp-sdk v5.1.0**, up from v3.0.0, via `.github/scripts/vendor-mcp-sdk.sh` at the release pinned in the repository-level `.mcp-sdk.lock`.
- **The vendored handler now enforces a startup floor of bash 4.1 and jq 1.7.** Below either version the `lifecycle-tooling` MCP server refuses to start and prints a message naming the floor it requires.
- **The native command wrappers no longer embed a `cd` in the emitted command.** `exec_command` enters the working directory itself before the command runs, rather than prefixing the command string with `cd <dir> &&`. Every lifecycle tool runs through `exec_command`, so this changes how all eight resolve their working directory under the `native` environment. It also keeps the project root out of shell program text, which makes a root containing a space or a shell metacharacter usable.
- **`shared/config.sh`'s cleanup is now the public `config_cleanup`**, renamed from `_config_cleanup` in `templates/mcp-shared/config.sh` and synced here. This plugin calls neither name: `lifecycle-tooling` relies on the module's own source-time `EXIT` trap, which still installs. The rename matters only to a consumer that reached for the private name.

### Added
- **Environment-side path-mapping functions in the template-synced `shared/environment.sh`** (`resolve_env_workdir` and its helpers, the `_env_is_container_environment` predicate, plus a parameterized scalar re-derivation seam). They back `dev-tooling`'s worktree targeting. No `lifecycle-tooling` tool calls them; for this plugin they are inert.

### Fixed
- **The merged-config temp file was left behind on every shutdown.** `config.sh` installs its cleanup as an `EXIT` trap at source time, and the protocol handler replaced that trap with its own when `run_mcp_server` took over, so the cleanup never ran — on a signal or on a clean exit. bash-mcp-sdk v5.1.0 runs the `EXIT` handler it displaces, which repairs this without a change in this plugin.

## [1.3.0] - 2026-09-03

### Changed
- **`shared/mcpserver_core.sh` is now vendored from [shopwareLabs/bash-mcp-sdk](https://github.com/shopwareLabs/bash-mcp-sdk) at the release pinned in the repository-level `.mcp-sdk.lock`, instead of template-synced from `templates/mcp-shared/`.** Protocol changes go upstream, get released there, and land here through `.github/scripts/vendor-mcp-sdk.sh`; the protocol handler's test suites live upstream as well. `config.sh`, `environment.sh`, and `docker-compose.sh` stay template-synced.
- **The vendored v3.0.0 argument validator enforces schema constraints the previous copy did not.** A declared `type` (including a union list of alternatives), `pattern`, array `items.type`/`items.enum`, and the numeric range bounds `minimum`/`maximum`/`exclusiveMinimum`/`exclusiveMaximum` are now checked on every `lifecycle-tooling` call, with diagnostic precedence missing > unknown > type > pattern > range > items > enum. Arguments that violate a declared constraint now return an `isError` result instead of reaching the tool function — for this plugin that guard sits in front of `database_reset` and the other lifecycle tools. Calls that satisfy the declared schemas behave unchanged.

## [1.2.5] - 2026-08-27

### Fixed
- **Tool arguments reached the shell without quoting or validation.** `tool_plugin_setup` checked only that `plugin_name` was non-empty — the PascalCase pattern its sibling `tool_plugin_create` applies was inside that function alone — and `plugin_namespace` was never checked at all, while `resolve_lifecycle_env` exported `docker_service` and `compose_file` straight into `DOCKER_CONTAINER` / `COMPOSE_SERVICE` / `COMPOSE_FILE`. Every one of these values is embedded into a command string that `exec_command` runs through `eval`. `tool_plugin_setup` now applies the same PascalCase pattern and message as `tool_plugin_create`, `plugin_namespace` and both compose values pass `assert_no_shell_hostile_chars`, and every value embedded in a command goes through `shell_quote_arg` in place of hand-written single-quote wrapping. Note that the guard refuses only what quoting cannot express — a single quote or a line break — so the quoting is what makes the rest safe.
- **A failed step reported success.** `tool_install_dependencies` appended each `exec_command` result to its output without checking any status and printed the accumulated text last, so a failed composer or npm install returned 0 with the error text embedded in what read as a normal result; later steps ran regardless. `tool_plugin_create`'s three steps and `tool_plugin_setup`'s two behaved the same way, so a failed `plugin:create` still reached `plugin:refresh` and `plugin:install`. Each function now checks every step, stops at the first failure, and returns non-zero with the output collected so far and the failing command named. This matters here more than elsewhere because `mcpserver_core.sh` dispatches tool functions on the left of `||`, which disables errexit for the entire body — nothing was going to catch these implicitly.
- Synced `shared/mcpserver_core.sh` with `templates/mcp-shared/mcpserver_core.sh`, whose `validate_tool_arguments` previously returned success for any `arguments` value that was not a JSON object: the jq pipeline ended in `|| true`, so `$args | keys` failing on a string, array, or null was masked and `required`, `additionalProperties`, and `enum` were all skipped. For this plugin that bypass reached `database_reset`, whose run leads to `system:install --drop-database`. Non-object arguments are now rejected by name and type.
- Synced `shared/mcpserver_core.sh` again: `handle_tools_call` derived the arguments object with `jq -c '.arguments // {}'`, and `//` treats a present `null` and a present `false` as absent, so neither reached the non-object rejection added earlier in this release. It now uses `has("arguments")`. `process_request` already gates the whole request through `jq -e '.'` on the MCP path, so this is defense in depth for direct invocation.
- Synced `shared/environment.sh` and `shared/docker-compose.sh`, whose four `docker exec -i` sites interpolated the container name unquoted into the string handed to `eval`. Combined with the unvalidated `docker_service` above, a configured service name carrying a command separator ran as a second command; the name now passes through `shell_quote_arg` at construction.
- Synced `shared/environment.sh` again for two further defects in it. `parse_paths_json` split a `paths` element on any line break it contained, so one element carrying a newline became two paths and the guard, running after the split, saw two clean fragments; it now refuses such an element before splitting. And `assert_no_shell_hostile_chars` now refuses shell metacharacters when the environment is `ddev`, because the ddev wrapper emits bare argv and the value is parsed once locally and again inside the container, which no fixed escaping depth survives. No `lifecycle-tooling` tool passes a `paths` array, but the ddev refusal applies to this plugin's tool arguments and is a behavior change for ddev users.
- Synced `shared/docker-compose.sh`, which built `-f ${file_path}` unquoted into the string handed to `eval`, so a compose file path or project root containing a space split into two arguments.

## [1.2.4] - 2026-08-27

### Fixed
- Synced `shared/environment.sh` with `templates/mcp-shared/environment.sh`, whose `exec_command` and `exec_npm_command` now redirect the wrapped command's stdin to `/dev/null`. Previously the child inherited the server's stdin — the JSON-RPC pipe from the MCP client, forwarded into containers via `docker exec -i` — so a `lifecycle-tooling` command that read stdin (an interactive composer or console prompt, for example) blocked forever on the never-delivering pipe and hung the tool call. Such prompts now see immediate EOF and fall back to their defaults.

## [1.2.3] - 2026-08-21

### Fixed
- Synced `shared/mcpserver_core.sh` with `templates/mcp-shared/mcpserver_core.sh`, whose `validate_tool_arguments` now rejects a tool-call argument that falls outside a parameter's declared `enum`. Previously only `required` and unknown properties were checked, so an out-of-enum value was dispatched to the tool and failed downstream, or ran with a value the schema never sanctioned. This changes behavior for every `lifecycle-tooling` tool: the `environment` parameter on all eight declares an enum of `native`, `docker`, `docker-compose`, `vagrant`, `ddev`, and a value outside that set is now refused by name before the tool runs.

## [1.2.2] - 2026-08-21

### Changed
- Synced `shared/environment.sh` with `templates/mcp-shared/environment.sh`, which gained four helpers in the `dev-tooling` 3.16.0 release: `npm_script_body` and `npm_script_append_safe` (read an npm script body and decide whether appending arguments to it is safe), `shell_quote_arg` together with `assert_no_shell_hostile_chars` (escape a caller-supplied value for one shell parse, and refuse values carrying a single quote, newline, or carriage return), and the path guards behind `assert_paths_exist`. `parse_paths_json` additionally now refuses a non-array `paths` value and an array holding an empty or non-string entry, rather than treating either as "no paths supplied". No `lifecycle-tooling` tool calls the new helpers and none passes a `paths` array, so this plugin's behavior is unchanged; the bump exists because `.claude/rules/template-sync.md` requires the copy to stay byte-identical to the template.

## [1.2.1] - 2026-07-13

### Changed
- The `dev-environment-bootstrapping` Phase 5 handoff message and README §Integration now point users to `github-mcp@github-agent-tools` for GitHub tooling instead of the retired `gh-tooling@shopware-ai-coding-tools` — the GitHub tooling moved to the standalone `github-agent-tools` marketplace.

## [1.2.0] - 2026-06-25

### Added
- Tool-call arguments are now validated against the called tool's declared `inputSchema` before dispatch. Every field listed in `required` must be present, and when the schema sets `additionalProperties: false` any field outside `properties` is rejected — the call returns an `isError` result naming the missing or unknown parameters instead of running the tool. Applies to the `lifecycle-tooling` server; tools without a schema are left unvalidated. Added as `validate_tool_arguments` in the shared `mcpserver_core.sh` (kept byte-identical to the `templates/mcp-shared/` source).

## [1.1.1] - 2026-05-13

### Changed
- `dev-environment-bootstrapping` description rewritten to follow https://agentskills.io/skill-creation/optimizing-descriptions: leads with imperative "Use this skill when..." and lists explicit trigger phrases drawn from the README ("set up a Shopware dev environment", "clone and install Shopware", "bootstrap Shopware and a new plugin called X", etc.). No behavior change.

## [1.1.0] - 2026-04-21

### Added
- `install_dependencies` MCP tool now accepts an `update` boolean (default `false`). When `true`, runs `composer update` instead of `composer install`, and passes `install` instead of `clean-install` to the npm:admin / npm:storefront composer scripts. Use after bumping versions in `composer.json` or `package.json` to regenerate lockfiles. Applies to whichever of `composer`, `administration`, `storefront` are enabled.

### Changed
- `install_dependencies` no longer auto-detects install-vs-update from `composer.lock` presence. The default is always `composer install` / npm `clean-install`; updates are opt-in via the new `update` flag. `composer install` on a fresh clone (no lockfile) emits a warning and proceeds to generate one, matching Shopware's own CI setup.

## [1.0.1] - 2026-04-19

### Changed
- Internal shellcheck cleanup. No behavior change. In `shared/mcpserver_core.sh`, the `log()` function now splits `local line` from its assignment so the `local` builtin no longer masks `date`'s exit status (SC2155). In `shared/environment.sh`, obsolete inline shellcheck directives (SC2154 / SC2034) were removed now that the repo-level `.shellcheckrc` covers them.

## [1.0.0] - 2026-04-18

### Added
- MCP server `lifecycle-tooling` with 8 tools: `install_dependencies`, `database_install`, `database_reset`, `testdb_prepare`, `frontend_build_admin`, `frontend_build_storefront`, `plugin_create`, `plugin_setup`
- `dev-environment-bootstrapping` skill for first-run setup orchestration
- SessionStart hook with lifecycle tool directives
- PreToolUse hook enforcing MCP tools over bash equivalents
- Reads dev-tooling's `.mcp-php-tooling.json` as optional config fallback
