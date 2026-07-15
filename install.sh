#!/bin/bash
# Installs QLRecipe and registers its Quick Look extension.
set -euo pipefail
cd "$(dirname "$0")"

# Prefer a fresh local build over the committed dist copy.
SRC="build/manual/QLRecipe.app"
[ -d "$SRC" ] || SRC="dist/QLRecipe.app"
[ -d "$SRC" ] || { echo "No built app found. Run ./build_manual.sh first."; exit 1; }

DEST="/Applications/QLRecipe.app"
echo "Installing $SRC -> $DEST"
rm -rf "$DEST"
cp -R "$SRC" "$DEST"

LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
"$LSREG" -f "$DEST"

# Launch once so the system registers the extension, then quit.
open "$DEST"
sleep 3
osascript -e 'quit app "QLRecipe"' 2>/dev/null || true

# Reset Quick Look so the new extension is picked up immediately.
qlmanage -r >/dev/null 2>&1 || true
qlmanage -r cache >/dev/null 2>&1 || true

echo
echo "Installed. Registered Quick Look extension:"
pluginkit -mAvvv -p com.apple.quicklook.preview 2>/dev/null | grep -i recipe || true
echo
echo "Try it: select any .recipe file in Finder and press the space bar."
