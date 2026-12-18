#!/bin/zsh
# Builds Videoer.app (release, with icon), signs it, and installs it to
# /Applications so it can be kept in the Dock.
#
#   scripts/build-app.sh            build + install to /Applications
#   scripts/build-app.sh --no-install   build only (.build/Videoer.app)
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"
APP=".build/Videoer.app"
DEST="/Applications/Videoer.app"
WORK=".build/app-work"

echo "==> Building release binary"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/Videoer"

echo "==> Rendering icon"
rm -rf "$WORK" && mkdir -p "$WORK/AppIcon.iconset"
swift scripts/make-icon.swift "$WORK/icon-1024.png" >/dev/null
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon-1024.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon-1024.png" --out "$WORK/AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$WORK/AppIcon.iconset" -o "$WORK/AppIcon.icns"

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp AppBundle/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/Videoer"
cp "$WORK/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

# Sign with a stable identity so macOS keeps the Camera and Accessibility
# permissions across rebuilds. Falls back to ad-hoc (permissions will be
# asked for again after each rebuild).
IDENTITY="${CODESIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')}"
if [[ -n "$IDENTITY" ]]; then
  echo "==> Signing with: $IDENTITY"
  codesign --force --sign "$IDENTITY" "$APP"
else
  echo "==> No signing identity found, signing ad-hoc"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict "$APP"

if [[ "${1:-}" == "--no-install" ]]; then
  echo "Built $APP"
  exit 0
fi

echo "==> Installing to $DEST"
# Quit a running copy first so it can be replaced.
osascript -e 'tell application id "com.merchistoun.Videoer" to quit' >/dev/null 2>&1 || true
sleep 1
rm -rf "$DEST"
ditto "$APP" "$DEST"
# Make Finder / the Dock pick up the new icon.
touch "$DEST"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true
echo "Installed $DEST"
