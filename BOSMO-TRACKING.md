# Following a subject in a 360° clip

Use a local Rosmo tracking.embedding.v1 pack such as Snow Match. Place Snow.rosmoext in the project folder or next to the CLI, or set BOSMO_TRACKER to its full path. The macOS app also checks `~/Library/Application Support/Bosmo/Snow.rosmoext` and its Resources folder. When no pack is available, **Track subject** opens the file picker. No network connection or Python installation is needed.

To package a local copy of the model with the app, run `BOSMO_SNOW_PACK=/path/to/Snow-Match packaging/bosmo-macos.sh`. The directory should contain Snow.rosmoext, README.md and Apache-2.0.txt from the extracted pack. A build without this option omits the model.

## In the editor

1. Choose a frame where the subject is easy to distinguish. Move outside any transition. Select **Camera → Track subject**. The editor holds that frame for selection.
2. Drag a box around the subject on the video, keeping the background out of the box. Escape cancels selection. Tracking starts at that source frame and goes forward to the end of the shot or the next follow boundary.
3. Review the result. Mint indicates visual matches, amber indicates estimates. Use **Next gap** to visit an estimated span. A match can still be wrong. Check nearby people, fast turns and trees, particularly where the subject changes size.
4. Use **Follow from** and **Follow until** at the playhead to trim the active range. Choose the strength from the **Smooth** menu. Use **Track again** for a correction starting at a clear frame. **Clear follow** removes that section. Undo restores the last edit.

Tracking runs in a local worker. Playback and seeking are available during analysis. A saved change to the timeline or a folder switch invalidates a pending result. Run tracking again after making the change. Only one tracking job runs in a window. **Cancel tracking** stops it. Project files contain observations and can be opened and rendered without the original model.

## Follow between two boxes

1. In Camera, choose **Track range** on an untracked frame. Inside a follow choose **Repair range with two boxes**. Right-drag to find the subject, scroll to zoom and drag with the left button to box them.
2. Seek ahead within the same shot. Choose a clear view of the same person after the obstruction. Right-dragging and scrolling while choosing the range only change the temporary view. Choose **End box**, then draw again. Press Escape to abandon the range.
3. Play through the result. Mint brackets show a selected point or a visual match. Amber means the position is estimated. The brackets show the raw center with an approximate size. The smoothed camera can point elsewhere. Use **Next gap** to inspect uncertainty and **Hide target** for a clean preview. Brackets are editor controls and never appear in an exported movie. They hide during overlaps, inspection and camera drags.
4. If the person changes direction or becomes very small, add another correction closer to that moment. An in-place repair keeps surrounding raw samples, handles, smoothing, offset, axes and handoff. Smoothing can affect the view on nearby frames. Each accepted range takes one Undo.

Both selected frames are included. The second must map to a later source frame. Choose two frames in one existing follow or in a gap between follows. A range cannot cross another section or use a blended frame. A long disappearance may have no visual evidence. Use a hidden guide for a known absence. Bosmo cannot identify someone from an obstructed view.

## Through the CLI

Every range uses an inclusive start and an exclusive end. A single clip uses source frames. A timeline seed uses an output frame, including changes in speed and rate. The box is left, top, right, bottom in the visible video, normalized from zero to one. Do not include letterboxing. A timeline selection must fall inside one unblended shot. If you omit the optional final argument in the commands below, tracking runs to the end of the shot.

```sh
b=target/bosmo
"$b" still skier.bosmo 1810 before.png
"$b" track skier.bosmo follow.bosmo 1810 0.442 0.318 0.519 0.578 Snow.rosmoext 2170
"$b" subjects follow.bosmo
"$b" motion follow.bosmo > camera.csv
"$b" export follow.bosmo follow.mp4
"$b" timeline Run camera 0
"$b" timeline Run track 1 0 0 0.442 0.318 0.519 0.578 Snow.rosmoext 2170
"$b" timeline Run undo 2
```

These coordinates are an example for a particular view of 0056. Check the actual preview first. The two numbers after timeline track are the timeline revision and zero-based shot index. The next number is the output frame. The final number is always a source frame. A successful timeline analysis creates one history entry.

### Range commands

Supply at least two boxes in ascending order. The clip command uses source frames. The timeline command uses **output** frames for every box. Times that resolve to the same source frame are rejected. Coordinates describe the video region at the specified frame. Optional `view` supplies a temporary camera in the displayed format, including its horizontal field of view in degrees. Leave it out when boxing the rendered shot as it stands.

```json
[
  {"frame":1800,"left":0.466,"top":0.403,"right":0.534,"bottom":0.597},
  {"frame":1890,"left":0.455,"top":0.373,"right":0.545,"bottom":0.627,
   "view":{"yaw":-58.2,"pitch":-16.6,"roll":0,"fov":96}}
]
```

```sh
"$b" agent track-range source.bosmo follow.bosmo boxes.json Snow.rosmoext
"$b" agent timeline Run track-range 1 0 timeline-boxes.json Snow.rosmoext
"$b" agent guide-range "$OSV" guides.json Snow.rosmoext > path.bosmo
"$b" agent timeline Run guide-range 2 0 guides.json Snow.rosmoext
```

The status returned for a repair describes the interval that changed. Inspect the saved project for the entire follow. New range tracks use `fit: "linear"` and smoothing at 95%. Use Bosmo 0.2.3 or later for those files. Older follows retain their original smoothing model.

## Guided reacquisition

For long absences or dramatic scale changes, supply an ordered array of key observations. Both guide commands take source frames, including on a timeline. Angles use degrees in the locked, leveled initial gyro basis. Height is the vertical angular extent. The optional width-to-height ratio `aspect` defaults to 0.63. The original `guide` requires a constant aspect. The new `guide-range` accepts changing aspect. At least two guides are required.

```json
[
  {"frame":1755,"pan":-127.2,"tilt":-4.6,"height":9.6,"visible":true},
  {"frame":1770,"pan":-118.6,"tilt":-4.0,"height":10.8,"visible":false},
  {"frame":1785,"pan":-109.6,"tilt":-4.0,"height":11.2,"visible":false},
  {"frame":1800,"pan":-90.6,"tilt":-6.4,"height":13.8,"visible":true},
  {"frame":1815,"pan":-77.0,"tilt":-8.4,"height":17.4,"visible":true}
]
```

```sh
"$b" guide "$OSV" guides.json Snow.rosmoext > guided.bosmo
"$b" subjects guided.bosmo
"$b" timeline Run guide 3 0 guides.json Snow.rosmoext
```

The original `guide` scores 25 candidate patches between visible endpoints at most four seconds apart. Longer distances are estimated. The [range solver](bosmo/range.blood) can search longer intervals. Each Metal dispatch scores crops at 77 locations and three scales. Blood uses both fixed endpoints, local texture and color to pick a connected path across frames. Short intervals buffer up to 159 interior feature rows. Longer intervals read the final appearance first and store two bytes per candidate per interior frame. If the two appearances disagree enough that even a perfect candidate would be rejected, the interval is estimated directly. Both modes preserve hidden intervals as estimates and include the final guide. A timeline guide preserves the existing shot trim and stabilization level.

## Repair and exchange

An edit for `bosmo edit OLD.bosmo NEW.bosmo PATCH.json` can contain the following fields. On a timeline put the same object under `changes` in a `shot` operation, using the embedded project's revision.

```json
{
  "revision": 3,
  "follow": {
    "at": 1850,
    "start": 1830,
    "end": 2160,
    "smooth": 80,
    "offset": [2, -1],
    "mode": "both",
    "ease_seconds": 0.32,
    "handoff": "smooth"
  }
}
```

- Use `at` to name a currently active source frame. You may omit it when there is just one section. The bounds in `subjects` distinguish available samples from active handles. Multiple active sections cannot overlap.
- Modes are `both`, `pan` and `tilt`. Adjacent handoffs are `smooth`, `linear`, `cut` or `manual`. Automatic banking ignores the jump across subject boundaries. Panorama output follows only longitude.
- A `bridge` such as `[1830,1845]` keeps its two observed endpoints and replaces the interior with estimates along the short longitude arc. Use `split` with one source frame, or `remove` with true, as separate edits. Pass `subjects: []` to clear all sections.
- `bake` converts the followed path into editable keys on a locked gyro frame and clears the live follow in the new document. Use `save-view` to transfer camera motion to another recording without transferring the subject.

```sh
"$b" save-track guided.bosmo skier.rosmotrack 1810
"$b" apply-track fresh.bosmo restored.bosmo skier.rosmotrack
```

The portable file contains one section in the level 2 basis. The importer checks the recording's filename, frame count and rate, then converts the samples to the project's gyro basis. Applying it replaces the target's subject list. Importing a complete Rosmo project retains its other sections.

## Engine

The [Metal kernel](bosmo/match.blood) samples calibrated tangent-plane crops from a companion dual-fisheye LRF or from both original OSV planes. It runs the MobileNetV3 stem, depthwise block and 24-dimensional projection in shared GPU memory. Only the descriptors come back to Blood. The loader verifies the manifest, payload size, SHA-256 and finite weight bounds. The checksum detects corruption. Only use trusted packs.

[Box search](bosmo/box.blood) keeps an immutable seed and a recent descriptor. A miss freezes learning and recovery needs two consecutive compatible proposals. Search is local and the single-box path uses a fixed angular scale. It can drift or miss a distant re-entry. [Guided tracking](bosmo/guided.blood) accepts new scale and position observations. Both use [spherical smoothing](bosmo/subject.blood) with confidence weighting and boundary correction, preserving manual roll and FOV.
