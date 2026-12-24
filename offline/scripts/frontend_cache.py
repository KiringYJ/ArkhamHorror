"""Validate the offline frontend cache against build inputs and restored files."""

import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys


# Vite, npm pre/postbuild, and the offline HTML injections all contribute.
INPUTS = (
    "frontend/src", "frontend/public", "frontend/scripts", "frontend/schemas",
    "frontend/package.json", "frontend/package-lock.json", "frontend/index.html",
    "frontend/vite.config.js", "frontend/tsconfig.json",
    "frontend/.env", "frontend/.env.local", "frontend/.env.production",
    "frontend/.env.production.local", "frontend/homebrew/*/locales",
    "contracts/manifest.json", "contracts/fixtures/question-mulligan.json",
    "contracts/fixtures/question-read*.json", "backend/arkham-api/i18n-emitted-keys.json",
    "offline/scripts/03-build-frontend.sh", "offline/scripts/frontend_cache.py",
)


def fingerprint(root, output, node_version):
    env = {k: v for k, v in os.environ.items() if k.startswith("VITE_") or k == "NODE_ENV"}
    digest = hashlib.sha256(json.dumps([node_version, env], sort_keys=True).encode())

    def include(path):
        # These are rebuilt by the launcher and slim-cards from the inputs above.
        # The packaged copies are still checked as part of the output tree.
        if path in (root / "frontend/public/cards", root / "frontend/public/locale-catalog"):
            return
        if path.is_symlink():
            raise ValueError(f"Cannot cache a symlink: {path}")
        if path.is_dir():
            for child in sorted(path.iterdir()):
                include(child)
        elif path != output / ".source_hash":
            content = hashlib.sha256()
            with path.open("rb") as stream:
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    content.update(block)
            digest.update(os.fsencode(path.relative_to(root)) + b"\0" + content.digest())

    for pattern in INPUTS:
        for path in sorted(root.glob(pattern)):
            include(path)
    include(output)
    return digest.hexdigest()


def main():
    root = Path(__file__).resolve().parents[2]
    output = root / "offline/_deps/frontend"
    marker = output / ".source_hash"
    if output.resolve() != output or marker.is_symlink():
        raise ValueError("Refusing redirected frontend cache")
    if not (output / "index.html").is_file():
        return 1
    if sys.argv[1:] not in (["check"], ["record"]):
        raise SystemExit("Expected check or record")
    check = sys.argv[1] == "check"
    if check and not marker.is_file():
        return 1
    node_version = subprocess.check_output(["node", "--version"], text=True).strip()
    expected = (fingerprint(root, output, node_version) + "\n").encode()
    if check:
        return 0 if marker.read_bytes() == expected else 1
    marker.write_bytes(expected)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Frontend cache error: {error}", file=sys.stderr)
        sys.exit(2)
