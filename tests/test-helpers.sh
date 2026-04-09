#!/usr/bin/env bash
# Shared test utilities for aos plugin E2E tests
#
# Provides: run_claude(), backup/restore_state(), assert_json_key(), fail()
# Every test sources this file and registers a trap for cleanup.

set -euo pipefail

# Path resolution
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Per-test isolation directories (PID-scoped)
WORKSPACE_DIR="/tmp/aos-e2e-$$"
BACKUP_DIR="/tmp/aos-e2e-backup-$$"

# Test counters (used by individual tests with sub-cases)
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# macOS compatibility: prefer gtimeout (coreutils) over timeout
TIMEOUT_CMD="timeout"
if ! command -v timeout &>/dev/null; then
    if command -v gtimeout &>/dev/null; then
        TIMEOUT_CMD="gtimeout"
    else
        echo "WARNING: neither 'timeout' nor 'gtimeout' found — install coreutils: brew install coreutils" >&2
        # Fallback: run without timeout
        TIMEOUT_CMD=""
    fi
fi

# --- Core: run claude with local plugin ---

run_claude() {
    local prompt="$1"
    local max_turns="${2:-25}"
    local timeout_secs="${3:-300}"
    local output_file
    output_file=$(mktemp)

    local cmd_prefix=""
    if [[ -n "$TIMEOUT_CMD" ]]; then
        cmd_prefix="$TIMEOUT_CMD $timeout_secs"
    fi

    if $cmd_prefix bash -c "cd \"$WORKSPACE_DIR\" && claude -p \"$prompt\" --plugin-dir \"$PLUGIN_DIR\" --dangerously-skip-permissions --max-turns $max_turns" > "$output_file" 2>&1; then
        cat "$output_file"
        rm -f "$output_file"
        return 0
    else
        local exit_code=$?
        cat "$output_file"
        rm -f "$output_file"
        return $exit_code
    fi
}

# --- Backup / Restore ---

backup_state() {
    mkdir -p "$BACKUP_DIR" "$WORKSPACE_DIR"

    # Global: snapshot plugin list
    claude plugin list --json > "$BACKUP_DIR/plugins.json" 2>/dev/null || echo "[]" > "$BACKUP_DIR/plugins.json"

    # Local: workspace files that tests may mutate
    for f in .mcp.json .claude/settings.json .env justfile; do
        if [[ -f "$WORKSPACE_DIR/$f" ]]; then
            mkdir -p "$BACKUP_DIR/$(dirname "$f")"
            cp "$WORKSPACE_DIR/$f" "$BACKUP_DIR/$f"
        fi
    done

    # Library.yaml — tracked file in the repo, must restore on crash
    if [[ -f "$PLUGIN_DIR/skills/aos-library/library.yaml" ]]; then
        cp "$PLUGIN_DIR/skills/aos-library/library.yaml" "$BACKUP_DIR/library.yaml"
    fi
}

restore_state() {
    # Restore local workspace files
    for f in .mcp.json .claude/settings.json .env justfile; do
        if [[ -f "$BACKUP_DIR/$f" ]]; then
            mkdir -p "$WORKSPACE_DIR/$(dirname "$f")"
            cp "$BACKUP_DIR/$f" "$WORKSPACE_DIR/$f"
        elif [[ -f "$WORKSPACE_DIR/$f" ]]; then
            # File was created by test but didn't exist before — remove it
            rm -f "$WORKSPACE_DIR/$f"
        fi
    done

    # Restore library.yaml
    if [[ -f "$BACKUP_DIR/library.yaml" ]]; then
        cp "$BACKUP_DIR/library.yaml" "$PLUGIN_DIR/skills/aos-library/library.yaml"
    fi

    # Restore plugin state: re-enable plugins that were disabled for testing
    if [[ -f "$BACKUP_DIR/plugins.json" ]]; then
        restore_plugins
    fi
}

restore_plugins() {
    # Compare current plugin state to backed-up state
    # Re-enable any plugins that were enabled before but are now disabled
    local backup_file="$BACKUP_DIR/plugins.json"
    local current_file
    current_file=$(mktemp)
    claude plugin list --json > "$current_file" 2>/dev/null || echo "[]" > "$current_file"

    # For each plugin that was enabled in backup but isn't now, re-enable it
    # Uses jq to extract enabled plugin sources
    if command -v jq &>/dev/null; then
        local before_enabled after_enabled
        before_enabled=$(jq -r '.[] | select(.enabled==true) | .id' "$backup_file" 2>/dev/null || true)
        after_enabled=$(jq -r '.[] | select(.enabled==true) | .id' "$current_file" 2>/dev/null || true)

        while IFS= read -r plugin_id; do
            [[ -z "$plugin_id" ]] && continue
            if ! echo "$after_enabled" | grep -qF "$plugin_id"; then
                echo "  Restoring plugin: $plugin_id"
                claude plugin enable "$plugin_id" 2>/dev/null || true
            fi
        done <<< "$before_enabled"

        # Also check if any plugins were uninstalled — reinstall them
        local before_ids after_ids
        before_ids=$(jq -r '.[].id' "$backup_file" 2>/dev/null || true)
        after_ids=$(jq -r '.[].id' "$current_file" 2>/dev/null || true)

        while IFS= read -r plugin_id; do
            [[ -z "$plugin_id" ]] && continue
            if ! echo "$after_ids" | grep -qF "$plugin_id"; then
                local source scope
                source=$(jq -r ".[] | select(.id==\"$plugin_id\") | .source // .id" "$backup_file" 2>/dev/null || echo "$plugin_id")
                scope=$(jq -r ".[] | select(.id==\"$plugin_id\") | .scope // \"user\"" "$backup_file" 2>/dev/null || echo "user")
                echo "  Reinstalling plugin: $plugin_id"
                claude plugin install "$source" --scope "$scope" 2>/dev/null || true
                claude plugin enable "$source" 2>/dev/null || true
            fi
        done <<< "$before_ids"
    fi

    rm -f "$current_file"
}

cleanup() {
    rm -rf "$WORKSPACE_DIR" "$BACKUP_DIR"
}

# --- Assertions ---

fail() {
    local msg="$1"
    echo "  FAIL: $msg" >&2
    TESTS_FAILED=$((TESTS_FAILED + 1))
    return 1
}

pass() {
    local msg="$1"
    echo "  PASS: $msg"
    TESTS_PASSED=$((TESTS_PASSED + 1))
}

# Assert a jq query on a JSON file equals an expected value
assert_json_key() {
    local file="$1" query="$2" expected="$3" label="${4:-json assertion}"
    TESTS_RUN=$((TESTS_RUN + 1))

    if [[ ! -f "$file" ]]; then
        fail "$label — file not found: $file"
        return 1
    fi

    local actual
    actual=$(jq -r "$query" "$file" 2>/dev/null) || {
        fail "$label — jq query failed: $query on $file"
        return 1
    }

    if [[ "$actual" == "$expected" ]]; then
        pass "$label"
        return 0
    else
        fail "$label — expected '$expected', got '$actual'"
        return 1
    fi
}

# Assert a jq query returns a non-null, non-empty value
assert_json_exists() {
    local file="$1" query="$2" label="${3:-json exists assertion}"
    TESTS_RUN=$((TESTS_RUN + 1))

    if [[ ! -f "$file" ]]; then
        fail "$label — file not found: $file"
        return 1
    fi

    local actual
    actual=$(jq -r "$query" "$file" 2>/dev/null) || {
        fail "$label — jq query failed: $query on $file"
        return 1
    }

    if [[ -n "$actual" && "$actual" != "null" ]]; then
        pass "$label"
        return 0
    else
        fail "$label — query '$query' returned null/empty"
        return 1
    fi
}

# Assert a file exists
assert_file_exists() {
    local file="$1" label="${2:-file exists}"
    TESTS_RUN=$((TESTS_RUN + 1))
    if [[ -f "$file" ]]; then
        pass "$label"
    else
        fail "$label — file not found: $file"
    fi
}

# Assert a plugin is enabled (state-based, not output-based)
assert_plugin_enabled() {
    local plugin_name="$1" label="${2:-plugin $1 is enabled}"
    TESTS_RUN=$((TESTS_RUN + 1))

    local plugin_json
    plugin_json=$(claude plugin list --json 2>/dev/null) || {
        fail "$label — could not list plugins"
        return 1
    }

    # Check if ANY matching plugin entry is enabled (there may be duplicates across marketplaces)
    local any_enabled
    any_enabled=$(echo "$plugin_json" | jq -r "[.[] | select(.id | startswith(\"${plugin_name}@\")) | .enabled] | any" 2>/dev/null)

    if [[ "$any_enabled" == "true" ]]; then
        pass "$label"
    else
        fail "$label — plugin '$plugin_name' not found or not enabled"
    fi
}

# Export functions for use in test scripts
export -f run_claude
export -f backup_state restore_state restore_plugins cleanup
export -f fail pass assert_json_key assert_json_exists assert_file_exists assert_plugin_enabled
export PLUGIN_DIR WORKSPACE_DIR BACKUP_DIR
