#!/usr/bin/env bash
set -euo pipefail

name="${1:-}"
[[ -z "$name" ]] && { echo "Usage: resolve-expertise.sh <name>" >&2; exit 1; }
[[ ! "$name" =~ ^[a-z0-9][a-z0-9_-]*$ ]] && { echo "Invalid name: '${name}'" >&2; exit 1; }

api="${BRAIN_API_URL:-http://localhost:7500}"
curl -sf --max-time 2 "${api}/expertise/${name}" 2>/dev/null
