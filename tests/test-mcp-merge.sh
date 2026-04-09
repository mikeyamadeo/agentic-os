#!/usr/bin/env bash
# Test: Existing .mcp.json entries preserved when library use adds linear
#
# HIGHEST VALUE TEST — the merge case is where destructive bugs hide.
# If library use overwrites instead of merging, users lose their MCP config.
#
# Safe test — operates entirely in temp workspace.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/test-helpers.sh"

trap 'cleanup' EXIT ERR INT TERM

echo "Test: MCP merge — existing entries preserved"

# Setup: workspace with pre-existing .mcp.json containing a custom entry
mkdir -p "$WORKSPACE_DIR"
cat > "$WORKSPACE_DIR/.mcp.json" <<'EOF'
{
  "mcpServers": {
    "custom-server": {
      "command": "npx",
      "args": ["-y", "custom-mcp-server"],
      "env": {
        "API_KEY": "test-key"
      }
    }
  }
}
EOF

# Action: install linear MCP server via library
echo "  Running /aos-library use linear ..."
OUTPUT=$(run_claude "/aos-library use linear" 25 300) || true

# Verify: linear was added
assert_json_exists "$WORKSPACE_DIR/.mcp.json" '.mcpServers.linear' "linear entry was added"
assert_json_key "$WORKSPACE_DIR/.mcp.json" '.mcpServers.linear.url' 'https://mcp.linear.app/mcp' "linear URL is correct"

# Verify: custom-server was preserved (NOT overwritten)
assert_json_key "$WORKSPACE_DIR/.mcp.json" '.mcpServers."custom-server".command' 'npx' "custom-server command preserved"
assert_json_key "$WORKSPACE_DIR/.mcp.json" '.mcpServers."custom-server".env.API_KEY' 'test-key' "custom-server env preserved"

echo ""
echo "  Results: $TESTS_PASSED passed, $TESTS_FAILED failed out of $TESTS_RUN assertions"

[[ $TESTS_FAILED -eq 0 ]]
