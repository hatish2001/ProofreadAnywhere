#!/bin/bash
set -e

cd "$(dirname "$0")"

APP_NAME="ProofreadAnywhere"
APP_BUNDLE="$APP_NAME.app"

echo "Building..."
swift build -c release

echo "Assembling app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp ".build/release/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp Info.plist "$APP_BUNDLE/Contents/Info.plist"

# Prefer a real signing identity: with ad-hoc signing, macOS invalidates the
# Accessibility permission on every rebuild and you must re-grant it each time.
IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null \
    | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')
if [ -z "$IDENTITY" ]; then
    IDENTITY="-"
    echo "warning: no code-signing identity found; using ad-hoc signing."
    echo "         You will need to re-grant Accessibility permission after every rebuild."
fi

echo "Code signing with: $IDENTITY"
codesign --force --deep --sign "$IDENTITY" "$APP_BUNDLE"

echo "Done: $APP_BUNDLE"
