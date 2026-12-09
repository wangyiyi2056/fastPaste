#!/bin/bash
set -euo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." >/dev/null && pwd)"
build_dir="$project_dir/build"
app_name=fastPaste
mkdir -p "$build_dir"

staging_dir="$(mktemp -d "$build_dir/.fastpaste.XXXXXXXX")"
trap 'rm -rf "$staging_dir"' EXIT

app="$staging_dir/$app_name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$project_dir/Resources/Info.plist" "$app/Contents/Info.plist"
cp "$project_dir/LICENSE" "$app/Contents/Resources/LICENSE.txt"
/usr/bin/plutil -lint "$app/Contents/Info.plist"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
swift_options=(-sdk "$sdk" -swift-version 5 -module-cache-path "$build_dir/module-cache")

xcrun --sdk macosx swiftc "${swift_options[@]}" \
    "$project_dir/Scripts/DrawIcon.swift" -o "$staging_dir/draw-icon"
"$staging_dir/draw-icon" "$app/Contents/Resources/AppIcon.icns"

binaries=()
for architecture in arm64 x86_64; do
    executable="$staging_dir/$app_name-$architecture"
    xcrun --sdk macosx swiftc "${swift_options[@]}" \
        -target "$architecture-apple-macosx13.0" \
        -module-name "$app_name" -O -whole-module-optimization \
        "$project_dir"/Sources/*.swift -o "$executable"
    binaries+=("$executable")
done
app_executable="$app/Contents/MacOS/$app_name"
xcrun lipo -create "${binaries[@]}" -output "$app_executable"
xcrun lipo "$app_executable" -verify_arch arm64
xcrun lipo "$app_executable" -verify_arch x86_64

/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict --all-architectures "$app"

destination="$build_dir/$app_name.app"
rm -rf "$destination"
mv "$app" "$destination"
printf '%s\n' "$destination"
