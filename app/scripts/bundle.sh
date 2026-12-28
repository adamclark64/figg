#!/usr/bin/env bash
# Builds figg and wraps the binary in build/Figg.app.
#
#   scripts/bundle.sh            # local build: "figg dev", dev.adamclark.figg.dev
#   FIGG_SIGN_IDENTITY="figg Release Signing" scripts/bundle.sh   # release: dev.adamclark.figg
#   FIGG_CONFIG=Debug scripts/bundle.sh
#
# A local build gets its own bundle ID so it never shares macOS privacy
# permissions with an installed release. macOS keeps one Accessibility (and
# Microphone, Screen Recording) entry per bundle ID, pinned to the signer it
# was granted to. A local build signed with "figg Local Signing" under the
# release's ID took that entry over, and the installed app, signed with
# "figg Release Signing", then showed as allowed but was refused. Only an
# explicit FIGG_SIGN_IDENTITY (the release job) builds the release ID;
# FIGG_BUNDLE_ID overrides either.
#
# Builds with xcodebuild rather than `swift build`: SwiftPM's own resource
# accessor only looks for resource bundles at the .app root (which codesign
# rejects), while Xcode's also checks Contents/Resources.
set -euo pipefail

cd "$(dirname "$0")/.."
CONFIG="${FIGG_CONFIG:-Release}"
# Default to the latest tag so local builds don't think they're outdated
# (the updater compares this against the published latest.json). CI sets FIGG_VERSION.
TAG_VERSION="$(git describe --tags --abbrev=0 2>/dev/null || true)"
VERSION="${FIGG_VERSION:-${TAG_VERSION#v}}"
VERSION="${VERSION:-0.1.0}"
BUILD="${FIGG_BUILD:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
# A stable identity keeps macOS privacy permissions (mic, system audio) across
# rebuilds. Ad-hoc signing ("-") ties them to one exact build, so every
# rebuild has to be re-approved. Create "figg Local Signing" once with
# docs/local-signing.md, or set FIGG_SIGN_IDENTITY.
RELEASE_ID="dev.adamclark.figg"
if [[ -n "${FIGG_SIGN_IDENTITY:-}" ]]; then
  BUNDLE_ID="${FIGG_BUNDLE_ID:-$RELEASE_ID}"
else
  BUNDLE_ID="${FIGG_BUNDLE_ID:-$RELEASE_ID.dev}"
fi
if [[ -z "${FIGG_SIGN_IDENTITY:-}" ]] && security find-identity -p codesigning 2>/dev/null | grep -q '"figg Local Signing"'; then
  FIGG_SIGN_IDENTITY="figg Local Signing"
fi
IDENTITY="${FIGG_SIGN_IDENTITY:--}"
APP="build/Figg.app"

# figg ships for Apple silicon only. An Intel Mac (the release job's runner)
# does not count itself as an arm64 destination, so there the build targets
# any Mac and names the architecture instead.
if [[ "$(uname -m)" == "arm64" ]]; then
  TARGET=(-destination 'platform=macOS,arch=arm64')
else
  TARGET=(-destination 'generic/platform=macOS' ARCHS=arm64 ONLY_ACTIVE_ARCH=NO)
fi
xcodebuild -scheme Figg -configuration "$CONFIG" "${TARGET[@]}" \
  -derivedDataPath .build/xcode -skipPackagePluginValidation -skipMacroValidation -quiet build
# The MCP server Claude Desktop and Claude Code run (Settings, Claude).
xcodebuild -scheme figg-mcp -configuration "$CONFIG" "${TARGET[@]}" \
  -derivedDataPath .build/xcode -skipPackagePluginValidation -skipMacroValidation -quiet build
BIN=".build/xcode/Build/Products/$CONFIG"
# A wrong architecture would only show as an app that will not open.
for name in Figg figg-mcp; do
  ARCH="$(lipo -archs "$BIN/$name")"
  [[ "$ARCH" == "arm64" ]] || { echo "$name was built for '$ARCH', not arm64" >&2; exit 1; }
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Figg" "$APP/Contents/MacOS/Figg"
cp "$BIN/figg-mcp" "$APP/Contents/MacOS/figg-mcp"
# Package resource bundles (GRDB, swift-crypto, swift-transformers).
find "$BIN" -maxdepth 1 -name '*.bundle' -exec cp -R {} "$APP/Contents/Resources/" \;
# Icons; regenerate from Resources/figg-logo.png with: swift scripts/make-icon.swift
cp Resources/AppIcon.icns Resources/MenuBarIcon.png Resources/MenuBarIcon@2x.png "$APP/Contents/Resources/"
# Dictation's start and stop sounds (DictationSound.Source.bundled).
cp -R Resources/Sounds "$APP/Contents/Resources/"
# The fig newton Claude Desktop shows for figg's extension (Settings, Claude).
cp Resources/ClaudeIcon.png "$APP/Contents/Resources/"
sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
if [[ "$BUNDLE_ID" != "$RELEASE_ID" ]]; then
  # A different name too, so the two can be told apart in Privacy & Security.
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" \
    -c "Set :CFBundleName figg dev" -c "Set :CFBundleDisplayName figg dev" "$APP/Contents/Info.plist"
fi

codesign --force --deep --options runtime --timestamp=none \
  --entitlements Resources/Figg.entitlements \
  --sign "$IDENTITY" "$APP"
# --deep gave figg-mcp the app's entitlements (mic, audio). It reads text
# only, so sign it again without them, then reseal the app around it.
codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP/Contents/MacOS/figg-mcp"
codesign --force --options runtime --timestamp=none \
  --entitlements Resources/Figg.entitlements \
  --sign "$IDENTITY" "$APP"

echo "Built $APP ($VERSION build $BUILD, $BUNDLE_ID, signed with '$IDENTITY')"
