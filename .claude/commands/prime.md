---
description: Prime agent with full AOS context for development, changes, and evaluation
---

# Prime AOS

Read the Core files, run discovery, then read Conditional files for your task area.

## Run

```bash
git ls-files
```

## Core (always read)

@README.md
@expertise.yaml
@.claude-plugin/plugin.json

## Conditional

Read all areas relevant to your task — these are additive.
Cross-cutting tasks (e.g., writing a test for a library feature) should load multiple areas.

### Skills
Each skill lives in `skills/<name>/`. Read `SKILL.md` and the colocated `.yaml` config.
For specific subcommands, also read `cookbook/<command>.md`.

- **aos** — unified onboarding entry point, setup orchestration, workspace infrastructure
- **aos-issue** — issue filing for broken library components, proactive trigger rules
- **aos-library** — catalog management, library commands, component distribution

### Tests
- tests/test-helpers.sh (shared E2E infrastructure — read first)
- The relevant test-*.sh file(s)
- New E2E tests must source test-helpers.sh and register cleanup traps. Unit-style tests (e.g., test-resolve-expertise.sh) may use their own patterns.

### Release
- .claude-plugin/plugin.json (version tracking)

### Templates
- templates/justfile

## Critical Rules

These gate every commit — the pre-commit hook enforces #1:

1. **Version bump required** — any change under `skills/`, `hooks/`, `commands/`, `.claude-plugin/`, `templates/`, or `tests/` must bump `.claude-plugin/plugin.json` version
2. **Run E2E tests** — `./tests/run-all.sh --verbose` must pass before committing tracked file changes
3. **expertise.yaml is source of truth** — when you learn something new about AOS architecture, update `expertise.yaml`, not this prompt

For architectural constraints (hook registration, delegation patterns, gotchas), see `expertise.yaml`.

## Self-Maintenance

If you discover reusable AOS knowledge, update `expertise.yaml` (not this prompt).
If you add/remove/rename a skill or core file, update this prompt's Core or Conditional sections to match.

## Report

State which conditional areas you loaded and confirm readiness.
