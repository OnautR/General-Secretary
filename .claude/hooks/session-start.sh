#!/bin/bash
# Installs headless-capable Godot and the GDScript linter for Claude Code on the web.
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

GODOT_VERSION="4.3-stable"
GODOT_DIR="$HOME/.local/godot/$GODOT_VERSION"
GODOT_BIN="$GODOT_DIR/Godot_v${GODOT_VERSION}_linux.x86_64"
mkdir -p "$HOME/.local/bin"

if [ ! -x "$GODOT_BIN" ]; then
  mkdir -p "$GODOT_DIR"
  tmp=$(mktemp -d)
  curl -fsSL --retry 4 -o "$tmp/godot.zip" \
    "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip"
  python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$tmp/godot.zip" "$GODOT_DIR"
  chmod +x "$GODOT_BIN"
  rm -rf "$tmp"
fi
ln -sf "$GODOT_BIN" "$HOME/.local/bin/godot"

# gdlint / gdformat for Godot 4
if ! command -v gdlint >/dev/null 2>&1; then
  pip install --quiet --user "gdtoolkit==4.*"
fi

echo "export PATH=\"$HOME/.local/bin:\$PATH\"" >> "$CLAUDE_ENV_FILE"

# Import resources once so tests and scripts can load them
cd "$CLAUDE_PROJECT_DIR"
"$HOME/.local/bin/godot" --headless --path . --import > /dev/null 2>&1 || true
