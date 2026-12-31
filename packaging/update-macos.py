#!/usr/bin/python3
"""Install attested Bosmo builds. The scheduled job runs as the logged-in user."""
import argparse
import ctypes
import datetime
import fcntl
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

REPO = "nommyt/bosmo"
REPO_ID = 1518608741
WORKFLOW = f"{REPO}/.github/workflows/macos.yml"
ASSET = "Bosmo-macOS-arm64.zip"
APP = Path("/Applications/Bosmo.app")
BUNDLE = "com.nommyt.bosmo"
LABEL = f"{BUNDLE}.updates"
DOMAIN = f"gui/{os.getuid()}"
HOME = Path.home()
STATE = HOME / "Library/Application Support/Bosmo/Updates"
AGENT = HOME / "Library/LaunchAgents" / (LABEL + ".plist")
SCRIPT = STATE / "update-macos.py"
PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
GH = "/opt/homebrew/bin/gh" if Path("/opt/homebrew/bin/gh").is_file() else "/usr/local/bin/gh"
SHA = re.compile(r"[0-9a-f]{40}")
os.environ.update(PATH=PATH, GH_HOST="github.com", GH_PROMPT_DISABLED="1", GH_NO_UPDATE_NOTIFIER="1")


def run(*args, timeout=90):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE,
                          timeout=timeout).stdout.strip()


def api(path):
    return json.loads(run(GH, "api", "--hostname", "github.com", f"repos/{REPO}{path}"))


def validate(app, target=None):
    if app.is_symlink() or not app.is_dir():
        raise RuntimeError(f"Unexpected app path {app}")
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    commit = info.get("BosmoCommit", "")
    if (info.get("CFBundleIdentifier") != BUNDLE or info.get("CFBundleExecutable") != "bosmo"
            or not SHA.fullmatch(commit) or (target is not None and commit != target)):
        raise RuntimeError("Bundle ID, executable or commit mismatch")
    run("/usr/bin/codesign", "--verify", "--deep", "--strict", app)
    return commit


def busy():
    status = subprocess.run(["/usr/bin/pgrep", "-x", "bosmo"], stdout=subprocess.DEVNULL)
    if status.returncode not in (0, 1):
        raise RuntimeError("Could not check whether Bosmo is running")
    return status.returncode == 0


def exchange(left, right):
    # renamex_np with RENAME_SWAP on a single volume. A failure leaves
    # the old bundle in Applications. Never move the installed app aside.
    swap = ctypes.CDLL(None, use_errno=True).renamex_np
    swap.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    swap.restype = ctypes.c_int
    if swap(os.fsencode(left), os.fsencode(right), 2):
        number = ctypes.get_errno()
        raise OSError(number, os.strerror(number))


def install(app, current, candidate, commit):
    validate(candidate, commit)
    exe = candidate / "Contents/MacOS/bosmo"
    run(exe, "--version", timeout=20)
    if current:
        validate(app, current)
    elif app.exists() or app.is_symlink():
        raise RuntimeError("Installation path changed while preparing update")
    if busy():
        return "Bosmo is in use. Waiting for it to quit."
    if current:
        exchange(candidate, app)
    else:
        os.rename(candidate, app)
    try:
        validate(app, commit)
        run(app / "Contents/MacOS/bosmo", "--version", timeout=20)
    except BaseException:
        if current:
            exchange(candidate, app)
        else:
            os.rename(app, candidate)
        raise
    if current:
        # Keep the last working build outside the application directory.
        backup = STATE / "Previous.app"
        if backup.exists():
            shutil.rmtree(backup)
        shutil.move(str(candidate), str(backup))
    return f"Installed {commit}"


def verify_archive(archive, commit):
    run(GH, "attestation", "verify", archive, "--repo", REPO,
        "--signer-workflow", WORKFLOW, "--source-ref", "refs/heads/main",
        "--source-digest", commit, "--deny-self-hosted-runners", timeout=180)


def update(check_only=False):
    current = validate(APP) if APP.exists() or APP.is_symlink() else None
    if not api("/releases?per_page=1"):
        return "Waiting for the first published macOS build"
    release = api("/releases/latest")
    tag = release["tag_name"]
    if not tag.startswith("mac-") or not SHA.fullmatch(tag[4:]):
        raise RuntimeError("Unrecognized build tag")
    commit = tag[4:]
    if current == commit:
        return f"Up to date at {commit}"
    if api("")["id"] != REPO_ID:
        raise RuntimeError("Unexpected GitHub repository")
    if current and api(f"/compare/{current}...{commit}")["status"] != "ahead":
        raise RuntimeError("Update would roll back or switch history")
    if check_only:
        return f"Available {commit}"
    if busy():
        return "Bosmo is in use. Waiting for it to quit."
    with tempfile.TemporaryDirectory(dir=APP.parent, prefix=".bosmo-") as tmp:
        folder = Path(tmp)
        archive = folder / ASSET
        run(GH, "release", "download", tag, "--repo", REPO, "--pattern", ASSET,
            "--dir", folder, timeout=180)
        verify_archive(archive, commit)
        run("/usr/bin/ditto", "-x", "-k", archive, folder)
        return install(APP, current, folder / APP.name, commit)


def local_update(checkout, check_only=False):
    """For a developer's Mac, test an already pushed local commit on the actual GPU."""
    if not checkout.is_dir() or checkout.stat().st_uid != os.getuid():
        raise RuntimeError("Expected a checkout owned by this user")

    def git(*args):
        return run("/usr/bin/git", "-C", checkout, *args)

    current = validate(APP)
    commit = git("rev-parse", "refs/heads/main")
    if not SHA.fullmatch(commit):
        raise RuntimeError("Unexpected main revision")
    if current == commit:
        return f"Up to date at {commit}"
    if (git("rev-parse", "refs/remotes/origin/main") != commit
            or git("rev-parse", "HEAD") != commit or git("branch", "--show-current") != "main"):
        return "Waiting for the local and pushed main branches to agree"
    git("merge-base", "--is-ancestor", current, commit)
    if check_only:
        return f"Available {commit}"
    # Prepare once even when the user is still editing. Only the developer
    # path caches a local build. Downloaded releases always require attestation.
    ready = STATE / "Prepared.app"
    if ready.is_symlink():
        raise RuntimeError("Unexpected staging path")
    if ready.exists() and validate(ready) != commit:
        shutil.rmtree(ready)
    if ready.exists() and busy():
        return "Prepared update waiting for Bosmo to quit"

    def matches_main():
        return (git("rev-parse", "refs/heads/main") == commit
                and git("rev-parse", "refs/remotes/origin/main") == commit
                and git("rev-parse", "HEAD") == commit and git("branch", "--show-current") == "main"
                and api("")["id"] == REPO_ID and api("/commits/main")["sha"] == commit)

    if not matches_main():
        raise RuntimeError("The checkout does not match GitHub main")
    if not ready.exists():
        os.environ.update(PATH=f"{HOME}/.blood/bin:{PATH}", BOSMO_COMMIT=commit,
                          BLOOD_DB=str(STATE / "build-db"))
        if "SDKROOT" not in os.environ:
            os.environ["SDKROOT"] = run("/usr/bin/xcrun", "--sdk", "macosx", "--show-sdk-path")
        with tempfile.TemporaryDirectory(dir=STATE) as tmp:
            source = Path(tmp) / "src"
            source.mkdir()
            tar = Path(tmp) / "src.tar"
            git("archive", "--format=tar", "-o", tar, commit)
            run("/usr/bin/tar", "-xf", tar, "-C", source)
            for step in (["blood", "pkg", "fetch"], ["blood", "check", "--all-errors"], ["blood", "lint"],
                         ["blood", "test", "--engine", "native"], ["packaging/bosmo-macos.sh"]):
                subprocess.run(step, cwd=source, check=True, timeout=600)
            built = source / "target" / APP.name
            validate(built, commit)
            if not matches_main():
                return "A newer change arrived. Deferring installation."
            os.rename(built, ready)
        if busy():
            return f"Prepared {commit}. Quit Bosmo to finish the update."
    with tempfile.TemporaryDirectory(dir=APP.parent, prefix=".bosmo-") as stage:
        candidate = Path(stage) / APP.name
        run("/usr/bin/ditto", ready, candidate)
        message = install(APP, current, candidate, commit)
    if message.startswith("Installed "):
        shutil.rmtree(ready)
    return message


def stop():
    if subprocess.run(["/bin/launchctl", "print", f"{DOMAIN}/{LABEL}"],
                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0:
        run("/bin/launchctl", "bootout", f"{DOMAIN}/{LABEL}")
    AGENT.unlink(missing_ok=True)


def register(checkout):
    stop()
    AGENT.parent.mkdir(exist_ok=True)
    log = str(STATE / "updates.log")
    if Path(__file__).resolve() != SCRIPT.resolve():
        shutil.copyfile(__file__, SCRIPT)
    args = ["/usr/bin/python3", "-I", str(SCRIPT), "--scheduled"]
    environment = dict(PATH=PATH)
    if checkout:
        args.extend(["--checkout", str(checkout)])
        if os.environ.get("SDKROOT"):
            environment["SDKROOT"] = os.environ["SDKROOT"]
    interval = 60 if checkout else 300
    agent = dict(Label=LABEL, ProgramArguments=args,
                 RunAtLoad=True, StartInterval=interval, ProcessType="Background",
                 StandardOutPath=log, StandardErrorPath=log, EnvironmentVariables=environment)
    AGENT.write_bytes(plistlib.dumps(agent))
    run("/bin/launchctl", "bootstrap", DOMAIN, AGENT)
    print(f"Bosmo updates enabled at login and every {interval} seconds. Log at {log}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkout", type=Path, help="Build from this trusted local checkout of nommyt/bosmo")
    group = parser.add_mutually_exclusive_group()
    for option in ("enable", "disable", "check", "scheduled", "install"):
        group.add_argument("--" + option, action="store_true")
    args = parser.parse_args()
    if sys.platform != "darwin" or os.uname().machine != "arm64" or os.getuid() == 0:
        raise RuntimeError("Use your regular account on an Apple silicon Mac")
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    if args.disable:
        stop()
        print("Bosmo automatic updates disabled")
        return
    if args.enable:
        if not APP.exists():
            raise RuntimeError("Install Bosmo before enabling automatic updates")
        validate(APP)
        run(GH, "auth", "status", "--hostname", "github.com")
        register(args.checkout.resolve() if args.checkout else None)
        return
    with (STATE / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if args.scheduled and not APP.exists():
            print("App removed. Disabling automatic updates.")
            AGENT.unlink(missing_ok=True)
            run("/bin/launchctl", "bootout", f"{DOMAIN}/{LABEL}")
            return
        check = args.check or not (args.install or args.scheduled)
        message = local_update(args.checkout.resolve(), check) if args.checkout else update(check)
        if not args.scheduled or not message.startswith(("Up to date", "Prepared update waiting")):
            print(datetime.datetime.now().isoformat(timespec="seconds"), message)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
        print(datetime.datetime.now().isoformat(timespec="seconds"), error, file=sys.stderr)
        sys.exit(1)
