# aos — Agentic OS

**A forkable starter kit for building your own private Claude Code skill distribution and agentic workspace.**

aos is a meta-skill that distributes other skills. It doesn't contain a marketplace — it gives you the infrastructure to run *your own* private one. Fork this repo, point it at your own skill sources, and you have a private catalog your team can install from on any machine.

## What It Does

**aos** is three Claude Code skills:

- **aos** — unified entry point. Guided setup wizard, workspace infrastructure bootstrap, and component orchestration.
- **aos-library** — manages a catalog of skills, agents, prompts, hooks, plugins, and MCP servers. Pull them on demand into any project.
- **aos-issue** — file GitHub issues when library components aren't working. Proactive detection or explicit `/aos-issue`.

## Fork This Repo

This repo is a template. To actually use it:

1. **Fork** `mikeyamadeo/agentic-os` to your own GitHub account or org (call the fork whatever you want).
2. **Clone** your fork locally.
3. **Search-replace** `mikeyamadeo/agentic-os` → `yourorg/yourrepo` in:
   - `install.sh` / `install.ps1`
   - `README.md`
   - `.claude-plugin/plugin.json` (if you change the plugin name too)
   - `skills/aos-library/cookbook/add.md`
   - `skills/aos-library/cookbook/remove.md`
   - `skills/aos-library/cookbook/audit.md`
   - `skills/aos-issue/SKILL.md`
   - `skills/aos-issue/cookbook/gather.md`
   - `skills/aos-issue/cookbook/file.md`
   - `expertise.yaml`

   Quick sweep: `rg -l 'mikeyamadeo/agentic-os' . | xargs sed -i '' 's|mikeyamadeo/agentic-os|yourorg/yourrepo|g'`

4. **Commit and push** your fork.
5. **Populate** `skills/aos-library/library.yaml` with your own private skill/agent/plugin sources.
6. **Install** from your fork (see below).

This manual sed-replace step will be automated in a future version — see the open issues.

## Prerequisites

- **Claude Code**
- **git**
- **gh** — for the install script
- **just** — command runner (`brew install just`)
- **GitHub SSH key or `GITHUB_TOKEN`** — for accessing private repos in your library

## Getting Started

### Quick Install

After forking and personalizing, run (from your own fork):

**macOS / Linux:**

```bash
gh api repos/yourorg/yourrepo/contents/install.sh -H "Accept: application/vnd.github.raw" | bash
```

**Windows (PowerShell):**

```powershell
gh api repos/yourorg/yourrepo/contents/install.ps1 -H "Accept: application/vnd.github.raw" > "$env:TEMP\aos.ps1"; & "$env:TEMP\aos.ps1"
```

Requires `gh auth login` (one-time).

### Manual Install

```bash
git clone git@github.com:yourorg/yourrepo.git ~/.claude/aos
```

### First-Time Setup

```bash
just install
```

## Usage

### Library — `/aos-library`

```
/aos-library use <name>              # Pull a skill, agent, prompt, hook, plugin, or MCP
/aos-library use <collection>        # Install an entire collection
/aos-library use <team>              # Install a team profile
/aos-library list                    # Show catalog with install status
/aos-library add <details>           # Register a new entry
/aos-library push <name>             # Push local changes to source
/aos-library remove <name>           # Remove from catalog
/aos-library sync                    # Re-pull all installed items
/aos-library search <keyword>        # Find by keyword
```

### Issues — `/aos-issue`

```
/aos-issue                           # File an issue about a failing component
/aos-issue <description>             # File with initial description
```

### Setup & Workspace — `/aos`

```
/aos                                 # Guided setup wizard (workspace + library)
/aos setup <team-name>               # Setup with team pre-selected
/aos workspace                       # Bootstrap workspace infrastructure only
/aos preview                         # Preview what setup would create
/aos archive <path>                  # Archive a component, exclude from agent searches
```

## What Ships in the Template

The template ships with a **minimal** seed catalog — just two Claude Code plugins as examples:

- `plugin-dev@claude-plugins-official`
- `superpowers@obra`

Everything else is empty. You populate `library.yaml`, `workspace.yaml`, collections, and teams with your own stuff.

## Architecture

```
aos/
  skills/
    aos/
      SKILL.md                    # Onboarding orchestrator + workspace infrastructure
      workspace.yaml              # Repos and directory config (empty by default)
      cookbook/                   # Setup wizard steps
    aos-issue/
      SKILL.md                    # Issue filing for broken components
      cookbook/                   # Gather + file procedures
    aos-library/
      SKILL.md                    # Catalog management brain
      library.yaml                # Your catalog (empty by default except 2 example plugins)
      cookbook/                   # Step-by-step guides for each command
  hooks/
    pre-commit                    # Enforces version bump on PRs
  tests/                          # E2E test suite
  templates/
    justfile                      # Workspace justfile template
  expertise.yaml                  # Repo-owned mental model
  justfile                        # CLI shortcuts
```

## How It Works

### Library

The `library.yaml` is a catalog of references — GitHub URLs for skills/agents/prompts/hooks, plugin identifiers, and MCP server configurations. Nothing is fetched until you ask for it. Collections group related entries for batch installation. Teams compose collections for team-specific use cases.

The library supports 6 entry types:
- **Skills, agents, prompts, hooks** — source-based (cloned from GitHub)
- **Plugins** — installed via `claude plugin install` + `claude plugin enable`
- **MCP servers** — configured by upserting into `.mcp.json`

Entries can declare typed dependencies (`bin:`, `env:`) checked before install, and catalog dependencies (`skill:`, `plugin:`, `mcp:`, etc.) auto-installed recursively.

Catalog mutations (add/remove) use a temp-clone pattern: clone your aos fork, modify, push, cleanup. Changes are pulled on next invocation via self-check.

### Workspace

The `workspace.yaml` defines repos to clone into `repos/`. Setup creates the directory structure, copies templates, and writes configuration. Component installation is handled entirely by the aos-library skill.

### Composition Flow

```
/aos setup
  → run /aos workspace
    → clone all repos from workspace.yaml
    → create archive/, artifacts/, .env, .ignore, justfile, .claude/CLAUDE.md
  → show available teams/collections from library.yaml
  → user picks a profile
  → /aos-library use <team>  (installs skills, plugins, MCPs, etc.)
```

## Justfile Shortcuts

```bash
just list                  # List catalog
just use <name>            # Pull a component
just push <name>           # Push changes back
just sync                  # Re-pull all installed items
just search "keyword"      # Search catalog
just install               # Guided setup wizard
just setup                 # Bootstrap infrastructure
```

## Design Principles

- **Private-first**: Built for specialized, competitive-edge agentics. This public repo is a *starter kit* — you run your own private fork.
- **Reference-based**: The catalog stores pointers, not copies. Skills live in their source repos.
- **Pure agent**: No scripts, no build tools. Markdown teaches the agent everything.
- **Git-based updates**: aos self-checks for updates on every invocation via git fetch + pull.
- **Clean separation**: aos owns infrastructure, aos-library owns components.
- **Composable**: Collections group entries, teams compose collections.

## Known Rough Edges (v0.1.0)

- **Fork personalization requires manual sed-replace.** Until fork-aware URL detection lands, forkers must search-replace `mikeyamadeo/agentic-os` across the files listed above.
- **`aos-issue` files to `mikeyamadeo/agentic-os` by default.** After forking, update the sed-replace list above — or leave it pointing at your own fork if that's what you want.
- **`expertise.yaml` has stale framing** from the original private repo. Rewrite deferred.
- **Test fixture coverage is thin** after the strip. Some tests were removed for MVP.

All rough edges are tracked as issues on this repo.
