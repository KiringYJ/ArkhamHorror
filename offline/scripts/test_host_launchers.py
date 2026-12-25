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

    @unittest.skipIf(WINDOWS, "POSIX launcher fixture")
    def test_checkout_refreshes_an_obsolete_image_resolver_once(self):
        checkout = self.package / "checkout"
        host = checkout / "backend/arkham-host"
        manager = host / "bin/arkham-host"
        panel = checkout / "frontend/dist-host"
        tools = checkout / "tools"
        for directory in (manager.parent, host / "src", panel, tools):
            directory.mkdir(parents=True)
        shutil.copyfile(ROOT / "start-host.sh", checkout / "start-host.sh")
        for asset in ("index.html", "panel.js", "panel.css", "mark.svg"):
            (panel / asset).touch()
        manager.write_text("#!/bin/sh\necho obsolete\n")
        manager.chmod(0o700)
        os.utime(manager, (1, 1))
        (host / "src/Images.hs").touch()
        (tools / "npm").write_text("#!/bin/sh\nexit 0\n")
        (tools / "stack").write_text(
            "#!/bin/sh\nset -eu\nprintf '#!/bin/sh\\necho current\\n' > bin/arkham-host\n"
        )
        for tool in tools.iterdir():
            tool.chmod(0o700)
        env = dict(os.environ, PATH=f"{tools}:/usr/bin:/bin")
        def start():
            return subprocess.check_output(["sh", checkout / "start-host.sh"], env=env, text=True)
        self.assertTrue(start().endswith("current\n"))
        self.assertEqual(start(), "current\n")

    def test_conflicting_options_never_launch(self):
        for options in (("--status", "--stop"), ("--update", "--no-browser"), ("--rebuild",)):
            status, output = self.launch(*options)
            self.assertNotEqual(status, 0)
            self.assertNotIn(b"start:", output)


if __name__ == "__main__":
    unittest.main()
