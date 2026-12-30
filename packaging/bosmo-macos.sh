#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
app="${1:-target/Bosmo.app}"
mkdir -p target
blood build -o target/bosmo
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" target/bosmo.iconset
cp target/bosmo "$app/Contents/MacOS/"
cp packaging/bosmo.plist "$app/Contents/Info.plist"
revision=${BOSMO_COMMIT:-$(git rev-parse HEAD 2>/dev/null || echo local)}
plutil -insert BosmoCommit -string "$revision" "$app/Contents/Info.plist"
if [ -n "${GITHUB_RUN_NUMBER:-}" ]; then
    plutil -replace CFBundleVersion -string "10.$GITHUB_RUN_NUMBER.${GITHUB_RUN_ATTEMPT:-1}" "$app/Contents/Info.plist"
fi
cp THIRD_PARTY.md BOSMO*.md licenses/Bloodshot-MIT.txt licenses/osvcut-Apache-2.0.txt "$app/Contents/Resources/"
cp vendor/objc/LICENSE "$app/Contents/Resources/Blood-MIT.txt"
if [ -n "${BOSMO_SNOW_PACK:-}" ]; then
    cp "$BOSMO_SNOW_PACK/Snow.rosmoext" "$app/Contents/Resources/"
    mkdir -p "$app/Contents/Resources/Snow-Match"
    cp "$BOSMO_SNOW_PACK/README.md" "$BOSMO_SNOW_PACK/Apache-2.0.txt" "$app/Contents/Resources/Snow-Match/"
else
    rm -f "$app/Contents/Resources/Snow.rosmoext" "$app/Contents/Resources/Snow-Match/README.md" "$app/Contents/Resources/Snow-Match/Apache-2.0.txt"
fi
for size in 16 32 128 256 512; do
    magick -background none packaging/bosmo.svg -resize "${size}x${size}" "target/bosmo.iconset/icon_${size}x${size}.png"
    magick -background none packaging/bosmo.svg -resize "$((2*size))x$((2*size))" "target/bosmo.iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns target/bosmo.iconset -o "$app/Contents/Resources/bosmo.icns"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
