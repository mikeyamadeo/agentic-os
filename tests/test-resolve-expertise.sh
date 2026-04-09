#!/usr/bin/env bash
# Unit tests for resolve-expertise.sh (HTTP-only resolver)
# Standalone — no Claude CLI required, runs in seconds.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVER="$SCRIPT_DIR/../scripts/resolve-expertise.sh"

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

pass() { echo "  PASS: $1"; TESTS_PASSED=$((TESTS_PASSED + 1)); }
fail() { echo "  FAIL: $1" >&2; TESTS_FAILED=$((TESTS_FAILED + 1)); }

# --- Setup: mock HTTP server ---
TMPDIR_TEST=$(mktemp -d)
trap 'rm -rf "$TMPDIR_TEST"; [[ -n "${SERVER_PID:-}" ]] && kill "$SERVER_PID" 2>/dev/null || true' EXIT

# Create mock content for the HTTP server
mkdir -p "$TMPDIR_TEST/serve/expertise"
echo "domain: hubspot" > "$TMPDIR_TEST/serve/expertise/hubspot"
echo "domain: expert-factory" > "$TMPDIR_TEST/serve/expertise/expert-factory"

# Start a simple Python HTTP server on a random port
MOCK_PORT=0
for port in 17500 17501 17502 17503; do
  if ! lsof -i :"$port" >/dev/null 2>&1; then
    MOCK_PORT=$port
    break
  fi
done

if [[ $MOCK_PORT -eq 0 ]]; then
  echo "ERROR: Could not find a free port for mock server" >&2
  exit 1
fi

(cd "$TMPDIR_TEST/serve" && python3 -m http.server "$MOCK_PORT" >/dev/null 2>&1) &
SERVER_PID=$!
sleep 0.5

MOCK_URL="http://localhost:${MOCK_PORT}"

echo ""
echo "=== resolve-expertise.sh (HTTP-only) ==="
echo ""

# --- Test 1: Script is executable ---
TESTS_RUN=$((TESTS_RUN + 1))
if [[ -x "$RESOLVER" ]]; then
  pass "script is executable"
else
  fail "script is not executable"
fi

# --- Test 2: No arguments — usage error ---
TESTS_RUN=$((TESTS_RUN + 1))
stderr=$(bash "$RESOLVER" 2>&1 >/dev/null || true)
if [[ "$stderr" == *"Usage:"* ]]; then
  pass "no arguments shows usage"
else
  fail "no arguments — expected 'Usage:', got '$stderr'"
fi

# --- Test 3: Path traversal rejected ---
TESTS_RUN=$((TESTS_RUN + 1))
stderr=$(bash "$RESOLVER" "../etc" 2>&1 >/dev/null || true)
if [[ "$stderr" == *"Invalid name"* ]]; then
  pass "path traversal (../etc) rejected"
else
  fail "path traversal (../etc) — expected 'Invalid name', got '$stderr'"
fi

# --- Test 4: Bare double-dot rejected ---
TESTS_RUN=$((TESTS_RUN + 1))
stderr=$(bash "$RESOLVER" ".." 2>&1 >/dev/null || true)
if [[ "$stderr" == *"Invalid name"* ]]; then
  pass "bare double-dot (..) rejected"
else
  fail "bare double-dot (..) — expected 'Invalid name', got '$stderr'"
fi

# --- Test 5: Uppercase rejected ---
TESTS_RUN=$((TESTS_RUN + 1))
stderr=$(bash "$RESOLVER" "HubSpot" 2>&1 >/dev/null || true)
if [[ "$stderr" == *"Invalid name"* ]]; then
  pass "uppercase name rejected"
else
  fail "uppercase name — expected 'Invalid name', got '$stderr'"
fi

# --- Test 6: HTTP resolution works via mock server ---
TESTS_RUN=$((TESTS_RUN + 1))
output=$(BRAIN_API_URL="$MOCK_URL" bash "$RESOLVER" hubspot 2>/dev/null) || true
if [[ "$output" == "domain: hubspot" ]]; then
  pass "HTTP resolution returns expertise content"
else
  fail "HTTP resolution — expected 'domain: hubspot', got '$output'"
fi

# --- Test 7: Hyphenated name resolves via HTTP ---
TESTS_RUN=$((TESTS_RUN + 1))
output=$(BRAIN_API_URL="$MOCK_URL" bash "$RESOLVER" expert-factory 2>/dev/null) || true
if [[ "$output" == "domain: expert-factory" ]]; then
  pass "hyphenated name resolves via HTTP"
else
  fail "hyphenated name — expected 'domain: expert-factory', got '$output'"
fi

# --- Test 8: Missing domain — exit non-zero, no stdout ---
TESTS_RUN=$((TESTS_RUN + 1))
stdout=$(BRAIN_API_URL="$MOCK_URL" bash "$RESOLVER" nonexistent 2>/dev/null) || true
if [[ -z "$stdout" ]]; then
  pass "missing domain returns empty stdout"
else
  fail "missing domain — expected empty stdout, got '$stdout'"
fi

# --- Test 9: API unreachable — exit non-zero, no stdout ---
TESTS_RUN=$((TESTS_RUN + 1))
stdout=$(BRAIN_API_URL="http://localhost:19999" bash "$RESOLVER" hubspot 2>/dev/null) || true
if [[ -z "$stdout" ]]; then
  pass "unreachable API returns empty stdout"
else
  fail "unreachable API — expected empty stdout, got '$stdout'"
fi

# --- Test 10: BRAIN_API_URL env var is respected ---
TESTS_RUN=$((TESTS_RUN + 1))
output=$(BRAIN_API_URL="$MOCK_URL" bash "$RESOLVER" hubspot 2>/dev/null) || true
output_bad=$(BRAIN_API_URL="http://localhost:19999" bash "$RESOLVER" hubspot 2>/dev/null) || true
if [[ -n "$output" && -z "$output_bad" ]]; then
  pass "BRAIN_API_URL env var is respected"
else
  fail "BRAIN_API_URL — mock='$output', bad='$output_bad'"
fi

# --- Summary ---
echo ""
echo "Results: $TESTS_PASSED/$TESTS_RUN passed, $TESTS_FAILED failed"

if [[ $TESTS_FAILED -gt 0 ]]; then
  exit 1
fi
