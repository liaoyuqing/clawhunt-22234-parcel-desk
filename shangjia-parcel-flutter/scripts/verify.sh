#!/usr/bin/env bash
# Cold-start verification entry point for Linux/macOS/Docker.
# Windows authors can call scripts/verify.py with the same flags.
# Scope: Flutter unit/widget tests + mock API replay/oracle on the public seed
# and a hidden seed, run twice after clearing build and generated data caches.
# Android APK / API 35 emulator / integration_test are NOT run by this script.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$HERE/verify.py" "$@"
