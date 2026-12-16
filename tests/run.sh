#!/usr/bin/env bash
# Import (registers class_name scripts), then run the test suite headless.
set -e
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://tests/run_tests.gd
