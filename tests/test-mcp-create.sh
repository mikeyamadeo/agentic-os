#!/usr/bin/env bash
# Test: .mcp.json missing → /aos-library use creates it with correct entry
#
# This is the safest test — operates entirely in a temp workspace directory.
# No global state mutation.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/test-helpers.sh"

trap 'cleanup' EXIT ERR INT TERM

echo "Test: MCP create — .mcp.json missing → library use creates it"

# Setup: clean workspace, no .mcp.json
mkdir -p "$WORKSPACE_DIR"
rm -f "$WORKSPACE_DIR/.mcp.json"

# Action: install linear MCP server via library
echo "  Running /aos-library use linear ..."
OUTPUT=$(run_claude "/aos-library use linear" 25 300) || true

# Verify: .mcp.json was created with linear entry
assert_file_exists "$WORKSPACE_DIR/.mcp.json" ".mcp.json was created"
assert_json_exists "$WORKSPACE_DIR/.mcp.json" '.mcpServers.linear' "linear entry exists in .mcp.json"

# Check the linear entry has the correct URL
assert_json_key "$WORKSPACE_DIR/.mcp.json" '.mcpServers.linear.url' 'https://mcp.linear.app/mcp' "linear URL is correct"

echo ""
echo "  Results: $TESTS_PASSED passed, $TESTS_FAILED failed out of $TESTS_RUN assertions"

[[ $TESTS_FAILED -eq 0 ]]
