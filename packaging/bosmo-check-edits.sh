#!/bin/sh
# Run against the Bosmo Cuts test kit. Use independent projects so the test
# never writes to a user's timeline or reuses an export or log name.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
here=${1:-$(cd "$(dirname "$0")" && pwd)}
b="$here/Bosmo.app/Contents/MacOS/bosmo"
work=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-check.XXXXXX")
printf 'Test copies and renders are in %s\n' "$work"
fail() { printf 'Check failed at %s\n' "$1" >&2; exit 1; }
snapshot() {
    mkdir -p "$work/$1/.bosmo"
    cp "$here/Originals/$1/.bosmo/"*.json "$work/$1/.bosmo/"
}
timeline() { "$b" agent timeline "$project" "$@"; }
expect_state() {
    count=0
    until grep -q "\"state\":\"$2\"" "$1" 2>/dev/null; do
        if grep -Eq '"state":"(complete|failed|canceled)"' "$1" 2>/dev/null; then
            grep -q "\"state\":\"$2\"" "$1" && return 0
            tail -1 "$1"
            fail "waiting for $2"
        fi
        count=$((count+1))
        [ "$count" -lt 1800 ] || fail "timeout waiting for $2"
        sleep .1
    done
}

printf 'Checking mode changes, tilt marks, stale edits, undo and redo\n'
snapshot 'Smooth Lab'
project="$work/Smooth Lab"
timeline motion-plan 0 > "$work/tilts.json"
grep -q 'Check steep tilt' "$work/tilts.json" || fail 'tilt detection'
timeline edit "$work/tilts.json" >/dev/null
[ "$(timeline motion-plan 0)" = null ] || fail 'duplicate marker'
if timeline edit "$work/tilts.json" >"$work/stale.txt" 2>&1; then fail 'accepted stale revision'; fi
grep -qi 'revision' "$work/stale.txt" || fail 'wrong stale edit error'
timeline undo 2 >/dev/null
[ "$(timeline markers)" = '[]' ] || fail 'marker undo'
timeline redo 3 >/dev/null
timeline markers >"$work/pins.json"
grep -q '"output":54' "$work/pins.json" || fail 'marker redo'
timeline edit - > /dev/null <<'EOF'
{"revision":4,"ops":[{"op":"stabilize","index":0,"level":4},{"op":"split","index":0,"frame":17028},{"op":"move","index":1,"to":2},{"op":"transition","index":0,"kind":"dissolve","frames":8}]}
EOF
timeline playback 54 26
timeline save-view 0 54 "$project/angle.json" >/dev/null
grep -q '"level":4' "$project/angle.json" || fail 'lost Ride preset'
timeline save-look 0 "$project/color.rosmolook" >/dev/null
timeline edit - >/dev/null <<'EOF'
{"revision":5,"ops":[{"op":"view","index":1,"path":"angle.json","mode":"angle"},{"op":"look","index":1,"path":"color.rosmolook"},{"op":"bank","index":1,"strength":20}]}
EOF
timeline playback 72 15
timeline camera 73 >"$work/camera.json"
timeline scopes 73 >"$work/scopes.json"
timeline seams 1 17111 3 >"$work/seams.json"

printf 'Checking the tracked shot through a Ride and Smooth round trip\n'
snapshot 'Tracking Lab'
project="$work/Tracking Lab"
timeline edit - >/dev/null <<'EOF'
{"revision":1,"ops":[{"op":"stabilize","index":0,"level":4}]}
EOF
timeline playback 96 18
timeline edit - >/dev/null <<'EOF'
{"revision":2,"ops":[{"op":"stabilize","index":0,"level":3}]}
EOF
timeline playback 96 18

printf 'Checking range selection, the tracking worker, rejection and undo\n'
snapshot 'Follow start'
project="$work/Follow start"
lab="$here/Follow Lab"
pack="$here/Bosmo.app/Contents/Resources/Snow.rosmoext"
timeline track-range 1 0 "$lab/Crossing timeline boxes.json" "$pack" >"$work/follow.json"
grep -q '"start":1755,"end":2251' "$work/follow.json" || fail 'timeline box interval'
if timeline track-range 1 1 "$lab/Descent timeline boxes.json" "$pack" >"$work/conflict" 2>&1; then fail 'stale follow'; fi
if timeline track-range 2 1 "$lab/Crossing timeline boxes.json" "$pack" >"$work/outside" 2>&1; then fail 'shot boundary'; fi
timeline playback 27 17
timeline undo 2 >/dev/null
timeline inspect >"$work/undone.json"
if grep -q '"subjects":' "$work/undone.json"; then fail 'range undo'; fi
timeline redo 3 >/dev/null
timeline inspect >"$work/restored.json"
grep -q '"fit":"linear"' "$work/restored.json" || fail 'range redo'
"$b" agent track-range "$lab/Crossing start.bosmo" "$work/Follow.bosmo" "$lab/Crossing boxes.json" "$pack" >"$work/clip.json"
"$b" range-stdin "$work/subject.json" "$pack" "$(cat "$lab/Crossing boxes.json")" <"$lab/Crossing start.bosmo"
grep -Fq -f "$work/subject.json" "$work/Follow.bosmo" || fail 'worker differs from CLI'
printf '%s\n' '[{"frame":45,"left":0.46,"top":0.39,"right":0.54,"bottom":0.61},{"frame":135,"left":0.45,"top":0.35,"right":0.55,"bottom":0.65}]' >"$work/repair.json"
timeline track-range 4 0 "$work/repair.json" "$pack" >"$work/interval.json"
grep -q '"start":1800,"end":1891' "$work/interval.json" || fail 'repair interval'
timeline inspect >"$work/repaired.json"
grep -q '"first":1755,"start":1755,"end":2251' "$work/repaired.json" || fail 'repair lost handles'
timeline playback 103 8
timeline undo 5 >/dev/null
printf 'Checking a background export while changing the saved aspect ratio\n'
snapshot 'Test Drive'
project="$work/Test Drive"
movie="$project/Portrait.mp4"
log="$project/Portrait.jsonl"
timeline export "$movie" --background --progress "$log"
expect_state "$log" rendering
timeline edit - >/dev/null <<'EOF'
{"revision":2,"ops":[{"op":"output","format":0,"size":1}]}
EOF
expect_state "$log" complete
grep -q '"revision":2,"state":"complete"' "$log" || fail 'export changed revision'
"$b" agent timeline "$here/Originals/Test Drive" verify "$movie" --decode
[ "$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$movie")" = '1080,1920' ] || fail 'portrait dimensions'
if timeline export "$movie" >"$work/overwrite.txt" 2>&1; then fail 'movie overwrite'; fi
printf 'Checking cancellation and partial output cleanup\n'
log="$project/Cancel.jsonl"
timeline export "$project/Cancel.mp4" --background --progress "$log"
expect_state "$log" rendering
touch "$log.cancel"
expect_state "$log" canceled
[ ! -e "$project/Cancel.mp4" ] || fail 'published canceled movie'
printf 'Edit and render checks passed. Demo timelines were left in place.\n'
