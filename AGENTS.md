@README.md

# Shopware AI Coding Tools Marketplace - Technical Reference

## Understanding Skills

**Skills are executable code, not documentation.** Markdown files in `skills/[skill-name]/` directories (SKILL.md, references/*.md) are instruction files that Claude Code reads and executes. Modifying these files changes the skill's behavior directly - treat them as you would Python or JavaScript code.

## Understanding Slash Commands

**Slash commands are executable code, not documentation.** Markdown files in `commands/` directories are instruction files that Claude Code reads and executes when users invoke the command. Modifying these files changes what happens when users run the slash command.

## Understanding Developer Documentation

**AGENTS.md, README.md, and CHANGELOG.md inside plugins are developer documentation, not runtime code.** These files are read by humans maintaining this repository. Claude Code does not load or execute them when the plugin is installed. Changes to these files affect documentation only, not plugin behavior.

Runtime files (executed by Claude Code):
- `skills/*/SKILL.md` and `skills/*/references/*.md`
- `agents/*.md`
- `commands/*.md`
- `hooks/` (hooks.json and scripts)
- `.mcp.json`

When modifying runtime behavior (e.g. MCP tool references, workflow instructions), edit only runtime files. When updating architectural descriptions or usage guides, edit the developer documentation.

## Marketplace Architecture

This marketplace uses a **distributed metadata pattern** where plugin metadata is stored in individual `plugin.json` files rather than centralized in `marketplace.json`.

### Structure
```
.claude-plugin/marketplace.json       # Minimal registry (name + source only)
plugins/
  [category]/
    [plugin-name]/
      .claude-plugin/plugin.json      # Full plugin metadata
      ...                             # Plugin components
```

### marketplace.json Schema (Minimal Registry)

The marketplace configuration acts as a lightweight registry pointing to plugins. Each plugin entry only needs `name` and `source`.

**Required fields:**
- `name` - Marketplace identifier in kebab-case
- `owner` - Object with at least `name` property (optionally `email`, `url`)
- `plugins` - Array of plugin definitions

**Plugin entry structure (minimal):**
- `name` (required) - Plugin identifier in kebab-case
- `source` (required) - Relative path starting with `./`, or a `git-subdir` object for a plugin maintained in another repository

**External plugins:** a plugin developed in another repository is listed with a `git-subdir` source (`url`, `path`, optional `ref`/`sha`) plus `description` and `homepage` on the entry, because Claude Code cannot read its `plugin.json` before install. Its versions, skills and CHANGELOG live in that repository: `validate-versions.sh` and `update-versions.sh` skip it (`list_local_plugins`), and only the issue-template plugin dropdown lists it.

**Optional marketplace-level metadata:**
- `metadata.description` - Marketplace description
- `metadata.version` - Marketplace version
- `metadata.pluginRoot` - Root directory for plugins

### plugin.json Schema (Per-Plugin Metadata)

Each plugin has its own `.claude-plugin/plugin.json` containing full metadata:

```json
{
  "name": "plugin-name",
  "version": "1.0.0",
  "description": "Plugin description",
  "author": { "name": "Author Name", "email": "email@example.com" },
  "license": "MIT",
  "keywords": ["tag1", "tag2"],
  "homepage": "https://github.com/...",
  "repository": "https://github.com/..."
}
```

**Fields:**
- `name` (required) - Plugin identifier in kebab-case
- `version` (required) - Semantic version string
- `description` - Full description of functionality
- `author` - Object with `name`, optionally `email` and `url`
- `license` - SPDX license identifier (e.g., "MIT", "Apache-2.0")
- `keywords` - Array of tags for discovery
- `homepage` - Documentation URL
- `repository` - Source code repository URL

## Plugin Component Types

Claude Code plugins can include any combination of these components:

- **Commands** - Custom slash commands (markdown files in `commands/`)
- **Agents** - Specialized subagents (markdown files in `agents/`)
- **Skills** - Model-invoked capabilities (`skills/[skill-name]/SKILL.md`)
- **Hooks** - Event handlers (configured via `hooks/hooks.json`)
- **MCP Servers** - External tool integration (`.mcp.json` configuration)

### MCP Server Cross-Plugin Dependencies

When an MCP config plugin needs to reference server code from another plugin, **do not use relative paths** like `${CLAUDE_PLUGIN_ROOT}/../other-plugin/`. This fails because the plugin cache uses versioned subdirectories (`plugin-name/1.0.0/`).

**Solution**: Use a wrapper script that dynamically discovers the dependency:

```bash
#!/bin/bash
# run-server.sh
CACHE_ROOT="$(dirname "$(dirname "$(cd "$(dirname "$0")" && pwd)")")"
SERVER=$(find "$CACHE_ROOT/dependency-plugin" -name "server.sh" -path "*/mcp-server/*" 2>/dev/null | sort -V | tail -1)
[ -z "$SERVER" ] && echo '{"jsonrpc":"2.0","error":{"code":-32603,"message":"dependency-plugin not found"}}' >&2 && exit 1
exec "$SERVER" "$@"
```

Reference in `.mcp.json`: `"command": "${CLAUDE_PLUGIN_ROOT}/run-server.sh"`

See `plugins/dev-tooling/` for implementation.

### Skills Directory Structure

Skills follow this pattern:
```
plugin-root/
└── skills/
    └── skill-name/
        └── SKILL.md
```

Example: `plugins/adr-writing/skills/adr-creating/SKILL.md`

## Commit Messages

All commit messages in this repository MUST be generated using the `commit-message-writer:writing-commit-messages` skill from the `commit-message-writer` plugin (installed via the `itb-ai-tools` marketplace). Do not write commit messages manually. Project-specific type and scope rules ride on top of the plugin via the overlay at `.claude/hook-contexts/writing-commit-messages.md`, delivered through the hook entries in `.claude/settings.json`.

## Development Workflow

### Adding a New Plugin

1. **Create plugin directory**: `plugins/[category]/[plugin-name]/`
2. **Create plugin.json**: `plugins/[category]/[plugin-name]/.claude-plugin/plugin.json`
   ```json
   {
     "name": "plugin-name",
     "version": "1.0.0",
     "description": "Plugin description",
     "author": { "name": "Author Name" },
     "license": "MIT",
     "keywords": ["tag1", "tag2"],
     "homepage": "https://github.com/...",
     "repository": "https://github.com/..."
   }
   ```
3. **Add component files** (choose any combination):
   - `commands/` - Custom slash commands
   - `agents/` - Specialized agents
   - `skills/[skill-name]/SKILL.md` - Model-invoked skills
   - `hooks/` - Event handlers (hooks.json)
   - `.mcp.json` - MCP server configuration
4. **Register in marketplace.json**: Add minimal entry to `plugins` array:
   ```json
   { "name": "plugin-name", "source": "./plugins/[category]/plugin-name" }
   ```
5. **Update README.md**: Add to "Available Plugins" section
6. **Validate**: `claude plugin validate .`

### Version Management

Use the `plugin-updating` skill at `.claude/skills/plugin-updating/SKILL.md` for all version bumps. It handles plugin.json, SKILL.md frontmatters, CHANGELOG updates, and setup skill synchronization. Do not bump versions manually.

## Testing & Validation

### Local Testing
```bash
# Validate marketplace structure
claude plugin validate .

# Test locally before publishing
/plugin marketplace add /path/to/ai-coding-tools
```

### Hook Script Testing
```bash
# Setup BATS (one-time)
./.github/scripts/setup-bats.sh

# Run all hook tests
.bats/bats-core/bin/bats plugin-tests/**/*.bats
```

Tests are in `plugin-tests/<plugin-name>/` mirroring plugin structure. Tests for shared templates under `templates/mcp-shared/` live in `plugin-tests/mcp-shared/` and source the template directly, since every plugin copy is kept byte-identical to it by the template-sync CI check. The MCP protocol handler (`plugins/*/shared/mcpserver_core.sh`) is vendored from [shopwareLabs/bash-mcp-sdk](https://github.com/shopwareLabs/bash-mcp-sdk) at the release pinned in `.mcp-sdk.lock` and is tested in that repository; here, `vendor-mcp-sdk.sh --check` only verifies the copies match the pinned release.

### Pre-release Checklist
- [ ] `claude plugin validate .` passes
- [ ] All plugin versions updated in `.claude-plugin/plugin.json` files
- [ ] All skill versions updated in SKILL.md frontmatter (must match plugin version)
- [ ] README.md "Available Plugins" section current
- [ ] Issue template dropdowns current (`.github/scripts/validate-issue-templates.sh`)
- [ ] Hook tests pass (`.bats/bats-core/bin/bats plugin-tests/**/*.bats`)

## Distribution

Repository must be public with `.claude-plugin/marketplace.json` in root for GitHub distribution.

## Agent Skills Export

Some skills are exported as portable packages following the [Agent Skills](https://agentskills.io) specification for use in Cursor, Codex, Gemini, and other compatible tools. Skills opt in via an empty `.agent-skills` marker file placed next to `SKILL.md`.

### Validation

When placing an `.agent-skills` marker on a skill or modifying a skill that has one, validate the exported output:

```bash
# Build and validate (from repo root)
uv run --project agent-skills-export build-agent-skill <skill-dir> /tmp/agent-skills-out
uv run --project agent-skills-export skills-ref validate /tmp/agent-skills-out/<skill-name>
```

Fix any validation errors before committing.

## Plugin Usage Directives

Directives for using official Anthropic plugins when developing this marketplace. Follow the thin subagent pattern for context isolation.

### Thin Subagent Invocation Pattern

When invoking plugin-dev skills, use the Task tool for context isolation:

```
Task(subagent_type="skill-reviewer", prompt="Review the skill at [path]")
```

This provides:
- **Context isolation** - Skill runs in separate context window
- **Role specification** - Agent focuses solely on skill task
- **Clean output** - Results returned without polluting main context

### Plugin Development (plugin-dev)

**Proactive Usage Rules:**
- ALWAYS use `/plugin-dev:create-plugin` when creating new plugins for this marketplace
- ALWAYS invoke `skill-reviewer` agent after creating or modifying any skill
- ALWAYS invoke `plugin-validator` agent before committing plugin changes

**Skill Invocation (via Task tool for isolation):**

| Skill | When to Invoke | Pre-validation |
|-------|---------------|----------------|
| `plugin-dev:skill-development` | Creating/improving skills | Verify skills/ directory exists |
| `plugin-dev:agent-development` | Creating/improving agents | Verify agents/ directory exists |
| `plugin-dev:command-development` | Creating slash commands | Verify commands/ directory exists |
| `plugin-dev:hook-development` | Adding hooks | Verify hooks/ directory structure |
| `plugin-dev:mcp-integration` | Configuring MCP servers | Verify .mcp.json path |
| `plugin-dev:plugin-structure` | Setting up plugin architecture | Verify plugin root path |
| `plugin-dev:plugin-settings` | Adding plugin configuration | Verify .claude/ directory exists |

**Agent Invocation (via Task tool):**

| Agent | When to Invoke | Scope Constraints |
|-------|---------------|-------------------|
| `skill-reviewer` | After creating/modifying skills | Read-only analysis, no edits |
| `agent-creator` | When user requests new agent | Generate config only, user applies |
| `plugin-validator` | Before commits/publishing | Validation only, report issues |

### Feature Development (feature-dev)

**Proactive Usage Rules:**
- Use `/feature-dev` when implementing significant new features
- Use `code-explorer` agent to understand existing patterns before making changes
- Use `code-architect` agent for non-trivial implementation decisions
- Use `code-reviewer` agent after completing significant code changes

**Command:**
- `/feature-dev [description]` - 7-phase guided workflow: Discovery → Exploration → Clarification → Architecture → Implementation → Review → Integration

**Agent Invocation (via Task tool):**

| Agent | When to Invoke | Scope Constraints |
|-------|---------------|-------------------|
| `code-explorer` | Research before changes | Read-only exploration |
| `code-architect` | Architectural decisions | Design only, no implementation |
| `code-reviewer` | After significant changes | Review only, suggest improvements |
