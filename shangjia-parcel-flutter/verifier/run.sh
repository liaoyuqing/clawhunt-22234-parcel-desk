#!/usr/bin/env bash
# Independent verifier entry point. Requires Flutter 3.24.5 / Dart 3.5.4,
# Node.js 18+, and Python 3.9+ on PATH (or FLUTTER pointing at the SDK).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$HERE/run.py" "$@"
