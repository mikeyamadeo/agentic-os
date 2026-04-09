#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="${HOME}/.claude/aos"
SKILLS_DIR="${HOME}/.claude/skills"

echo ""
echo "  ─── aos ────────────────────────────────"
echo ""

# Detect platform for install hints
if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* || "$(uname -s)" == CYGWIN* ]]; then
  _GIT_HINT="https://git-scm.com/download/win"
  _JUST_HINT="cargo install just (or winget install Casey.Just)"
else
  _GIT_HINT="xcode-select --install"
  _JUST_HINT="brew install just"
fi

# Check prerequisites (all at once so user sees everything they need)
missing=()
command -v claude >/dev/null 2>&1 && echo "  ✓ claude" || { echo "  ✗ claude — https://claude.ai/download"; missing+=("claude"); }
command -v git    >/dev/null 2>&1 && echo "  ✓ git"    || { echo "  ✗ git    — $_GIT_HINT"; missing+=("git"); }
command -v just   >/dev/null 2>&1 && echo "  ✓ just"   || { echo "  ✗ just   — $_JUST_HINT"; missing+=("just"); }

if [[ ${#missing[@]} -gt 0 ]]; then
  echo ""
  echo "  Install missing tools and re-run."
  echo ""
  exit 1
fi

# Guard against installing in home directory
if [ "$PWD" = "$HOME" ]; then
  echo ""
  echo "  ✗ You're in your home directory (~)."
  echo "    cd to where you want your workspace, then re-run."
  echo ""
  exit 1
fi

# Migration: move old layout (repo at ~/.claude/skills/aos/) to new location
if [ -d "${SKILLS_DIR}/aos/.git" ] && [ ! -L "${SKILLS_DIR}/aos" ]; then
  mkdir -p "$(dirname "$REPO_DIR")"
  mv "${SKILLS_DIR}/aos" "$REPO_DIR"
  echo "  ● Migrated from old layout"
fi

# Idempotent — if already cloned, pull latest
if [ -d "$REPO_DIR/.git" ]; then
  if git -C "$REPO_DIR" pull --ff-only --quiet 2>/dev/null; then
    echo "  ● Already installed — updated"
  else
    echo "  ⚠ Update failed (local changes?). Installed version unchanged."
  fi
else
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone https://github.com/mikeyamadeo/agentic-os.git "$REPO_DIR" --quiet || {
    echo "  ✗ Clone failed. Check network/auth."
    exit 1
  }
  echo "  ✓ Installed to ~/.claude/aos"
fi

# Create/update symlinks so Claude Code discovers skills
mkdir -p "$SKILLS_DIR"
# Clean up stale symlinks from pre-rename layout
rm -f "$SKILLS_DIR/library" "$SKILLS_DIR/workspace"
for skill in aos aos-issue aos-library; do
  if [ -d "$SKILLS_DIR/$skill" ] && [ ! -L "$SKILLS_DIR/$skill" ]; then
    echo "  ⚠ ~/.claude/skills/$skill is a directory — skipping symlink"
    continue
  fi
  rm -f "$SKILLS_DIR/$skill"
  if ln -sfn "$REPO_DIR/skills/$skill" "$SKILLS_DIR/$skill" 2>/dev/null; then
    : # symlink created
  else
    # Fallback for Windows (symlinks may require Developer Mode)
    cp -R "$REPO_DIR/skills/$skill" "$SKILLS_DIR/$skill"
  fi
done
echo "  ✓ Skills linked"

# Write starter justfile if one doesn't exist
if [ ! -f "justfile" ]; then
  cat > justfile << 'JUST'
set dotenv-load := true
set windows-shell := ["powershell.exe", "-NoLogo", "-Command"]

# List available commands
default:
    @just --list

# Set up workspace (guided)
install:
    claude --dangerously-skip-permissions --model opus "/aos"

# Update aos to latest version
update:
    git -C ~/.claude/aos pull --ff-only && echo "Updated. Restart your session."
JUST
  echo "  ✓ Wrote justfile"
else
  echo "  ● justfile exists — skipping"
fi

echo ""
echo "  ── next step ─────────────────────────────"
echo ""
echo "  Run from this directory:"
echo ""
echo "    just install"
echo ""
