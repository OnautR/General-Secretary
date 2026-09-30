#!/bin/sh
# Runs every headless test. Usage: ./run_tests.sh [--ui] [path-to-godot]
#   --ui  only the visual tests (UI-only changes); the backend tests are needed when game values can change
TESTS="test_economy test_construction test_machinery test_modules test_trade test_industry test_resources test_coldwar test_save_load test_politburo test_map_modes test_ui test_hud"
if [ "${1:-}" = "--ui" ]; then TESTS="test_ui test_hud"; shift; fi
GODOT=${1:-godot}
cd "$(dirname "$0")"
$GODOT --headless --path . --import > /dev/null 2>&1
fail=0
for t in $TESTS; do
  result=$($GODOT --headless --path . -s tests/$t.gd 2>&1 | grep "RESULT")
  echo "$t: $result"
  case "$result" in *PASS*) ;; *) fail=1 ;; esac
done
exit $fail
