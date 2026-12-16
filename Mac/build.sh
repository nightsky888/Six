#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

bundle="dist/Six.app"
contents="$bundle/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" .build/module-cache .build/Six.iconset
cp examples/library.json "$contents/Resources/library.json"
swift Mac/Icon/render.swift
for size in 16 32 128 256 512; do
 sips -z $size $size .build/icon.png --out ".build/Six.iconset/icon_${size}x${size}.png" >/dev/null
 sips -z $((size*2)) $((size*2)) .build/icon.png --out ".build/Six.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns .build/Six.iconset -o "$contents/Resources/Six.icns"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Six</string>
<key>CFBundleIdentifier</key><string>org.sixreader.Six</string>
<key>CFBundleName</key><string>Six</string>
<key>CFBundleIconFile</key><string>Six</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>1.1</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
PLIST

arch="$(uname -m)"
xcrun --sdk macosx swiftc -O -whole-module-optimization -target "${arch}-apple-macos14" \
  -module-cache-path .build/module-cache Mac/*.swift -o "$contents/MacOS/Six"
codesign --force --sign - "$bundle"
echo "Built $bundle"
