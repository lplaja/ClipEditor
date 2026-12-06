#!/bin/bash
# Compila ClipEditor.app sin necesidad de abrir Xcode.
# Uso: ./build.sh [--no-open] [--universal]
#   --universal: binario para Intel y Apple Silicon, firma ad hoc y genera ClipEditor-universal.zip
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

compile() {  # $1 = arquitectura, $2 = salida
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
  # Para repartir: firma ad hoc (un certificado de desarrollo personal no vale en otros Mac).
  codesign --force --sign - "$APP"
  rm -f ClipEditor-universal.zip
  ditto -c -k --keepParent "$APP" ClipEditor-universal.zip
  echo "Listo: $PWD/ClipEditor-universal.zip"
  exit 0
fi

IDENT=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development|Developer ID Application/ {print $2; exit}')
if [ -n "${IDENT:-}" ]; then
  codesign --force --sign "$IDENT" "$APP" && echo "Firmado con tu certificado ($IDENT)"
else
  codesign --force --sign - "$APP"
  echo "Firma ad hoc: el permiso de Accesibilidad puede pedirse de nuevo tras cada compilación"
fi
echo "Listo: $PWD/$APP"
if [ "$OPEN" = 1 ]; then open "$APP"; fi
