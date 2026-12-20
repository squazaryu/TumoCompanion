#!/bin/bash
# Build an UNSIGNED .ipa for TumoCompanion.
# Sign it afterwards with your developer cert via Feather Pro / Sideloadly.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
XCODE="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}/usr/bin/xcodebuild"
PATH="/opt/homebrew/bin:$PATH"
XCODE_JOBS="${XCODE_JOBS:-2}"
XCODE_ARGS=(-project UnleashedCompanion.xcodeproj -scheme UnleashedCompanion)
if [ -n "${TUMO_DERIVED_DATA_PATH:-}" ]; then
  XCODE_ARGS+=(-derivedDataPath "$TUMO_DERIVED_DATA_PATH")
fi

bash scripts/prepare_ios_project.sh

echo "==> Resolving Swift packages"
"$XCODE" -resolvePackageDependencies \
  "${XCODE_ARGS[@]}" >/dev/null

echo "==> Building (Release, iphoneos, unsigned)"
mkdir -p "$ROOT/build"
"$XCODE" build \
  "${XCODE_ARGS[@]}" \
  -sdk iphoneos -configuration Release -destination 'generic/platform=iOS' \
  -jobs "$XCODE_JOBS" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO 2>&1 | tee "$ROOT/build/ipa-build.log"

APP=$("$XCODE" "${XCODE_ARGS[@]}" \
  -sdk iphoneos -configuration Release -showBuildSettings -json 2>/dev/null \
  | python3 -c '
import json
import os
import sys

settings = next(
    (item["buildSettings"] for item in json.load(sys.stdin)
     if item.get("target") == "UnleashedCompanion"),
    None,
)
if settings is None:
    raise SystemExit("UnleashedCompanion build settings not found")
print(os.path.join(settings["TARGET_BUILD_DIR"], settings["FULL_PRODUCT_NAME"]))
')

if [ ! -d "$APP" ] || [ "${APP##*.}" != "app" ]; then
  echo "error: expected UnleashedCompanion.app, got: $APP" >&2
  exit 1
fi
if [ "$(plutil -extract CFBundlePackageType raw "$APP/Info.plist")" != "APPL" ]; then
  echo "error: build product is not an iOS application: $APP" >&2
  exit 1
fi

# Sign nested code first (shared framework, then the Live Activity extension),
# followed by the outer app. Home Screen widgets and their App Group were removed;
# the extension remains because ActivityKit renders Live Activities through it.
echo "==> Ad-hoc signing nested code and app"
APPEX="$APP/PlugIns/UnleashedWidgets.appex"
if [ -d "$APP/Frameworks" ]; then
  for fw in "$APP/Frameworks/"*; do
    [ -e "$fw" ] && codesign --force --sign - --timestamp=none "$fw" >/dev/null 2>&1 || true
  done
fi
if [ -d "$APPEX" ]; then
  codesign --force --sign - --timestamp=none "$APPEX"
fi
codesign --force --sign - --timestamp=none \
  --entitlements "$ROOT/Resources/UnleashedCompanion.entitlements" "$APP"

echo "==> Packaging IPA from $APP"
rm -rf build/ipa
mkdir -p build/ipa/Payload
cp -R "$APP" build/ipa/Payload/

# Always create a new archive. Updating an existing ZIP keeps entries that no
# longer exist in the app bundle, which invalidates the outer code signature.
PACKAGE_DIR=$(mktemp -d "$ROOT/build/.ipa-package.XXXXXX")
CHECK_DIR=$(mktemp -d "$ROOT/build/.ipa-check.XXXXXX")
PACKAGE_IPA="$PACKAGE_DIR/TumoCompanion-unsigned.ipa"
cleanup_ipa_temp() {
  rm -rf "$PACKAGE_DIR" "$CHECK_DIR"
}
trap cleanup_ipa_temp EXIT
( cd build/ipa && zip -qr "$PACKAGE_IPA" Payload )
ditto -x -k "$PACKAGE_IPA" "$CHECK_DIR"
codesign --verify --deep --strict "$CHECK_DIR/Payload/UnleashedCompanion.app"
mv -f "$PACKAGE_IPA" "$ROOT/build/TumoCompanion-unsigned.ipa"
cleanup_ipa_temp
trap - EXIT

echo "==> Done: build/TumoCompanion-unsigned.ipa"
ls -lh build/TumoCompanion-unsigned.ipa
