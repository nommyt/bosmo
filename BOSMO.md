# Bosmo

Bosmo is an in-progress, local Blood port of Rosmo 0.27, based on `f88bc1f`. Use it to turn DJI Osmo 360 recordings into stabilized, graded H.264 or HEVC movies or [edit a multi-shot sequence](BOSMO-TIMELINE.md) with speed ramps, music, captions, markers and transitions. The Blood package builds independently of Cargo. The original Rust implementation lives separately. You can use both editors on separate project files.

## Cutting a Reel in Bosmo 0.2.13

The desktop editor and [timeline operations](BOSMO-TIMELINE.md) share the same edits and undo history. Older versions can reject projects saved with new settings. Keep a copy if you need to use an older build.

1. In **Media**, click a recording to preview it for the end of the timeline. To insert at a particular cut, drag the recording there. Both open **Source** without changing the edit.
2. Scrub the source filmstrip, step with the arrow keys and mark the first and last frames with **I** and **O**. Both frames are included. Click either timecode to revisit that boundary. **Space** plays or pauses the range. **Reset** selects the full recording. **Back** or Escape discards the unsaved selection. Use **Save range** or **Name & save** to keep several selects from this recording. Click a timestamped thumbnail to jump there. Click a saved range to recall it, use ↑ to move it up or × to remove it. Insert all saved ranges in the displayed order as one undoable edit. **Add range** inserts the selection as one undoable edit. Camera moves in Source are for inspection only.
3. Hover over the timeline to preview another moment without moving the playhead. Filmstrips and hover images use a fixed view of the second lens, preferring the paired LRF proxy when available. Use the main viewer to judge the actual stitch, camera, color and titles.
4. Drag a clip’s left or right bracket to trim or extend it. The amber line and source time follow the drag. Release to save one change and shift subsequent shots. **Snap** attracts brackets and keyframes to nearby cuts, markers and the playhead. Turn it off for finer adjustments. Scroll to zoom while keeping the playhead visible. Shift-scroll pans freely. **Fit** restores the full timeline.
5. Right-drag in the main viewer to look around. **Auto-key** starts off. **Save view as key** commits the draft camera angle. Escape or a seek discards it. Enable **Auto-key** in Camera to record changes on release.
6. Choose **9:16**. **Guides** shows a gold rectangle based on [Meta’s Reels safe zone](https://business-auth.facebook.com/business/ads-guide/update/video/instagram-reels/traffic?locale=en_GB) and a dashed line at the start of the lower third. Leave 6% on either side, 14% at the top and 35% at the bottom for controls. Actual overlays vary. **360°** shows the surrounding scene with an approximate outline of your crop. Both overlays stay out of exports.
7. In **Edit → Cut**, slip by ±1 or ±10 source frames. The displayed number of delivery frames stays fixed, even when converting 29.97 fps to 30 fps. Disable **Move camera keys with slip** to anchor keyframes to their original source positions. The whole move is refused if an edge, moving key or speed knot would pass the file bounds. Source tracking, effects and markers stay with the recording.
8. In **Edit → Sound**, the camera waveform follows the current shot. **Wind filter** applies a 130 Hz high-pass filter. **10 ms fades** softens the ends of that shot without moving the picture cuts. Imported tracks have individual waveform rows, levels, mute, solo, wind filtering and fades. Click a row to select it or drag to reposition it. The inspector arrows reach additional groups of three. Solo is a saved mix setting and affects export.
9. Select the music track and apply **Detect … BPM** to display violet beat ticks. Adjust tempo with − and + or use **Align beat to playhead**. **Snap** attracts trims, keys, titles and audio moves to the grid. **Clear** removes the grid. Detection estimates a steady pulse from up to 90 seconds of the selected audio. It can choose a half or double tempo or miss a weak beat. Reapply after moving or trimming music. Waveforms show the first 20 minutes of each selection.
10. In **Export**, select **Reel 1080p** for 1080 × 1920 H.264 at 30 fps and Standard quality, or **4K landscape** for 3840 × 2160 HEVC at the timeline rate and High quality. Use **Use current frame** to add a JPEG of the delivered frame, including titles. **Exclude music tracks** keeps camera, voice and bypass audio while omitting music from this export. Choose **Export MP4**. Bosmo fully decodes H.264 and cover exports before publishing either file. Changing the export frame rate leaves the edit clock alone.

Linux encodes H.264 directly with h264_nvenc on NVIDIA or libx264 on CPU. The macOS writer renders HEVC, then uses FFmpeg with libx264 during finalization for H.264 delivery. Install FFmpeg with the codecs you intend to use.

For a direct launch, use `bosmo studio DIR --source INDEX` with a zero-based Media index, `bosmo studio DIR --delivery` for the export panel or `bosmo studio DIR FRAME --skim OTHER_FRAME` to preview a second timeline position.

## Project navigation

Bosmo 0.2.10 remembers the last open project, output frame, timeline zoom, panel, editing section, media page and audio lane. Normal quit saves the final position. During playback the app also saves about once a second for recovery. Restarting or installing a new build opens the project paused. Projects created before this feature start at frame zero on first use. An unavailable project returns you to Projects. If the timeline changed elsewhere, the playhead stays within the new duration and the timeline fits the window.

Use `bosmo studio --projects` to skip reopening. Passing a folder alone recalls that project’s position. Passing a frame explicitly overrides it. Headless renders and agent exports leave your position alone. Session data lives locally in `~/.local/share/bosmo/session.json` or your BOSMO_DATA_DIR override, separate from edits and undo history.

Scroll over the timeline to zoom near the pointer while keeping the playhead in view. Scroll sideways or hold Shift while scrolling to move along the edit. **+** and **−** zoom around the playhead and **Fit** shows the whole timeline. The thin blue bar shows how much of the timeline is visible. Zooming leaves the saved edit and export range unchanged.

Use the menu beside Export to choose portrait, landscape, square or 360°. Lens, seam, smoothing, color input and histogram region have their own menus.

- **Review a keyframe.** Click its diamond. While paused, the preview shows that exact source frame and angle even inside a dissolve or speed ramp. During playback, the playhead keeps moving. The amber selection stays on the key you picked. Use **‹ Key** and **Key ›** to reach closely spaced keys. Drag a diamond to retime it.
- **Remove an item.** Click a diamond or the clip body, then press Delete or Backspace. You can also right-click the item or use the timeline toolbar. Escape closes a menu or clears the selection. Command-Z undoes a change.
- **Move a clip.** Right-drag across neighboring clips. The mint line shows the destination. Release to insert, or drag outside the timeline to cancel.
- **Export one section.** Split at both ends. Click the section above or below the row of diamonds and choose **Keep only clip**, then **Export**. This edits the saved timeline, including timed captions and music. Undo once to restore the other clips. Original recordings remain untouched.

In Bosmo 0.2.7, [duck music under camera sound or narration](BOSMO-TIMELINE.md#music-ducking). The mix continues playing while a gain adjustment is prepared. Enable automatic updates for [Linux](README.md#linux-installation-and-updates) or [macOS](README.md#macos-updates).

In Bosmo 0.2.6, use **B** for a live before-color preview. Sliders, profiles and compatible cuts keep the active decoder and stitch. Motion matching reads more of the turns, and the optical flow pass rechecks the current pair of lenses at a finer scale. [Measurements and limits](BOSMO-BENCHMARKS.md#stitching-heading-and-color-cuts-in-bosmo-026)

In Bosmo 0.2.5, [match a reference movie](BOSMO-ALIGNMENT.md) in Smooth or Ride, adjust the seam shift on the current shot, and press **M** to compare the original gyro and stitch with your corrections.

Bosmo 0.2.4 prepares upcoming cuts, dissolves and other transitions in a background worker. The same code runs during desktop playback and timeline export. [Measure frame deadlines and compare renders](BOSMO-BENCHMARKS.md#checking-cuts-in-bosmo-024).

For moving subjects, see [two-box tracking, range repair and the target overlay](BOSMO-TRACKING.md#follow-between-two-boxes). The [0056 tests](BOSMO-BENCHMARKS.md#range-tracking-in-bosmo-023) separate camera error from visibility.

## Build on Linux

Follow [Omarchy and Linux](README.md#omarchy-and-linux) for the package list. The [builder](packaging/bosmo-linux.py) targets x86-64 Linux, uses the Blood 0.0.24 package lock and checks the SHA-256 of the wgpu-native v29.0.1.1 download. It stages the UI headers in a temporary workspace and bundles the matching shared library. Use this builder for Studio even if a plain Blood build works for CLI commands.

Outside Arch, use a recent glibc system with Python 3.12 or later, Git, curl, Clang with C23 `#embed`, and the development headers for EGL, OpenGL, FFmpeg (avformat, avcodec, avutil, swscale), libmpv, Pango, Cairo, FreeType, Fontconfig, HarfBuzz, Wayland, XKB and XCB. Install FFmpeg and FFprobe with HEVC Main10, libx265 and AAC support. Zenity supplies the file and text dialogs. The editor uses Vulkan independently of video processing. Prebuilt archives use Arch shared libraries. If your distribution uses different library versions, build from source and rebuild after incompatible library upgrades.

```sh
packaging/bosmo-linux.py --dev
blood check --all-errors
blood lint
BOSMO_BACKEND=cpu blood test --engine native
BOSMO_BACKEND=cpu python3 -IB packaging/test_linux.py target/bosmo --desktop
python3 -IB packaging/test_linux_updates.py
packaging/bosmo-linux.py
```

The smoke test generates a short dual-lens fixture, renders a still, tests seams and scopes, exports a captioned dissolve with audio, decodes it and renders the editor offscreen. Omit `--desktop` on systems without Vulkan. For real footage, set `BOSMO_TEST_TIMELINE` to an absolute path to a project with a single normally exposed OSV. Limit simultaneous test processes on cards with limited memory, for example with `BLOOD_JOBS=2`.

| BOSMO_BACKEND | Video processing |
| --- | --- |
| `auto` (default) | Try NVIDIA, other EGL hardware, then software. Retry unsupported NVIDIA decoding or encoder initialization with software codecs. |
| `nvidia` | Require NVIDIA OpenGL, CUDA/NVDEC for playback and H.264 or HEVC NVENC for delivery. The driver and FFmpeg must support the recording and output format. |
| `gpu` | Prefer another hardware adapter such as an AMD iGPU. Use FFmpeg CPU codecs on non-NVIDIA devices. |
| `cpu` | Mesa llvmpipe compute, FFmpeg software decode and libx264 or libx265. |

The [Linux renderer](linux/render.c) needs EGL device enumeration and OpenGL 4.3 compute shaders. `--backend` compiles the shaders and prints the preferred codecs. Confirm codec use with `BOSMO_VERBOSE=1` on a real export. The [video backend](linux/media.c) transfers the decoded lens planes through host memory to OpenGL and reads rendered P010 back for encoding. The report's `direct` flag identifies the built-in writer. These transfers still use memory bandwidth. NVIDIA acceleration does not require the CUDA development toolkit.

```sh
target/bosmo inspect "$OSV"
target/bosmo init "$OSV" preview.bosmo
BOSMO_BACKEND=nvidia BOSMO_VERBOSE=1 target/bosmo playback preview.bosmo 0 120
target/bosmo timeline "$PROJECT" check-audio
BOSMO_VERBOSE=1 target/bosmo timeline "$PROJECT" export "$PROJECT/Review.mp4"
target/bosmo timeline "$PROJECT" verify "$PROJECT/Review.mp4" --decode
```

Set `OSV` to the recording and `PROJECT` to a saved timeline directory. The audio check uses a muted transport and requires a working sound device and at least one second of audible material. See [Linux installation and updates](README.md#linux-installation-and-updates) for the optional launcher, timer and rollback.

## Build on macOS

Tested on Apple M1 Max with macOS 27.2.1. The direct path needs Metal and hardware HEVC Main10 support. Install [Blood 0.0.24](https://github.com/anomalyco/blood/releases/tag/v0.0.24), Apple's command line tools and FFmpeg. Put `blood` and `ffmpeg` on PATH. This machine needed the 26.5 SDK for the Blood linker. Use the export below only if that SDK is installed.

```sh
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
blood --version
blood pkg fetch
blood check
blood test --engine native
blood lint
blood build -o target/bosmo
target/bosmo --help
```

The lockfile pins Blood's math, native UI and protobuf libraries. The local objc package supplies just the one-shot completion block required by AVAssetWriter. See [credits and licenses](THIRD_PARTY.md). The Metal kernels are embedded as shader source in Blood and compiled by the Metal driver. The executable invokes FFmpeg for PNG output and for audio and MP4 finalization. It can also decode a preview through an FFmpeg pipe if opening the native reader fails.

## Open the desktop editor

For a moving subject, [set up a local model and draw a tracking box](BOSMO-TRACKING.md). The same guide covers multi-anchor tracking, reviewing uncertain spans, background analysis, timeline commands, and exchanging .rosmotrack files with Rosmo.

Run `target/bosmo` with no arguments to open Projects. For a Finder app, install ImageMagick for the icon, then run `packaging/bosmo-macos.sh` and open `target/Bosmo.app`. The script creates an ad hoc signed local app. FFmpeg and FFprobe must remain installed.

Choose **Open folder** for recordings already together. **New in Documents** opens the folder picker in `~/Documents/Bosmo`. Use New Folder in the picker to name the project. Use **Link videos** to reference external sources without copying them. A project stores its [sequence](BOSMO-TIMELINE.md), history and external links in `.bosmo`. A Rosmo directory can be opened safely. To bring its timeline across, run the explicit import before making edits in Bosmo.

Opening a folder reads directory entries and saved edit data. The media grid uses two background FFmpeg processes at most, with one page of twelve display slots. It prefers a neighboring DJI LRF file. The pictures are approximate first-frame crops. The editor opens the original OSV on insertion, uses the embedded calibration and gyro for playback, and suspends new thumbnail work during playback. MP4 and MOV appear in the browser but still require Rosmo for editing.

```sh
target/bosmo project create "Lift to run" "$PWD"
target/bosmo project link "Lift to run" "$OSV"
target/bosmo studio "Lift to run"
# After adding a shot, open a saved output frame.
target/bosmo studio "Lift to run" 120
target/bosmo studio "Lift to run" 120 --headless-render Inspector.png
```

* Select a recording in Media or drag it onto a cut. A mint line shows the insertion point. Confirm the In and Out frames in Source with **Add range**. Duplicate and Remove operate on the current shot. Removing a shot leaves the recording intact.
* Left-click the preview or press Space to play or pause. The arrow keys step a frame. Drag empty timeline space to scrub. Lavender indicates captions, filmstrips show shots, green indicates camera audio and the lower teal strip shows music. Drag a diamond to move a camera key within the shot. Drag a caption or music strip to move it. The move saves on release.
* Drag with the right button to look around, scroll to zoom, or adjust the camera sliders. The preview follows the gesture during playback. With **Auto-key** on, release to write a key at the current source frame. Wheel changes settle after 200 ms. With it off, use **Set keyframe** to save the angle. Escape cancels a gesture. A right click opens actions under the viewer.
* Use Set in and Set out to keep the current frame on the selected side. During an overlap the incoming shot receives edits. Split uses the current source frame. Move left and Move right reposition the active shot.
* Open **Edit → Cut** for output dimensions, constant speed, six ramps, motion blur, transitions and relinking a recording. Apply a transition while parked on the outgoing shot before the overlap. Scroll inside the panel for more choices. **1×** resets a ramp. Camera contains the trim, duplicate and remove controls.
* **Edit → Sound** controls camera gain, the mix, music placement, trims, splits and fades. Select a track with the arrows before dragging it across another. **Start here** changes placement. **Trim start** skips the corresponding part of the recording.
* **Edit → Titles** adds text at the playhead for up to two seconds or edits the current caption. Import non-overlapping SRT cues or adjust the style and position of one or all titles. Titles require a reframed output.
* **Edit → FX** applies a one-second camera effect around the playhead, bounded by the trim and neighboring effects. The gold line shows the source range. Change its strength and curve, trim it to the playhead or replace it in place. Use `--cut`, `--sound`, `--titles` or `--fx` to open the corresponding panel directly.
* Edits save immediately. The desktop editor and CLI share revision checks and undo history. **Export MP4** sends the current snapshot to a separate process and writes `Bosmo-REVISION.mp4` in the project directory. Repeated exports add a number. Keep editing or click the percentage to cancel. The destination appears after the picture and audio are complete.

The editor prepares the same stereo mix used for export in a background process. For timelines over two minutes it waits until playback begins. If playback starts before the mix is ready, sound joins at the playhead. Mute in the transport affects preview only. Camera adjustments and markers reuse the prepared mix.

### Choose a stabilization mode

In **Camera**, choose **Smooth** for normal follow or **Ride** when the camera points almost straight up or down. Ride uses the recorded rotations through steep tilts and rejoins the ordinary heading as the camera levels out. It keeps gravity leveling, editable camera moves, bank and subject tracking. Each shot remembers its mode. Selecting the current mode leaves the timeline alone.

**Mark steep tilts** adds up to three violet review stops for the current shot in one undoable edit. Use **[** and **]** to visit markers, then compare Smooth and Ride during playback. A steep tilt can be a deliberate move. Keep whichever framing works for that shot. **Save view** stores Ride and the current lens trims. Use **Apply angle** to transfer the angle to another run, or **Apply path** to retime a saved camera move.

Ride needs no reference movie. A fitted heading works only in the mode that produced it. Switching back restores it. Both modes honor lens trims. Check the [measurements and limitations](BOSMO-BENCHMARKS.md) before changing a finished shot.

### Inspect a turn while it plays

In Camera, use the following tools to check a stitch or the amount of stabilization. The comparison follows playback and leaves the saved framing, history and export alone. Press the same key again to turn off a comparison. Escape exits inspection.

| Control | What to look for |
| --- | --- |
| **S** or **Seam map** | The line follows the actual optical cut, or the nominal center for a fixed stitch. Teal indicates close agreement, gold about 8 codes apart, red at least 20. The comparison uses absolute pre-grade luma difference scaled by 255. A textured edge can show a mismatch even with good alignment. |
| **F** or **Fixed preview** | Compare the same lens pair with simple feathering. Flow history keeps running, so switching back during playback retains continuity. The saved **Optical flow** switch still controls the edit. |
| **B** or **Before color** | Bypass the LUT, color profile and adjustments for both sides of the edit while keeping the stitch, framing, effects and titles. The histogram follows the preview. Use B in Camera or Color. |
| **M** or **Before match** | Temporarily remove seam yaw, pitch, shift and the fitted heading. Keep the selected stabilization, optical flow, keyframes and grade. Combine with **D** for detail. |
| **G** or **Gyro bypass** | Check the original camera motion with the same creative framing, banking and stitch. This bypasses the recorded attitude correction only. |
| **D** or **Detail 3×** | Right-click the area to check and choose Detail 3×. The viewer projects that area from the original sensors. Right-drag to pan around the image without adding a keyframe. Wheel edits are disabled here. A transition briefly shows the full composition. Press D again to fit the frame. |
| **[** and **]** | Jump to the previous or next marker, wrapping at each end. Both shot and timeline markers participate. |

The preview crop follows the same bounded subregion approach as Bloodshot's `src/project/host/project_preview.blood`. Bosmo maps it into the spherical ray calculation so details are sampled before the output is scaled. Opening Color, Projects, Media or subject selection restores the ordinary view. In Color, press B to measure the ungraded image and B again to see the saved look.

```sh
target/bosmo studio Board 495 --seam-map --detail 92 35
target/bosmo studio Board 495 --fixed-view --detail 92 35 --headless-render fixed.png --frames 1
target/bosmo studio Board 495 --before-match --detail 92 35 --headless-render before.png --frames 1
target/bosmo studio Board 495 --gyro-bypass --headless-render gyro.png --frames 1
```

Detail coordinates are integer percentages from the left and top of the frame. The center is clamped so the crop stays inside the image. The same switches work with `--measure COUNT` before the headless output arguments.

On supported Macs the viewer binds the stitched image as a Metal texture. Each frame has its own storage so the previous image stays valid while the window draws it. If the layout or window cannot accept that texture, the editor automatically allocates a CPU buffer and uploads the image. Set `BOSMO_COPY_PREVIEW=1` to exercise this fallback. To include the live color integration test, run `BOSMO_TEST_TIMELINE="/path/to/short/project" blood test --engine native` using a timeline that starts with a single, normally exposed OSV.

### Project commands

All of these accept the optional `agent` prefix. `scan` lists files without updating the recent list. `open` and `link` also remember the folder. `unlink` expects the absolute paths returned by the scan. It removes external references only. Local files continue to appear on rescans. `forget` removes only the recent entry. The recent list is capped at 32 projects and stored in `~/.local/share/bosmo` or `BOSMO_DATA_DIR`.

```sh
target/bosmo agent project create NAME [PARENT]
target/bosmo agent project scan DIR
target/bosmo agent project open DIR
target/bosmo agent project link DIR FILE...
target/bosmo agent project unlink DIR FILE...
target/bosmo agent project recent
target/bosmo agent project forget DIR
```

## Edit a ride

Use an absolute path to the recording and LUT for projects used across working directories. Source frame indices start at zero. The end is exclusive. A project and every render must use fresh output paths. Every command accepts the optional `agent` prefix. Machine data goes to stdout, errors to stderr. The two CSV commands are `path` and `motion`.

```sh
b=target/bosmo
"$b" inspect "$OSV"
"$b" path "$OSV" > gyro.csv
"$b" agent init "$OSV" ride.bosmo
cat > edit.json <<'JSON'
{
  "revision": 0,
  "start": 7912, "end": 8545,
  "flow": true, "level": 3, "format": 0, "size": 2,
  "camera": {"yaw": 0, "pitch": -47, "roll": 0, "fov": 170},
  "curvature": 1, "action": true, "audio": true
}
JSON
"$b" agent edit ride.bosmo trim.bosmo edit.json
"$b" show trim.bosmo
"$b" motion trim.bosmo > camera.csv
"$b" agent seams trim.bosmo 7912 633 > seams.json
"$b" still trim.bosmo 8110 preview.png
"$b" playback trim.bosmo 7912 633
"$b" bake trim.bosmo editable.bosmo 0.015
"$b" export trim.bosmo ride.mp4
```

Use a shorter range when the input has fewer than 8,545 frames. `playback` measures unpaced rendering with RGBA readback. It does not open a viewer. `motion` emits source frame, nanoseconds since the trim start, evaluated view and the camera-space normal of the nominal lens seam. A ray perpendicular to this normal lies on the unwarped seam.

`bake` samples the filtered heading and any existing keys over the trim. It writes linear keys on the locked gyro frame, retaining gravity compensation. Its tolerance in degrees bounds each component at every source sample, with yaw measured around the circle. It limits gaps to 32 frames. It replaces the output key list with keys for this trim only. Keep the original project for later range changes.

### Review a lens seam

For a matching DJI Studio movie, use [reference alignment and Smooth heading correction](BOSMO-ALIGNMENT.md). Camera can save the lens trim for new clips with the same optical calibration. Motion stays with its source recording.

Use `agent seams PROJECT.bosmo [SOURCE_FRAME [COUNT]]` or `agent timeline DIR seams INDEX [SOURCE_FRAME [COUNT]]`. Both read the original lens pair without changing the edit. The default is the first 18 source frames or the remaining trim, whichever is shorter. Select 1–1,800 consecutive frames within the trim. The first frame starts a new flow history. Include some lead-in before a difficult turn.

The JSON report identifies the saved setting in `flow_enabled`. The analysis always computes flow so you can evaluate it before enabling it. Each frame measures 4,096 directions around the full lens boundary at the chosen cut. `raw_mae`, `warped_mae` and `balanced_mae` give mean absolute differences in ungraded luma scaled by 255 before alignment, after alignment and after local exposure correction. `shoulder_mae` checks the corrected overlap on either side of the cut. `p95` is the 95th percentile of corrected differences at the cut.

Inspect motion around `worst_frame`, the absolute source frame with the largest balanced mean. The camera may point away from the worst part of the ring. Even a low reading can hide an alignment error in flat snow. Use a moving crop for branches, ghosts and flicker. See [the measured comparisons](BOSMO-BENCHMARKS.md).

For a vertical cut, apply this patch to revision 1 of the example above. Outgoing easing belongs to the key at the start of a move. A key's view is a full camera snapshot. The first and last keys hold outside their span.

```json
{
  "revision": 1,
  "start": 8090, "end": 8135, "format": 1, "size": 1,
  "keys": [
    {"frame": 8090, "easing": 0, "view": {"yaw": -5, "pitch": -46, "roll": 0, "fov": 70}},
    {"frame": 8134, "view": {"yaw": 6, "pitch": -47, "roll": 0, "fov": 76}}
  ]
}
```

### Reuse the view and grade

In Camera, choose a stabilization mode and position the playhead on a good frame. Use **Save view** under **Gyro view**. Bosmo writes a JSON file beside the project with the shot, frame and revision in its name. Use **Apply angle** on another ride to retain the framing with its own gyro. Use **Apply path** to retime a saved move. Both protect shots with keyframes or tracking. You can also change the action lens, curvature and automatic banking in Camera.

Save the rider-relative camera and the grade independently. The view records the selected angle. It also stores a path when the source has keys or uses locked heading. Apply it to a target with a clean camera, after setting the new trim. Existing keys are protected.

```sh
"$b" save-view trim.bosmo board.json 8110
"$b" save-look trim.bosmo snow.json
"$b" save-look trim.bosmo snow.rosmolook
"$b" init "$OTHER_OSV" second.bosmo
"$b" apply-view second.bosmo forward.bosmo board.json angle
"$b" apply-look forward.bosmo graded.bosmo snow.json

# Carry a camera move to a different duration.
"$b" save-view editable.bosmo move.json 8110
"$b" apply-view second.bosmo move.bosmo move.json path
```

Use `angle` for a normal snowboard run. The new recording supplies its own sensor data and heading. For `path`, Bosmo samples the move relative to the trim, rescales it to the new duration and reduces the resulting keys with a 0.015° component tolerance per reduction. For a locked source it removes the original Smooth heading first. This keeps the baked turns of the earlier run out of the receiving camera. Unstabilized and equirectangular views cannot be saved as rider presets. Looks retain the LUT path, so the file must exist on the receiving machine. A look leaves the target camera, trim, audio and resolution unchanged.

### Portable looks and live color

Use **Before color** or **B** to compare with the ungraded source during playback. **Show grade**, B or Escape restores color. Moving a color slider also restores it. This is a monitor control. The timeline, export and agent scope report keep the saved grade. For a headless check, run `bosmo studio DIR 120 --rgb --before-color --headless-render before.png --frames 1`.

Use **Color** in the editor or launch directly with `bosmo studio DIR 120 --color`. The inspector applies to the incoming shot during an overlap. A slider drag stays with the shot where it began. Playback continues and the edit is recorded once on release. Escape cancels the draft. The preview can rebuild the 65³ color table in place on Metal and OpenGL. Moving between a direct transform and a compiled profile switches pipelines.

**Look or LUT** opens a Rosmo preset or a local three-dimensional Cube file. **Save look** writes `Look-SS-rN.rosmolook` to the project folder, with the shot number and timeline revision in its name. **Reset grade** preserves the current input transfer and LUT. **Clear** removes the LUT. Scroll to the six-band mixer to adjust hue, saturation or luminance for red, yellow, green, cyan, blue and magenta.

Use JSON for a reference to a local LUT. A portable `.rosmolook` embeds the LUT text, input transfer, profile, mixer and sliders. The shared [pack reader](bosmo/pack.blood) checks the capability, size, digest and Rosmo slider ranges. The receiving project caches a verified LUT under `.bosmo/luts` by its SHA-256 digest. An existing file must match. Save and apply preserve the source recording. Check the LUT's license before sharing a portable look.

```sh
"$b" apply-look second.bosmo alpine.bosmo snow.rosmolook
"$b" timeline Run save-look 0 alpine.rosmolook
# Use the current timeline revision. Relative input paths resolve from Run.
echo '{"revision":1,"ops":[{"op":"look","index":0,"path":"../alpine.rosmolook"}]}' | "$b" timeline Run edit -
BOSMO_TEST_TIMELINE=Run blood test --engine native
```

Use a valid nonempty OSV timeline for the optional GPU test. It compares a live exposure change with a new render of the same adjustment and checks all pixels after cancellation.

### Evaluate the snow and the board

In Color, select **Y** for luma, **RGB** to see each channel, or **Off** to stop collecting statistics. Use the **Full frame** menu to choose the top or bottom third. This lets you examine bright snow and the darker board separately. The chart groups four codes per point and uses square-root height. The clipping indicators and agent results use all 256 bins.

```sh
target/bosmo studio Board 495 --rgb
target/bosmo agent timeline Board scopes 495
target/bosmo agent timeline Board scopes 495 0 960 2560 480
target/bosmo agent scopes Board.bosmo 8407
```

The timeline takes an output frame. A single clip takes an absolute source frame. For optional crops, supply top-left X, Y, width and height in preview pixels. The returned dimensions describe the full monitor. Coordinates must be in bounds. Statistics cover opaque RGBA8 pixels after grading, transitions and captions. These are display values, so a clipped highlight here does not establish what the original 10-bit recording retained.

`scopes` contains the count, region, four histograms, nearest-rank percentiles and means. Y uses rounded Rec. 709 weights. `tint` gives red minus green and blue minus green means. `rms` measures luma deviation around the mean. All `clip` values are fractions of counted pixels. Black and white require all channels at 0 or 255, while `any_low` and `any_high` require just one. Dark and light cover luma 0–2 and 253–255.

### Project fields

| Field | Meaning |
| --- | --- |
| revision | Must match the input revision. A successful edit writes the next revision to a separate file. |
| edit | Optional replacement edit applied before individual field changes. |
| keys, remove | Remove by absolute source frame, then upsert by frame. New keys are sorted. |
| camera | Yaw, pitch, roll and horizontal field of view in degrees. Used when the key list is empty. |
| easing | 0 smooth, 1 linear, 2 ease in, 3 ease out, 4 hold, 5 jump, 6 fast ends, 7 glide, 8 custom Bézier. For 8 supply a key's `handles` with x1, y1, x2, y2 between 0 and 1. Require x1 ≤ x2. |
| level | 0 off, 1 horizon, 2 locked heading, 3 Smooth (default), 4 Ride. Use Bosmo 0.2.2 or later to open Ride edits. |
| bank | 0–100. Adds automatic roll through turns. Uses source-time turn rate, rejects held jumps and tapers near the poles. View presets include this control. |
| flow | True enables GPU alignment. False selects fixed feathering. New projects enable it. Older Bosmo files without this field retain fixed stitching. |
| curvature, action | 0 rectilinear through 1 stereographic. Action applies the landscape lens correction. |
| format | 0 landscape 16∶9, 1 portrait 9∶16, 2 square, 3 equirectangular 2∶1. |
| size | Landscape resolution 0 720p, 1 1080p, 2 2160p, 3 1440p. Portrait swaps dimensions. Large panoramas depend on the encoder's supported sizes. |
| lut, strength | Local .cube path or empty string, mix from 0 to 100. Supply your own LUT. |
| grade | Seven numbers for exposure in EV, contrast, saturation, warmth, tint, shadows and highlights. |
| tone | Blacks, whites, gamma, vibrance and hue. |
| input | 0 legacy, 1 Rec.709, 2 sRGB. LUT sampling precedes transfer conversion. Output is SDR Rec.709. |
| color | Profile, mix, highlight shoulder, shadow and highlight split tone and six hue bands. See below. |
| audio | Keep the first source audio stream if present. |

### Color profiles

To apply a profile, pass this complete `color` object in an edit patch. Omitted color fields reset to neutral. Use 0 for neutral, 1 for Alpine, 2 for Film or 3 for monochrome. Mix and shoulder range from 0 to 100. Low and high tint range from −100 to 100. Band order is red, yellow, green, cyan, blue and magenta. Each triple sets hue rotation (±60°), saturation (±100) and luminance (±100).

```json
{
  "revision": 1,
  "bank": 52,
  "color": {
    "profile": 1, "mix": 65, "shoulder": 26, "low": 3, "high": -4,
    "bands": [[0,0,0],[0,0,0],[0,0,0],[0,0,0],[-8,16,-10],[0,0,0]]
  }
}
```

The GPU builds a 65³ transform when a grade needs it. The first pass combines the source cube, input transfer, linear exposure, highlight roll-off, Rec.709 output, tone, mixer, profile and gamut compression. The render kernel samples the result for every subsequent frame in the job. Neutral input can skip this pass. Both preview and export use the same transform.

### Timelines and import limits

The [timeline guide](BOSMO-TIMELINE.md) includes an agent batch, key commands, clock conventions, restoration after a bad edit, and compatible Rosmo fields. Use FFprobe alongside FFmpeg for music duration checks. `bosmo cadence movie.mp4` decodes reduced luma in presentation order and reports isolated near-duplicate pairs surrounded by motion. It never changes playback or source timing. Repeats can be intentional. Check them before pairing footage for quality measurements.

`target/bosmo agent import shot.rosmo shot.bosmo` reads a subset of version 1 Rosmo projects. It supports source trim, camera keys, global easing and outgoing connection overrides, fixed or optical flow stitching, gyro levels, automatic bank, Action lens, profiles, grade, tone, LUT and original audio. Use the standard HEVC quality setting. Project files refer to local media. Check the converted snapshot with `show` before rendering.

The port expects matching square, constant-rate lens streams and DJMD metadata in a nonfragmented OSV. It targets the tested 10-bit recordings. The full project library, general-purpose extensions, masks and persistent job queue still need porting. The importer rejects known unsupported effects and adjustments. It is a one-way conversion, with no guarantee of round-tripping future Rosmo fields.

## Implementation

* [Container](bosmo/container.blood) and [DJMD](bosmo/djmd.blood) parse sample tables and metadata with bounded reads. Both native sensor timestamps are checked against the source frame clock.
* [Stabilization](bosmo/stabilize.blood) unwraps heading with a pole guard. Smooth compares gravity in camera coordinates with a short history centered 900 ms earlier. To detect the apex of a carve it also checks how far gravity departs from the midpoint of the observations one second before and after. Each contribution fades when the recording lacks support. The combined effect on heading is bounded at 1.5°. Gravity still follows each recorded pose. [Camera baking](bosmo/bake.blood) turns that motion into source-time keys.
* On macOS, [native decode](bosmo/native.blood) binds both 10-bit camera surfaces via CVMetalTextureCache. The [Metal pipeline](bosmo/metal.blood) reuses its command queue, scratch storage, LUT and pipelines. [Projection](bosmo/projection.blood) and [color](bosmo/color.blood) run together. [Delivery](bosmo/delivery.blood) writes luma and chroma directly into encoder pixel buffers. The desktop uses a Metal texture when available. CPU playback benchmarks and stills read back pixels. Direct export avoids that full-frame copy.
* [Optical flow](bosmo/flow.blood) tests 37 disparities at each of 1,024 directions. It routes the cut, resamples the sensors in 8 × 4 patches, then repeats the solve at 2,048 directions with a smaller footprint. At fine resolution a second iteration samples the corrected sensors in a narrower patch. Both fine fits account for brightness differences while solving both motion axes. Gyro transport carries the fine correction between adjacent frames. Fast changes release it. Flat snow does not accumulate a second motion estimate. On macOS all nine passes share a Metal command buffer and require at least 32 lanes per SIMD group. An isolated still starts with fresh history and can differ from continuous playback at the seam.
* [Publishing](bosmo/media.blood) stages renders alongside the destination. A successful render is published with a no-clobber hard link. Use a local file system supporting hard links.

## Bloodshot review

Reviewed [Bloodshot at 2b66ec8](https://github.com/anomalyco/bloodshot/tree/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098), its skill, setup and footage guides, and exercised its local catalog. The upstream workspace includes native host adapters and film-specific dependencies. Bosmo keeps the small reusable algorithms separate so its CLI can ship independently.

| Bloodshot source | Application to 360 editing | Status |
| --- | --- | --- |
| `src/mac/video_reader_internal.h` | Bound speculative decode work and check sample timestamps. The worker hands over a pair of fisheye buffers and prepares the incoming optical flow for a new pipeline. | [Preroll](bosmo/preroll.blood) and [paired reader](bosmo/native.blood). |
| `src/edit/sequence.blood` | Rational frame boundaries avoid accumulating drift with 30000/1001 sources. | Adapted in [clock](bosmo/clock.blood). |
| `src/project/tracking/stabilize_math.blood` | Error-bounded key reduction, extended to unwrapped headings and the full camera view. | Adapted in [bake](bosmo/bake.blood). |
| `src/host/tracking/track_recovery.blood` and `src/project/tracking/follow_math.blood` | Track on tangent-plane crops. Reproject to spherical directions. Retain the first trusted subject crop through occlusions and keep predicted positions out of the observation history. | Adapted in [tracking](BOSMO-TRACKING.md) with an immutable seed and two-match confirmation. |
| `src/edit/ramp.blood`, `src/edit/inverse.blood` and `src/project/ops/ops_inverse.blood` | Use one source-time map for speed ramps, gyro sampling and audio. Give edits typed inverses for timeline undo and agent transactions. | Adapted in [timing](bosmo/timing.blood) and [timeline history](bosmo/history.blood). |
| `src/project/media/conform.blood` and `src/audio/mix_duck.blood` | Align audio to the frame clock across cuts and duck music around live sound. | [Sample-clock mixing](bosmo/sound.blood) and [variable time stretching](bosmo/stretch.blood) implemented. [Streaming music ducking](bosmo/duck.blood) uses the same output clock. |
| `src/mac/metal_shared.m` | Reuse compiled Metal work when only the grade changes. | Each timeline [stream](bosmo/stream.blood) retains its compatible pipelines and refreshes the derived color table at a cut. |
| `src/project/render/parity_tests.blood` and `src/project/render/scopes.blood` | Compare aligned renders, examine seam motion and check highlight clipping on snow. | Offline comparisons, [Metal histogram and region analysis](bosmo/scope.blood) and [live scopes](bosmo/histogram.blood). |

See [benchmark protocol and results](BOSMO-BENCHMARKS.md) for performance and the current quality gap.
