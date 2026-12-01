#!/bin/bash
# Builds a universal (Apple Silicon + Intel) release Ledge.app into build/.
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHS=(arm64 x86_64)
for arch in "${ARCHS[@]}"; do
    swift build -c release --build-system native --triple "$arch-apple-macosx14.0" 2>&1 \
        | grep -v "has been deprecated" || true
    [[ -x ".build/$arch-apple-macosx/release/Ledge" ]] || { echo "Build failed for $arch" >&2; exit 1; }
done

APP=build/Ledge.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/Ledge" \
    .build/arm64-apple-macosx/release/Ledge .build/x86_64-apple-macosx/release/Ledge
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signature: required for "Open at login" to work.
codesign --force --sign - --timestamp=none "$APP"
"$APP/Contents/MacOS/Ledge" --self-check
echo "Built $APP"
