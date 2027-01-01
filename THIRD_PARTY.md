## Bosmo

Bosmo adapts the rational clock, reversible edits, key reduction and centered-window jitter measurement in
[Bloodshot's sequence](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/edit/sequence.blood),
[inverse edits](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/edit/inverse.blood)
and [stabilization math](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/project/tracking/stabilize_math.blood)
for 360-degree camera paths. See the [Bloodshot MIT license](licenses/Bloodshot-MIT.txt).

The reviewed distinction between a confident sample and a loss, and the separation of source time from output time, also draw on [Bloodshot's follow math](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/project/tracking/follow_math.blood). Bosmo uses a spherical observation model and its own range solver.

The bounded look-ahead and sample ownership design takes inspiration from [Bloodshot’s macOS video reader](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/mac/video_reader_internal.h). Bosmo implements paired-lens preparation, temporal seam handling and project revision checks in Blood.

The GPU histogram and agent reports follow the opaque-pixel sampling and
integer luma conventions of [Bloodshot's scopes](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/project/render/scopes.blood).
Bosmo computes the bins on the Metal monitor surface on macOS and in host memory on Linux.

The [local Objective-C callback package](vendor/objc) contains a subset
of [Blood's block support](https://github.com/anomalyco/blood/blob/v0.0.24/pkg/objc/block.blood),
with the [MIT license](vendor/objc/LICENSE). Blood's math, proto and [native UI](https://github.com/anomalyco/blood/tree/v0.0.24/pkg/ui) packages
resolve through package.lock. AVFoundation, CoreMedia, CoreVideo, Foundation,
Core Text, Core Graphics and Metal are provided by macOS. Both platforms invoke FFmpeg and FFprobe. No camera LUT,
recordings or DJI Studio files are distributed.

The Linux archive includes [wgpu-native v29.0.1.1](https://github.com/gfx-rs/wgpu-native/releases/tag/v29.0.1.1)
under its [MIT license](licenses/wgpu-native-MIT.txt). The Linux backend dynamically links the system
FFmpeg libraries, libmpv, Pango, Cairo, EGL and OpenGL. It invokes Zenity for dialogs.

The Blood container, DJMD and projection code port Rosmo's interpretation
of the DJI field layout, camera axes and lens model credited below. The port
uses a separate sample table reader, quaternion filters and Metal shaders.

The [osvcut project](https://github.com/ezshrimps/osvcut/tree/140ced89dbd785fbcf6f1a339e6c78a59e8fa164) informed DJI metadata layout and lens projection in Rosmo. Bosmo ports those conventions and uses its own reader, stabilization and Metal pipeline. See [Apache 2.0](licenses/osvcut-Apache-2.0.txt).

[Bloodshot's mixer](https://github.com/anomalyco/bloodshot/blob/2b66ec822b5e9902c07ac9be1f8d2cc93c07d098/src/audio/mix_duck.blood) informed the soft knee and lookahead detector. Bosmo processes streaming stereo buses with a configurable hold and a gain history. See [Bloodshot MIT](licenses/Bloodshot-MIT.txt).

DJI and Osmo are trademarks of DJI. This project is independent.
