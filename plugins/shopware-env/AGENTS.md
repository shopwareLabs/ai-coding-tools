@README.md

## Component Overview

This plugin provides:
- **One MCP Server** via `.mcp.json`:
  - `lifecycle-tooling` — 8 tools for dependencies, database, frontend builds, and plugin management
- **SessionStart Hook** via `hooks/hooks.json`:
  - Injects lifecycle tool directives into conversation context at session start
  - Prompt maintained in `hooks/prompts/mcp-tool-directives.md`
  - Outputs JSON `additionalContext` format
- **PreToolUse Hook** via `hooks/hooks.json`:
  - Blocks bash commands that should use lifecycle MCP tools instead
  - Blocks: `composer install/update`, `npm install/ci`, `bin/console system:install`, `bin/console plugin:create`, `bin/console plugin:install/refresh/activate`, `bin/console bundle:dump`, `bin/console assets:install`, `bin/console feature:dump`, `bin/console framework:schema:dump`, `bin/console theme:compile`
  - Configurable via `enforce_mcp_tools: false` in `.mcp-php-tooling.json`
- **One Skill** (`dev-environment-bootstrapping`):
  - Orchestrates the full first-run setup: detects state, proposes a plan, confirms with the user, executes lifecycle tools
  - Activates automatically when the user asks to bootstrap, set up, or initialize a Shopware environment

## Directory & File Structure

```
plugins/shopware-env/
├── README.md                                      # User documentation
├── AGENTS.md                                      # LLM navigation guide (this file)
├── CLAUDE.md                                      # Points to AGENTS.md
├── CHANGELOG.md                                   # Version history
├── LICENSE                                        # MIT license
├── .mcp.json                                      # MCP server registration (lifecycle-tooling)
│
├── hooks/                                         # HOOKS (MCP tool enforcement)
│   ├── hooks.json                                 # Hook configuration (SessionStart + PreToolUse)
│   ├── prompts/
│   │   └── mcp-tool-directives.md                 # SessionStart prompt: lifecycle tool listing and usage rules
│   └── scripts/
│       ├── session-start.sh                       # SessionStart hook: reads prompt file, checks enforcement, outputs JSON
│       ├── check-lifecycle-tools.sh               # Blocks composer, npm, bin/console lifecycle commands
│       └── lib/
│           └── common.sh                          # Shared: parse_hook_input(), load_mcp_config(), block_tool()
│
├── shared/                                        # SHARED FRAMEWORK (byte-identical to dev-tooling templates)
│   ├── mcpserver_core.sh                          # JSON-RPC 2.0 protocol handler
│   ├── config.sh                                  # Config discovery & merging (CONFIG_PREFIX parameterized)
│   ├── environment.sh                             # Environment detection, command wrapping, noise filtering
│   └── docker-compose.sh                          # Docker Compose environment: call-time container/workdir resolution
│
├── mcp-server-lifecycle/                          # LIFECYCLE TOOLS MCP SERVER
│   ├── server.sh                                  # Entry point — sets CONFIG_PREFIX="php-tooling"
│   ├── config.json                                # Server metadata (name="lifecycle-tooling")
│   ├── tools.json                                 # All 8 tool schemas
│   └── lib/
│       ├── resolve_env.sh                         # resolve_lifecycle_env(): config-wins env resolution; mcp_before_tool_call() runs it before every tool
│       ├── dependencies.sh                        # tool_install_dependencies()
│       ├── database.sh                            # tool_database_install(), tool_database_reset()
│       ├── testdb.sh                              # tool_testdb_prepare()
│       ├── frontend.sh                            # tool_frontend_build_admin(), tool_frontend_build_storefront()
│       └── plugin.sh                              # tool_plugin_create(), tool_plugin_setup()
│
└── skills/
    └── dev-environment-bootstrapping/
        └── SKILL.md                               # 5-phase bootstrapping orchestration skill
```

## Architecture

### Config Strategy

The `lifecycle-tooling` server uses `CONFIG_PREFIX="php-tooling"`, which means it reads the same `.mcp-php-tooling.json` config that `dev-tooling`'s PHP server reads. This is intentional: users who already have `dev-tooling` configured get automatic environment resolution in lifecycle tools without any additional setup.

Resolution priority (highest to lowest):

1. `.mcp-php-tooling.json` (any config search location) — read once at server start; its `environment` and that environment's block (`docker.container`, `docker-compose.service`, the workdirs) decide every call
2. Tool call arguments — `environment`, `docker_service`, `compose_file`, read only when no config file was found
3. Neither — the call is refused; there is no default environment

When a config file is present, tool call arguments for environment settings are silently ignored. The skill handles this by detecting the config file and omitting env args from MCP calls when found.

### Environment Resolution Pattern (`resolve_lifecycle_env`)

`lib/resolve_env.sh` defines `mcp_before_tool_call`, the hook the vendored SDK runs before every tool, in the tool's own shell. It calls `resolve_lifecycle_env` with the call's arguments for every tool, so no tool function resolves the environment itself. When resolution fails, the SDK does not run the tool and returns the hook's message as the call's error result. `resolve_lifecycle_env`:

1. Returns at once when the server started with a config file (`LIFECYCLE_HAS_CONFIG=true`): `server.sh` ran `load_config` and `detect_environment` at startup, and the environment they set stays in force
2. Otherwise reads `environment`, `docker_service` and `compose_file` from the tool arguments, and refuses the call when `environment` is missing or when `docker` or `docker-compose` is given no `docker_service`
3. Sets `LINT_ENV` from `environment`; for `docker` exports `DOCKER_CONTAINER` from `docker_service`; for `docker-compose` exports `COMPOSE_SERVICE` from `docker_service` and takes `compose_file` as the compose file
4. Sets `LINT_WORKDIR` per environment: the project root for `native`, `/var/www/html` for `docker` and `ddev`, `/vagrant` for `vagrant`; under `docker-compose` the container workdir is resolved at call time from the bind mount that covers the project root

The result: tools never see "config wins but arg was passed" conflicts — the resolution is centralised and consistent.

### Cancellation Hooks

`server.sh` calls `mcp_register_cancel_hooks` with `tools.json`, defining `tool_<name>_cancel` for every declared lifecycle tool in the shell that dispatches calls. The shared wrappers write the call's cancel record to `MCP_CALL_TMPDIR/cancel-target` and embed a per-call PID file in the container/VM command; `_env_cancel_tool_call` reads the record and signals the remote process group when the client cancels the call. For `docker` and `docker-compose`, the hook was verified end to end against a throwaway container; `ddev` and `vagrant` use their CLI contracts (`ddev exec --raw`, `vagrant ssh -c`) and were not probed end to end.

### Tool Dispatch Convention

Tools in `tools.json` map to bash functions with `tool_` prefix, sourced from `lib/*.sh`:

```bash
# In server.sh
source "${SERVER_DIR}/lib/dependencies.sh"
source "${SERVER_DIR}/lib/database.sh"
# ...

# Dispatch via mcpserver_core.sh
# tools.json "name": "install_dependencies" → tool_install_dependencies()
```

`mcpserver_core.sh` (shared) routes JSON-RPC `tools/call` requests to functions named `tool_<tool_name>`, where underscores in the tool name map directly to underscores in the function name. `server.sh` also calls `mcp_register_cancel_hooks` with `tools.json`, defining `tool_<name>_cancel` for every declared tool in the dispatch shell; the shared wrappers record the container/VM command's cancel target and `_env_cancel_tool_call` signals it when the client cancels the call.

### Hook Flow

```
SessionStart:
  session-start.sh
    → reads hooks/prompts/mcp-tool-directives.md
    → checks enforce_mcp_tools in .mcp-php-tooling.json
    → outputs JSON additionalContext with directive text (or empty if enforcement disabled)

PreToolUse (Bash matcher):
  check-lifecycle-tools.sh
    → parse_hook_input() (from lib/common.sh)
    → load_mcp_config("php-tooling") — resolves the project dir (CLAUDE_PROJECT_DIR, else the hook input's .cwd) and reads the enforce_mcp_tools flag
    → pattern-matches COMMAND against blocked bash patterns
    → block_tool() writes a plain-text message to stderr and exits 2 when a pattern matches; the script exits 0 when none does
```

Both hooks share `lib/common.sh` which provides `parse_hook_input()`, `load_mcp_config()`, and `block_tool()`. `block_tool()` takes the server name, the description, and one or more bare tool names, and the message names each tool with its server (``Use `plugin_setup` on the `lifecycle-tooling` MCP server instead!``) rather than a host-specific `mcp__…` name.

### Shared Templates Boundary

`shared/` contains four files. Three of them — `config.sh`, `environment.sh`, and `docker-compose.sh` — are byte-identical to templates in the repository's `templates/mcp-shared/` directory. A sync rule at `.claude/rules/template-sync.md` declares these three files as template derivatives. Edits to shared framework behavior must be applied to the templates and then synced to all consumers (dev-tooling and shopware-env). Never edit these three files directly for behavior changes; edit the template and sync. The fourth, `shared/mcpserver_core.sh`, is not a template derivative — it is vendored from `shopwareLabs/bash-mcp-sdk` at the release pinned in `.mcp-sdk.lock`; changes to it go upstream.

The hooks `lib/common.sh` is derived from `templates/hooks-shared/common.sh`. Same sync rule applies.

## Tool Reference

| Tool                       | Wrapped Command(s)                                                                                              |
|----------------------------|-----------------------------------------------------------------------------------------------------------------|
| `install_dependencies`     | `composer install` (or `composer update` with `update=true`), `composer init:js` (admin + storefront npm via composer script; falls back to `npm install`/`clean-install` when `update=true`) |
| `database_install`         | `bin/console system:install --drop-database --basic-setup`                                                      |
| `database_reset`           | `bin/console system:install --drop-database --basic-setup` (same as install, different intent)                  |
| `testdb_prepare`           | `bin/console system:install` with test DB flags + migrations                                                    |
| `frontend_build_admin`     | `bundle:dump`, `feature:dump`, `framework:schema:dump`, `entity-schema-types`, `npm build`, `assets:install`    |
| `frontend_build_storefront`| `bundle:dump`, `feature:dump`, npm production build, `theme:compile`, `assets:install`                         |
| `plugin_create`            | `bin/console plugin:create`, `bin/console plugin:refresh`, `bin/console plugin:install --activate`             |
| `plugin_setup`             | `bin/console plugin:refresh`, `bin/console plugin:install --activate`                                           |

All tools accept `environment`, `docker_service`, and `compose_file` arguments that are overridden by `.mcp-php-tooling.json` when present.

## Testing

BATS tests are in `plugin-tests/shopware-env/`:

| Test File               | Coverage                                                                 |
|-------------------------|--------------------------------------------------------------------------|
| `lifecycle_tools.bats`  | Tool command construction for all 8 tools across environments, the before-tool hook through the SDK's dispatch |
| `config_fallback.bats`  | Config-wins resolution, arg fallback, missing config handling            |
| `cancel_hooks.bats`     | Server entry-point wiring: `notifications/cancelled` runs `tool_install_dependencies_cancel` for a docker command |
| `session_start.bats`    | SessionStart hook output, enforcement toggle                             |
| `hook_enforcement.bats` | PreToolUse blocking patterns (composer, npm, bin/console commands)       |

Run tests:
```bash
.bats/bats-core/bin/bats plugin-tests/shopware-env/*.bats
```

## Key Navigation Points

| Task                                | File                                         | Key Concepts                                          |
|-------------------------------------|----------------------------------------------|-------------------------------------------------------|
| Add a new lifecycle tool            | `mcp-server-lifecycle/lib/<tool>.sh`         | `tool_<name>()`, environment already resolved by `mcp_before_tool_call()`, `exec_command()` |
| Register new tool schema            | `mcp-server-lifecycle/tools.json`            | JSON Schema Draft 7, `inputSchema` |
| Edit SessionStart prompt            | `hooks/prompts/mcp-tool-directives.md`       | Plain markdown, read by `session-start.sh`            |
| Add blocked bash pattern            | `hooks/scripts/check-lifecycle-tools.sh`     | `block_tool()`, grep regex pattern                    |
| Modify shared hook logic            | `hooks/scripts/lib/common.sh`                | `parse_hook_input()`, `load_mcp_config()`, `block_tool()` |
| Disable hook enforcement            | `.mcp-php-tooling.json`                      | `enforce_mcp_tools: false`                            |
| Adjust hook timeout                 | `hooks/hooks.json`                           | `timeout` field (default: 5s)                         |
| Modify config resolution            | `mcp-server-lifecycle/lib/resolve_env.sh`    | `resolve_lifecycle_env()`, `mcp_before_tool_call()`, config-wins logic |
| Modify shared config/environment/docker-compose logic | `templates/mcp-shared/` (repo root) | Edit template, sync to `shared/` — see `.claude/rules/template-sync.md` |
| Modify cancellation hooks | `templates/mcp-shared/environment.sh` (sync to `shared/`) | server `server.sh` call to `mcp_register_cancel_hooks`; `_env_cancel_*`, `mcp_register_cancel_hooks()` |
| Modify the protocol handler          | `shared/mcpserver_core.sh`                   | Vendored from `shopwareLabs/bash-mcp-sdk` — changes go upstream, not here |
| Modify bootstrapping skill          | `skills/dev-environment-bootstrapping/SKILL.md` | 5-phase flow, user story routing, Phase 5 hard stop |
| Modify server entry point           | `mcp-server-lifecycle/server.sh`             | `CONFIG_PREFIX="php-tooling"`, sourced lib files      |
| Register/change MCP server          | `.mcp.json`                                  | `mcpServers` object, `CLAUDE_PLUGIN_ROOT`             |

## Relationship to dev-tooling

`shopware-env` and `dev-tooling` are independent plugins installed separately. They share:

- The same config file (`.mcp-php-tooling.json`) — shopware-env reads it for environment resolution, dev-tooling reads it for tool configuration
- The same shared framework files (`shared/*.sh`) — `config.sh`, `docker-compose.sh`, and `environment.sh` are byte-identical copies derived from the same templates; `mcpserver_core.sh` is vendored from `shopwareLabs/bash-mcp-sdk` at the release pinned in `.mcp-sdk.lock`

They do not share MCP server processes or runtime state. Installing one does not require the other, though the bootstrapping skill's Phase 5 handoff message directs users to install `dev-tooling` after environment setup is complete.

See README for the user-facing integration description.

## External References

- [bash-mcp-sdk](https://github.com/shopwareLabs/bash-mcp-sdk) — the server's protocol handler is vendored from here
- [MCP Protocol Specification](https://modelcontextprotocol.io/specification) — JSON-RPC 2.0 protocol details
