"""Exercise the updater with isolated folders. Never write to Applications."""
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch, call

spec = importlib.util.spec_from_file_location("updates", Path(__file__).with_name("update-macos.py"))
u = importlib.util.module_from_spec(spec)
with patch.dict(os.environ):
    spec.loader.exec_module(u)

OLD, NEW = "1" * 40, "2" * 40


class UpdateTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.app = self.root / "Bosmo.app"
        self.ready = self.root / "Prepared.app"
        self.app.mkdir()
        self.ready.mkdir()
        for key, value in dict(APP=self.app, STATE=self.root).items():
            change = patch.object(u, key, value)
            change.start()
            self.addCleanup(change.stop)

    def test_empty_release_list(self):
        with patch.object(u, "validate", return_value=OLD), patch.object(u, "api", return_value=[]):
            self.assertIn("first published", u.update())

    def test_reject_failed_attestation_before_extraction(self):
        def api(path):
            return {"": {"id": u.REPO_ID}, "/releases?per_page=1": [{}],
                    "/releases/latest": {"tag_name": "mac-" + NEW},
                    f"/compare/{OLD}...{NEW}": {"status": "ahead"}}[path]

        with patch.object(u, "validate", return_value=OLD), patch.object(u, "api", api), \
                patch.object(u, "busy", return_value=False), patch.object(u, "run") as run:
            run.side_effect = ["", subprocess.CalledProcessError(1, "verify")]
            with self.assertRaises(subprocess.CalledProcessError):
                u.update()
            self.assertEqual(run.call_count, 2)
            args = run.call_args.args
            self.assertEqual(args[1:3], ("attestation", "verify"))
            for key, value in (("--source-ref", "refs/heads/main"), ("--source-digest", NEW),
                               ("--signer-workflow", u.WORKFLOW), ("--repo", u.REPO)):
                self.assertEqual(args[args.index(key) + 1], value)
            self.assertIn("--deny-self-hosted-runners", args)

    def test_wait_for_editor_then_use_prepared_build(self):
        def run(*args, **kwargs):
            if args[0] == "/usr/bin/git":
                return "main" if args[-1] == "--show-current" else NEW
            self.assertEqual(args[0:2], ("/usr/bin/ditto", self.ready))
            return ""

        def api(path):
            return {"": {"id": u.REPO_ID}, "/commits/main": {"sha": NEW}}[path]

        with patch.object(u, "validate", side_effect=lambda app: OLD if app == self.app else NEW), \
                patch.object(u, "api", api), patch.object(u, "run", run), \
                patch.object(u, "busy", side_effect=[True, False]), \
                patch.object(u, "install", return_value="Installed " + NEW) as install:
            self.assertIn("waiting", u.local_update(self.root))
            install.assert_not_called()
            self.assertTrue(self.ready.exists())
            self.assertEqual(u.local_update(self.root), "Installed " + NEW)
            install.assert_called_once()
            self.assertFalse(self.ready.exists())

    def test_mismatch_after_swap_restores_previous_bundle(self):
        with patch.object(u, "busy", return_value=False), patch.object(u, "run"), \
                patch.object(u, "exchange") as exchange, \
                patch.object(u, "validate", side_effect=[NEW, OLD, RuntimeError("bad app")]):
            with self.assertRaisesRegex(RuntimeError, "bad app"):
                u.install(self.app, OLD, self.ready, NEW)
            self.assertEqual(exchange.call_args_list, [call(self.ready, self.app)] * 2)

    def test_running_export_prevents_swap(self):
        with patch.object(u, "validate"), patch.object(u, "run"), \
                patch.object(u, "busy", return_value=True), patch.object(u, "exchange") as exchange:
            self.assertIn("in use", u.install(self.app, OLD, self.ready, NEW))
            exchange.assert_not_called()


if __name__ == "__main__":
    unittest.main()
