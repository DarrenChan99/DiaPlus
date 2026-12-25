#!/bin/bash
# Builds ~/Applications/DiaPlus.app: the menu bar companion, with the daypatch
# dylib bundled so it can patch Dia without a compiler.
#
#   ./companion/build.sh               build and install
#   ./companion/build.sh --launch      build, install, and open it
#   ./companion/build.sh --no-install  build only (build/DiaPlus.app; used by CI)
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/build/DiaPlus.app"
DEST="$HOME/Applications/DiaPlus.app"
VERSION="$(cat "$ROOT/VERSION")"
REPO="${DAYPATCH_REPO:-DarrenChan99/DiaPlus}"
# Public key that update downloads must be signed with (see scripts/make-update-key.sh).
UPDATE_KEY="${DAYPATCH_UPDATE_PUBLIC_KEY:-$(cat "$HERE/update-public-key.txt" 2>/dev/null || true)}"

rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"

# The patch itself.
clang -dynamiclib -arch arm64 -fobjc-arc -O2 -Wall -Wno-unused-function \
    -framework AppKit -framework QuartzCore -framework VideoToolbox -framework CoreMedia -lsqlite3 -DDAYPATCH_VERSION="\"$VERSION\"" \
    -o "$OUT/Contents/Resources/daypatch.dylib" "$ROOT"/src/*.m
cp "$ROOT/entitlements.plist" "$OUT/Contents/Resources/"
echo "$VERSION" > "$OUT/Contents/Resources/VERSION"

# The companion.
swiftc -O -swift-version 5 -module-name DiaPlus -target arm64-apple-macos14 \
    -o "$OUT/Contents/MacOS/DiaPlus" "$HERE"/Sources/*.swift

"$OUT/Contents/MacOS/DiaPlus" --make-icon "$OUT/Contents/Resources"

# The on-device AI helper (needs macOS 26 + Xcode's metal compiler; AgentService skips it when absent).
if [[ "$(sw_vers -productVersion | cut -d. -f1)" -lt 26 ]]; then
    echo "note: macOS < 26, building without AI Tabs" >&2
elif ! AGENT_OUT="$("$ROOT/agent/build.sh")"; then
    echo "warning: AI helper failed to build (needs full Xcode in /Applications), building without AI Tabs" >&2
else
    mkdir -p "$OUT/Contents/Helpers"
    cp "$(sed -n 1p <<<"$AGENT_OUT")" "$OUT/Contents/Helpers/diaplus-agent"
    # MLX looks for ../Resources/<SwiftPM bundle>/Contents/Resources/default.metallib from its binary
    # (a metallib next to the binary would break the app's code signature).
    KERNELS="$OUT/Contents/Resources/mlx-swift_Cmlx.bundle/Contents/Resources"
    mkdir -p "$KERNELS"
    cp "$(sed -n 2p <<<"$AGENT_OUT")" "$KERNELS/default.metallib"
    codesign -f -s - --options runtime "$OUT/Contents/Helpers/diaplus-agent"
fi

cat > "$OUT/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>io.github.darrenchan99.diaplus</string>
  <key>CFBundleName</key><string>DiaPlus</string>
  <key>CFBundleExecutable</key><string>DiaPlus</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleURLName</key><string>io.github.darrenchan99.diaplus</string>
    <key>CFBundleURLSchemes</key><array><string>diaplus</string></array>
  </dict></array>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>DayPatchRepo</key><string>$REPO</string>
  <key>DayPatchUpdatePublicKey</key><string>$UPDATE_KEY</string>
</dict></plist>
EOF

codesign -f -s - "$OUT/Contents/Resources/daypatch.dylib"
# Hardened runtime: DYLD_INSERT_LIBRARIES can't inject code that would inherit
# DiaPlus's App Management permission.
codesign -f -s - --options runtime "$OUT"

if [[ "${1:-}" == "--no-install" ]]; then echo "Built: $OUT"; exit 0; fi

if pgrep -fx "$DEST/Contents/MacOS/DiaPlus" >/dev/null; then pkill -fx "$DEST/Contents/MacOS/DiaPlus"; sleep 1; fi
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$OUT" "$DEST"
echo "Built: $DEST"

if [[ "${1:-}" == "--launch" ]]; then open "$DEST"; fi
