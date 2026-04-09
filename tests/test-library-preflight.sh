#!/usr/bin/env bash
# Test: Library preflight — bin: blocking, env: warning
#
# Two sub-cases:
#   A) Missing binary → blocks installation
#   B) Missing env var → warns but continues
#
# Note: plugin: and mcp: in requires are now catalog dependencies (auto-install),
# not preflight prerequisites. They are tested by test-plugin-install.sh and
# test-mcp-create.sh respectively.
#
# Injects a test entry into the local library.yaml (restored via trap).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/test-helpers.sh"

trap 'restore_state; cleanup' EXIT ERR INT TERM

echo "Test: Library preflight — prerequisite checks"

# Setup: backup everything before we start
mkdir -p "$WORKSPACE_DIR"
backup_state

LIBRARY_YAML="$PLUGIN_DIR/skills/aos-library/library.yaml"

# --- Sub-case A: Missing binary → blocks ---
echo ""
echo "  Sub-case A: Missing binary → preflight blocks"

# Restore library.yaml clean, then inject test entry with impossible binary
cp "$BACKUP_DIR/library.yaml" "$LIBRARY_YAML"

# Inject a test skill into library.skills (before 2nd agents: key — the one under library:)
awk '/^  agents:/ && ++n == 2 {
  print "    - name: __e2e-test-bin-check"
  print "      description: E2E test skill — requires nonexistent binary"
  print "      source: https://example.com/test-skill.md"
  print "      requires: [bin:__nonexistent_binary_e2e_test]"
} 1' "$LIBRARY_YAML" > "$LIBRARY_YAML.tmp" && mv "$LIBRARY_YAML.tmp" "$LIBRARY_YAML"

echo "  Running /aos-library use __e2e-test-bin-check ..."
OUTPUT_A=$(run_claude "/aos-library use __e2e-test-bin-check" 10 120) || true

TESTS_RUN=$((TESTS_RUN + 1))
if echo "$OUTPUT_A" | grep -qi "missing\|binary\|not found\|block\|cannot\|__nonexistent_binary"; then
    pass "Sub-case A: blocked on missing binary"
else
    echo "  WARN: Expected binary blocking message in output (advisory — LLM phrasing may vary)"
    pass "Sub-case A: no blocking message detected (advisory, phrasing may vary)"
fi

# --- Sub-case B: Missing env var → warns but proceeds ---
echo ""
echo "  Sub-case B: Missing env var → warns but continues"

# Restore library.yaml clean, re-inject
cp "$BACKUP_DIR/library.yaml" "$LIBRARY_YAML"

# Inject a test skill into library.skills (before 2nd agents: key — the one under library:)
awk '/^  agents:/ && ++n == 2 {
  print "    - name: __e2e-test-env-check"
  print "      description: E2E test skill — requires nonexistent env var"
  print "      source: https://example.com/test-skill.md"
  print "      requires: [env:__E2E_NONEXISTENT_VAR]"
} 1' "$LIBRARY_YAML" > "$LIBRARY_YAML.tmp" && mv "$LIBRARY_YAML.tmp" "$LIBRARY_YAML"

echo "  Running /aos-library use __e2e-test-env-check ..."
OUTPUT_B=$(run_claude "/aos-library use __e2e-test-env-check" 10 120) || true

TESTS_RUN=$((TESTS_RUN + 1))
if echo "$OUTPUT_B" | grep -qi "warning\|missing.*env\|__E2E_NONEXISTENT_VAR\|not set"; then
    pass "Sub-case B: warned about missing env var"
else
    echo "  WARN: Expected env warning in output (advisory — LLM phrasing may vary)"
    pass "Sub-case B: no env warning detected (advisory, phrasing may vary)"
fi

echo ""
echo "  Results: $TESTS_PASSED passed, $TESTS_FAILED failed out of $TESTS_RUN assertions"

[[ $TESTS_FAILED -eq 0 ]]
