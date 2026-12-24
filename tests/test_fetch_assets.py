import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "fetch-assets.sh"
ENGLISH = "img/arkham/cards/english.avif"
FRENCH = "img/arkham/fr/cards/french.avif"
SPANISH = "img/arkham/es/cards/Spanish with spaces.avif"
ICON = "img/icons/icon.svg"


class FetchAssetsTest(unittest.TestCase):
    def fetch(self, target):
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
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            public = root / "frontend/public"
            return {path.relative_to(public).as_posix() for path in public.rglob("*") if path.is_file()}

    @staticmethod
    def write_tool(path, body):
        path.write_text("#!/usr/bin/env bash\n" + body, encoding="utf-8")
        path.chmod(0o755)

    def test_all_fetches_only_lcg_images(self):
        self.assertEqual(self.fetch("all"), {ENGLISH, FRENCH, SPANISH, ICON})

    def test_mixed_target_keeps_static_images_and_filters_other_translations(self):
        self.assertEqual(self.fetch("en+fr"), {ENGLISH, FRENCH, ICON})


if __name__ == "__main__":
    unittest.main()
