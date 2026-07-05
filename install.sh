#!/bin/bash
set -e

cd "$(dirname "$0")"

APP_NAME="ProofreadAnywhere"

echo "== ProofreadAnywhere installer =="

# --- Preflight checks ---------------------------------------------------
OS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
if [ "$OS_MAJOR" -lt 26 ]; then
    echo "error: macOS 26 (Tahoe) or later is required (you have $(sw_vers -productVersion))."
    echo "       The app uses Apple's Foundation Models framework, which ships with macOS 26."
    exit 1
fi

if [ "$(uname -m)" != "arm64" ]; then
    echo "error: an Apple Silicon Mac is required (Apple Intelligence does not run on Intel Macs)."
    exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
    echo "error: the Swift toolchain was not found. Install Xcode from the App Store, then run:"
    echo "       sudo xcode-select -s /Applications/Xcode.app"
    exit 1
fi

# --- Build & install ----------------------------------------------------
./build.sh

echo "Installing to /Applications..."
rm -rf "/Applications/$APP_NAME.app"
cp -R "$APP_NAME.app" /Applications/

echo "Launching..."
open "/Applications/$APP_NAME.app"

cat <<'EOF'

== Almost done ==

1. Grant Accessibility permission (required to read and replace selected text):
     System Settings -> Privacy & Security -> Accessibility -> enable ProofreadAnywhere
   If it is not listed, click "+" and add it from /Applications.

2. Make sure Apple Intelligence is ON:
     System Settings -> Apple Intelligence & Siri

3. Select any text in any app and press Option+Cmd+P.

Use the "PA" menu bar icon -> Settings to change the hotkey or the prompt.
EOF
