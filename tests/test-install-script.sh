#!/usr/bin/env bash
# Unit tests for install.sh (git-clone acquisition script)
# Standalone — no Claude CLI required, runs in seconds.
# Tests prerequisite checks, clone, idempotent re-run, symlink creation,
# migration from old layout, and error reporting.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_SCRIPT="$SCRIPT_DIR/../install.sh"

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

pass() { echo "  PASS: $1"; TESTS_PASSED=$((TESTS_PASSED + 1)); }
fail() { echo "  FAIL: $1" >&2; TESTS_FAILED=$((TESTS_FAILED + 1)); }

# --- Setup ---
TMPDIR_TEST=$(mktemp -d)
trap 'rm -rf "$TMPDIR_TEST"' EXIT

# Helper: create a fake bin dir with claude, git (noop), and essential tools
make_fake_bin() {
    local dir="$1"
    local git_behavior="${2:-noop}"  # noop, clone, fail
    mkdir -p "$dir"
    printf '#!/bin/sh\necho "claude 1.0.0"\n' > "$dir/claude"
    chmod +x "$dir/claude"

    case "$git_behavior" in
        clone)
            cat > "$dir/git" << 'FAKEGIT'
#!/bin/sh
case "$1" in
    clone)
        shift
        target=""
        for arg in "$@"; do
            case "$arg" in
                --quiet|https://*|git@*) ;;
                *) target="$arg" ;;
            esac
        done
        if [ -n "$target" ]; then
            mkdir -p "$target/.git"
            # Create fake skill dirs so symlinks have targets
            mkdir -p "$target/skills/aos" "$target/skills/aos-issue" "$target/skills/aos-library"
        fi
        ;;
esac
FAKEGIT
            ;;
        fail)
            printf '#!/bin/sh\nexit 1\n' > "$dir/git"
            ;;
        *)
            printf '#!/bin/sh\nexit 0\n' > "$dir/git"
            ;;
    esac
    chmod +x "$dir/git"

    for cmd in bash env echo cat mkdir dirname rm ln readlink mv just; do
        cmd_path=$(command -v "$cmd" 2>/dev/null || true)
        [[ -n "$cmd_path" ]] && ln -sf "$cmd_path" "$dir/$cmd"
    done
}

echo ""
echo "=== install.sh ==="
echo ""

# --- Test 1: Script is executable ---
TESTS_RUN=$((TESTS_RUN + 1))
if [[ -x "$INSTALL_SCRIPT" ]]; then
    pass "script is executable"
else
    fail "script is not executable"
fi

# --- Test 2: Missing claude binary → exits with error ---
TESTS_RUN=$((TESTS_RUN + 1))
EMPTY_BIN="$TMPDIR_TEST/empty-bin"
mkdir -p "$EMPTY_BIN"
if command -v git &>/dev/null; then
    ln -sf "$(command -v git)" "$EMPTY_BIN/git"
fi
for cmd in bash env echo mkdir dirname rm ln just; do
    cmd_path=$(command -v "$cmd" 2>/dev/null || true)
    [[ -n "$cmd_path" ]] && ln -sf "$cmd_path" "$EMPTY_BIN/$cmd"
done

output=$(HOME="$TMPDIR_TEST" PATH="$EMPTY_BIN" bash "$INSTALL_SCRIPT" 2>&1) || exit_code=$?
if [[ "${exit_code:-0}" -ne 0 ]] && echo "$output" | grep -q "claude"; then
    pass "missing claude → exits with error message"
else
    fail "missing claude — expected exit 1 with error, got exit=${exit_code:-0}"
fi

# --- Test 3: Missing git binary → exits with error ---
TESTS_RUN=$((TESTS_RUN + 1))
GIT_LESS_BIN="$TMPDIR_TEST/no-git-bin"
mkdir -p "$GIT_LESS_BIN"
printf '#!/bin/sh\necho "claude 1.0.0"\n' > "$GIT_LESS_BIN/claude"
chmod +x "$GIT_LESS_BIN/claude"
for cmd in bash env echo mkdir dirname rm ln just; do
    cmd_path=$(command -v "$cmd" 2>/dev/null || true)
    [[ -n "$cmd_path" ]] && ln -sf "$cmd_path" "$GIT_LESS_BIN/$cmd"
done

output=$(HOME="$TMPDIR_TEST" PATH="$GIT_LESS_BIN" bash "$INSTALL_SCRIPT" 2>&1) || exit_code=$?
if [[ "${exit_code:-0}" -ne 0 ]] && echo "$output" | grep -q "git"; then
    pass "missing git → exits with error message"
else
    fail "missing git — expected exit 1 with error, got exit=${exit_code:-0}"
fi

# --- Test 4: Fresh install → clones repo and creates symlinks ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME="$TMPDIR_TEST/fake-home-fresh"
mkdir -p "$FAKE_HOME"

FAKE_BIN="$TMPDIR_TEST/fake-bin-clone"
make_fake_bin "$FAKE_BIN" "clone"

output=$(HOME="$FAKE_HOME" PATH="$FAKE_BIN" bash "$INSTALL_SCRIPT" 2>&1) || true
if echo "$output" | grep -q "Installed to"; then
    pass "fresh install → reports success"
else
    fail "fresh install — expected 'Installed to' message, got: $output"
fi

# --- Test 5: Symlinks created after fresh install ---
TESTS_RUN=$((TESTS_RUN + 1))
SYMLINKS_OK=true
for skill in aos aos-issue aos-library; do
    if [[ ! -L "$FAKE_HOME/.claude/skills/$skill" ]]; then
        SYMLINKS_OK=false
        break
    fi
done
if [[ "$SYMLINKS_OK" == "true" ]]; then
    pass "symlinks created for all 3 skills"
else
    fail "symlinks not created in $FAKE_HOME/.claude/skills/"
fi

# --- Test 6: Already installed → pulls instead of cloning ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_EXISTING="$TMPDIR_TEST/fake-home-existing"
mkdir -p "$FAKE_HOME_EXISTING/.claude/aos/.git"
mkdir -p "$FAKE_HOME_EXISTING/.claude/aos/skills/aos"
mkdir -p "$FAKE_HOME_EXISTING/.claude/aos/skills/aos-issue"
mkdir -p "$FAKE_HOME_EXISTING/.claude/aos/skills/aos-library"

FAKE_BIN_PULL="$TMPDIR_TEST/fake-bin-pull"
make_fake_bin "$FAKE_BIN_PULL" "noop"

output=$(HOME="$FAKE_HOME_EXISTING" PATH="$FAKE_BIN_PULL" bash "$INSTALL_SCRIPT" 2>&1) || true
if echo "$output" | grep -q "Already installed"; then
    pass "already installed → pulls and reports updated"
else
    fail "already installed — expected 'Already installed' message, got: $output"
fi

# --- Test 7: Pull failure → reports warning ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_FAIL="$TMPDIR_TEST/fake-home-fail"
mkdir -p "$FAKE_HOME_FAIL/.claude/aos/.git"
mkdir -p "$FAKE_HOME_FAIL/.claude/aos/skills/aos"
mkdir -p "$FAKE_HOME_FAIL/.claude/aos/skills/aos-issue"
mkdir -p "$FAKE_HOME_FAIL/.claude/aos/skills/aos-library"

FAKE_BIN_FAIL="$TMPDIR_TEST/fake-bin-fail"
make_fake_bin "$FAKE_BIN_FAIL" "fail"

output=$(HOME="$FAKE_HOME_FAIL" PATH="$FAKE_BIN_FAIL" bash "$INSTALL_SCRIPT" 2>&1) || true
if echo "$output" | grep -q "Update failed"; then
    pass "pull failure → reports warning"
else
    fail "pull failure — expected 'Update failed' message, got: $output"
fi

# --- Test 8: Output includes next step instructions ---
TESTS_RUN=$((TESTS_RUN + 1))
output=$(HOME="$FAKE_HOME_EXISTING" PATH="$FAKE_BIN_PULL" bash "$INSTALL_SCRIPT" 2>&1) || true
if echo "$output" | grep -q "just install"; then
    pass "output includes 'just install' next step"
else
    fail "output missing 'just install' next step instruction"
fi

# --- Test 9: Migration from old layout ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_MIGRATE="$TMPDIR_TEST/fake-home-migrate"
# Old layout: repo at ~/.claude/skills/aos/
mkdir -p "$FAKE_HOME_MIGRATE/.claude/skills/aos/.git"
mkdir -p "$FAKE_HOME_MIGRATE/.claude/skills/aos/skills/aos"
mkdir -p "$FAKE_HOME_MIGRATE/.claude/skills/aos/skills/aos-issue"
mkdir -p "$FAKE_HOME_MIGRATE/.claude/skills/aos/skills/aos-library"

FAKE_BIN_MIGRATE="$TMPDIR_TEST/fake-bin-migrate"
make_fake_bin "$FAKE_BIN_MIGRATE" "noop"

output=$(HOME="$FAKE_HOME_MIGRATE" PATH="$FAKE_BIN_MIGRATE" bash "$INSTALL_SCRIPT" 2>&1) || true
if echo "$output" | grep -q "Migrated"; then
    pass "migration from old layout detected and reported"
else
    fail "migration — expected 'Migrated' message, got: $output"
fi

# --- Test 10: Migration moves repo to new location ---
TESTS_RUN=$((TESTS_RUN + 1))
if [[ -d "$FAKE_HOME_MIGRATE/.claude/aos/.git" ]]; then
    pass "migration moved repo to ~/.claude/aos"
else
    fail "migration — repo not found at $FAKE_HOME_MIGRATE/.claude/aos/"
fi

# --- Test 11: Missing just → exits with error ---
TESTS_RUN=$((TESTS_RUN + 1))
NO_JUST_BIN="$TMPDIR_TEST/no-just-bin"
mkdir -p "$NO_JUST_BIN"
printf '#!/bin/sh\necho "claude 1.0.0"\n' > "$NO_JUST_BIN/claude"
chmod +x "$NO_JUST_BIN/claude"
if command -v git &>/dev/null; then
    ln -sf "$(command -v git)" "$NO_JUST_BIN/git"
fi
for cmd in bash env echo mkdir dirname rm ln readlink mv; do
    cmd_path=$(command -v "$cmd" 2>/dev/null || true)
    [[ -n "$cmd_path" ]] && ln -sf "$cmd_path" "$NO_JUST_BIN/$cmd"
done

FAKE_HOME_NOJUST="$TMPDIR_TEST/fake-home-nojust"
mkdir -p "$FAKE_HOME_NOJUST"
output=$(HOME="$FAKE_HOME_NOJUST" PATH="$NO_JUST_BIN" bash "$INSTALL_SCRIPT" 2>&1) || exit_code=$?
if [[ "${exit_code:-0}" -ne 0 ]] && echo "$output" | grep -q "just"; then
    pass "missing just → exits with error message"
else
    fail "missing just — expected exit 1 with error, got exit=${exit_code:-0}"
fi

# --- Test 12: Home directory guard ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_GUARD="$TMPDIR_TEST/fake-home-guard"
mkdir -p "$FAKE_HOME_GUARD"

FAKE_BIN_GUARD="$TMPDIR_TEST/fake-bin-guard"
make_fake_bin "$FAKE_BIN_GUARD" "clone"

# Run from HOME directory — should be blocked
output=$(HOME="$FAKE_HOME_GUARD" PWD="$FAKE_HOME_GUARD" PATH="$FAKE_BIN_GUARD" bash -c "cd '$FAKE_HOME_GUARD' && PATH='$FAKE_BIN_GUARD' HOME='$FAKE_HOME_GUARD' bash '$INSTALL_SCRIPT'" 2>&1) || exit_code=$?
if [[ "${exit_code:-0}" -ne 0 ]] && echo "$output" | grep -q "home directory"; then
    pass "home directory guard → exits with error"
else
    fail "home directory guard — expected exit 1, got exit=${exit_code:-0}, output: $output"
fi

# --- Test 13: Justfile created after fresh install ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_JF="$TMPDIR_TEST/fake-home-jf"
WORKSPACE_DIR="$TMPDIR_TEST/workspace-jf"
mkdir -p "$FAKE_HOME_JF" "$WORKSPACE_DIR"

FAKE_BIN_JF="$TMPDIR_TEST/fake-bin-jf"
make_fake_bin "$FAKE_BIN_JF" "clone"

output=$(HOME="$FAKE_HOME_JF" PATH="$FAKE_BIN_JF" bash -c "cd '$WORKSPACE_DIR' && bash '$INSTALL_SCRIPT'" 2>&1) || true
if [[ -f "$WORKSPACE_DIR/justfile" ]] && grep -q "^install:" "$WORKSPACE_DIR/justfile"; then
    pass "justfile created with install recipe"
else
    fail "justfile not created or missing install recipe in $WORKSPACE_DIR"
fi

# --- Test 14: Existing justfile not overwritten ---
TESTS_RUN=$((TESTS_RUN + 1))
FAKE_HOME_JF2="$TMPDIR_TEST/fake-home-jf2"
WORKSPACE_DIR2="$TMPDIR_TEST/workspace-jf2"
mkdir -p "$FAKE_HOME_JF2" "$WORKSPACE_DIR2"
echo "# my custom justfile" > "$WORKSPACE_DIR2/justfile"

FAKE_BIN_JF2="$TMPDIR_TEST/fake-bin-jf2"
make_fake_bin "$FAKE_BIN_JF2" "clone"

output=$(HOME="$FAKE_HOME_JF2" PATH="$FAKE_BIN_JF2" bash -c "cd '$WORKSPACE_DIR2' && bash '$INSTALL_SCRIPT'" 2>&1) || true
if grep -q "my custom justfile" "$WORKSPACE_DIR2/justfile" && echo "$output" | grep -q "justfile exists"; then
    pass "existing justfile preserved"
else
    fail "existing justfile was overwritten or skip message missing"
fi

# --- Summary ---
echo ""
echo "Results: $TESTS_PASSED/$TESTS_RUN passed, $TESTS_FAILED failed"

if [[ $TESTS_FAILED -gt 0 ]]; then
    exit 1
fi
