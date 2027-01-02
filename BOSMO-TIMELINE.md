# Bosmo timelines

## Playback across edits

Press Space to play through a cut. Adjacent source ranges with the same recording, optical flow setting, LUT and shader variant keep both lens streams and flow history. A different profile or exposure can reuse the compiled shader and refresh only the color transform at the cut. Changing LUT files or switching between direct and compiled grading needs a new setup. Jumping within the same recording can reuse calibration and grading while a worker seeks the next decoder. A new setup or overlap also gets a separate rendering pipeline and the first seam calculation. The foreground still applies current camera moves, color, captions, effects and transitions.

The worker starts up to 80 output frames ahead and prepares one incoming shot at a time. Starting playback close to a cut, very short shots, or very slow storage may still cause a wait. After a large seek, pause, project switch or edit, stale jobs cannot replace current media. A failed preparation falls back to opening at the cut, so playback can report the original media error. Disabling the worker with `BOSMO_PREROLL=0` is useful when [checking a seam or timing regression](BOSMO-BENCHMARKS.md#checking-cuts-in-bosmo-024).

See [reference matching](BOSMO-ALIGNMENT.md) for the `match-seam` command, revisioned `alignment` edits, remembered camera trims and per-shot heading curves.

See [subject tracking](BOSMO-TRACKING.md) for box selection, guided reacquisition and trimming a follow. Use `timeline DIR track-range` for a repair specified by output-frame boxes and `timeline DIR guide-range` for a source-frame path.

Keep a sequence in an ordinary local directory. The editor stores the current document at `.bosmo/timeline.json` inside it. Source recordings and LUTs stay in place. Build for [Linux](BOSMO.md#build-on-linux) or [macOS](BOSMO.md#build-on-macos) first. The examples assume the current directory contains `Lift.rosmo` and `Ride.rosmo`.

## Make a sequence

```sh
b=/absolute/path/to/target/bosmo
mkdir "Lift to run"
p="$PWD/Lift to run"
"$b" agent timeline "$p" edit - <<'JSON'
{"revision":0,"ops":[
  {"op":"add","project":"Lift.rosmo","start":110,"end":279},
  {"op":"add","project":"Ride.rosmo","start":7912,"end":8545},
  {"op":"transition","index":0,"kind":"dissolve","frames":14},
  {"op":"caption","cue":{"start":90,"end":170,"text":"Under the lift",
    "style":{"look":"box","size":6,"y":23}}},
  {"op":"mark","mark":{"frame":162,"label":"Check join","color":"mint"}},
  {"op":"output","format":0,"size":2}
]}
JSON
"$b" agent timeline "$p" inspect
"$b" timeline "$p" markers
"$b" timeline "$p" map > "$p/Source frames.csv"
"$b" timeline "$p" camera 162 0
"$b" timeline "$p" camera 162 1
"$b" timeline "$p" still 162 "$p/Join.png"
"$b" timeline "$p" playback 0 788
"$b" agent timeline "$p" seams 1 7912 633 > ride-seams.json
"$b" timeline "$p" srt "$p/Titles.srt"
"$b" timeline "$p" export
```

For two 30000/1001 sources the example renders 169 + 633 − 14 = 788 frames. A still uses preview dimensions. Export uses the selected delivery size and defaults to `Timeline-bosmo.mp4` inside the project. Pass a fresh MP4 filename to export another version. Render commands never replace an existing movie or PNG.

To start from a saved Rosmo edit instead, create an empty directory and run `"$b" timeline "$p" import "/absolute/path/to/.rosmo/timeline.json"`. Import fails if a Bosmo timeline already exists. Read the full snapshot with `inspect`. The original Rosmo directory is unchanged.

## Edit safely from an agent

Every command accepts the optional `agent` prefix. Run `timeline DIR` for the revision, rate, output, frame count and shot spans. Use that revision for `timeline DIR edit PATCH.json` or pipe the same JSON to `edit -`. A batch accepts 1 to 1,024 operations. Each intermediate state must be valid. A failed batch leaves the saved document unchanged. A file lock serializes writers. If another editor wins, reload the revision and review its changes before retrying.

```sh
"$b" timeline "$p" history
"$b" timeline "$p" diff
"$b" timeline "$p" undo 1
"$b" timeline "$p" diff redo
"$b" timeline "$p" redo 2
```

A successful undo or redo advances the revision. `diff` reports the region to replace on each track and the items to restore. Editing after undo clears redo. The history stores changed regions in `.bosmo/edits` with a limit of 50 changes or 256 MiB of live inverses. The inverse and index are written before the new document becomes current. A copied or externally changed document starts a new history. A corrupted inverse fails without changing the timeline.

## Time and operations

Indices and frames start at zero. All ranges exclude the end. Trims, speed knots, keys, effects and shot markers use absolute source frames. Output captions, timeline markers, audio split points and transitions use timeline frames. Song offsets and fades use seconds. The first shot supplies the editing clock. `map` emits both active shots in chronological order through each transition. `camera FRAME [INDEX]` reports the source frame, base and rendered cameras, and transition phase. It defaults to the incoming shot in an overlap.

| Operation | Fields and behavior |
| --- | --- |
| `add` | Give either `source` for an OSV or `project` for a .bosmo or supported .rosmo file. Optional `index`, `start`, `end`. Relative source and music paths start at the project directory. Project documents are read from the CLI working directory. |
| `trim`, `split`, `move`, `duplicate`, `remove` | Supply `index` and optionally `start` or `end` for trim, `frame` for split or `to` for move. Split keeps the original outgoing join on the right shot. |
| `speed`, `speed_ramp` | Use `index` with constant `speed` from 0.25 to 8, a ramp `preset` of ramp_up, ramp_down, rush, pulse, montage or highlight, or 2 to 32 `points` such as [[7912,1],[7980,0.5],[8100,2]]. |
| `relink` | Pass the shot `index` and a replacement OSV `source` path. Bosmo checks frame count and frame rate and keeps the shot edits. Check that it is the original recording before relying on tracking or gyro settings. Undo restores the previous path. |
| `transition` | Set `index`, `kind`, `frames` for the join after the shot. Clear it with cut and zero frames. Each shot needs at least one frame outside both joins. |
| `stabilize`, `bank`, `motion` | Set `index` and either `level` and `flow`, `strength` from 0 to 100, or `blur` from 0 to 3 and optional `easing`. An explicit easing replaces per-key curves. |
| `shot`, `copy_color` | Set `index` and a nested `changes` object using the [single-shot patch](BOSMO.md) and embedded project revision. Or copy a grade and LUT from shot `from`. |
| `look` | Apply a portable Rosmo color preset to shot `index`. Supply a `path` ending in `.rosmolook`, absolute or relative to the project folder. Export a preset with `timeline DIR save-look INDEX OUTPUT.rosmolook`. |
| `view` | Save with `timeline DIR save-view INDEX OUTPUT_FRAME OUTPUT.json`. The frame must be inside the selected shot. For a new shot use `{"op":"view","index":0,"path":"Board.view.json","mode":"angle"}` in a revisioned edit. Use `path` as the mode to retime camera motion. The receiver keeps its grade, trim, tracking protection and output aspect ratio. |
| `keep` | Keep just the clip at `index` in one undoable edit. Drop transitions, trim and rebase captions and music, and move in-range timeline markers with the clip. Source frames stay absolute. |
| `mark`, `highlights` | `mark` takes a nested `mark` object with `frame`, optional `label`, `color`, `to` or `remove`. Include `index` for source marks. `highlights` keeps windows of `before` and `after` frames around visible marks in shot `index`, merging overlaps. Optional colors are amber, mint, blue, rose and violet. |
| `caption`, `split_caption`, `remove_caption` | Add `cue` with start, end, text and optional style. To replace one, include its previous start in `from`. Split takes `start` and `frame`. Removal takes `start`. |
| `import_srt`, `caption_style`, `caption_visibility` | Import `path` with optional `replace` and `style`. A style sets `look` to box, outline, yellow, title or mono, `size` to 3–12% of the shorter edge and `y` to 5–95% of the height. Set `visible` to toggle burn-in. Panorama preserves cues for SRT output only. |
| `volume`, `music`, `add_audio` | Set camera volume with `index` and `volume` in percent. `music` replaces the first layer. `add_audio` appends. Give `path` with optional `start`, `offset`, `duration`, `volume`, `fade_in`, `fade_out` or `muted`. |
| `audio`, `split_audio`, `remove_audio`, `clear_music` | Edit a `lane` with a nested `settings` object, split it at `frame` outside the fades or remove it. Clearing music removes the first lane. |
| `save_range`, `move_range`, `remove_range`, `insert_range` | Save a `source` with inclusive `start`, exclusive `end` and optional `name`. Use the zero-based `range` in the project’s `ranges` array to move to `to`, remove or insert at clip `index`. Insertion keeps the saved range. |
| `slip` | Shift the source by signed `frames` at clip `index`. Speed knots and camera keys move with the range. Pass `keys: false` to keep keys on the source. The saved phase preserves frame rounding at export. |
| `mic` | Set `wind` and independent `in_ms` and `out_ms` fades (0–1000) for clip `index`. Transition fades take precedence when longer. For imported audio pass `solo` or `wind` in the `audio` operation’s settings. |
| `detect_beats`, `beats` | Detect the pulse on a music `lane` or set a grid with `bpm` (40–240) and `offset` in seconds. Zero BPM clears the grid. |
| `output` | Choose `format` 0 landscape, 1 portrait, 2 square or 3 panorama, `size` 0 to 3 and `audio` on or off. Set `fps` to 0 (timeline), 24, 25, 30, 50 or 60. Encoder `quality` is 0 Compact, 1 Standard (default) or 2 High. |

For a portrait Reel, apply `{"op":"output","format":1,"size":1,"fps":30,"quality":1,"h264":true}`. Use `cover` for a timeline frame to save as a sibling JPEG, `clear_cover:true` to remove that setting, or `omit_music:true` to export without music-role tracks. The destination and any requested JPEG must both be new. Unspecified settings retain their values. Older timelines default to their own frame rate and Standard quality. Resolution indices 0, 1, 3 and 2 select 720, 1080, 1440 and 2160 respectively for the short edge of a 16:9 or 9:16 frame.

`export`, `render-stdin` and `verify` convert a snapshot to the selected delivery clock. Transition lengths and caption boundaries round to output frames. Source trims, speed knots and keys stay in source frames, and music stays in seconds. Very short cuts or cues that collapse at a lower frame rate can fail validation. Use the timeline rate or lengthen the affected range. Editing, preview and mapping keep the original timeline clock.

Ordinary joins include dissolve, wipe, wipe_right, wipe_down, dip, dip_white, slide_left, slide_right, iris, split and diagonal. Camera joins include whip_left, whip_right, spin_left, spin_right, zoom_in, zoom_out, planet and tunnel. Camera joins require a reframed output.

## Renderer

Run `timeline DIR scopes OUTPUT_FRAME [X Y WIDTH HEIGHT]` for a [post-composite histogram and clipping report](BOSMO.md#evaluate-the-snow-and-the-board). The measured frame includes both sides of an active transition. The shot index for saving a view selects one camera even in an overlap.

The [sequence renderer](bosmo/sequence_render.blood) streams to one writer. At most two [streams](bosmo/stream.blood) overlap. A contiguous blade with a matching look and flow setting reuses the decoder and optical-flow history. A jump reopens decoding and clears the history. Compatible streams reuse their calibration, GPU programs and color tables. A slow shot holds the current lens pair until the source frame advances. Transitions use a half-float intermediate. Core Text on macOS or Pango and Cairo on Linux rasterize the active cue once. The renderer composites its mask after the transition and grade. No intermediate movie is made for each shot.

Use the [seam report](BOSMO.md#review-a-lens-seam) before adding review markers. The shot index is zero-based and `worst_frame` uses source time. To mark it, use a `mark` operation with the shot index. An output marker instead uses the time from `map`, accounting for retiming and overlaps.

### Compare stabilization and locate steep tilts

```sh
b=target/bosmo
p="$PWD/Run"
"$b" agent path Clip.OSV --ride > headings.csv
"$b" agent inspect Clip.OSV --ride
"$b" agent motion-report Shot.bosmo
"$b" agent timeline "$p" motion-report 0
"$b" agent timeline "$p" motion-plan 0 > tilt.json
"$b" agent timeline "$p" markers
```

The optional `--ride` flag appends `ride_deg` to the original four CSV columns. On `inspect` it selects the Ride path for load timing. The report compares unwrapped raw, Smooth and Ride heading within the shot's half-open source trim. It excludes reframe keys, bank, tracked subjects, speed, matched heading and the lens correction. The peak is the largest absolute step between consecutive frames. Its frame is the second sample. Jitter measures RMS deviation from a centered mean with a 0.2 s radius. It is null when the trim contains no full window. This metric also responds to intentional pans.

Each dip spans a continuous tilt of at least 55° in either direction with an absolute peak over 65°. Dip start, peak and exclusive end use source frames. The plan proposes up to three violet source marks, spaced by at least 1.5 output seconds from existing marks and each other. It skips overlaps and uses a nearby displayed frame only within the same dip. The command returns JSON `null` if there are no candidates. Review a non-null batch before applying it with `"$b" agent timeline "$p" edit tilt.json`. Recompute the plan if the revision changed. Set `level` to 4 for Ride or 3 for Smooth via the `stabilize` operation. Neither operation needs to transcode the source.

### Suggest review stops for an agent

`seam-plan INDEX [SOURCE_FRAME [COUNT]]` runs the same optical analysis, even if the shot currently uses fixed stitching. It prints a revisioned edit batch for the three highest mean corrected gaps that are at least 1.5 seconds apart in output time, rounded to the nearest frame. It skips dropped samples and frames in a transition. Existing shot and sequence markers also reserve this spacing. If no eligible stops remain, the command prints `null`. It leaves the project untouched.

```sh
"$b" agent timeline "$p" seam-plan 1 7912 633 > seam-marks.json
cat seam-marks.json
```

After reviewing a non-null batch, apply it with `"$b" agent timeline "$p" edit seam-marks.json`. This adds amber markers tied to the source shot. The edit fails if the project revision has changed. Use `"$b" agent timeline "$p" markers` to get the corresponding output frames, then move between them with **[** and **]** in Camera. The full lens ring can contain a mismatch outside the current view.

Camera audio follows speed changes, with FFmpeg tempo stages for constant speeds and a Blood waveform-similarity overlap-add pass for ramps. Ramps use temporary stereo PCM. The mixer aligns joins to the nearest 48 kHz sample, crossfades camera audio, mixes up to 32 music layers and limits peaks. Audio preparation and AAC encoding run concurrently with the picture render. Finalization copies the compressed streams into one movie. Silent exports skip the mixer. A failed audio job prevents publication. Detached audio with a separate Rosmo source clock is unsupported. Keep the original projects.


## Render while editing

```sh
"$b" timeline "$p" export "$p/Ride v2.mp4" --background
"$b" timeline "$p" inspect | "$b" render-stdin "$p/Ride v3.mp4"
```

The background command returns the process ID, revision, frame count and destination after submitting the snapshot. It does not wait for completion. The file appears only after rendering and audio finalization succeed. Check that it exists and verify the movie before delivery. Closing the editor leaves an active export running. Use the foreground form for a final exit status and render timing, or pipe a timeline into `render-stdin`. Neither command overwrites an existing movie.

### Follow, stop and check a render

Use a new progress filename for each job. The following commands assume the destination and log do not exist.

```sh
"$b" agent timeline "$p" export "$p/Review.mp4" --background --progress "$p/Review.jsonl"
tail -f "$p/Review.jsonl"
# To request cancellation while the job is running, use a separate shell.
touch "$p/Review.jsonl.cancel"
# After a successful export, check it against the same project revision.
"$b" agent timeline "$p" verify "$p/Review.mp4" --decode
```

Omit `--background` for a foreground job with the same log. Read complete JSON lines. Each has a revision, state and percentage. States are `starting`, `rendering`, `finalizing`, `complete`, `failed` and `canceled`. A cancel request is cooperative. The renderer checks periodically during picture encoding and again before publishing. An already published movie stays in place. Check the terminal state, process status and destination before proceeding.

Verification compares coded size, the selected 10-bit HEVC or 8-bit H.264 format, color matrix, rate, frame count, duration and audio against the current timeline. Add `--decode` to decode the video and audio with FFmpeg. Mismatches return JSON with `ok` false, a list of issues and exit status 4. A matching stream layout cannot identify an edit by itself. Keep the export revision with the movie and inspect content separately.

## Audition or export the mix

```sh
"$b" timeline "$p" mix "$p/Audio.m4a"
"$b" timeline "$p" inspect | "$b" mix-stdin "$p/Audio copy.m4a"
"$b" timeline "$p" check-audio
```

The standalone mix uses the same 48 kHz graph, ramps, clip gains, crossfades, music and AAC settings as video export. Both commands require an audible timeline and a fresh destination. The native desktop player prepares its copy in a temporary directory, follows output time, seeks on a jump and corrects drift larger than 100 ms. A muted or paused preview leaves the timeline mix intact.

`check-audio` uses a zero-volume native player and the same background worker as the editor. It requires at least one second of timeline with an active audio track. It checks forward and backward seeks, clock advancement and pause, then prints JSON with mix startup time and maximum observed seek error. This measures the player clock. It does not measure latency at the speaker.

## Adjust lens alignment

With **Camera → Optical flow** on, use **Seam yaw** and **Seam pitch** to correct a small, consistent offset near the stitch. Both controls move the two lenses together. The correction fades toward the centers of the lenses. Start at zero and check a distant edge while scrubbing. A moving double edge calls for inspecting the optical flow. **F** bypasses flow and trim together. **S** shows the remaining difference between the two images.

The `seam_shift` setting moves both sides of the overlap together and accepts −0.5 to +0.5 degrees. Set it to zero to reset it. It is specific to a shot. `seam_yaw` and `seam_pitch` are camera angles.

One slider drag commits one change to the shot where the drag began. **Save view** includes both angles for reuse with the same camera. Applying an older preset without these fields preserves the target values. The CLI accepts signed degrees from −1 through +1. For example, to apply a measured pair to the first shot in a timeline at revision 2 with shot revision 9, pass this batch to `bosmo agent timeline DIR edit -`.

```json
{"revision":2,"ops":[{"op":"shot","index":0,"changes":{"revision":9,"seam_yaw":0.45,"seam_pitch":-0.30,"seam_shift":0.10}}]}
```

For a single file, pass just the inner `changes` object to `bosmo agent edit OLD.bosmo NEW.bosmo patch.json`. The read-only `seams` report measures the lenses at the chosen cut before this common rotation and grading. Use an exported movie to judge the effect on framing.
## Music ducking

In **Edit → Sound**, select a lane and choose **Music**, **Voice** or **Bypass**. Enable **Music ducking** to reduce all music lanes together as the camera or narration gets louder. Set the trigger to **Voice only** if wind or board noise is getting in the way. Camera audio remains in the mix. A bypass track keeps its level and never triggers a dip. The output limiter still acts on the final mix.

The green chart shows music reduction through the timeline. The white cursor and number follow the playhead. **Use measured** sets the threshold near the loudest fifth of active trigger levels, ignoring silence below −60 dBFS. Treat it as a starting point. A lower threshold causes more ducking. A longer release brings the music back more slowly. Analysis responds to level, including wind and impacts. It does not recognize speech.

Use a revisioned edit on a timeline with a music track. For narration, add an audio lane with `role` set to `voice` or change its role with the `audio` operation.

```json
{
  "revision": 2,
  "ops": [
    {"op":"audio","lane":0,"settings":{"role":"music"}},
    {"op":"ducking","settings":{"enabled":true,"camera":true,"depth_db":10,"threshold_db":-23,"release_ms":320}}
  ]
}
```

The optional `output.ducking` object is absent on earlier timelines. Use the `ducking` operation to patch individual settings and `enabled:false` to bypass while retaining the values. A first edit enables ducking by default. Accepted integer ranges follow.

| Field | Default | Range |
| --- | ---: | ---: |
| depth_db | 10 | 1–24 |
| threshold_db | −22 | −60 to −6 |
| lookahead_ms | 12 | 0–50 |
| attack_ms | 6 | 1–200 |
| hold_ms | 90 | 0–1000 |
| release_ms | 320 | 20–3000 |

`timeline DIR mix NEW.m4a` reports reduction and suggested threshold when a music lane and a trigger are present. Mean reduction includes periods without music. The preview worker can reuse up to 256 MiB of pre-gain speed-ramp audio per session. Camera file identity, timestamps, trim, speed knots, rate and exact output sample count must match. Export always rebuilds the mix. A gain edit keeps the previous mix playing until its replacement is ready. Cuts and mute changes take effect immediately. Older builds may reject timelines containing roles or ducking settings.
