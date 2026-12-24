"""Run on Linux or on Windows with WSL. The fixture never starts a game."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
WINDOWS = os.name == "nt"


class LauncherTest(unittest.TestCase):
    def setUp(self):
        parent = Path(tempfile.gettempdir()).resolve()
        self.package = Path(tempfile.mkdtemp(prefix="Arkham 'host' & ", dir=parent))
        self.addCleanup(self.remove_fixture, parent, self.package.stat())
        for launcher in ("start-host.sh", "Start-Host.ps1"):
            shutil.copyfile(ROOT / launcher, self.package / launcher)
        game = self.package / "game"
        game.mkdir()
        (game / "start.sh").write_bytes(
            b'echo "start:$#:$1"\nif [ "$1" = --stop ]; then exit 17; fi\n'
        )
        (game / "update.sh").write_bytes(b'[ "$1" = "$PWD" ] && echo update\n')

    def remove_fixture(self, parent, identity):
        self.assertEqual(self.package.resolve(strict=True), self.package)
        self.assertEqual(self.package.parent, parent)
        self.assertTrue(os.path.samestat(identity, self.package.stat()))
        for path in self.package.rglob("*"):
            self.assertFalse(path.is_symlink() or path.is_mount())
            self.assertEqual(path.resolve(strict=True), path)
        shutil.rmtree(self.package)

    def launch(self, *args, checkout=False):
        directory = ROOT if checkout else self.package
        if WINDOWS:
            command = ["powershell.exe", "-NoProfile", "-File", directory / "Start-Host.ps1"]
        else:
            command = ["sh", directory / "start-host.sh"]
        if checkout:
            command.extend(["--offline", self.package])
        result = subprocess.run(command + list(args), cwd=ROOT, capture_output=True, timeout=45)
        return result.returncode, result.stdout.strip()

    def test_package_and_checkout_dispatch(self):
        self.assertEqual(self.launch(), (0, b"start:0:"))
        self.assertEqual(self.launch("--no-browser", checkout=True), (0, b"start:1:--no-browser"))
        self.assertEqual(self.launch("--status"), (0, b"start:1:--status"))
        self.assertEqual(self.launch("--stop", checkout=True), (17, b"start:1:--stop"))
        self.assertEqual(self.launch("--update"), (0, b"update"))

    def test_conflicting_options_never_launch(self):
        for options in (("--status", "--stop"), ("--update", "--no-browser"), ("--rebuild",)):
            status, output = self.launch(*options)
            self.assertNotEqual(status, 0)
            self.assertNotIn(b"start:", output)


if __name__ == "__main__":
    unittest.main()
