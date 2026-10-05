#!/bin/sh
# Runs every headless test. Usage: ./run_tests.sh [path-to-godot]
GODOT=${1:-godot}
cd "$(dirname "$0")"
$GODOT --headless --path . --import > /dev/null 2>&1
fail=0
for t in test_economy test_construction test_machinery test_modules test_trade test_industry test_resources test_coldwar test_save_load test_politburo test_principles test_law_passage test_public_opinion test_rival test_race test_plan test_map_modes test_ui test_hud; do
  result=$($GODOT --headless --path . -s tests/$t.gd 2>&1 | grep "RESULT")
  echo "$t: $result"
  case "$result" in *PASS*) ;; *) fail=1 ;; esac
done
exit $fail
