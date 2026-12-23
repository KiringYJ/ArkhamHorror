"""Regression coverage for local build inputs and database compatibility."""
from dataclasses import asdict
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"app"))
import stack


class WorktreeBuildTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.folder = self.root/"checkout"
        self.folder.mkdir()
        (self.folder/".git").mkdir()
        self.write("Dockerfile", "FROM scratch")
        self.write(stack.SCHEMA_SOURCE, 'schemaRevision = "0.1.99"')
        self.write("frontend/src/changed.ts", "changed source")
        self.write("frontend/src/new.ts", "new untracked source")
        self.write("frontend/translation-private/private.json", "private")
        self.names = [
            "Dockerfile", stack.SCHEMA_SOURCE, "frontend/src/changed.ts",
            "frontend/src/new.ts", "frontend/src/removed.ts",
        ]

    def write(self, name, content):
        file = self.folder/name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content, "utf-8")

    def git(self, args, **kwargs):
        command = args[3]
        out = b"a"*40 if command == "rev-parse" else "\0".join(self.names).encode() + b"\0"
        return subprocess.CompletedProcess(args,0,out,b"")

    def test_snapshot_uses_working_files_and_ignores_private_files(self):
        with patch("stack.subprocess.run", side_effect=self.git) as git:
            first = stack.snapshot(self.folder, self.root/"first")
            self.write("frontend/src/changed.ts", "another edit")
            latest = stack.snapshot(self.folder, self.root/"latest")
            again = stack.snapshot(self.folder, self.root/"again")

        self.assertEqual(first.schema, "0.1.99")
        self.assertNotEqual(first.source_key, latest.source_key)
        self.assertEqual(latest, again)
        self.assertEqual((self.root/"latest/frontend/src/changed.ts").read_text(), "another edit")
        self.assertEqual((self.root/"latest/frontend/src/new.ts").read_text(), "new untracked source")
        self.assertFalse((self.root/"latest/frontend/src/removed.ts").exists())
        self.assertFalse((self.root/"latest/frontend/translation-private").exists())
        self.assertIn("--exclude-standard", git.call_args.args[0])

    def test_images_share_source_and_local_selection_survives_reopen(self):
        room = stack.Stack(self.root/"room", lambda _: None)
        contexts = []

        def inspect(args, **kwargs):
            if args[0] == "buildx":
                self.assertIn("io.arkhamhost.source="+room.build.source_key, args)
                if "--build-context" in args:
                    source = args[args.index("--build-context")+1].removeprefix("game-source=")
                    key = stack.frontend_identity(room.images["web"],room.build)
                else:
                    source = args[-1]
                    key = ""
                self.assertTrue((Path(source)/"frontend/src/new.ts").is_file())
                contexts.append(source)
                if key:
                    inspect.translation = key.encode()
            return Mock(stdout=getattr(inspect,"translation",b""))

        with patch.object(stack, "CHECKOUT", self.folder), patch("stack.subprocess.run", side_effect=self.git), \
             patch.object(room, "engine"), patch.object(room, "pull"), \
             patch.object(room, "present", return_value=False), patch.object(room, "verify"), \
             patch.object(room, "run", side_effect=lambda *args,**kwargs: inspect(args,**kwargs)):
            room.prepare(build=True)
            self.assertEqual(len(contexts),3)
            self.assertEqual(len(set(contexts)),1)
            self.assertFalse(Path(contexts[0]).exists())
        reopened = stack.Stack(room.root, lambda _: None)
        self.assertEqual(reopened.build, room.build)
        self.assertEqual(reopened.images, room.build.images())

    def test_start_reuses_selected_images_and_can_select_release(self):
        room = stack.Stack(self.root/"room", lambda _: None)
        build = stack.Build("a"*40,"0.1.99","b"*64)
        stack.atomic(room.worktree_build, json.dumps(asdict(build)))
        with patch.object(room, "engine"), patch.object(room, "pull"), \
             patch.object(room, "present", return_value=True), patch.object(room, "verify"), \
             patch.object(room, "build_frontend") as frontend, patch.object(stack, "snapshot") as snapshot:
            room.prepare()
            self.assertEqual(room.build, build)
            frontend.assert_called_once_with(None)
            room.prepare(release=True)
            self.assertEqual(room.build, stack.release_build())
            self.assertTrue(room.worktree_build.exists())
            snapshot.assert_not_called()

    def test_newer_database_blocks_migration_before_web_starts(self):
        room = stack.Stack(self.root/"room", lambda _: None)
        with patch.object(room, "migration_plan", return_value={"base"}), \
             patch.object(room, "applied_migrations", return_value={"base", "newer"}), \
             patch.object(room, "compose") as compose:
            with self.assertRaises(stack.Problem):
                room.start()
        compose.assert_called_once_with("up","-d","--pull","never","--wait","db",
                                        timeout=300,what="啟動資料庫")

    def test_known_retired_migration_preserves_older_windows_save(self):
        room = stack.Stack(self.root/"room", lambda _: None)
        applied = {"base", "arkham_third_edition_tables"}
        with patch.object(room, "migration_plan", return_value={"base"}), \
             patch.object(room, "applied_migrations", return_value=applied) as read_db, \
             patch.object(room, "compose", return_value=Mock(stdout=b"")) as compose, \
             patch.object(room, "ready", return_value=True), \
             patch("stack.rpc", return_value=b"<html>"), patch("stack.language_report", return_value={}):
            room.start()
        self.assertEqual(read_db.call_count, 2)
        self.assertEqual(compose.call_args.args, ("up","-d","--pull","never","web"))
        self.assertEqual(applied, {"base", "arkham_third_edition_tables"})


if __name__ == "__main__":
    unittest.main()
