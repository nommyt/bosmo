#!/usr/bin/env python3
"""Per-user installation and opt-in systemd updates for Bosmo on Linux."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

REPO = "nommyt/bosmo"
REPO_ID = 1518608741
WORKFLOW = f"{REPO}/.github/workflows/linux.yml"
ASSET = "Bosmo-Linux-x86_64.tar.gz"
SHA = re.compile(r"[0-9a-f]{40}")
HOME = Path.home()
STATE = HOME / ".local/share/bosmo/linux"
CURRENT = STATE / "current"
PREVIOUS = STATE / "previous"
BIN = HOME / ".local/bin/bosmo"
DESKTOP = HOME / ".local/share/applications/bosmo.desktop"
UNITS = HOME / ".config/systemd/user"
TIMER = "bosmo-update.timer"
SERVICE = "bosmo-update.service"
SCRIPT = STATE / "update-linux.py"


def run(*args, timeout=120):
    env = dict(os.environ, GH_HOST="github.com", GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1")
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE,
                          timeout=timeout, env=env).stdout.strip()


def api(path):
    return json.loads(run("gh", "api", "--hostname", "github.com", f"repos/{REPO}{path}"))


def verify_archive(archive, commit):
    if not SHA.fullmatch(commit):
        raise ValueError("Invalid build commit")
    run("gh", "attestation", "verify", archive, "--repo", REPO,
        "--signer-workflow", WORKFLOW, "--source-ref", "refs/heads/main",
        "--source-digest", commit, "--deny-self-hosted-runners", timeout=180)


def extract(archive, directory):
    with tarfile.open(archive, "r:gz") as tar:
        total = 0
        for member in tar:
            parts = Path(member.name).parts
            total += member.size
            if (not parts or parts[0] != "Bosmo" or ".." in parts or
                    not (member.isdir() or member.isfile()) or total > 256 * 1024 * 1024):
                raise ValueError(f"Unexpected archive entry {member.name}")
            tar.extract(member, directory, filter="data")
    return directory / "Bosmo"


def validate(app, expected=None):
    for name in ["COMMIT", "bosmo", "lib/libwgpu_native.so", "bosmo.svg"]:
        path = app / name
        if path.is_symlink() or not path.is_file():
            raise ValueError(f"Missing or invalid {path}")
    commit = (app / "COMMIT").read_text().strip()
    if not SHA.fullmatch(commit) or (expected and expected != commit):
        raise ValueError("Mismatched Bosmo commit")
    return commit


def installed(link):
    if not link.is_symlink():
        if link.exists():
            raise ValueError(f"Unmanaged installation at {link}")
        return None
    target = link.resolve(strict=True)
    if target.parent != STATE.resolve() or not target.name.startswith("build-"):
        raise ValueError(f"Unexpected target for {link}")
    validate(target)
    return target


def busy():
    for exe in Path("/proc").glob("[0-9]*/exe"):
        try:
            path = exe.readlink()
        except OSError:
            continue
        if path.name == "bosmo" and path.is_relative_to(STATE.resolve()):
            return True
    return False


def relink(link, target):
    with tempfile.TemporaryDirectory(dir=link.parent) as tmp:
        new = Path(tmp) / "link"
        new.symlink_to(target)
        new.replace(link)


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        new = Path(tmp) / "new"
        new.write_text(content)
        new.replace(path)


def launchers():
    if BIN.is_symlink():
        if BIN.readlink() != CURRENT / "bosmo":
            raise ValueError(f"Refusing to replace {BIN}")
    elif BIN.exists():
        raise ValueError(f"Refusing to replace {BIN}")
    marker = "X-Bosmo-Managed=true"
    if DESKTOP.is_symlink() or (DESKTOP.exists() and marker not in DESKTOP.read_text().splitlines()):
        raise ValueError(f"Refusing to replace {DESKTOP}")
    BIN.parent.mkdir(parents=True, exist_ok=True)
    relink(BIN, CURRENT / "bosmo")
    executable = str(BIN).replace("%", "%%").replace('"', '\\"')
    write(DESKTOP, f"""[Desktop Entry]
Type=Application
Name=Bosmo
Comment=Reframe and edit DJI Osmo 360 footage
Exec="{executable}"
Icon={CURRENT / 'bosmo.svg'}
Terminal=false
Categories=AudioVideo;Video;AudioVideoEditing;
{marker}
""")


def activate(candidate, commit):
    validate(candidate, commit)
    run(candidate / "bosmo", "--version", timeout=20)
    current, previous = installed(CURRENT), installed(PREVIOUS)
    if busy():
        return "Bosmo is running. Retry after the editor and exports finish."
    launchers()
    if candidate != previous:
        dest = STATE / ("build-" + commit + "-" + os.urandom(6).hex())
        candidate.rename(dest)
    else:
        dest = previous
    if current:
        relink(PREVIOUS, current)
    relink(CURRENT, dest)
    if previous and previous not in (dest, current):
        shutil.rmtree(previous)
    return f"Installed Bosmo {commit} at {BIN}"


def update(check_only):
    if api("")["id"] != REPO_ID:
        raise ValueError("Unexpected GitHub repository")
    # macOS owns /releases/latest. Linux releases use a separate tag per commit.
    # The release list can put an older Linux build before a newer one.
    builds = []
    for release in api("/releases?per_page=100"):
        tag = release["tag_name"]
        if (not release["draft"] and not release["prerelease"] and
                release.get("published_at") and
                tag.startswith("linux-") and SHA.fullmatch(tag[6:]) and
                any(a["name"] == ASSET for a in release["assets"])):
            builds.append(release)
    if not builds:
        return "Waiting for the first published Linux build"
    tag = max(builds, key=lambda r: (r["published_at"], r["id"]))["tag_name"]
    commit = tag[6:]
    current = installed(CURRENT)
    if current:
        old = validate(current)
        if old == commit and not (current / "LOCAL").exists():
            return f"Up to date at {commit}"
        if old != commit and api(f"/compare/{old}...{commit}")["status"] != "ahead":
            raise ValueError("Update would roll back or switch history")
    if check_only:
        return f"Available Linux build {commit}"
    if busy():
        return "Bosmo is running. Retry after the editor and exports finish."
    with tempfile.TemporaryDirectory(dir=STATE) as folder:
        root = Path(folder)
        run("gh", "release", "download", tag, "--repo", REPO, "--pattern", ASSET,
            "--dir", root, timeout=180)
        verify_archive(root / ASSET, commit)
        return activate(extract(root / ASSET, root), commit)


def schedule(enable):
    if not enable:
        run("systemctl", "--user", "disable", "--now", TIMER)
        return "Disabled automatic Bosmo updates"
    write(SCRIPT, Path(__file__).read_text())
    write(UNITS / SERVICE, """[Unit]
Description=Install verified Bosmo releases

[Service]
Type=oneshot
ExecStart=/usr/bin/python3 -IB %h/.local/share/bosmo/linux/update-linux.py --install
TimeoutStartSec=10min
""")
    write(UNITS / TIMER, """[Unit]
Description=Check for Bosmo releases

[Timer]
OnStartupSec=5min
OnUnitInactiveSec=30min
RandomizedDelaySec=2min

[Install]
WantedBy=timers.target
""")
    run("systemctl", "--user", "daemon-reload")
    run("systemctl", "--user", "enable", "--now", TIMER)
    return "Enabled automatic Bosmo updates"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group(required=True)
    for action in ("check", "install", "local", "rollback", "enable", "disable"):
        actions.add_argument("--" + action, action="store_true")
    args = parser.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64" or os.getuid() == 0:
        raise RuntimeError("Use your regular account on x86-64 Linux")
    if args.check:
        return update(True)
    STATE.mkdir(parents=True, exist_ok=True)
    with (STATE / "update.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if args.enable or args.disable:
            return schedule(args.enable)
        if args.rollback:
            previous = installed(PREVIOUS)
            if not previous:
                raise ValueError("No previous build")
            return activate(previous, validate(previous))
        if args.local:
            base = Path(__file__).resolve().parent
            source = base if (base / "COMMIT").is_file() else base.parent / "target/Bosmo"
            commit = validate(source)
            with tempfile.TemporaryDirectory(dir=STATE) as tmp:
                candidate = shutil.copytree(source, Path(tmp) / "Bosmo")
                return activate(candidate, commit)
        return update(False)


if __name__ == "__main__":
    try:
        print(main())
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, tarfile.TarError) as error:
        sys.exit(f"Bosmo update failed: {error}")
