#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
cp tests/Smoke.swift "$temp/main.swift"
xcrun --sdk macosx swiftc Mac/Model.swift Mac/ReviewPDF.swift "$temp/main.swift" -o "$temp/smoke"
"$temp/smoke"
