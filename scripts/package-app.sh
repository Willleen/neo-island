#!/bin/zsh
# Ported from open-island (https://github.com/Willleen/open-island),
# scripts/package-app.sh and scripts/launch-dev-app.sh — GPL-3.0, see LICENSE.
# Dropped: hooks/setup helpers, Sparkle + appcast, resource bundles, brand
# icon, smoke launch, notarization and the DMG.
#
# Usage: scripts/package-app.sh
#   NEO_ISLAND_SIGN_IDENTITY  codesign identity (default: ad-hoc "-")
#   NEO_ISLAND_UNIVERSAL=true build arm64 + x86_64
#   NEO_ISLAND_ZIP=true       also write build/NeoIsland.zip

set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "Neo Island packaging runs only on macOS." >&2
    exit 1
fi

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
app_name="${NEO_ISLAND_APP_NAME:-NeoIsland}"
display_name="${NEO_ISLAND_DISPLAY_NAME:-Neo Island}"
bundle_identifier="${NEO_ISLAND_BUNDLE_ID:-dev.neoisland.NeoIsland}"
version="${NEO_ISLAND_VERSION:-0.1.0}"
build_number="${NEO_ISLAND_BUILD_NUMBER:-$(git -C "$repo_root" rev-list --count HEAD 2>/dev/null || echo 1)}"
package_root="${NEO_ISLAND_PACKAGE_ROOT:-$repo_root/build}"
bundle_dir="$package_root/$app_name.app"
zip_path="$package_root/$app_name.zip"
signing_identity="${NEO_ISLAND_SIGN_IDENTITY:--}"

cd "$repo_root"

arch_flags=()
if [[ "${NEO_ISLAND_UNIVERSAL:-false}" == "true" ]]; then
    arch_flags=(--arch arm64 --arch x86_64)
fi

swift build -c release "${arch_flags[@]}" --product NeoIsland
build_bin_dir="$(swift build -c release "${arch_flags[@]}" --show-bin-path)"
app_binary="$build_bin_dir/NeoIsland"

rm -rf "$bundle_dir" "$zip_path"
mkdir -p "$bundle_dir/Contents/MacOS" "$bundle_dir/Contents/Resources"

cp "$app_binary" "$bundle_dir/Contents/MacOS/NeoIsland"
chmod +x "$bundle_dir/Contents/MacOS/NeoIsland"

cat > "$bundle_dir/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>$display_name</string>
    <key>CFBundleExecutable</key>
    <string>NeoIsland</string>
    <key>CFBundleIdentifier</key>
    <string>$bundle_identifier</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>$display_name</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$version</string>
    <key>CFBundleVersion</key>
    <string>$build_number</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Neo Island needs automation access to read what Apple Music or Spotify is playing and to show the selected event in Calendar.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Neo Island shows your upcoming events in the island.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

plutil -lint "$bundle_dir/Contents/Info.plist"

# A real identity gets the hardened runtime and a secure timestamp, both
# required for notarization (as in open-island's package-app.sh).
codesign_flags=()
if [[ "$signing_identity" != "-" ]]; then
    codesign_flags=(--options runtime --timestamp)
fi
codesign --force ${codesign_flags[@]+"${codesign_flags[@]}"} --sign "$signing_identity" "$bundle_dir"
codesign --verify --strict --verbose=2 "$bundle_dir"

if [[ "${NEO_ISLAND_ZIP:-false}" == "true" ]]; then
    ditto -c -k --keepParent "$bundle_dir" "$zip_path"
    echo "Archive: $zip_path"
fi

echo "Bundle: $bundle_dir"
if [[ "$signing_identity" == "-" ]]; then
    echo "Ad-hoc signed (set NEO_ISLAND_SIGN_IDENTITY to use a real identity)."
else
    echo "Signed with identity: $signing_identity"
fi
