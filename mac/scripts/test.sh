#!/bin/bash
# swift test, with the fixes this Mac needs.
set -euo pipefail
source "$(dirname "$0")/env.sh"
cd "$MAC_DIR"
swift test ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"} "$@"
