# Workspace Conventions

## Output Path
Agent output goes to `${DEFAULT_AGENT_OUTPUT_PATH}<namespace>/` (default: `./artifacts/<namespace>/`).
A PreToolUse hook enforces this — writes outside the convention are blocked.
Use a namespace subdirectory: plugin name, skill name, or task context.

## Configuration
Single `.env` file at workspace root for all config. No plugin-specific config files.
Key variable: `DEFAULT_AGENT_OUTPUT_PATH` (default: `./artifacts/`)

## Structure
- `.claude/` — skills, agents, commands, hooks (managed by `/aos-library`)
- `archive/` — retired components (excluded from agent searches via `.ignore`)
- `artifacts/` — agent output, organized by namespace
- `projects/` — in-progress work and scratch space
- `repos/` — cloned source repos
- `.env` — all configuration
- `justfile` — launch and library recipes

## Working Directory
Workspace root is home base. Directory-scoped work must not leave CWD changed:
1. Prefer no-cd forms: `git -C repos/aos status`
2. Otherwise subshell: `(cd repos/aos && cmd1 && cmd2)`
3. If persistent `cd` is needed, return to workspace root when scoped work completes

## Principles
- Nothing is required. Check before reading, `mkdir -p` before writing. Degrade gracefully.
- Convention over configuration. Directory naming IS the convention. Follow existing patterns.
