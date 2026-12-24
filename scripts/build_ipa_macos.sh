#!/usr/bin/env bash
set -euo pipefail

# Local macOS build script for FitFace iOS (SideStore-compatible unsigned ARM64 IPA)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_DIR"
python3 scripts/restore_bundled_assets.py

echo "=== [1/3] Building Release ARM64 FitFaceiOS.app ==="
xcodebuild build \
  -project FitFaceiOS.xcodeproj \
  -scheme FitFaceiOS \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  ARCHS=arm64 \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

APP_PATH="build/DerivedData/Build/Products/Release-iphoneos/FitFaceiOS.app"
test -d "$APP_PATH"

echo "=== [2/3] Verifying ARM64 binary & bundled Project 1 TVA assets ==="
lipo -info "$APP_PATH/FitFaceiOS"
test -f "$APP_PATH/TVA_Loki_TemPad_RW3A.bin" || test -f "$APP_PATH/BundledWatchFaces/TVA_Loki_TemPad_RW3A.bin"

echo "=== [3/3] Packaging FitFace-iOS.ipa ==="
rm -rf build/ipa build/FitFace-iOS.ipa
mkdir -p build/ipa/Payload
cp -R "$APP_PATH" build/ipa/Payload/FitFaceiOS.app
rm -rf build/ipa/Payload/FitFaceiOS.app/_CodeSignature
(cd build/ipa && zip -qry ../FitFace-iOS.ipa Payload)

unzip -t build/FitFace-iOS.ipa > /dev/null
shasum -a 256 build/FitFace-iOS.ipa | tee build/FitFace-iOS.ipa.sha256
echo "DONE: $PROJECT_DIR/build/FitFace-iOS.ipa"
