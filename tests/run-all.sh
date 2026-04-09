#!/usr/bin/env bash
# aos Plugin E2E Test Suite — runs all test-*.sh files, reports summary
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"

# Parse arguments
VERBOSE=false
SPECIFIC_TEST=""
TIMEOUT=360  # Default 6 minute timeout per test

while [[ $# -gt 0 ]]; do
    case $1 in
        --verbose|-v)
            VERBOSE=true
            shift
            ;;
        --test|-t)
            SPECIFIC_TEST="$2"
            shift 2
            ;;
        --timeout)
            TIMEOUT="$2"
            shift 2
            ;;
        --help|-h)
            echo "Usage: $0 [options]"
            echo ""
            echo "Options:"
            echo "  --verbose, -v        Show full output from each test"
            echo "  --test, -t NAME      Run only the specified test file"
            echo "  --timeout SECONDS    Timeout per test (default: 180)"
            echo "  --help, -h           Show this help"
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

# Check prerequisites
if ! command -v claude &>/dev/null; then
    echo "ERROR: Claude Code CLI not found"
    exit 1
fi

if ! command -v jq &>/dev/null; then
    echo "ERROR: jq not found (required for JSON assertions)"
    exit 1
fi

echo "========================================"
echo " aos Plugin E2E Test Suite"
echo "========================================"
echo ""
echo "Plugin dir: $(cd "$DIR/.." && pwd)"
echo "Test time:  $(date)"
echo "Claude:     $(claude --version 2>/dev/null || echo 'unknown')"
echo ""

# macOS compatibility: prefer gtimeout (coreutils) over timeout
TIMEOUT_CMD="timeout"
if ! command -v timeout &>/dev/null; then
    if command -v gtimeout &>/dev/null; then
        TIMEOUT_CMD="gtimeout"
    else
        echo "WARNING: neither 'timeout' nor 'gtimeout' found — tests will run without timeout"
        TIMEOUT_CMD=""
    fi
fi

# Discover tests
passed=0
failed=0
skipped=0

if [[ -n "$SPECIFIC_TEST" ]]; then
    test_files=("$DIR/$SPECIFIC_TEST")
else
    test_files=("$DIR"/test-*.sh)
fi

for test_file in "${test_files[@]}"; do
    name="$(basename "$test_file")"

    # Skip helper files — they're sourced, not run directly
    [[ "$name" == "test-helpers.sh" ]] && continue

    if [[ ! -f "$test_file" ]]; then
        echo "  [SKIP] $name — not found"
        skipped=$((skipped + 1))
        continue
    fi

    [[ ! -x "$test_file" ]] && chmod +x "$test_file"

    echo "----------------------------------------"
    echo "Running: $name"
    echo "----------------------------------------"

    start_time=$(date +%s)

    if [[ "$VERBOSE" == "true" ]]; then
        if ${TIMEOUT_CMD:+$TIMEOUT_CMD $TIMEOUT} bash "$test_file"; then
            elapsed=$(( $(date +%s) - start_time ))
            echo "  [PASS] $name (${elapsed}s)"
            passed=$((passed + 1))
        else
            exit_code=$?
            elapsed=$(( $(date +%s) - start_time ))
            if [[ $exit_code -eq 124 ]]; then
                echo "  [FAIL] $name (timeout after ${TIMEOUT}s)"
            else
                echo "  [FAIL] $name (${elapsed}s)"
            fi
            failed=$((failed + 1))
        fi
    else
        if output=$(${TIMEOUT_CMD:+$TIMEOUT_CMD $TIMEOUT} bash "$test_file" 2>&1); then
            elapsed=$(( $(date +%s) - start_time ))
            echo "  [PASS] (${elapsed}s)"
            passed=$((passed + 1))
        else
            exit_code=$?
            elapsed=$(( $(date +%s) - start_time ))
            if [[ $exit_code -eq 124 ]]; then
                echo "  [FAIL] (timeout after ${TIMEOUT}s)"
            else
                echo "  [FAIL] (${elapsed}s)"
            fi
            echo ""
            echo "  Output:"
            echo "$output" | sed 's/^/    /'
            failed=$((failed + 1))
        fi
    fi

    echo ""
done

# Summary
echo "========================================"
echo " Results: $passed passed, $failed failed, $skipped skipped"
echo "========================================"

[[ $failed -eq 0 ]]
