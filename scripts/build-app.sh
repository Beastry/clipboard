#!/bin/bash
# Build a local Clipboard.app with Xcode Command Line Tools.
# Does not call xcodebuild and does not require Xcode.app.
set -euo pipefail

cd "$(dirname "$0")/.."

XCODE_SELECT_PATH="$(xcode-select -p 2>/dev/null || true)"
echo "xcode-select: ${XCODE_SELECT_PATH:-unavailable}"

if ! command -v swiftc >/dev/null 2>&1; then
  echo "error: swiftc not found. Install Xcode Command Line Tools. Xcode.app is not required." >&2
  exit 1
fi
if ! command -v codesign >/dev/null 2>&1; then
  echo "error: codesign not found. It ships with Xcode Command Line Tools." >&2
  exit 1
fi

echo "swiftc: $(command -v swiftc)"
swiftc --version

SDK=""
if command -v xcrun >/dev/null 2>&1; then
  SDK="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
fi
if [[ -z "$SDK" && -n "$XCODE_SELECT_PATH" ]]; then
  SDK="${XCODE_SELECT_PATH}/SDKs/MacOSX.sdk"
fi
if [[ -z "$SDK" || ! -d "$SDK" ]]; then
  echo "error: macOS SDK not found (${SDK:-unset})." >&2
  exit 1
fi
echo "sdk: $SDK"

if [[ ! -d "$SDK/System/Library/Frameworks/SwiftUI.framework" ]]; then
  echo "error: SwiftUI.framework is not in this SDK, so the skeleton cannot compile with these Command Line Tools." >&2
  exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
  arm64|x86_64) ;;
  *)
    echo "error: unsupported architecture: $ARCH" >&2
    exit 1
    ;;
esac
TARGET="${ARCH}-apple-macos14.0"
echo "target: $TARGET"

APP="build/Clipboard.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Clipboard/Info.plist "$APP/Contents/Info.plist"

# Carbon: Control-Option-V via RegisterEventHotKey (not an event tap).
# ApplicationServices: Accessibility trust check for synthetic Command-V.
# CoreGraphics: CGEvent used to post that keystroke.
SOURCES=(
  Clipboard/ClipboardApp.swift
  Clipboard/ClipboardHistoryStore.swift
  Clipboard/GlobalHotKey.swift
  Clipboard/HistoryPanelView.swift
  Clipboard/PasteboardMonitor.swift
  Clipboard/PasteService.swift
)

swiftc \
  -parse-as-library \
  -swift-version 5 \
  -sdk "$SDK" \
  -target "$TARGET" \
  "${SOURCES[@]}" \
  -framework SwiftUI \
  -framework AppKit \
  -framework Carbon \
  -framework ApplicationServices \
  -framework CoreGraphics \
  -o "$APP/Contents/MacOS/Clipboard"

# Ad-hoc signature for launch on this Mac. This does not use a certificate.
codesign --force --sign - "$APP"

echo "built: $APP"
echo "bundle id: app.beastry.clipboard"
if command -v otool >/dev/null 2>&1; then
  echo "---- otool -L ----"
  otool -L "$APP/Contents/MacOS/Clipboard"
fi
