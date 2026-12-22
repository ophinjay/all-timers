#!/bin/zsh
# Redraws the app icons from the logo and installs every size each platform
# needs. Run from the project root: tool/generate_app_icons.sh
set -euo pipefail

src=assets/icon
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT

mkdir -p "$src"
xcrun swiftc -framework AppKit tool/draw_app_icons.swift -o "$build/draw"
"$build/draw" "$src"

resize() { sips -s format png -z "$2" "$2" "$1" --out "$3" >/dev/null; }

# Android: a plain icon for old versions, and adaptive layers for the rest.
res=android/app/src/main/res
for pair in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
  density=${pair%%:*}
  rest=${pair#*:}
  resize "$src/icon.png" "${rest%%:*}" "$res/mipmap-$density/ic_launcher.png"
  resize "$src/icon_foreground.png" "${rest##*:}" "$res/mipmap-$density/ic_launcher_foreground.png"
done
mkdir -p "$res/mipmap-anydpi-v26"
cat > "$res/mipmap-anydpi-v26/ic_launcher.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
XML
cat > "$res/values/ic_launcher_background.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#FFFFFF</color>
</resources>
XML

# macOS
mac=macos/Runner/Assets.xcassets/AppIcon.appiconset
for size in 16 32 64 128 256 512 1024; do
  resize "$src/icon_macos.png" "$size" "$mac/app_icon_$size.png"
done

echo "App icons updated."
