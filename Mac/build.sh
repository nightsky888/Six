#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

bundle="dist/Six.app"
contents="$bundle/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources" .build/module-cache
cp examples/library.json "$contents/Resources/library.json"
cat > "$contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Six</string>
<key>CFBundleIdentifier</key><string>org.sixreader.Six</string>
<key>CFBundleName</key><string>Six</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
PLIST

arch="$(uname -m)"
xcrun --sdk macosx swiftc -target "${arch}-apple-macos14" \
  -module-cache-path .build/module-cache Mac/*.swift -o "$contents/MacOS/Six"
codesign --force --sign - "$bundle"
echo "Built $bundle"
