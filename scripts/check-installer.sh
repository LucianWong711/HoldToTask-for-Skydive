#!/bin/bash
# Read-only DMG integrity and smoke tests. Never starts a voice or install flow.
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")/.."
name=HoldToTask-0.3.0-arm64.dmg
(cd dist && shasum -a 256 -c "$name.sha256")
hdiutil verify -quiet "dist/$name"
root="$(mktemp -d "$PWD/dist/mount.XXXXXXXX")"
hdiutil attach "dist/$name" -readonly -nobrowse -noautoopen -mountpoint "$root" -quiet
trap 'hdiutil detach -quiet "$root" && rmdir "$root"' EXIT
a="$root/Install HoldToTask.app"
b="$a/Contents/Helpers/HoldToTask.app"
for folder in "$a" "$b"; do
    codesign --verify --deep --strict "$folder"
    p="$folder/Contents/Info.plist"
    test "$(plutil -extract CFBundleShortVersionString raw "$p")" = "0.3.0"
    test "$(lipo -archs "$folder/Contents/MacOS/$(plutil -extract CFBundleExecutable raw "$p")")" = arm64
done
cmp "$root/Start Here.html" "Installer/Start Here.html"
for file in login-standby.sh start.command; do cmp "$a/Contents/Resources/$file" "scripts/$file"; done
for file in complete.wav exit.wav; do cmp "$b/Contents/Resources/$file" "assets/$file"; done
"$a/Contents/MacOS/Setup" --self-test
"$b/Contents/MacOS/HoldToTask" --simulate
echo "Mounted disk image passed read-only verification."
