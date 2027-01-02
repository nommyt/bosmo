# Bosmo

A local DJI Osmo 360 editor written in [Blood](https://github.com/anomalyco/blood). Reframe two fisheye streams, stabilize from the camera gyro, edit a multi-shot timeline and export H.264 or 10-bit HEVC. The desktop app and headless CLI share the same timeline and render engine.

**0.2.13** · [Omarchy and Linux](#omarchy-and-linux) · [Apple silicon](#build-on-macos) · [Builds](https://github.com/nommyt/bosmo/releases) · [Editor guide](BOSMO.md) · [Timeline API](BOSMO-TIMELINE.md) · [Benchmarks](BOSMO-BENCHMARKS.md)

## Start editing

Install FFmpeg with FFprobe. Open Bosmo, choose a folder of OSV recordings and click a recording in **Media**. In **Source**, press **I** at the first frame you want and **O** at the last. Choose **Add range** to insert just those frames, or **Name & save** to collect several moments and insert them together. Use separate folders for independent timelines. Bosmo stores edits in `.bosmo` under the project and writes exports alongside it.

- **Pick up where you left off.** Bosmo reopens the last project paused at your playhead, with the same timeline zoom and tools. Each project remembers its own position. Run `bosmo studio --projects` to start at the project browser.
- **Frame the shot.** Right-drag to look around and scroll to zoom. **Auto-key** starts off. Choose **Save view as key** to keep a new angle or Escape to discard it. Left-click or press Space to play or pause. Use a saved angle or camera path on the next clip.
- **Cut a short clip.** Hover over the filmstrip to find the moment. Drag the brackets at either end of a clip to trim it. **Snap** attracts edits to nearby cuts, markers and the playhead. **Undo** restores the previous trim. Right-click a clip for more actions or right-drag to change its order.
- **Slip a shot.** In **Edit → Cut**, move the source by one or ten frames while keeping the cut duration. Camera keyframes move with the shot by default.
- **Cut to music.** Select a waveform in **Edit → Sound**. Solo or mute individual tracks, filter wind and apply the detected tempo to snap edits to beats.
- **Review a keyframe.** Click a diamond to seek to its camera view. Scroll to zoom while keeping the playhead in view. Shift-scroll to pan and use **Fit** to zoom out. Use the adjacent key arrows to separate crowded points. Delete or Backspace removes the highlighted item. Escape clears selection.
- **Review the stitch.** Compare fixed and optical flow stitching, Horizon, Lock, Smooth and Ride. [Match a reference export](BOSMO-ALIGNMENT.md) and press M to inspect the correction.
- **Edit.** Trim, split, reorder, crossfade, retime, mix audio and add titles. Duck music under original sound or a voice track. Load a CUBE, adjust a profile and press B to compare with the ungraded image.
- **Track.** [Box a subject and repair a gap](BOSMO-TRACKING.md) using a compatible local embedding pack. Review estimates through occlusions. Model weights, camera LUTs and test recordings are separate.
- **Deliver.** Choose **9:16** to see the Reels safe area, lower third and a surrounding 360° view. **Export** groups framing, resolution, frame rate, quality and audio, with one-click presets for a 1080p H.264 Reel or a 4K HEVC landscape movie. **Use current frame** saves a separate JPEG alongside the MP4. Continue editing while the render runs.

## Omarchy and Linux

Build on x86-64 Linux with [Blood 0.0.24](https://github.com/anomalyco/blood/releases/tag/v0.0.24) on PATH. On Omarchy, install any missing packages and use the desktop builder from this checkout.

```sh
omarchy pkg add base-devel git clang python curl ffmpeg mpv pango libglvnd mesa wayland libxcb libxkbcommon ttf-dejavu zenity
packaging/bosmo-linux.py
target/bosmo --backend
target/bosmo studio
```

Arch users can install the same packages with `pacman`. Studio needs a working Vulkan driver. Keep the NVIDIA driver and its userspace libraries in sync. For software Vulkan use `vulkan-swrast`. See [Linux build and testing](BOSMO.md#build-on-linux) for other distributions, development builds and footage checks.

The default selects NVIDIA first, then another hardware adapter, then Mesa software rendering. Choose a backend for one process with `BOSMO_BACKEND=nvidia`, `gpu` or `cpu`. For example, run `BOSMO_BACKEND=cpu target/bosmo --backend` to check the software renderer. Set `BOSMO_VERBOSE=1` during playback or export to see the decoders and encoder actually used.

## Linux installation and updates

Run `packaging/update-linux.py --local` to install the current build for your account. It places a launcher at `~/.local/bin/bosmo` and a desktop entry in the application menu. The builder also writes `target/Bosmo-Linux-x86_64.tar.gz`. Keep the extracted Bosmo directory together with its lib folder. An extracted trusted build can install itself with `./Bosmo/update-linux.py --local`.

For published builds, install `github-cli` and sign in with `gh auth login`. From a trusted checkout, check for a release and install it with these commands.

```sh
packaging/update-linux.py --check
packaging/update-linux.py --install
```

The [Linux workflow](.github/workflows/linux.yml) tests on Arch and publishes a separate `linux-<commit>` release on main. The updater checks the GitHub repository identity, commit history and build attestation from that workflow before unpacking a download. It launches the staged binary with `--version` before switching the current symlink. Missing libraries or a running installed editor or render leave the current build in place. Local installs trust the files you built.

Automatic checks are optional. Run `packaging/update-linux.py --enable` to install a systemd user timer that checks about every 30 minutes. If you enabled updates with an older checkout, run this command again from the updated checkout. This refreshes the separate helper so it picks the newest published Linux build even when GitHub lists releases out of order.

See `journalctl --user -u bosmo-update.service` for results. Run `packaging/update-linux.py --disable` to stop checks. To return to the previous build, disable checks, quit Bosmo, then run `packaging/update-linux.py --rollback`. Both builds live under `~/.local/share/bosmo/linux`. Projects stay in their own folders.

## macOS updates

On an Apple silicon Mac with Xcode command line tools, FFmpeg and a signed-in GitHub CLI, the opt-in [updater](packaging/update-macos.py) checks the latest release and its GitHub attestation before installing. It pins the repository, workflow, main branch and commit. Run from this checkout with your regular account.

```sh
packaging/update-macos.py --check
packaging/update-macos.py --install
packaging/update-macos.py --enable
```

The per-user LaunchAgent checks at login and every five minutes. It waits while Bosmo or its rendering processes are running. The last installed app and update log are under `~/Library/Application Support/Bosmo/Updates`. Run `packaging/update-macos.py --disable` to stop checks. To roll back, disable updates, quit Bosmo and restore `Previous.app` to `/Applications/Bosmo.app`. The updater is separate from the editor. Rerun the enable command to upgrade the helper.

For development on a trusted source checkout, run `packaging/update-macos.py --enable --checkout "$PWD"` instead. Every minute this checks local main for a new commit. It requires the checked-out commit, origin/main and GitHub main to agree. It builds a clean source snapshot locally and runs the full native tests. A tested update waits in `Prepared.app` until the editor and its rendering processes have quit. This mode uses the local Blood compiler, ImageMagick and SDK. It leaves uncommitted work alone. Pull main to pick up changes pushed from another machine.

## Agent workflow

```sh
b=/Applications/Bosmo.app/Contents/MacOS/bosmo
p="$HOME/Movies/My Project"
"$b" agent timeline "$p" inspect
"$b" agent timeline "$p" export "$p/Review.mp4"
"$b" agent timeline "$p" verify "$p/Review.mp4" --decode
```

Use `bosmo --help` for commands. The [timeline guide](BOSMO-TIMELINE.md) covers revisioned JSON batches, undo, progress and cancellation.

## Build on macOS

Use Apple command line tools, Blood 0.0.24, ImageMagick and FFmpeg on an Apple silicon Mac with Metal and hardware HEVC support. See [setup notes](BOSMO.md#build-on-macos) if the linker needs an explicit SDK.

```sh
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
blood pkg fetch
blood check --all-errors
blood lint
blood test --engine native
packaging/bosmo-macos.sh
open target/Bosmo.app
```

The [macOS build workflow](.github/workflows/macos.yml) tests the non-Metal subset on pushes to main, builds the app and creates a GitHub artifact attestation. Builds are ad hoc signed and have no Apple notarization. GPU, camera and player checks need physical hardware. The scripts named `bosmo-check-*` also require the separate local demo kit.

## Current limits

The editor targets the tested 10-bit dual-lens OSV layout with DJMD metadata on Apple silicon and x86-64 Linux. General MP4/MOV input and a persistent export queue remain open. Fast trees, nearby objects and long tracking gaps still need visual review. This independent project has no affiliation with DJI. See [credits](THIRD_PARTY.md).
