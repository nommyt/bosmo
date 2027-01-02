#!/usr/bin/env python3
"""Generate a small dual-track ISO BMFF + DJMD fixture and exercise Bosmo."""
import argparse
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile


def run(*cmd):
    return subprocess.check_output(cmd, text=True)


def u32(n):
    return struct.pack(">I", n)


def box(kind, data):
    return u32(len(data) + 8) + kind + data


def varint(n):
    return bytes([n]) if n < 128 else bytes([128 | (n & 127)]) + varint(n >> 7)


def message(tag, data):
    return varint(tag * 8 + 2) + varint(len(data)) + data


def floats(*values):
    return b"".join(varint(i * 8 + 5) + struct.pack("<f", f) for i, f in enumerate(values, 1))


def fixture(root):
    # Opposite rotations around X put the optical axes along +/- Y.
    def lens(sign):
        return floats(76, 76, 128, 128, 0, 0, 0, 0, 0, 256, 256) + message(
            28, floats(2**-0.5, sign * 2**-0.5, 0, 0))

    path = root / "Two lenses.OSV"
    base = root / "base.mp4"
    frames = 12
    run("ffmpeg", "-v", "error", "-nostdin",
        "-f", "lavfi", "-i", "testsrc2=s=256x256:r=30000/1001",
        "-f", "lavfi", "-i", "smptebars=s=256x256:r=30000/1001",
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
        "-map", "0:v", "-map", "1:v", "-map", "2:a", "-t", "0.4004",
        "-c:v", "libx265", "-pix_fmt", "yuv420p10le", "-preset", "ultrafast",
        "-x265-params", "pools=2:log-level=error", "-tag:v", "hvc1", "-c:a", "aac", base)
    data = base.read_bytes()
    moov = data.index(b"moov") - 4
    assert moov + int.from_bytes(data[moov:moov+4], "big") == len(data)
    cal = message(2, message(6, message(1, lens(-1)) + message(2, lens(1))))
    sample = message(3, message(2, message(9, floats(1, 0, 0, 0))))
    samples = [cal + sample] + [sample] * (frames-1)
    offset = moov + 8
    offsets = b""
    for item in samples:
        offsets += u32(offset)
        offset += len(item)
    # Match Bosmo's one-metadata-sample-per-chunk contract. Reuse the
    # audio track's timing header layout with a separate data track ID.
    header = bytearray(84)
    header[12:16] = u32(4)
    header[20:24] = u32(400)
    timing = bytes(12) + u32(30000) + u32(1001*frames) + bytes(4)
    table = (box(b"stsd", bytes(4)+u32(1)+box(b"djmd", bytes(7)+b"\1")) +
             box(b"stts", bytes(4)+u32(1)+u32(frames)+u32(1001)) +
             box(b"stsc", bytes(4)+u32(1)*4) +
             box(b"stsz", bytes(8)+u32(frames)+b"".join(u32(len(x)) for x in samples)) +
             box(b"stco", bytes(4)+u32(frames)+offsets))
    media = (box(b"mdhd", timing) + box(b"hdlr", bytes(8)+b"meta"+bytes(13)) +
             box(b"minf", box(b"nmhd", bytes(4)) + box(b"stbl", table)))
    track = box(b"trak", box(b"tkhd", header)+box(b"mdia", media))
    path.write_bytes(data[:moov]+box(b"mdat", b"".join(samples))+box(b"moov", data[moov+8:]+track))
    base.unlink()
    return path


def exercise(exe, root, desktop, audio):
    os.environ["BOSMO_DATA_DIR"] = str(root / "app-data")
    source = fixture(root)
    project = root / "test.bosmo"
    video = json.loads(run(exe, "inspect", source))["video"]
    assert video["lenses"] == 2 and video["frames"] == 12
    doc = json.loads(run(exe, "init", source, project))
    doc["edit"].update(size=0, start=1, end=7)
    doc["edit"]["color"]["profile"] = 1
    project.write_text(json.dumps(doc))
    shot = dict(project=doc, has_audio=True, rate=video["rate"])
    timeline = dict(rate=video["rate"], clips=[dict(shot, join=dict(kind="dissolve", frames=2)), shot],
                    output=dict(size=0), captions=[dict(start=0, end=7, text="Bosmo · 360°")])
    (root / ".bosmo").mkdir()
    (root / ".bosmo/timeline.json").write_text(json.dumps(timeline))
    print(run(exe, "playback", project, "2", "3"))
    print(run(exe, "still", project, "3", root / "sample.png"))
    print(run(exe, "seams", project, "2", "1"))
    print(run(exe, "export", project, root / "clip.mp4"))
    scopes = json.loads(run(exe, "timeline", root, "scopes", "4"))["scopes"]
    assert scopes["y"]["max"] - scopes["y"]["min"] > 50
    movie = root / "timeline.mp4"
    print(run(exe, "timeline", root, "export", movie))
    report = json.loads(run(exe, "timeline", root, "verify", movie, "--decode"))
    print(report)
    assert report["ok"] and report["decoded"] and report["frames"] == 10
    assert {s["codec_name"] for s in report["streams"]} == {"hevc", "aac"}
    reel = root / "reel"
    (reel / ".bosmo").mkdir(parents=True)
    portrait = dict(timeline, output=dict(format=1, size=0, fps=60, quality=0))
    (reel / ".bosmo/timeline.json").write_text(json.dumps(portrait))
    short = reel / "short.mp4"
    print(run(exe, "timeline", reel, "export", short))
    verified = json.loads(run(exe, "timeline", reel, "verify", short, "--decode"))
    print(verified)
    assert verified["ok"] and verified["decoded"] and verified["frames"] == 20
    stream = next(s for s in verified["streams"] if s["codec_type"] == "video")
    assert (stream["width"], stream["height"], stream["avg_frame_rate"]) == (720, 1280, "60/1")
    # The Reel path uses a different encoder and extracts a JPEG from the
    # delivered frame, even when the project clock differs from the movie.
    edits = {"revision": 0, "ops": [
        dict(op="save_range", source=str(source), start=1, end=4, name="Take one"),
        dict(op="save_range", source=str(source), start=6, end=10, name="Take two"),
        dict(op="slip", index=1, frames=2),
        dict(op="mic", index=0, wind=True, in_ms=10, out_ms=10),
        dict(op="output", h264=True, cover=4),
    ]}
    patch = root / "changes.json"
    patch.write_text(json.dumps(edits))
    run(exe, "timeline", reel, "edit", patch)
    share = reel / "share.mp4"
    run(exe, "timeline", reel, "export", share)
    report = json.loads(run(exe, "timeline", reel, "verify", share, "--decode"))
    assert report["ok"] and report["decoded"] and report["frames"] == 20
    assert {s["codec_name"] for s in report["streams"]} == {"h264", "aac"}
    cover = share.with_suffix(".jpg")
    assert cover.read_bytes().startswith(b"\xff\xd8")
    probe = run("ffprobe", "-v", "error", "-show_entries", "stream=width,height",
                "-of", "csv=p=0", cover).strip()
    assert probe == "720,1280"
    sentinel = reel / "occupied.jpg"
    sentinel.write_bytes(b"existing image")
    refused = subprocess.run([exe, "timeline", reel, "export", sentinel.with_suffix(".mp4")],
                             capture_output=True)
    assert refused.returncode and sentinel.read_bytes() == b"existing image"
    assert not sentinel.with_suffix(".mp4").exists()
    if desktop:
        editor = root / "studio.png"
        run(exe, "studio", root, "4", "--headless-render", editor, "--frames", "1")
        assert editor.read_bytes().startswith(b"\x89PNG\r\n\x1a\n") and editor.stat().st_size > 10000
        preview = reel / "preview.png"
        run(exe, "studio", reel, "4", "--delivery", "--headless-render", preview, "--frames", "1")
        assert preview.stat().st_size > 10000
    if audio:
        # Give the real libmpv transport room to seek in both directions
        # and replace the ducked mix during muted playback.
        folder = root / "audio"
        (folder / ".bosmo").mkdir(parents=True)
        bed = folder / "bed.m4a"
        run("ffmpeg", "-v", "error", "-nostdin", "-f", "lavfi", "-i",
            "sine=frequency=220:sample_rate=48000:duration=3", "-c:a", "aac", bed)
        mix = dict(rate=video["rate"], clips=[shot] * 12, output=dict(ducking={}),
                   music=[dict(path=str(bed))])
        (folder / ".bosmo/timeline.json").write_text(json.dumps(mix))
        result = json.loads(run(exe, "timeline", folder, "check-audio"))
        print(result)
        assert result["silent"] and result["paused"] and result["live_remix"]
        assert result["max_seek_error_ms"] < 100 and result["meter_bins"] > 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("exe", type=Path)
    parser.add_argument("--keep", type=Path)
    parser.add_argument("--desktop", action="store_true", help="also render the editor via Vulkan")
    parser.add_argument("--audio", action="store_true", help="test muted playback on a working sound device")
    args = parser.parse_args()
    if args.keep:
        args.keep.mkdir()
        exercise(args.exe.resolve(), args.keep.resolve(), args.desktop, args.audio)
    else:
        with tempfile.TemporaryDirectory() as directory:
            exercise(args.exe.resolve(), Path(directory), args.desktop, args.audio)
