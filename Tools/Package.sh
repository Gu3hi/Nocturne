#!/bin/sh
# Build an unsigned iPhone IPA with the Live Activity. Keep the optional Watch
# companion in the source tree, outside the iPhone signing workflow.
set -eu
cd "$(dirname "$0")/.."
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
out="${DERIVED_DATA_PATH:-$PWD/Build/ProductsCache}"
xcodebuild -quiet -project Nocturne.xcodeproj -scheme Nocturne -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$out" -jobs 3 CODE_SIGNING_ALLOWED=NO build
mkdir -p "$temp/Payload" Build
ditto "$out/Build/Products/Release-iphoneos/Nocturne.app" "$temp/Payload/Nocturne.app"
rm -rf "$temp/Payload/Nocturne.app/Watch"
ditto -c -k --keepParent "$temp/Payload" "$temp/Nocturne.ipa"
unzip -tq "$temp/Nocturne.ipa"
python3 - "$temp/Nocturne.ipa" <<'PY'
import sys, zipfile, plistlib
with zipfile.ZipFile(sys.argv[1]) as z:
    root='Payload/Nocturne.app/'
    widget=root+'PlugIns/NocturneLive.appex/'
    phone,live=[plistlib.loads(z.read(n+'Info.plist')) for n in (root,widget)]
    assert phone['NSSupportsLiveActivities']
    assert live['CFBundleIdentifier'] == phone['CFBundleIdentifier']+'.live'
    assert live['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension'
    for key in ['CFBundleVersion','CFBundleShortVersionString']:
        assert live[key] == phone[key]
    assert not any(k.startswith(root+'Watch/') for k in z.namelist())
    for prefix, info in [(root,phone),(widget,live)]:
        assert z.getinfo(prefix+info['CFBundleExecutable']).file_size > 0
        print(info['CFBundleIdentifier'],info['CFBundleShortVersionString'],info['CFBundleVersion'])
PY
cp "$temp/Nocturne.ipa" Build/Nocturne-iPhone-unsigned.ipa
