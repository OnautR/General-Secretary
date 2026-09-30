#!/bin/sh
# Renders game screenshots headless (Xvfb + OpenGL) via tools/screenshot.gd.
# Usage (from anywhere inside the project):
#   shot.sh OUT.png [what] [arg] [days] [tab]   one screenshot; arguments as in tools/screenshot.gd
#   shot.sh --set DIR                           the standard set that matches docs/screenshots/game_*.png
set -eu
ROOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
GODOT=${GODOT:-godot}
cd "$ROOT"
[ -d .godot/imported ] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true

shot() {
  out=$1; shift
  timeout 180 xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path . --resolution 1920x1080 \
    --rendering-driver opengl3 -s tools/screenshot.gd -- "$out" "$@" 2>&1 | grep -E "^saved|SCRIPT ERROR|ERROR:" | grep -vE "audio|ERR_CANT_OPEN|status < 0" || true
  [ -s "$out" ] || { echo "FAILED: $out was not written" >&2; return 1; }
}

if [ "${1:-}" = "--set" ]; then
  dir=${2:?usage: shot.sh --set DIR}
  mkdir -p "$dir"
  # name | what | arg   (names match docs/screenshots/game_<name>.png)
  while IFS='|' read -r name what arg; do
    [ -n "$name" ] || continue
    shot "$dir/game_$name.png" $what $arg || echo "  ($name failed)" >&2
  done <<'LIST'
main||
economy|economy|
politburo|pbdemo|
foreign_military|foreign|military
foreign_bloc|foreign|bloc
industry|industry|
resources|resources|
trade|trade|
settings|menu|
region|region|SAX
map|mode|industry
event|event|
LIST
  exit 0
fi

out=${1:?usage: shot.sh OUT.png [what] [arg] [days] [tab]}
shift
shot "$out" "$@"
