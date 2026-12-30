#!/bin/sh
# Run against copies of the original 0014 example. Decode the audio to
# check actual attenuation, timing, bypass gain and channel placement.
set -eu
export PATH="$PATH:/opt/homebrew/bin:/usr/local/bin" LC_ALL=C
here=${1:-$(cd "$(dirname "$0")" && pwd)}
b="$here/Bosmo.app/Contents/MacOS/bosmo"
work=$(mktemp -d "${TMPDIR:-/tmp}/bosmo-sound.XXXXXX")
printf 'Test mixes and reports are in %s\n' "$work"
cd "$work"
mkdir .bosmo
cp "$here/Originals/Test Drive/.bosmo/"*.json .bosmo/
project=$(pwd)
timeline() { "$b" agent timeline "$project" "$@"; }
fail() { printf 'Failed at %s\n' "$1" >&2; exit 1; }
audio_hash() { ffmpeg -v error -xerror -nostdin -i "$1" -map 0:a:0 -c:a pcm_f32le -f hash -hash sha256 -; }
timeline inspect > start.json
timeline mix "$project/Flat.m4a" > flat.json
timeline edit "$here/Originals/Sound Lab/Duck.json" > change.json
timeline inspect > on.json
timeline mix "$project/Music.m4a" > measured.json
cat measured.json
jq -e '.revision==3 and .reduction.samples==581381 and .reduction.peak_db>8 and
    .reduction.mean_db>1 and .reduction.mean_db<7 and .reduction.suggested_threshold_db<0' measured.json >/dev/null
"$b" monitor-stdin "$project/Monitor.m4a" "$project/cache" <on.json > monitor.json
jq -e '.reused_ramps==0' monitor.json >/dev/null
cmp Music.m4a Monitor.m4a
test "$(wc -c <Monitor.m4a.gain)" -eq 607
jq '.clips[1].volume=19|.output.ducking.threshold_db=-21' on.json > change-mix.json
"$b" monitor-stdin "$project/Reused.m4a" "$project/cache" <change-mix.json > reused.json
jq -e '.reused_ramps==1' reused.json >/dev/null
"$b" mix-stdin "$project/Fresh.m4a" <change-mix.json >/dev/null
cmp Reused.m4a Fresh.m4a
jq '.clips[1].curve[2].speed=0.7' change-mix.json > new-clock.json
"$b" monitor-stdin "$project/Retimed.m4a" "$project/cache" <new-clock.json > retimed.json
jq -e '.reused_ramps==0' retimed.json >/dev/null
"$b" mix-stdin "$project/RetimedFresh.m4a" <new-clock.json >/dev/null
cmp Retimed.m4a RetimedFresh.m4a
printf 'The preview reused the ramp after a gain change and rebuilt it after a timing change.\n'
timeline check-audio > check.json
cat check.json
jq -e '.meter_bins==606 and .silent and .paused and .live_remix and .max_seek_error_ms<100' check.json >/dev/null
timeline export "$project/Sound.mp4" > export.json
timeline verify "$project/Sound.mp4" --decode > verify.json
audio_hash Music.m4a > mix.hash
audio_hash Sound.mp4 > movie.hash
cmp mix.hash movie.hash
audio_hash Flat.m4a > before.hash
if cmp -s before.hash mix.hash; then fail "no music change"; fi
if timeline mix "$project/Music.m4a" > retry.txt 2>&1;then fail "overwrote a mix";fi
cmp Music.m4a Monitor.m4a
timeline undo 3 >undo.json
timeline mix "$project/Undo.m4a" >/dev/null
cmp Flat.m4a Undo.m4a
timeline redo 4 >redo.json
timeline mix "$project/Redo.m4a" >/dev/null
cmp Music.m4a Redo.m4a
cp .bosmo/timeline.json saved.json
printf '%s\n' '{"revision":5,"ops":[{"op":"audio","lane":0,"settings":{"role":"keep"}},{"op":"ducking","settings":{"threshold_db":-61}}]}' >bad.json
if timeline edit bad.json >err.txt 2>&1;then fail "accepted invalid settings";fi
cmp saved.json .bosmo/timeline.json
printf 'Camera mix, preview, live replacement, export and history passed.\n'

# Controlled 3.003 s test. Distinct coherent tones per channel. Outside
# the voice interval, the detector must ignore the bypass pair.
tone() {
    ffmpeg -v error -xerror -nostdin -f lavfi -i "aevalsrc=$1:s=48000:d=$2" -c:a pcm_f32le "$3.wav"
}
tone '0.1*sin(2*PI*1000*t)|0.1*sin(2*PI*1500*t)' 3 music
tone '0.15*sin(2*PI*3000*t)|-0.15*sin(2*PI*3000*t)' 0.6 voice
tone '0.06*sin(2*PI*4000*t)|0.06*sin(2*PI*5000*t)' 3 fx
jq --arg dir "$project" '
    .clips=[.clips[0]] | .clips[0].project.edit.end=(.clips[0].project.edit.start+90) |
    .clips[0].join={kind:"cut",frames:0} | .clips[0].volume=0 | .marks=[] | .captions=[] |
    .music=[{path:($dir+"/music.wav"),duration:3,volume:100},
        {path:($dir+"/voice.wav"),start:0.7,duration:0.6,volume:100,role:"voice"},
        {path:($dir+"/fx.wav"),duration:3,volume:100,role:"keep"}] |
    .output.ducking={depth_db:12,threshold_db:-36,lookahead_ms:20,attack_ms:3,hold_ms:120,release_ms:140}
' on.json > tones.json
"$b" mix-stdin "$project/Tones.m4a" < tones.json > tones-report.json
jq -e '.reduction.samples==144144 and .reduction.peak_db>11.9 and .reduction.peak_db<=12.001' tones-report.json >/dev/null
jq '.music[1].muted=true' tones.json > mute.json
"$b" mix-stdin "$project/Mute.m4a" < mute.json > muted-report.json
jq -e 'has("reduction")|not' muted-report.json >/dev/null
jq 'del(.output.ducking)' mute.json > mute-flat.json
"$b" mix-stdin "$project/MuteFlat.m4a" < mute-flat.json >/dev/null
cmp Mute.m4a MuteFlat.m4a
ffmpeg -v error -xerror -nostdin -i Tones.m4a -ac 2 -ar 48000 -f s16le tones.pcm
# Correlate 10 ms windows with the original waveforms. The windows
# contain whole periods of all five frequencies, including the voice.
od -An -v -t d2 tones.pcm | awk '
function magnitude(sum,amp) {return sum*2/(480*32768*amp)}
function db(x) {return 20*log(x>0.000001?x:0.000001)/log(10)}
function check(value,want,limit) {if(value<want-limit||value>want+limit) bad=1}
BEGIN {w=2*atan2(0,-1)/48000}
{
    for(i=1;i<=NF;i+=2) {
        ms=int(frame/480)*10
        if(ms==300||ms==690||ms==900||ms==1390||ms==2600) {
            left=$i; right=$(i+1); t=frame*w
            m1+=left*sin(1000*t); m2+=right*sin(1500*t)
            v1+=left*sin(3000*t); v2-=right*sin(3000*t)
            fx1+=left*sin(4000*t); fx2+=right*sin(5000*t)
            if(frame%480==479) {
                a=db(magnitude(m1,0.1)); b=db(magnitude(m2,0.1))
                c=magnitude(v1,0.15); d=magnitude(v2,0.15)
                e=db(magnitude(fx1,0.06)); f=db(magnitude(fx2,0.06))
                printf "%4d ms   music %6.2f %6.2f dB   voice %5.3f %5.3f   bypass %5.2f %5.2f dB\n",ms,a,b,c,d,e,f
                goal=(ms==300||ms==2600)?0:-12
                check(a,goal,1); check(b,goal,1)
                check(c,ms==900?1:0,0.04);check(d,ms==900?1:0,0.04)
                check(e,0,0.6);check(f,0,0.6)
                m1=m2=v1=v2=fx1=fx2=0
                seen++
            }
        }
        frame++
    }
}
END {if(bad||seen!=5||frame<144144||frame>=145168)exit 1}
' > tones.txt || { cat tones.txt;fail "stereo tone test"; }
cat tones.txt
printf 'Stereo, lookahead, hold, release, voice mute and bypass checks passed.\n'
