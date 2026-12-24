"""Exercise offline launch cleanup and recovery with a private PostgreSQL cluster."""

import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


class MigrationBackupTest(unittest.TestCase):
    def setUp(self):
        self.parent = Path(tempfile.gettempdir()).resolve()
        self.root = Path(tempfile.mkdtemp(prefix="arkham-migration-test-", dir=self.parent))
        self.identity = self.root.stat()
        self.addCleanup(self.remove_fixture)
        self.backup = self.root / "backup"
        self.backup.mkdir()
        for name, contents in (("latest.dump", "latest\n"), ("previous.dump", "previous\n")):
            (self.backup / name).write_text(contents)

    def check_owner(self):
        self.assertEqual(self.root.resolve(strict=True), self.root)
        self.assertEqual(self.root.parent, self.parent)
        self.assertTrue(os.path.samestat(self.identity, self.root.stat()))

    def remove_fixture(self):
        self.check_owner()
        self.assertFalse((self.root / "cluster/postmaster.pid").exists(), "PostgreSQL still running")
        for path in self.root.rglob("*"):
            self.assertFalse(path.is_symlink() or path.is_mount())
            self.assertEqual(path.resolve(strict=True), path)
        shutil.rmtree(self.root)

    def run_shell(self, *args, env=None):
        return subprocess.run(
            args, cwd=self.root, env=env, capture_output=True, text=True,
            timeout=15, check=False,
        )

    def test_failed_launches_do_not_rotate_backups(self):
        source = (ROOT / "offline/scripts/05-package.sh").read_text(encoding="utf-8")
        names = ("_cleanup_on_exit", "backup_database_dump", "do_stop", "archive_pending_migration_backup")
        functions = [
            re.search(rf"^{name}\(\) \{{\n.*?^\}}", source, re.M | re.S)[0]
            for name in names
        ]
        script = self.root / "stop-test.sh"
        script.write_text("\n".join(functions) + """
set -eu
PG_DATA="$PWD"
PG_DB=test
BACKUP_DIR="$PWD/backup"
PG_DUMP_FILE="$BACKUP_DIR/latest.dump"
PG_DUMP_PREV="$BACKUP_DIR/previous.dump"
PG_DUMP_TMP="$BACKUP_DIR/latest.dump.tmp"
PG_DUMP_PENDING="$BACKUP_DIR/pre-migration.pending.dump"
PG_DUMP_BEFORE="$BACKUP_DIR/pre-migration.dump"
PG_DUMP_LOG="$PWD/dump.log"
VERSION_FILE="$PWD/version"
VERSION_FILE_LOCAL="$PWD/version-local"
_STARTUP_SUCCEEDED=0
info(){ :; }
warn(){ :; }
release_start_lock(){ echo unlocked >> stopped.log; }
get_nginx_pid(){ return 1; }
get_api_pid(){ return 1; }
get_pg_pid(){ :; }
pg_ready(){ :; }
database_exists(){ :; }
ensure_dir(){ :; }
pg_ctl(){ echo stopped >> stopped.log; [[ "$1" == -D && "${FAIL_STOP:-}" != yes ]]; }
die(){ exit 1; }
pg_dump_cmd(){ printf 'current schema\n' > "$PG_DUMP_TMP"; }
dump_file_is_valid(){ :; }
grep(){ return 1; }  # Skip the WSL shutdown delay in this fixture.

if [[ "$1" == failed ]]; then
  _CLEANUP_ON_EXIT=1
  _cleanup_on_exit
elif [[ "$1" == preserve ]]; then
  _CLEANUP_ON_EXIT=1
  trap _cleanup_on_exit EXIT
  archive_pending_migration_backup
  _CLEANUP_ON_EXIT=0
else
  do_stop
fi
""")
        for fail_stop in ("", "yes"):
            result = self.run_shell("bash", str(script), "failed", env={**os.environ, "FAIL_STOP": fail_stop})
            self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.backup / "latest.dump").read_text(), "latest\n")
        self.assertEqual((self.backup / "previous.dump").read_text(), "previous\n")
        self.assertEqual((self.root / "stopped.log").read_text(), "stopped\nunlocked\nstopped\nunlocked\n")

        pending = self.backup / "pre-migration.pending.dump"
        pending.write_text("before upgrade\n")
        archive = self.backup / "pre-migration.dump"
        archive.mkdir()
        result = self.run_shell("bash", str(script), "preserve")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(pending.read_text(), "before upgrade\n")
        self.assertEqual((self.backup / "latest.dump").read_text(), "latest\n")
        self.assertEqual((self.backup / "previous.dump").read_text(), "previous\n")
        self.assertEqual((self.root / "stopped.log").read_text(), "stopped\nunlocked\n" * 3)
        archive.rmdir()
        result = self.run_shell("bash", str(script), "preserve")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.backup / "pre-migration.pending.dump").exists())
        self.assertEqual((self.backup / "pre-migration.dump").read_text(), "before upgrade\n")
        result = self.run_shell("bash", str(script), "normal")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.backup / "latest.dump").read_text(), "current schema\n")
        self.assertEqual((self.backup / "previous.dump").read_text(), "latest\n")
        self.assertFalse((self.backup / "pre-migration.dump").exists())

    def test_recover_original_database_after_repeated_failure(self):
        # A private socket and explicit environment keep this off any live server.
        pg_bin = os.environ.get("ARKHAM_TEST_PG_BIN")
        if not pg_bin:
            if not shutil.which("pg_config"):
                self.skipTest("Set ARKHAM_TEST_PG_BIN to test PostgreSQL recovery")
            pg_bin = subprocess.check_output(["pg_config", "--bindir"], text=True).strip()
            if not (Path(pg_bin) / "initdb").is_file():
                self.skipTest("PostgreSQL server binaries unavailable")
        root = self.root
        data = root / "cluster"
        backup = self.backup / "pre-migration.pending.dump"
        env = dict(PATH=f"{root}:{pg_bin}:/usr/bin:/bin", PGHOST=str(root),
                   PGUSER="tester", PGDATABASE="postgres", LC_ALL="C", HOME=str(root))

        def run(*cmd, fail=False):
            result = self.run_shell(*cmd, env=env)
            self.assertEqual(result.returncode != 0, fail, result.stdout + result.stderr)
            return result.stderr if fail else result.stdout.strip()

        def sql(statement, db="postgres"):
            return run("psql", "-XAtq", "-d", db, "-v", "ON_ERROR_STOP=1", "-c", statement)

        def stop():
            self.check_owner()
            if (data / "postmaster.pid").exists():
                run("pg_ctl", "-D", data, "-m", "fast", "-w", "stop")

        run("initdb", "-D", data, "-U", "tester", "--no-locale", "-E", "UTF8", "-A", "trust")
        self.addCleanup(stop)
        options = shlex.join(["-k", str(root), "-h", ""])
        run("pg_ctl", "-D", data, "-o", options, "-l", root / "server.log", "-w", "start")
        sql("CREATE TABLE game(state text); INSERT INTO game VALUES ('original');"
            "CREATE TABLE arkham_schema_migrations(name text PRIMARY KEY);")
        shutil.copyfile(ROOT / "migrate.sh", root / "migrate.sh")
        deploy = root / "migrations" / "deploy"
        deploy.mkdir(parents=True)
        (deploy.parent / "sqitch.plan").write_text("step_one\nstep_two\n")
        (deploy / "step_one.sql").write_text("UPDATE game SET state = 'partial';")
        (deploy / "step_two.sql").write_text("SELECT 1/0;")
        migrate = ["sh", "migrate.sh", "--backup-before-migration", backup]

        # No SQL changes are allowed if the backup cannot be saved or read.
        stub = root / "pg_dump"
        for command in ("exit 1", 'echo invalid > "$3"'):
            stub.write_text("#!/bin/sh\n" + command + "\n")
            stub.chmod(0o700)
            self.assertIn("unable to save or verify", run(*migrate, fail=True))
            self.assertEqual(sql("SELECT state FROM game"), "original")
            self.assertFalse(backup.exists())
        stub.unlink()
        backup.write_text("invalid")
        self.assertIn("unable to save or verify", run(*migrate, fail=True))
        self.assertEqual(backup.read_text(), "invalid")
        self.assertEqual(sql("SELECT state FROM game"), "original")
        backup.unlink()

        for attempt in range(2):
            self.assertIn("division by zero", run(*migrate, fail=True))
            self.assertEqual(sql("SELECT state FROM game"), "partial")
            self.assertEqual(sql("SELECT name FROM arkham_schema_migrations"), "step_one")
            if attempt == 0:
                original = backup.read_bytes()
                # A truncated archive can still have a readable table of contents.
                backup.write_bytes(original[:-16])
                self.assertIn("unable to save or verify", run(*migrate, fail=True))
                backup.write_bytes(original)
            self.assertEqual(backup.read_bytes(), original)

        sql("CREATE DATABASE recovery")
        run("pg_restore", "--exit-on-error", "-d", "recovery", backup)
        self.assertEqual(sql("SELECT state FROM game", "recovery"), "original")
        self.assertEqual(sql("SELECT count(*) FROM arkham_schema_migrations", "recovery"), "0")
        (deploy / "step_two.sql").write_text("UPDATE game SET state = 'ready';")
        run(*migrate)
        self.assertEqual(sql("SELECT state FROM game"), "ready")
        run("sh", "migrate.sh", "--backup-before-migration", root / "noop.dump")
        self.assertFalse((root / "noop.dump").exists())


if __name__ == "__main__":
    unittest.main()
