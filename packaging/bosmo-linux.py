#!/usr/bin/env python3
"""Build the desktop editor using the locked Blood packages and wgpu-native."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "target"
WGPU = "v29.0.1.1"
DIGEST = "95a4d90c071005a98d03eab348beaa6b07e16eb00d1dcdb9f8348f75eb97ec5a"
ASSET = "Bosmo-Linux-x86_64.tar.gz"


def read(*args):
    return subprocess.check_output(args, text=True, cwd=ROOT).strip()


def wgpu(stage):
    archive = TARGET / "wgpu.zip"
    if not archive.is_file() or hashlib.sha256(archive.read_bytes()).hexdigest() != DIGEST:
        url = f"https://github.com/gfx-rs/wgpu-native/releases/download/{WGPU}/wgpu-linux-x86_64-release.zip"
        subprocess.run(["curl", "--proto", "=https", "-fsSL", "--retry", "3", url,
                        "-o", stage / "wgpu.zip"], check=True)
        if hashlib.sha256((stage / "wgpu.zip").read_bytes()).hexdigest() != DIGEST:
            raise RuntimeError("Unexpected wgpu-native archive digest")
        (stage / "wgpu.zip").replace(archive)
    import zipfile
    with zipfile.ZipFile(archive) as z:
        for name in ["include/webgpu/webgpu.h", "include/webgpu/wgpu.h", "lib/libwgpu_native.so"]:
            z.extract(name, stage / "wgpu")


def workspace(stage):
    # Blood 0.0.24 requires headers of external packages to live inside the
    # package or the system include tree. Stage the verified sources as local
    # members so ui can include the matching headers without a system install.
    subprocess.run(["blood", "pkg", "fetch"], cwd=ROOT, check=True)
    members = ["vendor/objc", "."]
    lock = (ROOT / "package.lock").read_text()
    for name, path in re.findall(r'name: "([^"]+)"[^}]+path: "([^"]+)"', lock):
        src = Path(re.search(r"cached: (.+)", read("blood", "pkg", "info", name))[1])
        if not path.startswith("pkg/") or ".." in Path(path).parts:
            raise ValueError(path)
        dest = stage / path
        shutil.copytree(src, dest)
        for directory in [dest, *dest.rglob("*")]:
            if directory.is_dir():
                directory.chmod(0o755)
        members.append(path)
        # Test-only dependencies of the toolchain aren't in Bosmo's lock.
        manifest = dest / "package.blood"
        manifest.chmod(0o644)
        manifest.write_text(re.sub(r"    test_deps: \[.*?\]", "", manifest.read_text(), flags=re.S))
    shutil.copytree(stage / "wgpu/include/webgpu", stage / "pkg/ui/linux/third_party/webgpu")
    for path in ["bosmo", "linux", "vendor/objc"]:
        shutil.copytree(ROOT / path, stage / path)
    manifest = (ROOT / "package.blood").read_text().replace(", source: .Blood", "")
    manifest = manifest.replace(', allow_callbacks: ["blood_ui_live_relayout_cb"]', "")
    (stage / "package.blood").write_text(manifest)
    workspace = (ROOT / "workspace.blood").read_text()
    (stage / "workspace.blood").write_text(re.sub(r"members: \[.*?\]", "members: " + json.dumps(members), workspace))


def build(dev):
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise RuntimeError("The bundled wgpu-native build targets Linux x86_64")
    TARGET.mkdir(exist_ok=True)
    app = TARGET / "Bosmo"
    with tempfile.TemporaryDirectory(dir=TARGET) as tmp:
        stage = Path(tmp)
        wgpu(stage)
        workspace(stage)
        cc = stage / "clang-bosmo"
        cc.write_text("""#!/bin/sh
exec clang -DUI_LINUX_HAS_WGPU=1 -L"$(dirname "$0")/wgpu/lib" '-Wl,-rpath,$ORIGIN/lib' -Wno-unused-command-line-argument "$@"
""")
        cc.chmod(0o755)
        package = stage / "Bosmo"
        package.mkdir()
        (package / "lib").mkdir()
        shutil.copy2(stage / "wgpu/lib/libwgpu_native.so", package / "lib")
        subprocess.run(["blood", "build", "--dev" if dev else "--release", "-o", package / "bosmo"],
                       env=dict(os.environ, BLOOD_CC=str(cc)), cwd=stage, check=True)
        subprocess.run([package / "bosmo", "--version"], check=True)
        deps = subprocess.check_output(["ldd", package / "bosmo"], text=True)
        if "libwgpu_native.so" not in deps or "not found" in deps:
            raise RuntimeError("Incomplete Linux desktop build")
        sha = os.environ.get("BOSMO_COMMIT") or read("git", "rev-parse", "HEAD")
        (package / "COMMIT").write_text(sha+"\n")
        if not os.environ.get("BOSMO_COMMIT"):
            (package / "LOCAL").write_text("Built locally from the working tree. COMMIT records the base revision.\n")
        for item in [ROOT / "packaging/update-linux.py", ROOT / "README.md", ROOT / "THIRD_PARTY.md", ROOT / "packaging/bosmo.svg",
                     *ROOT.glob("BOSMO*.md"), *ROOT.glob("licenses/*.txt")]:
            shutil.copy2(item, package)
        shutil.copy2(ROOT / "vendor/objc/LICENSE", package / "Blood-MIT.txt")
        if not dev:
            with tarfile.open(stage / ASSET, "w:gz") as archive:
                archive.add(package, arcname="Bosmo")
            (stage / ASSET).replace(TARGET / ASSET)
        if app.exists():
            app.rename(stage / "previous")
        package.rename(app)
        link = stage / "bosmo-link"
        link.symlink_to("Bosmo/bosmo")
        link.replace(TARGET / "bosmo")
    print(f"Built {app / 'bosmo'}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--dev", action="store_true", help="skip optimization and release archive")
    build(parser.parse_args().dev)
