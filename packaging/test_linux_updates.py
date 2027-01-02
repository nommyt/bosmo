"""Exercise Linux updates in a disposable home with no network or systemd changes."""
import importlib.util
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

OLD, NEW = "1" * 40, "2" * 40


class LinuxUpdates(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name) / "Fake home"
        spec = importlib.util.spec_from_file_location("updater", Path(__file__).with_name("update-linux.py"))
        self.u = u = importlib.util.module_from_spec(spec)
        with patch.object(Path, "home", return_value=self.home):
            spec.loader.exec_module(u)
        u.STATE.mkdir(parents=True)
        self.mac = dict(tag_name="macos-build", draft=False, prerelease=False, assets=[])
        self.release = dict(self.mac, tag_name="linux-" + NEW, assets=[dict(name=u.ASSET)],
                            published_at="2027-01-02T01:30:51Z", id=3)
        self.run = self.enterContext(patch.object(u, "run"))
        self.api = self.enterContext(patch.object(u, "api"))
        self.busy = self.enterContext(patch.object(u, "busy", return_value=False))

    def build(self, commit):
        app = self.home / commit
        (app / "lib").mkdir(parents=True)
        for item in ["bosmo", "bosmo.svg", "lib/libwgpu_native.so"]:
            (app / item).touch()
        (app / "COMMIT").write_text(commit)
        return app

    def test_remote_install_checks_attestation_before_launch(self):
        u = self.u
        self.api.side_effect = [dict(id=u.REPO_ID), [self.mac, self.release]]
        archive = self.home / u.ASSET
        with tarfile.open(archive, "w:gz") as tar:
            tar.add(self.build(NEW), "Bosmo")

        def command(*args, **kwargs):
            if args[:3] == ("gh", "release", "download"):
                self.assertEqual(args[3], "linux-" + NEW)
                shutil.copy(archive, args[-1])

        self.run.side_effect = command
        self.assertIn(NEW, u.update(False))
        download, verify, launch = self.run.call_args_list
        self.assertEqual(verify.args, ("gh", "attestation", "verify", download.args[-1] / u.ASSET,
                                      "--repo", u.REPO, "--signer-workflow", u.WORKFLOW,
                                      "--source-ref", "refs/heads/main", "--source-digest", NEW,
                                      "--deny-self-hosted-runners"))
        self.assertEqual(launch.args[1], "--version")
        self.assertEqual(u.validate(u.CURRENT), NEW)
        self.assertTrue(u.BIN.is_file())

    def test_unverified_archive_cannot_replace_current(self):
        u = self.u
        u.activate(self.build(OLD), OLD)
        self.api.side_effect = [dict(id=u.REPO_ID), [self.release], dict(status="ahead")]
        self.run.side_effect = [None, subprocess.CalledProcessError(1, "gh")]
        with self.assertRaises(subprocess.CalledProcessError):
            u.update(False)
        self.assertEqual(u.validate(u.CURRENT), OLD)

    def test_published_linux_releases_can_arrive_out_of_order(self):
        u = self.u
        u.activate(self.build(OLD), OLD)
        old = dict(self.release, tag_name="linux-" + OLD, published_at="2027-01-02T01:03:40Z", id=2)
        incomplete = dict(old, assets=[], published_at="2027-01-02T01:32:00Z")
        for builds in ([old, self.release], [self.release, old],
                       [dict(old, published_at=self.release["published_at"]), self.release]):
            with self.subTest(builds=builds):
                self.api.side_effect = [dict(id=u.REPO_ID), [self.mac, *builds, incomplete],
                                        dict(status="ahead")]
                self.assertEqual(u.update(True), f"Available Linux build {NEW}")
                self.api.assert_called_with(f"/compare/{OLD}...{NEW}")
        u.activate(self.build(NEW), NEW)
        self.api.side_effect = [dict(id=u.REPO_ID), [self.mac, old, self.release]]
        self.assertEqual(u.update(True), f"Up to date at {NEW}")

    def test_archive_rejects_links_and_traversal(self):
        for name, kind in [("Bosmo/../bad", tarfile.REGTYPE), ("Bosmo/bin", tarfile.SYMTYPE),
                           ("other/bosmo", tarfile.REGTYPE), ("/bad", tarfile.REGTYPE)]:
            with self.subTest(name=name):
                archive = self.home / self.u.ASSET
                with tarfile.open(archive, "w:gz") as tar:
                    info = tarfile.TarInfo(name)
                    info.type = kind
                    tar.addfile(info)
                with self.assertRaises(ValueError):
                    self.u.extract(archive, self.home)

    def test_identity_and_history(self):
        u = self.u
        with self.assertRaises(ValueError):
            u.verify_archive("archive", "short")
        self.api.return_value = dict(id=-1)
        with self.assertRaises(ValueError):
            u.update(True)
        u.activate(self.build(OLD), OLD)
        for status in ("behind", "diverged"):
            self.api.side_effect = [dict(id=u.REPO_ID), [self.release], dict(status=status)]
            with self.assertRaises(ValueError):
                u.update(False)
        self.assertEqual(u.validate(u.CURRENT), OLD)

    def test_ignore_other_builds_and_defer_while_busy(self):
        u = self.u
        releases = [self.mac, dict(self.release, draft=True), dict(self.release, prerelease=True),
                    dict(self.release, assets=[]), dict(self.release, tag_name="linux-bad")]
        self.api.side_effect = [dict(id=u.REPO_ID), releases]
        self.assertIn("first published", u.update(True))
        self.api.side_effect = [dict(id=u.REPO_ID), [self.release]]
        self.assertIn(NEW, u.update(True))
        self.busy.return_value = True
        self.api.side_effect = [dict(id=u.REPO_ID), [self.release]]
        self.assertIn("running", u.update(False))
        self.run.assert_not_called()

    def test_rollback(self):
        u = self.u
        u.activate(self.build(OLD), OLD)
        u.activate(self.build(NEW), NEW)
        self.assertEqual(u.validate(u.PREVIOUS), OLD)
        u.activate(u.installed(u.PREVIOUS), OLD)
        self.assertEqual(u.validate(u.CURRENT), OLD)
        self.assertEqual(u.validate(u.PREVIOUS), NEW)
        self.assertEqual(u.BIN.resolve(), u.CURRENT.resolve() / "bosmo")

    def test_invalid_build_leaves_install_alone(self):
        u = self.u
        u.activate(self.build(OLD), OLD)
        app = self.build(NEW)
        with self.assertRaises(ValueError):
            u.activate(app, OLD)
        (app / "lib/libwgpu_native.so").unlink()
        with self.assertRaises(ValueError):
            u.activate(app, NEW)
        self.assertEqual(u.validate(u.CURRENT), OLD)
        self.assertFalse(u.PREVIOUS.exists())

    def test_unmanaged_launcher(self):
        u = self.u
        u.BIN.parent.mkdir(exist_ok=True)
        u.BIN.write_text("existing")
        with self.assertRaises(ValueError):
            u.activate(self.build(NEW), NEW)
        self.assertEqual(u.BIN.read_text(), "existing")
        self.assertFalse(u.CURRENT.exists())

    def test_timer_is_opt_in(self):
        u = self.u
        u.activate(self.build(OLD), OLD)
        self.assertFalse(u.UNITS.exists())
        u.schedule(True)
        self.assertIn("update-linux.py --install", (u.UNITS / u.SERVICE).read_text())
        self.assertIn("OnUnitInactiveSec=30min", (u.UNITS / u.TIMER).read_text())
        self.run.assert_called_with("systemctl", "--user", "enable", "--now", u.TIMER)
        u.schedule(False)
        self.run.assert_called_with("systemctl", "--user", "disable", "--now", u.TIMER)


if __name__ == "__main__":
    unittest.main()
