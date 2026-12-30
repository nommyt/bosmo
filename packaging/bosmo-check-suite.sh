#!/bin/sh
# A failed check must leave useful diagnostics, and must not hide other
# failures. Keep each run in its own private directory for bug reports.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin" LC_ALL=C
here=${1:-$(cd "$(dirname "$0")" && pwd)}
here=$(cd "$here" && pwd)
for tool in ffmpeg ffprobe jq shasum codesign; do
    if ! command -v "$tool" >/dev/null; then
        printf 'Missing %s. Install it and rerun Check all.\n' "$tool" >&2
        exit 1
    fi
done
dir=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-suite.XXXXXX")
printf 'Reports and test renders will be in %s\n' "$dir"
export TMPDIR="$dir"
version=$(plutil -extract CFBundleShortVersionString raw "$here/Bosmo.app/Contents/Info.plist")
printf 'Bosmo %s on %s %s\n' "$version" "$(uname -m)" "$(sw_vers -productVersion)"
printf 'Keep other rendering apps idle until playback finishes.\n'
ok=true
: > "$dir/checks.jsonl"
for name in playback sound grades edits match samples; do
    start=$(date +%s)
    printf 'Checking %s…\n' "$name"
    code=0
    "$here/Check $name.command" >"$dir/$name.log" 2>&1 || code=$?
    elapsed=$(($(date +%s)-start))
    jq -nc --arg name "$name" --argjson code "$code" --argjson seconds "$elapsed" \
        '{name:$name,seconds:$seconds,ok:($code==0),exit:$code,log:($name+".log")}' >>"$dir/checks.jsonl"
    if [ "$code" = 0 ];then
        printf 'Passed %s in %s s\n' "$name" "$elapsed"
    else
        printf 'Failed %s after %s s\n' "$name" "$elapsed" >&2
        tail -10 "$dir/$name.log" >&2
        ok=false
    fi
done
jq -s --arg version "$version" '{version:$version,ok:all(.[];.ok),checks:.}' "$dir/checks.jsonl" >"$dir/report.json"
printf 'Report saved to %s/report.json\n' "$dir"
if [ "$ok" != true ]; then exit 1; fi
printf 'All automated checks passed. See playback.log for frame timing and Start here.md for the hands-on tests.\n'
