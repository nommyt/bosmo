#!/bin/sh
# Run in the Bosmo Motion Match kit or pass the kit's directory.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
here=${1:-$(cd "$(dirname "$0")" && pwd)}
here=$(cd "$here" && pwd)
b="$here/Bosmo.app/Contents/MacOS/bosmo"
work=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-match.XXXXXX")
printf 'Test copies and reports are in %s\n' "$work"
command -v jq >/dev/null || { echo 'Install jq to run the automated comparison.';exit 1; }
timeline() { "$b" agent timeline "$project" "$@"; }
ref="$here/Board/Reference-0014.mp4"
for test in Board Ride; do
    if [ "$test" = Board ];then level=3;other=4;else level=4;other=3;fi
    project="$work/$test"
    mkdir -p "$project/.bosmo"
    cp "$here/Originals/$test before/.bosmo/"*.json "$project/.bosmo/"
    rev=$(jq -r .revision "$project/.bosmo/timeline.json")
    profile="$project/Measured.json"
    printf 'Matching 0014 in %s on an independent timeline\n' "$test"
    timeline match-seam 0 "$ref" "$profile" > "$project/Report.json"
    jq -e --argjson level "$level" '.skip==89 and (.heading|length)>10 and
        (.shift>0 and .shift<=0.5) and .after_deg<.before_deg and
        all(.heading[]; (.level // 3)==$level)' "$profile" >/dev/null
    printf '{"revision":%s,"ops":[{"op":"alignment","index":0,"path":"Measured.json"}]}' "$rev" > "$project/apply.json"
    timeline edit "$project/apply.json" >"$project/result.json"
    timeline camera 495 >"$project/matched.json"
    jq -e --argjson level "$level" '.heading_level==$level and .heading_adjustment>0.4 and .seam_shift>0' "$project/matched.json" >/dev/null
    printf '{"revision":%s,"ops":[{"op":"stabilize","index":0,"level":%s}]}' "$((rev+1))" "$other" |
        timeline edit - >/dev/null
    timeline camera 495 | jq -e --argjson level "$level" '.heading_level==$level and .heading_adjustment==0' >/dev/null
    timeline undo "$((rev+2))" >/dev/null
    timeline camera 495 | jq -e --slurpfile old "$project/matched.json" 'del(.revision)==($old[0]|del(.revision))' >/dev/null
    timeline undo "$((rev+3))" >/dev/null
    timeline camera 495 | jq -e '.heading_level==0 and .seam_shift==0' >/dev/null
    timeline redo "$((rev+4))" >/dev/null
    timeline camera 495 | jq -e --slurpfile old "$project/matched.json" 'del(.revision)==($old[0]|del(.revision))' >/dev/null
    if timeline edit "$project/apply.json" >"$project/stale.log" 2>&1; then echo 'Accepted a stale match';exit 1;fi
    grep -qi revision "$project/stale.log"
    cp "$project/.bosmo/timeline.json" "$project/saved.json"
    "$b" studio "$project" 495 --before-match --detail 92 35 --headless-render "$project/before.png" >/dev/null
    "$b" studio "$project" 495 --detail 92 35 --headless-render "$project/after.png" >/dev/null
    cmp "$project/saved.json" "$project/.bosmo/timeline.json"
    jq -c '{level,heading_level,heading_adjustment,seam_shift}' "$project/matched.json"
done
printf 'Checking rejection of a different projection and trim\n'
if timeline match-seam 0 "$here/Panorama/Reference-0055.mp4" "$work/rejected.json" >"$work/rejected.log" 2>&1;then exit 1;fi
test ! -e "$work/rejected.json"
printf 'Both match profiles, mode changes, history and preview checks passed.\n'
