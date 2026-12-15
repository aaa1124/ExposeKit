#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP="$ROOT/build/ExposeKit.app"
SWIFT_FLAGS=(-c "$CONFIG")

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    SWIFT_FLAGS+=(--arch arm64 --arch x86_64)
fi

cd "$ROOT"

ARCH_LABEL="native"
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    ARCH_LABEL="universal"
fi
echo "==> Building ExposeKit ($CONFIG $ARCH_LABEL)"
swift build "${SWIFT_FLAGS[@]}"

BIN_DIR="$(swift build "${SWIFT_FLAGS[@]}" --show-bin-path)"
BIN="$BIN_DIR/ExposeKit"
if [[ ! -x "$BIN" ]]; then
    echo "error: built binary not found at $BIN" >&2
    exit 1
fi

SPARKLE_FRAMEWORK="$(find "$ROOT/.build/artifacts" -type d -path '*/Sparkle.xcframework/*/Sparkle.framework' -print -quit 2>/dev/null || true)"
if [[ -z "$SPARKLE_FRAMEWORK" || ! -d "$SPARKLE_FRAMEWORK" ]]; then
    echo "error: Sparkle.framework not found under .build/artifacts; run 'swift package resolve' first" >&2
    exit 1
fi

echo "==> Packaging $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/ExposeKit"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
cp "$ROOT/Resources/Sparkle-LICENSE.txt" "$APP/Contents/Resources/Sparkle-LICENSE.txt"

# ditto preserves the framework's symlinks and executable permissions.
ditto "$SPARKLE_FRAMEWORK" "$APP/Contents/Frameworks/Sparkle.framework"

if ! otool -l "$APP/Contents/MacOS/ExposeKit" | grep -q '@executable_path/../Frameworks'; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/ExposeKit"
fi

echo "==> Ad-hoc signing"
sign_target() {
    codesign --force --sign - --timestamp=none "$1"
}

SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
for xpc in "$SPARKLE"/Versions/B/XPCServices/*.xpc; do
    if [[ -e "$xpc" ]]; then
        sign_target "$xpc"
    fi
done
if [[ -e "$SPARKLE/Versions/B/Updater.app" ]]; then
    sign_target "$SPARKLE/Versions/B/Updater.app"
fi
if [[ -e "$SPARKLE/Versions/B/Autoupdate" ]]; then
    sign_target "$SPARKLE/Versions/B/Autoupdate"
fi
sign_target "$SPARKLE"
sign_target "$APP"

echo "==> Built $APP"
lipo -info "$APP/Contents/MacOS/ExposeKit" 2>/dev/null || true
