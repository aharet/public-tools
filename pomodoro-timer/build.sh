#!/bin/bash
set -euo pipefail

# Local build: build.sh [directory]
# Public download: build.sh directory --notarize "Developer ID Application: Name (TEAM)" keychain-profile
source_dir="$(cd "$(dirname "$0")/Source" && pwd)"
output_dir="${1:-$PWD}"
destination="$output_dir/Pomodoro Timer.app"
if (( $# > 1 )); then
    if [[ $# != 4 || $2 != --notarize || ${3:-} != "Developer ID Application: "* || -z ${4:-} ]]; then
        echo 'Usage: build.sh directory --notarize "Developer ID Application: Name (TEAM)" keychain-profile' >&2
        exit 2
    fi
    identity="$3"
    profile="$4"
    destination="$output_dir/Pomodoro-Timer-Mac.zip"
    if ! security find-identity -v -p codesigning | grep -Fq "\"$identity\""; then
        echo "The requested Developer ID Application certificate and private key are unavailable." >&2
        exit 1
    fi
    xcrun --find notarytool >/dev/null
    xcrun --find stapler >/dev/null
fi
if [[ -e "$destination" ]]; then
    echo "Output already exists at $destination." >&2
    exit 1
fi
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
bundle="$scratch/Pomodoro Timer.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$source_dir/Info.plist" "$bundle/Contents/Info.plist"
cp "$source_dir/../Assets/"*.png "$source_dir/../Assets/"*.wav "$bundle/Contents/Resources/"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$scratch/modules}"
for architecture in arm64 x86_64; do
    xcrun swiftc -O -swift-version 5 -target "${architecture}-apple-macos14.0" \
        "$source_dir/Clock.swift" "$source_dir/Reminder.swift" "$source_dir/Views.swift" \
        "$source_dir/Application.swift" "$source_dir/main.swift" -o "$scratch/PomodoroTimer-$architecture"
done
xcrun lipo -create "$scratch/PomodoroTimer-arm64" "$scratch/PomodoroTimer-x86_64" \
    -output "$bundle/Contents/MacOS/PomodoroTimer"
xcrun swift "$source_dir/Icon.swift" "$bundle/Contents/Resources/Dial.icns"
mkdir -p "$output_dir"
if (( $# <= 1 )); then
    codesign --force --sign - --identifier local.andreiharet.stilltimer "$bundle"
    codesign --verify --strict --all-architectures "$bundle"
    ditto "$bundle" "$destination"
    exit 0
fi

codesign --force --sign "$identity" --options runtime --timestamp "$bundle"
codesign --verify --strict --all-architectures "$bundle"
ditto -c -k --keepParent --norsrc "$bundle" "$scratch/submission.zip"
xcrun notarytool submit "$scratch/submission.zip" --keychain-profile "$profile" \
    --wait --output-format plist > "$scratch/result.plist"
submission_id="$(plutil -extract id raw "$scratch/result.plist")"
status="$(plutil -extract status raw "$scratch/result.plist")"
echo "Apple submission $submission_id returned $status."
if [[ "$status" != Accepted ]]; then
    xcrun notarytool log "$submission_id" --keychain-profile "$profile"
    exit 1
fi
xcrun stapler staple "$bundle"
xcrun stapler validate "$bundle"
codesign --verify --strict --all-architectures "$bundle"
spctl --assess --type execute --verbose "$bundle"
# Repackage the app with Apple's ticket so it can be verified offline.
ditto -c -k --keepParent --norsrc "$bundle" "$scratch/release.zip"
mv -n "$scratch/release.zip" "$destination"
test ! -e "$scratch/release.zip"
