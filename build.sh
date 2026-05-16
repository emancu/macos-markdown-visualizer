#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MarkdownViewer"
APP_DIR="build/${APP_NAME}.app"
MACOS_DIR="${APP_DIR}/Contents/MacOS"
RES_DIR="${APP_DIR}/Contents/Resources"
ICONSET_DIR="AppIcon.iconset"

echo "==> Cleaning previous build"
rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${RES_DIR}"

# Regenerate iconset PNGs from SVG only if rsvg-convert is available AND
# the SVG is newer than the iconset. Otherwise use the committed PNGs.
if command -v rsvg-convert >/dev/null 2>&1 && [[ AppIcon.svg -nt "${ICONSET_DIR}/icon_512x512@2x.png" ]]; then
  echo "==> Regenerating icon PNGs from AppIcon.svg"
  for spec in "16:16" "16:32@2x" "32:32" "32:64@2x" "128:128" "128:256@2x" "256:256" "256:512@2x" "512:512" "512:1024@2x"; do
    base="${spec%%:*}"
    rest="${spec##*:}"
    size="${rest%@*}"
    suffix=""
    if [[ "$rest" == *"@2x"* ]]; then suffix="@2x"; fi
    rsvg-convert -w "${size}" -h "${size}" AppIcon.svg \
      -o "${ICONSET_DIR}/icon_${base}x${base}${suffix}.png"
  done
else
  echo "==> Using committed icon PNGs (skipping SVG regeneration)"
fi

echo "==> Building AppIcon.icns"
iconutil -c icns "${ICONSET_DIR}" -o "${RES_DIR}/AppIcon.icns"

echo "==> Copying Info.plist"
cp MarkdownViewer/Info.plist "${APP_DIR}/Contents/Info.plist"

echo "==> Compiling Swift sources"
swiftc -O \
  -o "${MACOS_DIR}/${APP_NAME}" \
  -target arm64-apple-macosx13.0 \
  -sdk "$(xcrun --show-sdk-path)" \
  -framework SwiftUI -framework WebKit -framework AppKit -framework Combine \
  MarkdownViewer/*.swift

echo "==> Touching bundle to refresh Launch Services cache"
touch "${APP_DIR}"

echo ""
echo "✓ Built ${APP_DIR}"
echo ""
echo "Launch with:  open ${APP_DIR}"
echo "Install with: cp -R ${APP_DIR} /Applications/"
