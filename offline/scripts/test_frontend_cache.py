"""Run with python3 offline/scripts/test_frontend_cache.py."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import frontend_cache


class FrontendCacheTest(unittest.TestCase):
    def setUp(self):
        parent = Path(tempfile.gettempdir()).resolve()
        root = Path(tempfile.mkdtemp(prefix="offline-cache-test-", dir=parent))
        identity = root.stat()
        self.addCleanup(self.cleanup_tree, parent, root, identity)
        self.root = root

    def test_bootstrap_replaces_stale_node_and_reuses_the_matching_version(self):
        scripts = self.root / "offline/scripts"
        scripts.mkdir(parents=True)
        for name in ("utils.sh", "01-check-project-deps.sh"):
            shutil.copyfile(Path(__file__).with_name(name), scripts / name)
        frontend = self.root / "frontend"
        frontend.mkdir()
        (frontend / "package.json").write_text('{"engines":{"node":"27.1.2"}}')
        deps = self.root / "offline/_deps"
        (deps / "node/bin").mkdir(parents=True)
        (deps / "stamp_node_installed").touch()
        harness = scripts / "bootstrap.sh"
        harness.write_text("""\
source ./01-check-project-deps.sh
download_cached() {
    [[ "$1" == "https://nodejs.org/dist/v27.1.2/node-v27.1.2-"* ]] || exit 1
    echo called >> downloads
}
extract_tgz() {
    mkdir -p "$2/bin"
    cp node npm "$2/bin/"
}
install_nodejs
require_frontend_node
""")
        (scripts / "node").write_text("#!/bin/sh\necho v27.1.2\n")
        (scripts / "npm").write_text("#!/bin/sh\necho 11\n")
        for executable in ("node", "npm"):
            (scripts / executable).chmod(0o755)
        stale = deps / "node/v27.1.2/bin"
        stale.mkdir(parents=True)
        (stale / "node").write_text("#!/bin/sh\necho v22.12.0\n")
        (stale / "node").chmod(0o755)
        shutil.copy(stale / "node", deps / "node/bin/node")
        shutil.copy(scripts / "npm", stale / "npm")
        for _ in range(2):
            result = subprocess.run(["bash", harness], cwd=scripts, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual((scripts / "downloads").read_text(), "called\n")

    def test_only_matching_artifacts_and_inputs_are_reused(self):
        root = self.root
        output = root / "offline/_deps/frontend"
        output.mkdir(parents=True)
        (output / "index.html").write_bytes(b"page")
        (output / "asset.js").write_bytes(b"script")
        source = root / "frontend/src/a file\nwith spaces.ts"
        source.parent.mkdir(parents=True)
        source.write_bytes(b"original")
        script = root / "offline/scripts/frontend_cache.py"
        script.parent.mkdir()
        script.write_bytes(b"cache")

        def run(action):
            with patch.object(frontend_cache, "__file__", str(script)), \
                    patch("sys.argv", [str(script), action]), \
                    patch("subprocess.check_output", return_value="v26.7.0"):
                return frontend_cache.main()

        self.assertEqual(run("record"), 0)
        marker = output / ".source_hash"
        (output.parent / "stamp_frontend_built").write_bytes(marker.read_bytes())
        self.assertEqual(run("check"), 0)
        for path in (source, output / "asset.js", marker):
            original = path.read_bytes()
            path.write_bytes(original + b"changed")
            self.assertEqual(run("check"), 1, path)
            path.write_bytes(original)
        renamed = source.rename(source.with_name("renamed.ts"))
        self.assertEqual(run("check"), 1)
        renamed.rename(source)
        for name in ("public/cards_en.json", "scripts/slim-cards.cjs", "vite.config.js"):
            extra = root / "frontend" / name
            extra.parent.mkdir(exist_ok=True)
            extra.write_bytes(b"new")
            self.assertEqual(run("check"), 1, name)
            extra.unlink()
        with patch.dict(os.environ, VITE_API_HOST="https://test.invalid"):
            self.assertEqual(run("check"), 1)
        for generated in ("cards", "locale-catalog"):
            directory = root / "frontend/public" / generated
            directory.mkdir()
            (directory / "generated.json").write_bytes(b"local build only")
        self.assertEqual(run("check"), 0)
        marker.unlink()
        self.assertEqual(run("check"), 1)

    def cleanup_tree(self, parent, root, identity):
        self.assertEqual(root.resolve(strict=True), root)
        self.assertEqual(root.parent, parent)
        self.assertTrue(os.path.samestat(identity, root.stat()))
        self.assertFalse(any(p.is_symlink() or p.is_mount() for p in root.rglob("*")))
        shutil.rmtree(root)


if __name__ == "__main__":
    unittest.main()
