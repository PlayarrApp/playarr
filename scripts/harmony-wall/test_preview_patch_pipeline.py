"""Runs every patcher of preview.sh, in order, on a copy of the real Harmony sources."""
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
CLIENT = HERE.parents[1] / "clients/harmony"
STEP = re.compile(r'python3 "\$HERE/(patch_\w+\.py)"([^\n;#]*)')


class PreviewPatchPipelineTests(unittest.TestCase):
    def run_pipeline(self, device):
        steps = STEP.findall((HERE / "preview.sh").read_text())
        self.assertGreater(len(steps), 10)
        with tempfile.TemporaryDirectory() as tmp:
            app = pathlib.Path(tmp)
            shutil.copytree(CLIENT / "entry/src", app / "entry/src")
            shutil.copytree(HERE / "overlay", app / "entry", dirs_exist_ok=True)
            for script, raw in steps:
                if script == "patch_drawer.py" and device != "phone":
                    continue
                args = raw.replace('"$CTL"', "40017").replace('"${PREVIEW_LANGUAGE:-en}"', "en").split()
                run = subprocess.run([sys.executable, str(HERE / script), *args], cwd=app, text=True,
                                     capture_output=True, env={**os.environ, "DEVICE": device})
                self.assertEqual(run.returncode, 0, f"{script}: {run.stderr}")
            return (app / "entry/src/main/ets/pages/Index.ets").read_text()

    def test_every_patch_applies_and_index_uses_the_preview_routes(self):
        for device in ("tv", "phone"):
            with self.subTest(device=device):
                index = self.run_pipeline(device)
                self.assertEqual(index.count(".navDestination(this.previewRoutes)"), 1)
                self.assertIn("this.startPreviewRoutePoll();", index)
                # The root Stack is the fixed stage, so its bottom-end alignment places the mini-player on the stage and cannot
                # move the stage from its offset.
                width = 1920 if device == "tv" else 360
                self.assertRegex(index, r"\n    \.width\(%d\)\n    \.height\(\d+\)\n    \.margin\([^\n]+\n    \.clip\(false\)\n  }\n}" % width)


if __name__ == "__main__":
    unittest.main()
