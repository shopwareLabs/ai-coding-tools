# Dev Tooling

PHP and JavaScript tooling for Shopware 6 exposed through three MCP servers. Wraps the toolchain you already run on the command line: PHPStan, ECS, PHPUnit, Rector, Symfony Console, ESLint, Stylelint, Prettier, Jest, Vitest, ludtwig, TypeScript, and the Vite and Webpack builds. Works against native installs, Docker, Docker Compose, Vagrant, and DDEV, with the environment auto-detected from your config. Runs on Claude Code and on OpenAI Codex; the runner agent and the worktree reminder hook are Claude Code only.

## 🧩 Features

### PHP Tools (`php-tooling`)
- `phpstan_analyze`: PHPStan static analysis
- `ecs_check`, `ecs_fix`: ECS / PHP-CS-Fixer code style
- `phpunit_run`: PHPUnit test runner
- `phpunit_coverage_gaps`: uncovered line and method discovery from a Clover report
- `console_run`, `console_list`: Symfony Console
- `rector_fix`, `rector_check`: Rector refactoring
- `worktree_prepare`: `composer install` for a fresh worktree

### Administration Tools (`js-admin-tooling`)
- `eslint_check`, `eslint_fix`: ESLint
- `stylelint_check`, `stylelint_fix`: Stylelint SCSS
- `prettier_check`, `prettier_fix`: Prettier formatting
- `tsc_check`: TypeScript type checking
- `lint_all`: runs TSC, ESLint, Stylelint, and Prettier in one pass
- `lint_twig`: ESLint against Admin Vue Twig templates
- `jest_run`: Jest unit tests
- `unit_setup`: regenerate the component import resolver map
- `vite_build`: Vite build
- `worktree_prepare`: `npm ci` for a fresh worktree

### Storefront Tools (`js-storefront-tooling`)
- `eslint_check`, `eslint_fix`: ESLint
- `stylelint_check`, `stylelint_fix`: Stylelint SCSS
- `jest_run`: Jest unit tests for the `app/storefront` package suite
- `vitest_run`: Vitest tests for the component suite under `views/components/`
- `ludtwig_check`, `ludtwig_fix`: ludtwig linting for Twig templates
- `webpack_build`: Webpack build
- `worktree_prepare`: `npm ci` for a fresh worktree

> [!NOTE]
> Storefront tests are split across two runners. Jest's `rootDir` is the `app/storefront` package, so it never collects the component tests under `src/Storefront/Resources/views/components/` — those run through `vitest_run`, and `jest_run` rejects a `testPathPatterns` value naming that tree.

> [!IMPORTANT]
> `ludtwig_check` / `ludtwig_fix` need a `ludtwig` binary where the command runs (host or container). No tool in this plugin installs it.

> [!NOTE]
> Prettier and TypeScript aren't exposed for Storefront because the Shopware 6 Storefront `package.json` doesn't ship corresponding npm scripts.

### Shared Behavior

All three servers read a single JSON config per language (`.mcp-php-tooling.json`, `.mcp-js-tooling.json`) and discover it from the project root or any of the common AI-tool config directories (`.claude/`, `.cursor/`, `.windsurf/`, `.zed/`, `.cline/`, `.aiassistant/`, `.amazonq/`, `.kiro/`). Multiple files are deep-merged so you can commit a base config and layer a personal override on top. Every command is wrapped for the declared environment (native, docker, docker-compose, vagrant, ddev). Known runtime noise such as Xdebug Step Debug connection failures is stripped from tool output before it reaches Claude, which keeps results clean without hiding actual errors.

## ⚡ Quick Start

### Installation (Claude Code)

```bash
/plugin install dev-tooling@shopware-ai-coding-tools
```

> [!IMPORTANT]
> Restart Claude Code after installation so the three MCP servers come up.

### Installation (Codex)

The repository carries a Codex marketplace at [`.agents/plugins/marketplace.json`](../../.agents/plugins/marketplace.json), which lists this plugin and nothing else, and a Codex plugin manifest at [`.codex-plugin/plugin.json`](./.codex-plugin/plugin.json) beside the Claude Code one:

```bash
codex plugin marketplace add shopwareLabs/ai-coding-tools
codex plugin add dev-tooling@shopware-ai-coding-tools
```

`codex.mcp.json` starts each server with `cwd: "."`, which Codex resolves against the plugin root — so the three servers come up in the plugin's own directory with no project root, and every tool but `set_project_root` and `cwd` refuses until one is bound. The recommended way to bind is on demand: trust the plugin hooks, and the SessionStart directive names the session directory and tells the model to call `set_project_root` on the server that refused. An untrusted SessionStart hook does not run, and then only the refusal text remains — it names the call but not the path. Exporting `PROJECT_ROOT` with the project path before starting Codex binds at startup instead. [🌳 Worktree Support](#-worktree-support) has the details.

> [!WARNING]
> Codex's long-lived app-server process inherits `PROJECT_ROOT` from the environment it was started in and keeps it until that process restarts. Later sessions it serves, including other projects and the IDE extension, then start bound to that path.

> [!IMPORTANT]
> A bind succeeds only for a project that already holds the server's configuration file: `.mcp-php-tooling.json` for `php-tooling`, `.mcp-js-tooling.json` for `js-admin-tooling` and `js-storefront-tooling`, at the project's top or in one of the supported tool directories. `MCP_PHP_TOOLING_CONFIG` or `MCP_JS_TOOLING_CONFIG` can name an existing file instead, and a relative path there is read against the project being bound. The file has to parse as a JSON object, declare an `environment` of `native`, `docker`, `docker-compose`, `vagrant` or `ddev`, and keep to the scope rules: a `default_scope` other than `shopware` has to be declared in `scopes`, and no scope may be named `shopware`. Write it by hand, as [docs/configuration.md](./docs/configuration.md) describes: the Interactive Setup section below runs through `plugin-setup`, which has no Codex manifest, and the Verification section below is written for Claude Code's `/mcp` list.

Codex runs plugin hooks only once you trust them. Its startup review and the `/hooks` command both record trust in your Codex user config, and a non-interactive `codex exec` runs the trusted hooks without asking, or all of them with `--dangerously-bypass-hook-trust`. An untrusted hook is skipped, so MCP tool enforcement and the PHPStan baseline warning stay off until you trust them.

> [!NOTE]
> Two parts are Claude Code only: the `dev-tooling-runner` subagent (Codex has no plugin agents) and the `EnterWorktree`/`ExitWorktree` reminder hook (those tools are Claude Code's).

### Interactive Setup

Install the `plugin-setup` plugin, then ask Claude to help you set up dev-tooling:

```bash
/plugin install plugin-setup@shopware-ai-coding-tools
```

```
Help me set up dev-tooling
```

The `dev-tooling-setting-up` skill checks prerequisites, walks you through config file creation, and validates the result. If you'd rather write the config by hand, [docs/configuration.md](./docs/configuration.md) covers the file formats, the discovery order, and the recommended `docker-compose` setup for the `shopware/shopware` repo.

### Verification

Run `/mcp` and confirm `php-tooling`, `js-admin-tooling`, and `js-storefront-tooling` are listed as connected servers.

## 🗜️ Tools Reference

The [full reference](./docs/reference.md) has parameter tables and examples for every tool; the table below is the quick scan, by server.

| Server                  | Tools                                                                                                                                                                                                                           |
|-------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `php-tooling`           | `phpstan_analyze`, `ecs_check`, `ecs_fix`, `phpunit_run`, `phpunit_coverage_gaps`, `console_run`, `console_list`, `rector_fix`, `rector_check`, `worktree_prepare`, `set_project_root`, `cwd`                                   |
| `js-admin-tooling`      | `eslint_check`, `eslint_fix`, `stylelint_check`, `stylelint_fix`, `prettier_check`, `prettier_fix`, `jest_run`, `tsc_check`, `lint_all`, `lint_twig`, `unit_setup`, `vite_build`, `worktree_prepare`, `set_project_root`, `cwd` |
| `js-storefront-tooling` | `eslint_check`, `eslint_fix`, `stylelint_check`, `stylelint_fix`, `jest_run`, `vitest_run`, `ludtwig_check`, `ludtwig_fix`, `webpack_build`, `worktree_prepare`, `set_project_root`, `cwd`                                      |

## 🌳 Worktree Support

Every tool except `cwd`, on all three servers, takes an optional `project_root` to run one call against a linked git worktree of the server's project root. `set_project_root` and `cwd` manage that state rather than targeting one call with it — `set_project_root` takes a `project_root` and sticks it for every later call on that server process (each server is a separate process holding its own sticky value), and omitting the argument, or naming the launch root itself, clears it; `cwd` takes no parameters and reports what a server currently resolves to.

A server started in its own plugin directory — what this plugin's Codex manifest produces, since it launches each server with `cwd` `.` — has no project root yet, so it has no launch root to fall back on and every tool but `set_project_root` and `cwd` refuses until one is bound. There the first `set_project_root` call with a path binds the server: it discovers the configuration, derives the environment, and records the root every later call enters, so from then on the server behaves as one started in that root — and later calls may stick a linked git worktree of it. Omitting the argument while unbound is refused rather than clearing anything. To skip the bind, export `PROJECT_ROOT` with the project path before starting the host, which binds at startup; on Codex the app-server process keeps that value, so later sessions it serves start bound to the same path until it restarts.

> [!NOTE]
> Worktree targeting works in every environment. Under `docker`, `docker-compose`, `vagrant`, and `ddev` the worktree has to sit inside the launch project root — that root is the only tree the container or VM mounts — so a worktree created elsewhere on the host is refused. An in-root worktree is reached at its own position below the environment's working directory: `docker.workdir`, `vagrant.workdir`, or `ddev.workdir`, and for `docker-compose` a configured `docker-compose.workdir`, or else the destination of the longest matching bind mount.

> [!IMPORTANT]
> A worktree's `.git` file has to carry a relative `gitdir` pointer under `docker`, `docker-compose`, `vagrant`, and `ddev`. `git worktree add` writes an absolute one unless the repository sets `worktree.useRelativePaths`, and an absolute pointer names a host path that does not exist inside a container, so those environments refuse it. `native` accepts an absolute pointer, because the command runs on the host where the pointer resolves. Relink an existing worktree by rewriting its `.git` file to a relative pointer, `printf 'gitdir: %s\n' <relative-gitdir> > <worktree-path>/.git`, where `<relative-gitdir>` is the relative path from the worktree to `<repo>/.git/worktrees/<name>`; the refusal names the exact command. Never relink with `git worktree repair`: without `worktree.useRelativePaths` it writes the pointer absolute again. Do not create worktrees with `git worktree add --relative-paths` or set `worktree.useRelativePaths` in the repository either: whenever git writes the per-worktree back-pointer relative, it sets `extensions.relativeWorktrees` in the repository's config, and tools built on a libgit2 release before 1.9.4, such as the gitstatusd daemon behind the powerlevel10k prompt, then refuse to open the repository and every worktree of it. A relative `.git` file alone needs no extension.

A fresh worktree holds tracked files only, so the launch tree's `vendor/` and `node_modules` are not in it and every composer- or npm-backed tool refuses until they exist. Each server's `worktree_prepare` installs its own toolchain's dependencies in the target root — `composer install` on `php-tooling`, `npm ci` in the package directory on the JS servers — through the configured environment, which under a container runs the install inside the container at the mapped path. Re-run it after the worktree's `composer.json`/`composer.lock` or `package-lock.json` changes; the dependency check only tests that the install directory exists.

> [!WARNING]
> Do not symlink `vendor/` from the launch tree into a worktree. Composer's generated autoloaders derive their base directory from `__DIR__`, which resolves through the symlink, so the worktree would silently autoload the launch tree's classes — tests would then exercise the wrong code.

See [docs/reference.md](./docs/reference.md#-worktree-support) for the full parameter reference, and [docs/configuration.md](./docs/configuration.md) for how a worktree's own configuration is selected.

## 🤖 Agents

### dev-tooling-runner

A subagent that runs your dev-tooling checks — and, when you ask, the rule-driven fixers — and hands back a condensed pass/fail report, so a big `phpunit_run`, `phpstan_analyze`, coverage report, or Vite/Webpack build doesn't fill the conversation with output you read once and never reference again. It is built to run on **haiku**.

You decide what to check, whether to apply a fix, and which targets to give it. It maps each target to the right toolchain by path (PHP / admin JS / storefront JS), runs the matching MCP tools, and reports which checks passed, which failed (with capped `file:line` findings), any fixes it applied, and which remaining findings are mechanically auto-fixable. It only executes what you give it.

The SessionStart guidance steers Claude to delegate larger dev-tool runs to this agent. It is a soft default — a quick single-file check can still call the MCP tool inline.

> [!NOTE]
> The runner never freeform-edits and never decides scope on its own. It has no `Edit`/`Write`, so its only file changes come from the deterministic rule-driven fixers (`ecs_fix`, `rector_fix`, `eslint_fix`, `stylelint_fix`, `prettier_fix`, `ludtwig_fix`) — and only when your request asks for that fix. `console_run`, `console_list`, `unit_setup`, `worktree_prepare`, and `set_project_root` are denied via `disallowedTools` — `set_project_root`'s value is sticky and outlives the call that set it, so it would otherwise redirect every later dev-tooling call in your session, and `worktree_prepare` rewrites `vendor/`/`node_modules`, a setup mutation a check-only dispatch never authorized.

## 🧭 Scopes

Use scopes when developing a Shopware plugin inside `custom/plugins/<name>/`. A scope declares the plugin cwd, per-tool configs (phpstan, rector, phpunit, style, eslint, stylelint, jest), and optional bootstrap prereqs.

### Config example (`.mcp-php-tooling.json`)

```json
{
  "environment": "docker-compose",
  "docker-compose": { "service": "web" },
  "default_scope": "swag-commercial",
  "scopes": {
    "swag-commercial": {
      "cwd": "custom/plugins/SwagCommercial",
      "phpstan": { "config": "phpstan.neon", "bootstrap": ["php tests/phpstan/bootstrap.php"] },
      "phpunit": { "config": "phpunit.xml.dist" },
      "style":   { "tool": "php-cs-fixer", "config": ".php-cs-fixer.dist.php" }
    }
  }
}
```

### Calling tools

- Omit `scope` → uses `default_scope` (or project-root behavior) for scope-aware PHP tools, JS lint/format tools, `tsc_check`, `jest_run`, and JS `worktree_prepare`.
- Omit `scope` on `lint_all`, `lint_twig`, `unit_setup`, `vite_build`, `webpack_build`, or `vitest_run` → ignores `default_scope` and uses the core package. `ludtwig_check` and `ludtwig_fix` take no `scope` at all and always use the core package.
- Pass `scope: "swag-commercial"` → selects that plugin for tools that support plugin scopes; `vitest_run` refuses plugin scopes.
- Pass `scope: "shopware"` → forces project-root behavior.

Run the `setting-up` skill to let Claude probe the plugin and write the scope for you.

## 📚 Documentation

The plugin docs are split by concern so the README stays scannable:

- [docs/configuration.md](./docs/configuration.md) covers config files, discovery priority, environment options, dependencies, and troubleshooting.
- [docs/mcp-enforcement.md](./docs/mcp-enforcement.md) explains the hook layer, how to turn it off, which bash commands get redirected, and how other plugins integrate with these tools.
- [docs/reference.md](./docs/reference.md) is the full tool parameter reference.

## ⚖️ License

MIT
