#!/bin/bash
# Apple silicon community distribution. Never removes quarantine or installs on this Mac.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")/.."
umask 022
[[ "$(uname -m)" == arm64 ]] || { echo "Use an Apple silicon Mac."; exit 1; }
mkdir -p dist
work="$(mktemp -d "$PWD/dist/installer.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
name=HoldToTask-0.3.0-arm64.dmg
if [[ -e "dist/$name" || -L "dist/$name" ]]; then echo "Move the previous image aside first."; exit 1; fi
root="$work/files"
bundle="$root/Install HoldToTask.app"
app="$bundle/Contents"
mkdir -p "$app/MacOS" "$app/Helpers" "$app/Resources" "$root/Notices"
bash scripts/build-app.sh
src=dist/HoldToTask.app
[[ "$(plutil -extract CFBundleShortVersionString raw "$src/Contents/Info.plist")" == 0.3.0 ]]
payload="$app/Helpers/HoldToTask.app"
mkdir -p "$payload/Contents/MacOS" "$payload/Contents/Resources"
install -m 644 "$src/Contents/Info.plist" "$payload/Contents/"
install -m 755 "$src/Contents/MacOS/HoldToTask" "$payload/Contents/MacOS/"
install -m 644 "$src/Contents/Resources/"{complete,exit}.wav "$payload/Contents/Resources/"
codesign --force --sign - --timestamp=none "$payload"
codesign --verify --strict "$payload"
install -m 644 scripts/{login-standby.sh,start.command} "$app/Resources/"
install -m 644 "Installer/Start Here.html" "$root/"
install -m 644 LICENSE "$root/Notices/LICENSE.txt"
install -m 644 THIRD_PARTY_NOTICES.md "$root/Notices/"
# Reuse the versioned bridge model and fixtures. Exclude the CLI dispatch.
sed -e '1d' -e '/^do {$/,$d' scripts/configure-bridge.swift > "$work/Bridge.swift"
grep -q '^func selfTest()' "$work/Bridge.swift"
if grep -q 'CommandLine.arguments' "$work/Bridge.swift"; then exit 1; fi
swiftc -swift-version 5 -O -gnone -file-prefix-map "$PWD=." -target arm64-apple-macosx14.2 -parse-as-library \
    Installer/{Install,Setup,Session,AudioSetup,BridgeSetup,Dependencies}.swift \
    "$work/Bridge.swift" Sources/RemoteCore/AudioCheck.swift -o "$app/MacOS/Setup"
strip -S -x "$app/MacOS/Setup"
python3 - "$app" <<'PY'
import sys,plistlib,pathlib
p=pathlib.Path(sys.argv[1])/'Info.plist'
p.write_bytes(plistlib.dumps(dict(CFBundleExecutable="Setup", CFBundleIdentifier="local.holdtotask.installer",
 CFBundleName="Install HoldToTask", CFBundleDisplayName="Install HoldToTask",CFBundlePackageType="APPL",
 CFBundleVersion="9",CFBundleShortVersionString="0.3.0",LSMinimumSystemVersion="14.2",
 NSHighResolutionCapable=True)))
PY
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --strict --deep "$bundle"
"$app/MacOS/Setup" --self-test
"$payload/Contents/MacOS/HoldToTask" --simulate >/dev/null
python3 - "$root" <<'PY'
import pathlib,sys
for p in pathlib.Path(sys.argv[1]).rglob('*'):
 if p.is_symlink():raise SystemExit("Unexpected link")
 if p.is_file():
  data=p.read_bytes()
  if any(s in data for s in (b'/' + b'Users/',b'/var/' + b'folders/',b'BEGIN PRIVATE KEY')):raise SystemExit("Private data check failed in "+p.name)
PY
hdiutil create -quiet -fs HFS+ -format UDZO -volname "HoldToTask 0.3.0" -srcfolder "$root" "$work/test.dmg"
hdiutil verify -quiet "$work/test.dmg"
mv -n "$work/test.dmg" "dist/$name"
(cd dist && shasum -a 256 "$name" > "$name.sha256")
echo "Built dist/$name"
