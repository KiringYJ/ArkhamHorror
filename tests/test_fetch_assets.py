import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "fetch-assets.sh"
ENGLISH = "img/arkham/cards/English with spaces.avif"
FRENCH = "img/arkham/fr/cards/french.avif"
SPANISH = "img/arkham/es/cards/Spanish with spaces.avif"
ICON = "img/icons/icon.svg"


class FetchAssetsTest(unittest.TestCase):
    def fetch(self, target, expected_status=0):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "scripts").mkdir()
            script = root / "scripts" / SCRIPT.name
            shutil.copyfile(SCRIPT, script)

            # Emulate a bucket that also serves other apps and local-only art.
            keys = [ENGLISH, FRENCH, SPANISH, ICON, "img/other-app/art.avif", "img/custom/local.avif"]
            (root / "keys").write_text("".join(f"3\t{key}\n" for key in keys), encoding="utf-8")
            tools = root / "bin"
            tools.mkdir()
            self.write_tool(tools / "aws", """
prefix=
while [ "$#" -gt 0 ]; do
  if [ "$1" = "--prefix" ]; then prefix="$2"; shift; fi
  shift
done
[ -n "$prefix" ] || exit 1
awk -F '\t' -v prefix="$prefix" 'index($2, prefix) == 1' keys
""")
            self.write_tool(tools / "curl", 'printf art > "${!#}"\n')

            result = subprocess.run(
                ["bash", str(script), target],
                cwd=root,
                env={
                    **os.environ,
                    "PATH": f"{tools}{os.pathsep}{os.environ['PATH']}",
                    "FETCH_PARALLEL": "1",
                    "FETCH_RETRIES": "1",
                },
                text=True,
                capture_output=True,
            )
            self.assertEqual(result.returncode, expected_status, result.stdout + result.stderr)
            public = root / "frontend/public"
            return {path.relative_to(public).as_posix() for path in public.rglob("*") if path.is_file()}

    @staticmethod
    def write_tool(path, body):
        path.write_text("#!/usr/bin/env bash\n" + body, encoding="utf-8")
        path.chmod(0o755)

    def test_full_targets_share_english_artwork_and_exclude_translations(self):
        for target in ("en", "all"):
            with self.subTest(target=target):
                self.assertEqual(self.fetch(target), {ENGLISH, ICON})

    def test_cards_only_excludes_static_images(self):
        self.assertEqual(self.fetch("cards"), {ENGLISH})

    def test_retired_targets_do_not_download_images(self):
        for target in ("fr", "en+fr"):
            with self.subTest(target=target):
                self.assertEqual(self.fetch(target, expected_status=1), set())


if __name__ == "__main__":
    unittest.main()
