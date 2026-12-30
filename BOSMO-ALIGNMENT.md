# Matching a reference movie

The Camera inspector can match a DJI Studio export to an individual shot. The comparison runs locally in a child process. It measures the offset of features in the overlap between the lenses. For short shots in Smooth or Ride mode it also measures horizontal drift using features away from the overlap. The result keeps your keyframes, effects, music and color settings editable.

## Try the camera controls

1. Trim the shot to the same source frames as the reference. Match its view, lens, aspect ratio and stabilization. Use normal speed. Choose a frame outside a transition. Use a single-shot reference without titles or transitions.
2. In **Camera**, turn on **Optical flow**. Scroll to **Lens alignment** and choose **Match movie…**. Select the reference MP4. The movie needs a known frame count. You can cancel near the top of Camera. Changing the project or saving another edit before the result arrives invalidates the pending analysis.
3. Check the seam at normal speed and with **D** for detail. Use **S** for a seam map, **F** for fixed preview and **G** for gyro bypass. The map shows differences between sensor samples. It cannot measure registration against the reference movie.
4. Press **M** or click **Before match**. This suppresses the fitted heading and all three lens corrections, including any manual trims. Optical flow and the selected stabilization continue. Press M again to return. The switch affects only the monitor.
5. Use **Undo** to return to your earlier settings. Redo restores the match. Adjust yaw, pitch and **Seam shift** by hand if needed. **Remove matched motion** keeps the lens correction. Switching away from the matched mode suspends the heading correction. Returning to that mode restores it.

A successful match writes a file such as `Seam-01-r4.json` in your project. **Load match…** reapplies it. Applying the same profile twice replaces the settings. It never adds the same rotation twice.

**Reuse yaw and pitch for this camera** stores only the current seam yaw and pitch in the project. New raw OSV shots get those values when their two sets of lens calibration coefficients match. Imported edits and existing timeline shots keep their own settings. **Clear project seam defaults** clears all saved camera defaults in that project. Either action is undoable. The default is opt-in because scene depth and motion can change the best setting.

## Agent commands

Use new output names. The single-shot form creates a copy.

```sh
b="$PWD/target/bosmo"
"$b" agent match-seam ride.bosmo studio.mp4 match.json
"$b" agent apply-seam ride.bosmo matched.bosmo match.json
"$b" agent export matched.bosmo review.mp4
```

The timeline form analyzes one shot using its source clock and the timeline's output aspect. It writes a profile without modifying the timeline. Read the timeline revision before starting the worker and apply the result only against that revision. The following example uses jq.

```sh
set -eu
p="$PWD/Board"
revision=$("$b" agent timeline "$p" | jq -r .revision)
"$b" agent timeline "$p" match-seam 0 "$p/studio.mp4" "$p/match.json"
printf '{"revision":%s,"ops":[{"op":"alignment","index":0,"path":"match.json"}]}\n' "$revision" |
  "$b" agent timeline "$p" edit -
"$b" agent timeline "$p" camera 0
```

- `alignment` takes a shot index and a profile path. Relative paths in edit operations start at the project directory. A mismatched lens profile fails the batch. A matching camera on another recording receives only yaw and pitch. The optional shift follows the source path, frame count and trim. Applying a profile without a compatible shift resets it to zero.
- `remember_seam` takes a shot index. `clear_lens_trims` takes no fields. Up to 32 lens configurations can have defaults in a project.
- `camera` reports the current `seam_shift`, `heading_level` and `heading_adjustment` separately from the authored camera. Level 0 means no curve, 3 means Smooth and 4 means Ride. Old profiles without per-sample levels use Smooth. Use 0.2.5 or later to open projects with seam shifts or Ride profiles. A `shot` change with the embedded shot revision and `"heading":[]` removes the matched heading.
- CLI status 5 means the reference clock, trim, speed or aspect was incompatible. Status 6 means the fit lacked support, failed the held-out test or belonged to another calibration.

## What the profile measures

The matcher decodes the reference and the source once. A reader queues at most two selected gray images while Metal measures the preceding frame. The matcher waits for the decoder and the cadence check to succeed before publishing a profile. With differing frame rates it keeps one reference frame of lookahead to recognize an isolated near-repeat surrounded by motion. It accepts a small rate difference up to 0.11% and at most one extra frame. Multiple repeats inside the scan window fail the match. An identified repeat changes only the comparison indices. Export timing and original source frames are unchanged.

The [Metal matcher](bosmo/register.blood) searches a ±13 pixel neighborhood at half preview size, or one third for panoramas. Tiles share the search window. Local normalized correlation reduces sensitivity to grading. A close runner-up, weak texture or a peak on the search boundary disqualifies a match. The [fit](bosmo/alignment.blood) uses the existing projection and recorded gyro pose to interpret displacement in lens coordinates. Every third sampled frame is reserved for validation. The fit must reduce the mean absolute overlap-normal residual by over 6% and over 0.02°. The JSON fields `before_deg` and `after_deg` measure this residual after any heading correction. They do not report optical flow between the two sensors, full-image pixel error or perceived image quality.

A rotation moves opposite sides of the overlap in opposite directions. A **Seam shift** moves both in the same direction along the camera’s lens axis. The displacement tapers to zero outside the overlap region. The matcher tries this extra term only when both the training and validation sets cover a wide enough range of directions. It keeps the shift only if the absolute mean residual improves by more than 5% and 0.012° over the rotation-only fit. A shift is limited to ±0.5° and stays out of camera defaults and view presets. Its benefit depends on the scene.

The scan takes up to 160 samples on shots eligible for heading correction, reserving every third one for validation. Other shots use up to 60 samples within the first 900 frames. At most 107 measured heading points and two endpoint anchors fit in the existing 120-point format. [Motion matching](bosmo/heading_match.blood) requires Smooth or Ride mode, at most 900 source frames, no existing subject tracks, enough matches away from the overlap and improvement on separate validation frames. It limits corrections to ±1.5° and interpolates them in source time. The profile binds the motion to the source path, frame count and trim. Moving a source to a new path can prevent reapplying motion from a saved profile. A view preset or camera default never copies a ride's heading samples. Creating a subject track later fades the correction out around the tracked interval. Baking a camera folds the correction into its keys once.

These checks help reject unrelated footage. A moving foreground, repeating branches or an incorrectly matched view can still give a misleading estimate. Review the rendered result before saving a camera default.
