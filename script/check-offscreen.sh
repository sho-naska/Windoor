#!/bin/bash
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/windoor-check.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch"/{Sources/Windoor,Tests/WindoorTests}
cp "$root"/Windoor/{SettingsModel,LocalizationManager,LoginItemManager,VisualEffectManager,WindowInteractionEngine}.swift "$scratch/Sources/Windoor/"
cp "$root"/WindoorTests/WindowInteractionEngineTests.swift "$scratch/Tests/WindoorTests/"
cat > "$scratch/Package.swift" <<'MANIFEST'
// swift-tools-version: 5.10
import PackageDescription
let package = Package(name: "WindoorChecks", platforms: [.macOS(.v14)],
    targets: [.target(name: "Windoor"), .testTarget(name: "WindoorTests", dependencies: ["Windoor"])])
MANIFEST
cd "$scratch"
/usr/bin/xcrun swift test --disable-sandbox
/usr/bin/xcrun swiftc Sources/Windoor/{SettingsModel,LocalizationManager,LoginItemManager}.swift "$root/Tests/ShortcutBehavior.swift" -o "$scratch/shortcut-check"
"$scratch/shortcut-check"
