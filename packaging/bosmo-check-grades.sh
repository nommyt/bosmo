#!/bin/sh
# Rebuild a short profile test with revisioned edits. Never write to
# the user's working project or overwrite one of their movies.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin"
here=${1:-$(cd "$(dirname "$0")" && pwd)}
here=$(cd "$here" && pwd)
b="$here/Bosmo.app/Contents/MacOS/bosmo"
work=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-grades.XXXXXX")
printf 'Temporary comparison and timing reports are in %s\n' "$work"
cd "$work"
mkdir .bosmo
cp "$here/Originals/Board/.bosmo/"*.json .bosmo/
cp .bosmo/timeline.json start.json
jq '(.clips[0].project) as $shot |
    ($shot.edit.start+400) as $start |
    {revision, ops:(
    [.marks[] | {op:"mark",mark:{frame,remove:true}}] +
    [{op:"trim",index:0,start:$start,end:($start+192)}] +
    [range(1;16) as $i | {op:"split",index:($i-1),frame:($start+12*$i)}] +
    [range(0;16) as $i | {op:"shot",index:$i,changes:{revision:$shot.revision,
        color:($shot.edit.color + {profile:($i%4),mix:100})}}])}' start.json > changes.json
timeline() { "$b" agent timeline "$work" "$@"; }
timeline edit changes.json > shots.json
jq -e '.frames==192 and (.clips|length)==16' shots.json >/dev/null
cp .bosmo/timeline.json saved.json
"$b" studio "$work" 0 --measure 192 --headless-render preview.png > monitor.log
head -1 monitor.log > monitor.json
jq -e '.textures==192 and .render.timing.submitted==0 and (.render.timing.cuts|length)==15' monitor.json >/dev/null
timeline export "$work/Grades.mp4" > export.json
jq -e '.render.frames==192 and .render.timing.submitted==0' export.json >/dev/null
timeline verify "$work/Grades.mp4" --decode > verify.json
# Test both sides of every Mono boundary. HEVC and chroma downsampling
# allow a small nonzero residual even on nominally monochrome scenes.
ffmpeg -nostdin -v error -xerror -hwaccel videotoolbox -i Grades.mp4 -an \
    -vf 'scale=320:180,format=yuv420p,signalstats,metadata=mode=print:key=lavfi.signalstats.SATAVG:file=-' \
    -fps_mode passthrough -f null - > saturation.txt
awk -F= '/SATAVG=/{mono=(int(f/12)%4==3); if((mono && $2>1)||(!mono && $2<2)){print "Unexpected color at frame",f;bad=1} f++}
    END{if(f!=192||bad)exit 1}' saturation.txt
"$b" studio "$work" 42 --color --before-color --headless-render original.png --frames 1 >/dev/null
"$b" studio "$work" 42 --color --headless-render graded.png --frames 1 >/dev/null
cmp saved.json .bosmo/timeline.json
for log in monitor.json export.json;do
    jq -c '.render|{frames,width,height,steady_fps,p95_ns,cuts:(.timing.cuts|length),over_budget:.timing.over_budget}' "$log"
done
printf 'All 192 decoded frames passed the color checks. The saved timeline remained unchanged.\n'
