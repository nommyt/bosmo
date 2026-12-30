# Bosmo and Rosmo on 0014 and 0056

## Sound in Bosmo 0.2.7

On a 12.11 s portrait 0014 edit with two transitions, a speed ramp, camera audio at 28% and music at 64%, the suggested threshold was −23 dB. At 10 dB depth the measured mean reduction was 3.98 dB across 581,381 stereo samples. The monitor mix and standalone AAC file matched byte for byte. Their decoded audio also matched the exported movie. A stereo tone test at 12 dB depth measured a 12 dB change in music during the voice interval. Separate bypass tones retained their levels within 0.3 dB. The test checks lookahead, hold and release using decoded samples.

Over six alternating runs after one warmup, median time to prepare the mix fell from 278 to 232 ms with the ramp cache. On a 28.16 s timeline with four music layers and a 0.5×–1×–0.5× curve, median time went from 574 to 500 ms. Each comparison changed the threshold. Cached and fresh AAC and meter data matched for every pair. The measurements include process launch and exclude playback device latency.

## Stitching, heading and color cuts in Bosmo 0.2.6

The new optical flow pass keeps a recent estimate where the lenses agree. It lets go when an object crosses the overlap and corrects the estimate against a narrower patch of the current sensors. This also runs without a reference movie. On every sampled frame in these ranges the balanced mean absolute difference between the two corrected luma samples at the cut was lower. The comparison uses 4,096 directions per frame, in 8-bit equivalent codes, with a fresh history per recording.

| Recording and source frames | Mean at cut 0.2.5 → 0.2.6 | Mean at shoulders 0.2.5 → 0.2.6 |
| --- | ---: | ---: |
| 0014, 7912–8544 | 1.865 → 1.545 | 2.263 → 2.251 |
| Trees within 0014, 8392–8451 | 1.621 → 1.323 | 1.986 → 1.963 |
| 0055, 0–432 | 3.274 → 2.759 | 4.108 → 3.988 |
| 0056, 1750–2129 | 3.117 → 2.507 | 3.850 → 3.722 |

Brightness agreement can improve even when geometry is wrong. The next check measures feature positions against DJI Studio. For the same 0014 snowboard trim and Action camera as in 0.2.5, the matcher now measures every fourth frame. It produced a heading curve with 107 points in both modes. The earlier matcher used every eleventh frame. The same reference informed the fit and the evaluation, so this is evidence for this clip only.

| 1280 × 720 sample | Shared points | Smooth 0.2.5 | Smooth 0.2.6 | Ride 0.2.5 | Ride 0.2.6 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Full frame | 377,102 | 1.430 / 4.234 | 1.375 / 4.191 | 1.426 / 4.249 | 1.376 / 4.191 |
| Within 2° of the nominal seam | 3,636 | 1.329 / 2.738 | 1.312 / 2.487 | 1.335 / 2.691 | 1.320 / 2.483 |
| Same band on frames neither scan used | 2,532 | 1.317 / 2.723 | 1.317 / 2.490 | 1.323 / 2.668 | 1.322 / 2.488 |
| Trees within 2°, output frames 480–539 | 391 | 1.097 / 2.280 | 1.014 / 2.072 | 1.051 / 2.266 | 1.013 / 2.025 |

Each cell gives median / p90 distance to the Studio export in pixels. The 632 unique pairs exclude the duplicated reference frame at 89. Use the same bidirectional feature check described for 0.2.5 below. The separate 0055 panorama at 1280 × 640 changed little, from 1.214 / 2.924 to 1.205 / 2.927 px on 7,260 common seam features.

A robust rotation fit away from the overlap used 290,386 common observations, at least 360 per frame. RMS heading error relative to Studio fell from 0.0736° to 0.0374° for Smooth and 0.0724° to 0.0374° for Ride. RMS change of the error fell from 0.0224° to 0.0168° per frame and 0.0222° to 0.0167° respectively.

On 1,727 track pairs still inside the seam a frame later, the p90 change in registration error fell from 1.212 to 1.152 px/frame for Smooth and from 1.212 to 1.158 for Ride. For the 135 pairs across 37 tree frames those figures were 1.496 to 1.426 and 1.522 to 1.460. Median tree movement improved slightly in Smooth and rose from 0.572 to 0.581 in Ride. Occlusions and fast branches still deserve visual review.

### Color cuts on the M1 Max

Run [Check grades](packaging/bosmo-check-grades.sh) with the Steady kit directory as its argument. It uses the CLI to split 192 frames of 0014 into 16 consecutive shots, switching among four profiles every 12 frames. It checks all decoded frames for the expected color or monochrome section and verifies the saved document after using Before color. FFmpeg, FFprobe and jq are required.

For timing, both binaries opened an identical 0.2.5 project with that cut pattern. Three paired runs used the order old/new, new/old, old/new. Median full-speed monitor rendering at 2560 × 1440 took 2.962 s before and 1.092 s after. Frame p95 fell from 86.4 to 6.6 ms. Both builds met all deadlines in a separate paced run. Total 3840 × 2160 HEVC export including audio fell from 3.339 to 2.542 s. The longer four-shot test had little change in export speed. These are cut-specific results. The headless monitor exercises the Metal texture path without window presentation or live audio.

A separate two-picture GPU queue did not consistently improve 4K or 8K export on this machine. The build keeps ordered delivery.


## Motion matching in Bosmo 0.2.5

The [reference matcher](BOSMO-ALIGNMENT.md) now fits a shot-specific seam shift when yaw and pitch alone leave an offset that is consistent on separate samples. In 0014 the fitted shift was +0.103° for Smooth and +0.100° for Ride. The panorama 0055 retained its two-angle fit, with no shift. The shift changes the direction sampled near the overlap. It does not change the pairwise optical flow solver.

For 0014, use the same 633-frame trim, Action 170° and pitch −47° throughout. The 0.2.4 Smooth project already had a heading and seam match. The earlier Ride project had only manual lens trims, so its change includes adding a heading match. Both new projects use the same DJI Studio export for fitting and measurement. They are tests on a known shot. They do not measure automatic alignment on unrelated footage.

| Region at 1280 × 720 | Common observations | Smooth 0.2.4 | Smooth 0.2.5 | Ride 0.2.4 | Ride 0.2.5 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Whole frame | 375,686 | 1.45 / 4.30 | 1.43 / 4.23 | 2.65 / 6.63 | 1.43 / 4.24 |
| ±2° seam | 3,558 | 1.94 / 3.61 | 1.32 / 2.74 | 2.71 / 6.64 | 1.33 / 2.69 |
| Seam outside the sampled frames | 3,251 | 1.94 / 3.60 | 1.33 / 2.74 | 2.71 / 6.61 | 1.33 / 2.69 |
| Trees at frames 480–539 | 378 | 1.47 / 2.82 | 1.08 / 2.26 | 3.54 / 5.38 | 1.03 / 2.23 |

Cells show median / p90 distances in pixels to the Studio reference. After excluding the repeated reference frame at 89, use 632 unique pairs. Start with up to 600 corners per reference frame. Track them in both directions with a 21 × 21 Lucas–Kanade window and four pyramid levels. Retain tracks with forward error below 20 and reverse distance below a pixel in all four renders. Use a fixed nominal overlap mask. Exclude every 11th output frame for the unsampled row. In the separate 0055 panorama comparison at 1280 × 640, median and p90 seam distances were unchanged at 1.216 and 2.932 px on 7,292 common features.

A robust small-angle rotation fit away from the seam used at least 359 shared features per frame. Ride yaw RMS relative to the reference fell from 0.392° to 0.072°. Smooth stayed at 0.074°. On the 131 tree feature pairs still in the seam a frame later, the p90 change in the two-dimensional registration error rose from 1.50 to 1.53 px/frame for Smooth and from 1.38 to 1.54 for Ride. Median changes were 0.58 to 0.59 and 0.69 to 0.57 respectively. Better correspondence does not imply less visible shimmer. Review high-motion tree edges separately.

On the M1 Max, the packaged app exported the 3840 × 2160 movies with audio in 7.22 s for Smooth and 7.07 s for Ride. A two-frame reader queue overlaps reference decode with OSV rendering. In paired tests the concurrent reader and parallel Metal search reproduced the serial match profiles byte for byte. The packaged run took 5.38 vs 5.15 s for Smooth, 4.93 vs 5.12 s for Ride, and 3.79 vs 3.52 s for Panorama. Results varied across runs. No consistent speed gain is established.


## Checking cuts in Bosmo 0.2.4

Inside the Bosmo Cuts kit, run **Check playback.command**. The [script](packaging/bosmo-check-playback.sh) also accepts the absolute path of the kit. It uses original snapshots, writes new files under the system temporary directory, and prints the location. It exercises 0056, the portrait 0014 edit with music, a switch between recordings and a rapid series of effects. It compares seven final monitor PNGs, verifies two full portrait exports and compares hashes of the decoded video and PCM. Codec or driver changes can affect the latter test. Inspect differing frames before drawing a conclusion.

To isolate a single cut, run the following in the kit with new image paths.

```sh
b="$PWD/Bosmo.app/Contents/MacOS/bosmo"
p="$PWD/Originals/Follow Lab"
BOSMO_PREROLL=0 "$b" studio "$p" 383 --realtime 130 --headless-render cold.png
"$b" studio "$p" 383 --realtime 130 --headless-render warm.png
cmp cold.png warm.png
"$b" agent timeline "$p" playback 383 130
```

The first line of each studio report is JSON. `--realtime` renders every requested frame, starting the clock after startup. It sleeps until each frame is due at the timeline's rational frame rate. `late_frames` counts frames completed after the next deadline, including effects of scheduling and earlier stalls. No frames are intentionally dropped. The real editor may skip to keep up with audio. These tests exercise the monitor path without window presentation, user input or audio playback.

`--measure` and agent playback run unpaced. Use them to study throughput. `render.timing` reports the cost of the first frame of each incoming shot, including its first blended frame. Frame and shot numbers are zero-based. `worst_ns`, `over_budget` and percentiles omit startup and intentional sleeps. `submitted`, `used`, `discarded` and `wait_ns` cover speculative work and total waiting time on the response channel. A worker can compete for decode bandwidth at full speed. Compare whole-run timing as well as individual cuts. Use `total_ns` for the whole export including finalization.

## Range tracking in Bosmo 0.2.3

On 0056 the same sparse guides drove the original guided tracker and the new range solver. The table compares the smoothed view from `bosmo motion` with the other visible guide positions inside four disjoint intervals. Each value is the median angular separation between two unit vectors in degrees. Both use locked heading. The clips were used during tuning. The 71 omitted points are a regression check against the existing guides, with uncertainty in the labels and no independent identity verification.

| Source frames inclusive | Input guides | Omitted positions | Guided view | Range view |
| --- | ---: | ---: | ---: | ---: |
| 0–930 | 9 | 17 | 4.38° | 3.31° |
| 1755–2250 | 8 | 11 | 2.27° | 1.18° |
| 2850–3660 | 10 | 29 | 4.49° | 1.39° |
| 12180–12655 | 6 | 14 | 7.14° | 5.62° |
| All four | 33 | 71 | 4.49° | 2.17° |

The 90th percentile fell from 12.59° to 10.08°. Raw sample median fell from 4.93° to 2.25°. All 14 withheld points in the crowded ending had zero confidence with the new method. They show interpolation quality only.

On a separate run using all 161 guides, the 13-frame centered RMS residual of the unwrapped yaw and pitch fell from 0.0852° to 0.0669° over 12,656 frames. The new solver accepted fewer positions as observed (2,082 compared with 2,733). The 10,574 estimates include a long absence. A smooth estimate does not establish where the skier was.

The M1 Max took 6.44 s to construct this full guided path with the camera LRF beside the OSV. This excludes movie rendering. On a separate two-box interval from frame 0 to 930 the two crops disagreed. Skipping the interior once no match could pass the acceptance gate took 0.34 s compared with 2.33–2.40 s with a full scan and gave identical samples. A two-buffer Metal trial yielded no consistent throughput gain and was dropped.

For a portrait camera drag on the full project, the median CPU time to assemble Metal parameters fell from 9.13 to 4.14 microseconds across three 5,000-update passes per method. This isolates camera parameters and excludes display, decoding and GPU execution. Tests compare the complete parameter arrays for all four formats. The preview brackets are drawn separately in the UI after rendering.

## Ride in Bosmo 0.2.2

Ride is opt-in. When the camera points nearly vertically, the horizontal projection of the forward axis can change sign even during a small rotation. Ride integrates the measured twist about world gravity inside that interval. It smoothly distributes any disagreement with the two reliable endpoints. Outside those intervals it follows the projected heading. A 1.1 s neighborhood weights turns using changes in heading and gravity. A bank correction is bounded to 0.225°. These timings were tuned with 0014. They need testing on other mounts.

### Steep-tilt replay

The reports use the same trimmed source frames for both modes. Steps are peak absolute heading change in degrees per frame. Jitter is in degrees, using a 13-frame centered mean at 30000/1001 fps. These are gyro path measurements. They do not prove visual similarity to DJI Studio. The tilt sections are separate from the reference export.

| Recording and source interval | Smooth step | Ride step | Smooth jitter | Ride jitter |
| --- | ---: | ---: | ---: | ---: |
| 0014 [16960,17090) | 8.327 | 0.985 | 3.370 | 0.148 |
| 0014 [17100,17191) | 9.290 | 4.392 | 5.131 | 1.027 |
| 0056 [1650,1900) | 7.845 | 0.618 | 1.809 | 0.085 |

### Board against the DJI Studio reference

Same 633-frame trim, pitch −47°, Action 170°, no fitted heading. The analysis below uses 632 frames after accounting for the repeated frame in the reference. Each cell shows median / p90 distance in pixels at 1280 × 720. The seam mask uses the same nominal ±2° region for both versions. The test retains only features with successful forward and backward tracking in both renders of each pair. Counts differ between the two trim settings. The manual calibration was +0.45° yaw, −0.30° pitch.

| Region | Paired features | 0.2.1 Smooth | 0.2.2 Ride |
| --- | ---: | ---: | ---: |
| Manual trim, whole image | 374,960 | 2.923 / 7.058 | 2.649 / 6.619 |
| Manual trim, seam | 3,467 | 3.167 / 7.371 | 2.688 / 6.680 |
| Manual trim, trees | 349 | 4.978 / 6.300 | 3.569 / 5.348 |
| Zero trim, whole image | 374,657 | 3.020 / 7.203 | 2.745 / 6.967 |
| Zero trim, seam | 3,357 | 4.917 / 9.862 | 5.466 / 10.172 |
| Zero trim, trees | 349 | 8.165 / 10.534 | 7.628 / 10.179 |

The untrimmed seam regressed even as overall feature alignment improved. This measures changes in the rendered image, including camera direction. The optical flow algorithm is unchanged in this build. For a shot with a matching reference, the existing fitted Smooth profile remains closer on 0014. This comparison uses the tuning footage and cannot establish parity on new runs.

### Preparation and rendering

The long filter now accumulates two cosine harmonics in double precision. The fast path uses one. Both clamp endpoints and restart every 8,192 frames. A direct convolution remains as a test oracle. Smooth changed by at most 0.00005° in the path CSV on 0014, 0056 and 0055. The preview and exporter compute only the modes they use, with additional paths cached as needed on each live stream.

On the M1 Max, median internal load time across nine warm runs of `inspect` on 0014 went from 23.79 to 20.67 ms for Smooth. Ride took 21.10 ms. On 0056, Smooth went from 15.75 to 13.45 ms. On the short 433-frame 0055 it went from 0.45 to 0.50 ms. These timings exclude process startup, video decoding and playback. A direct Metal 3840 × 2160 Ride export with sound took 7.16 s for 633 frames on the same machine. This is one local observation.

## Reference alignment in Bosmo 0.2.1

The [matching workflow](BOSMO-ALIGNMENT.md) used existing DJI Studio exports of the Board shot and a 433-frame 0055 panorama. Both recordings reported identical lens calibration. The reference supplied the target motion. These are results on those two shots. They do not establish performance on another ride or automatic stabilization without a reference.

The 0014 profile measured +0.499° yaw and −0.216° pitch. It also saved 40 source-frame heading samples including an endpoint. The 0055 panorama used Lock mode and received +0.802° yaw and −0.056° pitch, with no motion curve.

| Region | Pairs | Zero trim | Previous tune | Matched |
| --- | ---: | ---: | ---: | ---: |
| 0014 whole image | 374,558 | 3.019 / 7.201 | 2.924 / 7.058 | 1.446 / 4.294 |
| 0014 seam | 3,353 | 4.929 / 9.877 | 3.199 / 7.426 | 1.939 / 3.634 |
| 0014 seam outside sampled frames | 3,065 | 4.914 / 9.885 | 3.254 / 7.425 | 1.943 / 3.620 |
| 0014 seam at trees, frames 480–539 | 336 | 8.385 / 10.537 | 4.979 / 6.226 | 1.471 / 2.759 |
| 0055 seam | 7,261 | 2.885 / 4.513 | — | 1.213 / 2.918 |

Each cell reports median / 90th percentile distance in pixels to the DJI Studio feature. Movies were decoded to gray at 1280 × 720 or 1280 × 640. The independent Lucas–Kanade check used up to 600 corners per reference frame with a 21 × 21 window and four pyramid levels. Only common bidirectional correspondences with return error under one pixel and forward error below 20 were included. The seam band is within 2° of the nominal camera overlap in the original target view. The 0014 check pairs 632 unique frames after skipping reference frame 89. The 0055 check uses all 433. The unsampled check excludes every 11th frame of 0014. The same reference supplies both calibration and evaluation. Feature displacement measures registration, which can improve even if a double edge remains.

One local M1 Max run matched 0014 in 5.35 s. Fusing cadence detection with the reference decode had produced the same profile in 5.46 s versus 8.42 s in two passes. The packaged preview benchmark bound 633 Metal textures at 2560 × 1440, with 212.5 fps once warm and 8.21 ms p95. This is unpaced rendering. The 3840 × 2160 Main10 movie with AAC completed in 7.17 s including finalization. The 3840 × 1920 silent panorama completed in 4.57 s. Both passed full decode verification.

## Motion comparison for Bosmo 0.2

The Board project uses the same trim, view, markers and DJI grade as the earlier Optics comparison below. It adds −0.30° pitch and +0.45° yaw at the lens overlap. Both corrections taper to zero away from the seam. The view preset saves these camera-specific adjustments. A fresh edit starts at zero. The new stabilization also adjusts the weight of gyro headings around a carve, with a 1.5° cap.

I compared 632 aligned frames from a local DJI Studio export, dropping its duplicate at frame 89. Each Bosmo and Rosmo movie has 633 frames. The measurements below use bidirectionally checked correspondences at 1280 × 720 and the same fixed ±2° seam band within each before/after pair. The tree sample covers output frames 480–539. The silent quarter-speed comparison starts at 450 and uses 90 frames of the original 4K right edges. These results include projection, camera posture, compression and stitching error. Lower is better.

| Distance from the Studio export | Previous Bosmo | Bosmo 0.2 | Previous Rosmo | Rosmo Motion |
| --- | ---: | ---: | ---: | ---: |
| Median of frame median displacement | 3.527 px | 2.575 px | 3.533 px | 2.575 px |
| Fitted yaw RMS | 0.550° | 0.433° | 0.550° | 0.433° |
| 90th percentile near the seam | 9.415 px | 7.210 px | 9.420 px | 7.149 px |
| 90th percentile near the trees | 11.786 px | 6.391 px | 11.708 px | 6.320 px |
| Tree sample, 90th percentile change in position error per frame | 1.764 px | 1.704 px | 1.527 px | 1.540 px |

I used 0014 to tune the correction. In a separate comparison on common matches with both trims at zero, median displacement improved from 3.527 to 2.636 px, while the seam's 90th percentile **increased from 9.433 to 10.001 px**. Check alignment on a new camera before copying the setting. The slight regression in the Rust tree motion metric also warrants more testing. These measurements cannot establish parity.

Bosmo's second fine pass and temporal filtering reduced mean balanced lens luma mismatch by 9.8% on 633 frames of 0014, 11.3% on 433 frames of 0055 and 10.7% on 380 frames of 0056. Those are lens-to-lens measurements before the manual correction. Only 0014 was compared against a Studio movie in this run.

Three interleaved runs per version used the same untrimmed lens alignment and the 21.12-second Board edit on M1 Max. Bosmo's steady 2560 × 1440 direct texture throughput went from 235.19 to 236.64 frames/s. The median 95th percentile frame time went from 5.275 to 5.193 ms. Median 4K export took 7.091 s versus 7.131 s. Rust readback throughput went from 149.51 to 150.37 frames/s and export took 7.616 s versus 7.617 s. Differences this small may reflect run variability. These are unpaced render tests, and the two preview paths perform different work.

In Measurements, compare `latest` with `motion` for Bosmo, and `rfinal` with `rmix` for Rust. `auto` is the zero-adjustment control. `b4` defines the older seam location. The earlier numbers below use different comparison pairs.

## Earlier Optics comparison on the 0014 snowboard clip

The local **Board** edit runs from source frame 7,912 through 8,544 inclusive, with Smooth gyro stabilization, the 170° Action lens, −47° pitch and zero roll, bank and yaw. There are no camera keys. The grade uses the locally installed DJI D-Log M to Rec.709 cube at 87%. The editable project requires the original recording and installed LUT. Both exported movies play independently.

The Bosmo timeline has three amber markers at output frames 140, 205 and 274 for high lens residuals at least 45 frames apart. The mint marker at 495 opens on the trees at source frame 8,407. These markers leave the movie unchanged. Use **[** or **]** to move between them. Switch **S** for the seam map, **F** for fixed stitching or **G** to bypass gyro correction in the monitor. Use **D** to inspect a region at 3×. Escape restores the whole image.

### Comparison with DJI Studio

I tuned the changes using 0014, so these results measure fit on a known clip. They cannot establish 1:1 parity or predict the error on other recordings. The earlier five-key Tree pass addressed one short turn manually. Those offsets are absent here. Both editors adjust the weight of unwrapped headings when the rider leans and refine the interior of the Action lens projection.

Each 4K export contains 633 frames at 30000/1001 fps. I omitted the repeated frame at index 89 in the local 30 fps DJI Studio export and compared its remaining frames with output frames 0–631 in order. The two quarter-speed movies show the same 640 × 1080 right-edge crop from each 4K frame starting at output frame 450. They have no audio.

I tracked features in both directions at 1280 × 720, rejected inconsistent matches and used common points within each before/after comparison. I froze the ±2° band around an earlier nominal seam to avoid selecting easier points as the camera moved. Pixel differences reflect framing, projection, stitching and compression together. Fitted yaw estimates horizontal rotation between views. Smaller values are closer to this reference.

| Measurement | Previous Bosmo | Bosmo | Previous Rosmo | Rosmo |
| --- | ---: | ---: | ---: | ---: |
| Median of frame median displacement | 3.714 px | 3.522 px | 3.714 px | 3.530 px |
| Fitted yaw RMS | 0.631° | 0.550° | 0.631° | 0.550° |
| Median near seam | 3.861 px | 3.391 px | 3.864 px | 3.390 px |
| 90th percentile near seam | 10.347 px | 9.411 px | 10.238 px | 9.384 px |
| 95th percentile near seam | 13.201 px | 11.204 px | 13.198 px | 11.125 px |
| Trees, 90th percentile near seam | 15.377 px | 11.705 px | 15.364 px | 11.611 px |
| Trees, 90th percentile change in position error over one frame | 2.187 px | 1.750 px | 1.815 px | 1.524 px |
| Trees, mean absolute difference of brightness changes | 3.534 | 3.388 | 4.593 | 4.422 |

Bosmo had 373,504 common observations including 3,365 near the seam over 456 frames. Rosmo had 373,479 with 3,350 near the seam over 454 frames. The trees at frames 480–539 contributed 377 and 375 points respectively. I compared each matched point's motion between consecutive frames against DJI Studio. The tree sample included 268 such pairs for Bosmo and 266 for Rosmo. Brightness changes use 3 × 3 patches in 8-bit luma units. Residual motion is still visible. The full 18,101-frame 0014 gyro path showed slightly lower RMS angular acceleration but slightly higher RMS third difference, from 0.08891 to 0.08924 degrees per frame cubed. Raw and Horizon paths were unchanged on 0014, 0055 and 0056.

In the Bosmo CSV files, `b4` is the earlier view used to select the seam band. `board` is the previous automatic version. `turn` changes only the gyro and lens. `latest` includes the additional optical pass. The new framing accounts for most of the improvement in position. The extra optical pass brought the tree motion difference from 1.848 to 1.750 px. Its full-clip 90th percentile position error near the seam increased slightly from 9.390 to 9.411 px compared with changing only the framing. In the Rust files, compare `rustold` and `rfinal`.

### What changed at the cut?

Bosmo samples the original lens pair at the final cut and solves a regularized two-axis optical-flow update. It downweights occlusions and limits movement and exposure changes. The read-only `seams` command measures 4,096 directions per frame before the grade. These mean absolute differences compare the two sensors in luma units scaled by 255. The selected cut can move. The results are independent of the Studio export.

| Bosmo sample | After warp, old → new | After brightness correction, old → new | Reduction after correction |
| --- | ---: | ---: | ---: |
| 0014, 633 frames | 3.780 → 3.607 | 2.576 → 2.068 | 19.7% |
| 0014, 60 tree frames within that render | 3.602 → 3.432 | 2.282 → 1.794 | 21.4% |
| 0055, 433 frames from 0 | 6.519 → 6.046 | 4.944 → 3.692 | 25.3% |
| 0056, 380 frames from 1,750 | 5.411 → 4.756 | 4.601 → 3.491 | 24.1% |

The corrected mean improved on all 1,446 sampled frames. A low luma error on snow can hide misregistration. Only 0014 had a matching DJI Studio reference. In the Rust path the corrected means changed from 1.713 to 1.641 on 0014, 3.055 to 2.954 on 0055 and 2.524 to 2.427 on 0056. The Rust change estimates remaining exposure bias after displacement, leaving the warp error unchanged. The engines use different solvers, so compare each with its own baseline.

### Performance on the local M1 Max

Three interleaved trials per build used the same project. Unpaced 2560 × 1440 monitor rates exclude display refresh, UI work and audio playback. Bosmo produces a direct Metal texture. Rosmo includes RGBA readback. A complete export includes 4K HEVC Main10, AAC and container finalization. Trial-to-trial variation matters, particularly for small differences.

Rust's median monitor throughput changed from 141.28 to 142.50 frames/s and median p95 frame time from 8.62 to 8.39 ms. Export time was essentially flat at 7.643 versus 7.630 s. On the supported texture path the compiled grade uses eight bytes per entry instead of sixteen. The original input LUT retains its floating-point representation. Across three full 4K stills the largest observed difference from the float buffer path was 7 of 65,535 per channel, under 0.11 of a 10-bit code. The Linux x86-64 archive was cross-compiled on the Mac. No hardware Vulkan performance measurements were made.

Bosmo's median monitor rate changed from 234.04 to 235.58 frames/s, with median p95 frame times of 5.18 and 5.20 ms. This difference is small relative to the spread of the trials. Full export time fell from 7.309 to 7.148 seconds. AAC preparation and encoding now overlap picture rendering. No camera keys or extra pass through an image editor were used. All three inspection modes produced 90 direct Metal textures for the 90-frame test. Re-exporting with the inspection tools built in produced identical decoded Y, U and V samples over all 633 frames and identical AAC packets. The compressed HEVC bitstreams differed by one byte in length.

The 57-test Blood run covered revisioned seam review plans, marker navigation, held-frame inspection, fixed-stitch preview, live changes and 1080 × 1920 export. The music, variable-speed, caption and failure cases were checked separately. The Rust suite passed 117 standard tests. Additional real-media comparisons verified every monitor pixel against synchronous rendering and all 633 frames of pre-encode YUV against the combined decoder.

## 0014 camera correction using the DJI Studio reference

The **Tree pass** project uses a temporary heading correction, with smooth entry and exit. It keeps pitch at −47°, roll at zero and the Action view at 170°. It uses Bosmo Smooth and optical flow throughout. The original **Board** edit stays available with no camera keys.

| Output frame | Source frame | Yaw offset |
| ---: | ---: | ---: |
| 465 | 8377 | 0.000° |
| 480 | 8392 | 0.458° |
| 495 | 8407 | 1.242° |
| 510 | 8422 | 0.753° |
| 525 | 8437 | 0.000° |

The agent used the measured rotation between an earlier Bosmo render and the matching DJI Studio frame, taking every fifteenth sample. A monotone cubic links the samples with zero slope at reversals. First I tried 43 keys for the full ride. That improved the fitted yaw but moved features near the stitch farther away from the reference on many frames. The five-key version keeps the positive part of the correction around the trees. It starts and ends at rest. To inspect the changes, open **Tree pass** at frame 495 or run `bosmo agent timeline "Tree pass" camera 495`. A single Undo at revision 2 restores the original shot. The two JSON edit batches in the folder reproduce the timeline from the local project.

I compared fresh 4K exports from all three timelines, scaled to 1280 × 720 for feature tracking. The reference skips one repeated frame at index 89. I omitted all 43 sample frames when scoring, leaving 589 frames with 348,233 common tracked points and 3,079 observations within 2° of the nominal seam. The tree section spans frames 480–539 with 348 seam observations. Smaller values indicate closer alignment with the reference.

| Camera edit | Fitted yaw RMS ° | Median seam px | Seam p90 px | Tree seam median px | Tree seam p90 px |
| --- | ---: | ---: | ---: | ---: | ---: |
| Board, gyro only | 0.629 | 3.94 | 10.71 | 11.42 | 15.24 |
| Matched, 43 keys | 0.074 | 6.37 | 9.23 | 5.19 | 8.02 |
| Tree pass, five keys | 0.584 | 3.76 | 8.47 | 3.20 | 6.04 |

The camera move was selected after examining this footage. These results describe a reference-assisted edit of one recording. They combine framing, projection and stitch differences. They cannot establish an improvement in automatic stitching or predict performance on another run. The clip-specific correction stays out of the gyro preset and the renderer.

The 12-second **Tree comparison** shows the rightmost 640 × 1080 pixels of each 4K frame, starting 450 pixels down. It displays frames 450–539 at 7.5 fps with no sound. The full-resolution exports contain audio at normal speed.

## Direct Metal preview on the 0014 timeline

On the M1 Max, the packaged Blood editor rendered all 633 frames of Board at 2560 × 1440. The test starts the actual editor monitor, decodes the OSV, stabilizes, stitches, grades and binds each display image. It draws the window once at the end. Each row gives medians of three interleaved fresh processes. Steady fps and p95 exclude the first frame. Peak resident memory comes from `/usr/bin/time -l` for the whole process in decimal MB. It excludes some video and driver allocations.

| Monitor path | Steady fps | p95 frame ms | Peak RSS MB |
| --- | ---: | ---: | ---: |
| CPU readback and upload | 96.49 | 17.97 | 180.7 |
| Direct texture | 194.39 | 11.33 | 125.6 |
| Direct texture with RGB histogram | 176.44 | 11.36 | 123.8 |

The window accepted all 633 textures on every direct run. The last editor PNG was byte-identical across both paths for each pane, including one additional RGB copy run. These timings exclude audio, vsync and drawing the controls on every frame. Normal playback follows the 29.97 fps recording. The copy runs ranged from 88.53 to 108.49 fps and direct Camera runs from 164.95 to 199.88 fps. An earlier 220-frame trial reached roughly 235 fps on both paths. Throughput is sensitive to machine load, cache state and run length. The new path eliminates a full CPU download and re-upload per display image. Live scopes read back only 4,148 bytes of histogram data.

```sh
b=target/bosmo
BOSMO_COPY_PREVIEW=1 /usr/bin/time -l "$b" studio Board 0 --measure 633 --headless-render copy.png
/usr/bin/time -l "$b" studio Board 0 --measure 633 --headless-render direct.png
/usr/bin/time -l "$b" studio Board 0 --rgb --measure 633 --headless-render rgb.png
cmp copy.png direct.png
```

Use fresh output paths. `--measure` accepts 1–1,800 consecutive timeline frames, requires `--headless-render` and emits a JSON report. `textures` counts accepted direct images. A measured span must fit inside the timeline.

The packaged timeline exported 633 frames in 7.69 seconds on one run, including muxing. FFprobe reported 3840 × 2160 HEVC Main10 at 30000/1001 fps and 48 kHz AAC. The full file passed a decode check. FFmpeg measured 0.994716 SSIM against the earlier Bosmo single-clip export. That comparison checks consistency between Bosmo render paths. The separate DJI Studio measurements below use common feature points on the single-clip renders.

For the GPU scope check, an independent pixel count from exported PNGs matched every histogram bin for a full frame and crop on Board frame 495, two captioned transition frames and a vertical edit. Board also passed a bottom-third check and matched the same region from source frame 8407. The test checked means, percentiles, luma spread, tint and clipping fractions.

## Tilt-aware stabilization and subject tracking

### Final packaged builds

A second three-run comparison on the same Apple M1 Max used the packaged apps, the same 633 frames of 0014 and the same order as below. All six movies passed the frame count, codec, Main10 pixel format, dimensions, timebase and AAC checks.

| App | Unpaced 1440p steady fps | Playback wall seconds | 4K export seconds |
| --- | ---: | ---: | ---: |
| Rosmo Rust | 146.73 | 5.030 | 7.635 |
| Bosmo Blood | 228.26 | 3.167 | 7.345 |

Bosmo delivered 1.56× the unpaced preview throughput and took 3.8% less time for export. These are application comparisons, including differences in hardware access, decoder, renderer and encoder. They do not isolate the programming languages. The wall times include launch and the first frame. Normal UI playback follows the recording at 29.97 fps.

In a separate paired trial of Rust builds, computing one upcoming seam while the GPU rendered the current frame raised the median from 137.30 to 146.36 fps (+6.6%). The 95th percentile fell from 8.447 to 8.424 ms. All 633 preview frames agreed byte for byte with synchronous rendering. Rewind and toggling optical flow also matched. An extra GPU input slot had similar throughput and used more memory. Three export slots took 7.668 seconds versus 7.646 for two, so delivery still uses two. These experiments did not establish a Rust export speedup.

The Blood editor now keeps the GPU color transform and its original LUT available during grading. On 0014 and 0056 a live exposure adjustment matched a fresh render and cancel restored the initial pixels. The two apps independently saved byte-identical portable 0014 presets, including the full LUT.

### Earlier comparison before monitor lookahead on 0014

The Smooth filter now reduces the influence of heading samples during a vertical glance. It measures the change in the vertical component of the forward camera axis over a symmetric 600 ms interval. Confidence stays between 0.5 and 1. Gravity correction still uses the current attitude. The same rule runs in Blood and Rust.

On the M1 Max, the same 633-frame project was opened in fresh processes, in order Rosmo, Bosmo, Bosmo, Rosmo, Rosmo, Bosmo. Times include project loading. Throughput excludes first-frame setup. The unpaced monitor includes GPU readback and excludes display timing. Every export contained 633 HEVC Main10 frames at 3840 × 2160, 30000/1001 fps, and AAC audio. Both retained files passed a full decode. Architecture and codec paths differ, so the comparison measures the applications.

| Engine | 1440p steady fps | Playback wall seconds | 4K export seconds |
| --- | ---: | ---: | ---: |
| Rosmo Rust | 140.60 | 5.203 | 7.614 |
| Bosmo Blood | 221.44 | 3.246 | 7.268 |

These are medians of three runs each. Bosmo achieved 1.57× the throughput and 4.5% shorter export time. A separate six-run trial in Rust overlapped color and seam setup with decoder startup. Median 30-frame export fell from 1.346 to 1.329 seconds, while median playback went from 0.924 to 0.932 seconds. This is a small change in either direction. A separate vectorized cost search and alternate workgroup layout failed to improve throughput and were removed.

The 30 fps DJI Studio comparison skips its repeated frame 89, pairing the remaining 632 frames with local frames 0 through 631. The 720p analysis uses 374,455 common bidirectionally tracked points. It includes 3,382 points in a ±2° band around the same nominal lens boundary over 455 frames. Overall displacement is the median of frame medians. The seam columns pool individual displacements. Yaw is estimated from matched rays. These are in-sample differences in framing, projection and stitching together. They cannot measure absolute seam quality or establish parity on independent recordings.

| Engine | Median displacement px | Fitted yaw RMS ° | Seam median px | Seam p90 px | Seam p95 px |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rust before | 3.794 | 0.646 | 4.213 | 10.408 | 13.197 |
| Rust after | 3.715 | 0.631 | 3.853 | 10.244 | 13.211 |
| Blood before | 3.768 | 0.646 | 4.220 | 10.458 | 13.195 |
| Blood after | 3.721 | 0.630 | 3.847 | 10.380 | 13.231 |

The difficult right-side trees still differ at 16–18 seconds. On 377 seam observations in frames 480–539, Rust p90 rose from 15.22 to 15.37 px and Blood p90 rose from 15.24 to 15.38 px. The revised filter helped the typical frame, with a small regression in that interval. The previous results below used different intersections of valid points.

### Snow Match on 0056

Both programs used the original 12,656-frame OSV with its companion LRF, the same 161 local guides, and the same 40 KB model. The model was adapted to skiing footage. This comparison checks a port on familiar material and provides no independent test of identity recognition. The complete paths were generated in fresh processes. Each timing includes loading media and writing JSON.

| Guided solver | Measured seconds | Observed frames | Estimated frames |
| --- | --- | ---: | ---: |
| Rust CPU | 8.09, 8.18 | 2,737 | 9,919 |
| Blood Metal | 7.08, 6.85 | 2,733 | 9,923 |

A six-frame asynchronous variant measured 7.84 and 7.87 seconds and was removed. The selected version uses a single cooperative GPU dispatch for all 25 candidate crops. At 2,733 commonly observed frames, the median separation between paths was below 0.001° and p95 was 0.20°. Maximum disagreement reached 8.28°. The two systems' agreement does not imply a correct visual lock. Most frames rely on interpolation because anchors are hidden or too far apart.

The separate single-box test selected the skier in the Rosmo 1440p view at frame 1810. Over the following 360 frames it reported no gaps but differed from the guided centers by a median 2.81° and up to 7.34°. The model can drift. Check the result before relying on it.

```sh
"$ROSMO" guide "$OSV" guides.json Snow.rosmoext > rust.json
target/bosmo guide "$OSV" guides.json Snow.rosmoext > guided.bosmo
target/bosmo subjects guided.bosmo
```

## Previous three-build measurements

All 633 frames of 0014 were decoded, stabilized, stitched with optical flow and graded on the M1 Max. Each run opened a fresh process for unpaced playback with CPU readback, then another for hardware HEVC export. The test rotated the three builds through each position once. Each movie was checked for 633 frames of 3840 × 2160 HEVC and an AAC stream. The two final examples passed full decode verification.

| Median of three runs | Rosmo 0.27 base | Rosmo revised | Bosmo revised |
| --- | ---: | ---: | ---: |
| Offscreen 2560 × 1440 steady fps | 142.72 | 140.02 | 229.48 |
| Playback wall seconds | 5.169 | 5.228 | 3.201 |
| P95 frame ms | 8.16 | 8.06 | 6.98 |
| Export wall seconds | 7.634 | 7.649 | 7.199 |

Bosmo delivered 1.64× the steady throughput of revised Rosmo and used 5.9% less elapsed time to export. Bosmo uses native AVFoundation decode and encode surfaces. Rosmo uses FFmpeg, wgpu and a CPU seam solver. The comparison includes those architecture differences. The editor's display loop and audio playback are excluded. The final Rust build was 1.9% slower in steady throughput than the base. Export time changed by 0.2%. No net Rust speedup has been established. Extra parallel row selection and parallel readback also failed to reduce elapsed time consistently and were removed.

### Aligned DJI Studio results

The final projection applies a small horizontal correction in Action mode. It tapers smoothly to zero before the left and right borders. The same curve is used for Rust CPU sampling, subject overlays, WGSL and Bosmo's Metal projection. The revised Smooth gyro filter is described below. Using the alignment procedure below, all six renders shared 374,314 observations. The common seam band contains 3,382 observations on 457 frames. For comparability it uses the same nominal band from the gyro-only Bosmo render for every build.

| Difference from the Studio render at 1280 × 720 | Rust base | Revised Rust | Revised Bosmo |
| --- | ---: | ---: | ---: |
| Median of frame median displacements, px | 4.294 | 3.785 | 3.766 |
| Fitted yaw RMS, degrees | 0.673 | 0.646 | 0.646 |
| Median seam displacement, px | 4.398 | 4.203 | 4.205 |
| P90 seam displacement, px | 10.544 | 10.356 | 10.423 |
| P95 seam displacement, px | 13.222 | 13.182 | 13.191 |

The gyro-only change scored 0.638° fitted yaw RMS and 4.105 px image displacement in Rust. The lens correction improved image alignment but gave back 0.008° on fitted yaw. Yaw is inferred from image features and is sensitive to the lens model. The camera motion data is identical between those two versions. Image displacement includes camera and lens differences. It cannot be attributed solely to the stitch. The right edge around 16.5 seconds still has some of the largest residuals. These are calibration results on one recording. Other rides, crossings, occlusions and the GPU display path need separate tests.

Use `rosmo agent cadence REFERENCE.mp4` or `bosmo cadence REFERENCE.mp4` before comparing frame ordinals. The diagnostics flag isolated near-duplicates and leave the original media alone.

## Earlier gyro-only measurements

The updated smooth filter gives a small boost to turns sustained across a 0.4 s and a 1.33 s window. The renderer uses the same-frame gravity estimate throughout. Both implementations were tested on the same M1 Max using the recording and trim below. Rosmo here is the local Rust development build with the same revised filter, seam and upload work. The original comparison against the base commit follows separately.

| Three-process median with optical flow | Rosmo | Bosmo |
| --- | ---: | ---: |
| 0014, unpaced 2560 × 1440, steady frames/s | 150.69 | 216.75 |
| 0014, playback wall seconds | 4.893 | 3.313 |
| 0014, P95 frame ms | 7.74 | 7.29 |
| 0014, 633 frames, 4K HEVC export seconds | 7.618 | 7.269 |
| 0014, 394 frames, four shots, four captions, 4K HEVC seconds | 5.427 | 5.110 |

The 633-frame benchmark measured 1.44× steady offscreen throughput and 4.6% less total export time. The four-shot edit includes two dissolves and a zoom-in camera transition. All 394 frames passed Rosmo's decode check. SRT timing and text matched the original file byte for byte. In a separate AB BA AB trial on that edit, reusing the calibrated rig, LUT and GPU programs raised Bosmo's median steady playback from 165.06 to 169.23 fps. All 394 decoded frames scored SSIM 1 against the uncached build.

The earlier Lift to run import had 169 frames of 0055, 633 frames of 0014 and 14 frames of overlap. That pre-filter build took 8.984 seconds against 10.141 seconds in the base Rust build. Its decoded 4K SSIM against that Rust export was 0.993406. A 120-frame 0014 test with three straight blade cuts measured 110–117 fps before continuous decoder reuse and 229–234 fps after it. The split and unsplit 720p movies had the same decoded video hash.

### Source-aligned comparison before the lens update

The Studio movie has an isolated repeat. Its zero-based frames 88 and 89 differ by 0.013 on average on a 0–255 luma scale at 320 × 180. Adjacent changes measure 13.05 and 12.00. No similar repeat was detected in the Bosmo movie. Feature matching confirmed that from ordinal 89 onward the previous source frame gave the closer match to the Studio picture. The original ordinal test below counts this timing difference as image displacement and should not be used to assess geometric parity.

For the corrected test, skip Studio frame 89 and omit the unpaired final source frame. Keep the original 30000/1001 footage and all exports unchanged. At 1280 × 720, retain corners tracked both ways within one pixel in all four builds. This produced 374,334 shared observations across 632 distinct frames. Use the new Bosmo camera normal and its projected points to choose one ±2° seam band for every comparison. That left 3,383 observations on 457 frames.

| Against DJI Studio | Rust base | Blood base | Rust revised | Blood revised |
| --- | ---: | ---: | ---: | ---: |
| Median per-frame displacement, px | 4.294 | 4.288 | 4.105 | 4.101 |
| Fitted yaw RMS, degrees | 0.673 | 0.673 | 0.638 | 0.638 |
| Median seam displacement, px | 4.398 | 4.425 | 4.243 | 4.227 |
| P90 seam displacement, px | 10.544 | 10.567 | 10.426 | 10.538 |

Use these as in-sample results. The same recording informed filter tuning. Motion through the seam includes effects of the camera path, lens projection, optical flow and scene depth. This test does not isolate stitching quality or cover lost features. A more aggressive turn weighting increased P90 seam error. An extra joint alignment pass also failed to improve the median consistently. Both were dropped. A Rust workgroup experiment measured only 7.70 versus 7.71 seconds and was dropped.

```sh
b="$PWD/target/bosmo"
"$b" cadence "$DJI_EXPORT"
"$b" cadence "$BOSMO_EXPORT"
"$b" compare "$ROSMO" "$b" "$PROJECT" > ride.jsonl
"$b" compare-timeline "$ROSMO" "$b" "$ROSMO_DIRECTORY" > sequence.jsonl
```

The timeline runner takes a Rosmo inspection snapshot, imports it in a temporary project and checks every completion count. Use original projects with absolute source and LUT paths. Filenames, rendered media and measurements remain local.

## Earlier measurements at the base commit

The renderers both produced 633 video frames from source frames [7912,8545) at 30000/1001 fps. Bosmo's first optical flow port was faster and had slightly larger displacement from the DJI Studio reference around the seam. The bidirectional cost pass improved the median on a shared feature set. A small gap remains, particularly at the 90th percentile.

## Throughput

Apple M1 Max, macOS 27.2.1, local warm files, Blood 0.0.24 and Rosmo 0.27 at `f88bc1f`. Medians of three separate processes per engine in AB BA AB order. Each launch pair runs playback first, then export. Both previews include CPU readback. Export wall time includes process startup, audio and finalization.

| Optical flow enabled | Rosmo | Bosmo |
| --- | ---: | ---: |
| 2560 × 1440 steady frames/s | 126.12 | 227.38 |
| Playback wall seconds | 5.777 | 3.237 |
| First frame reported ms | 517.94 | 348.57 |
| P95 frame ms | 10.30 | 7.49 |
| 3840 × 2160 export wall seconds | 7.887 | 7.176 |
| Shortest to longest export seconds | 7.677–8.405 | 7.117–7.183 |

The measured steady rendering ratio is **1.80×**, with **9.0% less elapsed time** for 4K export. Both applications use hardware encoding. Treat the first-frame numbers as indicative because the applications start internal timers at different boundaries. Wall measurements use an external monotonic clock. Playback here is unpaced offscreen throughput. Interactive display, playback while editing and UI latency require separate tests.

| Fixed stitching | Rosmo | Bosmo |
| --- | ---: | ---: |
| 2560 × 1440 steady frames/s | 132.96 | 229.09 |
| Playback wall seconds | 5.577 | 3.185 |
| First frame reported ms | 512.68 | 361.99 |
| P95 frame ms | 9.61 | 7.24 |
| 3840 × 2160 export wall seconds | 7.696 | 7.158 |

An earlier optical flow run during heavier system load measured 91.23 and 223.22 fps and 8.905 and 7.400 seconds for Rosmo and Bosmo respectively. It is recorded separately. Both engines used identical source and edit settings within each run. Bosmo directly binds AVFoundation planes in Metal and routes the seam on the GPU. Rosmo uses FFmpeg, wgpu and a CPU optical flow solver. Encoder behavior, shaders and I/O differ. The measurements compare complete applications and cannot isolate a language speedup. One camera, clip and Mac are a limited sample.

## Picture and sound checks

* Both Bosmo 4K exports passed a complete decode with Rosmo's verifier. Each reports HEVC Main10, BT.709, 633 frames over 21.121100 s and 48 kHz AAC over 21.121104 s. The verifier measured a peak of −0.9 dB. Audio verification covered decoding, stream duration and levels.
* FFmpeg SSIM over all 633 decoded 4K frames against Rosmo was 0.994911 with fixed stitching and 0.993332 with optical flow. These are renderer comparisons, separate from DJI Studio. A 104-frame 1080p stress case with a custom curve, Glide, bank, Alpine, shoulder, split toning and a blue-band correction measured 0.987427 against Rosmo.
* A separate check on all 18,101 source frames compared the Blood gyro filters to Rosmo's published `Rig::bearing` on the same metadata and rate, relative to the first heading. RMS differences were 0.0000081° for Horizon and 0.0000336° for Smooth. Peak absolute differences were 0.000093° and 0.000373°. This tests heading calculations only.

## Direct comparison to DJI Studio

The existing 4K DJI Studio export had 633 frames at 30 fps. This historical comparison paired by ordinal and includes the repeated frame described above. The older comparison reel plays all three streams at 30000/1001 with Bosmo's original sound. The reference is on top, Rosmo in the middle and Bosmo at the bottom.

Downsample with Lanczos to 1280 × 720 luma. Select up to 600 corners from the DJI frame. Use pyramidal Lucas–Kanade correspondence with 21 × 21 windows, four pyramid levels, error below 20, and round-trip error below one pixel in **both** comparisons. Back-project through the Action lens and use the per-frame normal from `bosmo motion` for a ±2° seam band. Matched corners are a proxy for visible alignment. They also include reframing differences. Completely lost or occluded corners cannot contribute. Tree-edge doubling, exposure jumps and flicker still need visual inspection.

| Paired metric against DJI Studio | Rosmo | Bosmo |
| --- | ---: | ---: |
| Median per-frame median displacement, px | 4.163 | 4.160 |
| RMS fitted yaw deviation, degrees | 0.68758 | 0.68756 |
| Median seam displacement, px | 9.032 | 9.112 |
| P90 seam displacement, px | 29.816 | 30.307 |

All 633 frames had at least 405 shared tracks. The seam subset contains 2,782 observations over 450 frames. To compare builds, restrict further to 2,533 observations shared across Rosmo and both Bosmo builds. The first solver, with independent row matches, measured 9.317 px median. The bidirectional solver with the compiled grade reduced this to 9.199 px. Rosmo measured 9.158 px on that same intersection. P90 went from 31.330 to 31.550 px versus Rosmo's 31.224 px. These are small changes. The results leave open seam and stabilization differences.

## Reproduce

Use a local 0014 Rosmo version 1 project and a locally licensed DJI D-Log M to Rec.709 cube. Set frame range [7912,8545), camera [0,−47,0,170], no keys, Smooth level 3, Action lens, curvature 1, landscape, size 2, hardware HEVC quality 1, original audio, LUT strength 87, color input 1, grade [0.055,1,3,5,1,7,−14], neutral tone and no other effects. Run twice with flow on and off. Keep the original media and LUT local.

```sh
# Use a trusted, local release build of each executable.
b="$PWD/target/bosmo"
"$b" compare "$ROSMO" "$b" "$PROJECT" > timings.jsonl

# Keep one pair of rendered movies for quality checks.
"$b" import "$PROJECT" sample.bosmo
"$b" motion sample.bosmo > camera.csv
"$ROSMO" agent export "$PROJECT" rust.mp4
"$b" agent export sample.bosmo blood.mp4
"$ROSMO" agent verify "$PROJECT" blood.mp4 --decode
ffmpeg -i rust.mp4 -i blood.mp4 -filter_complex '[0:v][1:v]ssim=stats_file=ssim.txt' -an -f null -
```

The bundled Blood comparison runner copies the project, imports the same settings for Bosmo, checks preview dimensions and frame counts, and deletes temporary exports after timing. It uses the full trim six times for each operation. Provide enough local storage for six video files and use trusted executables. Each JSON line reports one playback and one export. Compute the median for each engine and metric independently. The repository excludes local video and the DJI LUT.
