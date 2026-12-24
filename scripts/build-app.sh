#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
config=${CONFIGURATION:-release}
[[ "$config" == release || "$config" == debug ]] || exit 64
if [[ "$config" == release ]]; then
    swift build -c "$config" --product HoldToTask -Xswiftc -gnone -Xswiftc -file-prefix-map -Xswiftc "$PWD=."
else
    swift build -c "$config" --product HoldToTask
fi
bin="$(swift build -c "$config" --show-bin-path)/HoldToTask"
dest="dist/HoldToTask.app/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources"
cp Resources/Info.plist "$dest/Info.plist"
install -m 755 "$bin" "$dest/MacOS/HoldToTask"
if [[ "$config" == release ]]; then
    /usr/bin/strip -S -x "$dest/MacOS/HoldToTask"
fi
cp assets/exit.wav assets/complete.wav "$dest/Resources/"
# An incremental build may still contain the former wake-up cue.
if [[ -f "$dest/Resources/ready.wav" || -L "$dest/Resources/ready.wav" ]]; then
    /bin/unlink "$dest/Resources/ready.wav"
fi
plutil -lint "$dest/Info.plist"
codesign --force --sign - --timestamp=none "dist/HoldToTask.app"
codesign --verify --strict "dist/HoldToTask.app"
echo "$PWD/dist/HoldToTask.app"
