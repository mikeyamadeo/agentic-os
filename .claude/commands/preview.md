---
description: Preview what /aos workspace would create — validates workspace.yaml and library.yaml changes before pushing
---

# Preview Workspace Target State

Read the configuration files from the local repo, resolve the full target state, and render it as a tree. **Read-only — no files are created, cloned, or modified.**

This command uses the same resolution logic as the workspace preview cookbook but reads from the **repo working tree** instead of the installed plugin.

## Configuration Files

@skills/aos/workspace.yaml
@skills/aos-library/library.yaml

## Resolution Logic

Follow the steps in the preview cookbook for resolution and rendering:

@skills/aos/cookbook/preview.md

## Path Overrides

When following the cookbook steps, use these local repo paths instead of plugin-relative paths:

| Cookbook says | Use instead |
|---|---|
| `workspace.yaml` (colocated with skill) | `skills/aos/workspace.yaml` (already loaded above) |
| `library.yaml` (sibling skill directory) | `skills/aos-library/library.yaml` (already loaded above) |
| `templates/` relative to plugin root | `templates/` relative to repo root |
| `scripts/` relative to plugin root | `scripts/` relative to repo root |

## Execute

Run the preview cookbook steps using the loaded configuration and path overrides.
