#!/bin/bash
# Builds ClipEditor.app without opening Xcode.
# Usage: ./build.sh [--no-open] [--universal]
#   --universal: Intel + Apple Silicon binary, ad hoc signature, and creates ClipEditor-universal.zip
set -euo pipefail
cd "$(dirname "$0")"

OPEN=1
UNIVERSAL=0
for a in "$@"; do
  case "$a" in
    --no-open) OPEN=0 ;;
    --universal) UNIVERSAL=1 ;;
  esac
done

APP="ClipEditor.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

compile() {  # $1 = architecture, $2 = output
  swiftc -parse-as-library -O -swift-version 5 \
    -target "$1-apple-macos13.0" \
    Sources/*.swift -o "$2"
}

if [ "$UNIVERSAL" = 1 ]; then
  TMP="$(mktemp -d)"
  compile arm64  "$TMP/ClipEditor-arm64"
  compile x86_64 "$TMP/ClipEditor-x86_64"
  lipo -create "$TMP/ClipEditor-arm64" "$TMP/ClipEditor-x86_64" -output "$APP/Contents/MacOS/ClipEditor"
  rm -rf "$TMP"
else
  compile "$(uname -m)" "$APP/Contents/MacOS/ClipEditor"
fi

cp Sources/formula.html "$APP/Contents/Resources/"
cp AppIcon.icns "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/Info.plist"

if [ "$UNIVERSAL" = 1 ]; then
  # For distribution: ad hoc signature (a personal development certificate is not valid on other Macs).
  codesign --force --sign - "$APP"
  rm -f ClipEditor-universal.zip
  ditto -c -k --keepParent "$APP" ClipEditor-universal.zip
  echo "Done: $PWD/ClipEditor-universal.zip"
  exit 0
fi

IDENT=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development|Developer ID Application/ {print $2; exit}')
if [ -n "${IDENT:-}" ]; then
  codesign --force --sign "$IDENT" "$APP" && echo "Signed with your certificate ($IDENT)"
else
  codesign --force --sign - "$APP"
  echo "Ad hoc signature: the Accessibility permission may be requested again after each build"
fi
echo "Done: $PWD/$APP"
if [ "$OPEN" = 1 ]; then open "$APP"; fi
