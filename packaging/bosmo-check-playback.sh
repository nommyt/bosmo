#!/bin/sh
# Check the application against read-only snapshots. Run from Finder or
# pass the kit directory as the only argument. All outputs get fresh names.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
here=${1:-$(cd "$(dirname "$0")" && pwd)}
here=$(cd "$here" && pwd)
b="$here/Bosmo.app/Contents/MacOS/bosmo"
source_dir="$here/Originals"
work=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-playback.XXXXXX")
printf 'Reports and temporary renders are in %s\n' "$work"
cd "$work"
export BOSMO_COPY_PREVIEW=0
fail() { printf 'FAILED %s\n' "$1" >&2; exit 1; }
probe() {
    id=$1
    folder=$2
    frame=$3
    n=$4
    mode=$5
    expected=$6
    printf '\n%s   timeline frames %s to %s\n' "$folder" "$frame" "$((frame+n-1))"
    for pre in 0 1; do
        path="$id-$pre"
        BOSMO_PREROLL=$pre "$b" studio "$source_dir/$folder" "$frame" "$mode" "$n" --headless-render "$path.png" >"$path.log"
        head -n 1 "$path.log" >"$path.json"
        cat "$path.json"
        grep -Fq "\"textures\":$n," "$path.json" || fail 'expected a direct Metal image on every frame'
        grep -Fq "\"used\":$((pre*expected))," "$path.json" || fail 'unexpected count of prepared cuts'
        grep -Fq '"discarded":0,' "$path.json" || fail 'a prepared cut failed'
    done
    cmp "$id-0.png" "$id-1.png" || fail "preview changed at $id"
}
probe follow 'Follow Lab' 383 130 --realtime 1
probe board 'Test Drive' 0 252 --realtime 2
probe tilt 'Tilt Lab' 22 234 --realtime 2
probe effects 'Effects Lab' 0 300 --realtime 4
probe cut 'Follow Lab' 394 103 --measure 1
probe dissolve 'Test Drive' 0 87 --measure 1
probe whip 'Test Drive' 125 105 --measure 1
printf '\nComparing all decoded frames and audio samples of the portrait movie\n'
for pre in 0 1; do
    path="export-$pre"
    BOSMO_PREROLL=$pre "$b" agent timeline "$source_dir/Test Drive" export "$work/$path.mp4" >"$path.json"
    cat "$path.json"
    grep -Fq "\"used\":$((2*pre))," "$path.json" || fail 'export decoder preparation'
    "$b" agent timeline "$source_dir/Test Drive" verify "$work/$path.mp4" --decode >"$path.verify.json"
    ffmpeg -v error -xerror -nostdin -i "$path.mp4" -map 0:v:0 -map 0:a:0 -f streamhash -hash sha256 - >"$path.hash"
    cat "$path.hash"
done
cmp export-0.hash export-1.hash || fail 'decoded export differs between runs'
printf 'All seven preview pairs and both decoded streams matched. Inspect late_frames in the four realtime pairs for timing.\n'
