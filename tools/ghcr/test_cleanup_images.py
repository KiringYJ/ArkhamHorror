from dataclasses import replace
import unittest

from cleanup_images import (
    Deferred, GitHub, PUBLICATION, Version, WORKFLOWS, cleanup,
    collect_items, timestamp,
)


CURRENT = "a" * 40
OLDER = "b" * 40
MANUAL = "c" * 40
OTHER_BRANCH = "d" * 40
BEFORE = "2026-12-23T10:00:00Z"
AFTER = "2026-12-23T10:00:10Z"


def version(number, *tags):
    created = timestamp("2026-12-23T10:00:03Z")
    return Version(number, f"sha256:{number:064x}", frozenset(tags), created, created)


def step(name, start=BEFORE, end=BEFORE):
    return dict(name=name, conclusion="success", started_at=start, completed_at=end)


class Fixture:
    def __init__(self):
        self.head = CURRENT
        self.versions_by_id = {item.id: item for item in [
            version(1, "main", f"sha-{CURRENT}"),
            version(2, "migrate-main", f"migrate-sha-{CURRENT}"),
            version(3, f"sha-{OLDER}"),
            version(4, f"migrate-sha-{OLDER}"),
        ]}
        self.runs_by_sha = {
            (workflow, CURRENT): [dict(id=1, status="completed", conclusion="success")]
            for workflow in WORKFLOWS
        }
        self.runs_by_sha[PUBLICATION, OLDER] = [dict(id=2, status="completed", conclusion="success")]
        publication = dict(name="Build, smoke test and publish private images",
                           conclusion="success", steps=[
                               step("Smoke test images"), step("Verify Arkham Host startup"),
                               step("Push images", BEFORE, AFTER),
                           ])
        host = dict(name="Check published Host", conclusion="success", steps=[
            step("Launch published main with Arkham Host", AFTER, AFTER),
        ])
        self.jobs_by_run = {1: [publication, host], 2: [publication]}
        self.ancestors = {OLDER, MANUAL}
        self.manifests = {}
        self.registry_overrides = {}
        self.private = True
        self.deleted = []
        self.history = []
        self.messages = []

    def main(self):
        return self.head

    def private_package(self):
        return self.private

    def versions(self):
        return self.versions_by_id.copy()

    def version(self, version_id):
        return self.versions_by_id[version_id]

    def deleted_versions(self):
        return self.history

    def runs(self, workflow, sha):
        return self.runs_by_sha.get((workflow, sha), [])

    def jobs(self, run):
        return self.jobs_by_run[run["id"]]

    def is_ancestor(self, older, newer):
        return older in self.ancestors and newer == CURRENT

    def manifest(self, digest):
        return self.manifests.get(digest, dict(mediaType="application/vnd.oci.image.manifest.v1+json"))

    def tag_digest(self, tag):
        if tag in self.registry_overrides:
            return self.registry_overrides[tag]
        return next(item.digest for item in self.versions_by_id.values() if tag in item.tags)

    def delete(self, version_id):
        self.deleted.append(version_id)
        del self.versions_by_id[version_id]

    def run(self, *, apply=False):
        cleanup(self, CURRENT, apply=apply, report=self.messages.append)


class CleanupTests(unittest.TestCase):
    def test_dry_run_and_apply_only_a_complete_older_main_pair(self):
        api = Fixture()
        api.run()
        self.assertEqual(api.deleted, [])
        self.assertEqual(api.messages, [
            f"Would delete version 3 (sha-{OLDER})",
            f"Would delete version 4 (migrate-sha-{OLDER})",
        ])
        api.run(apply=True)
        self.assertEqual(api.deleted, [3, 4])
        self.assertEqual(set(api.versions_by_id), {1, 2})

    def test_pending_missing_or_failed_workflow_blocks_deletion(self):
        for status, conclusion in [("", ""), ("in_progress", ""), ("completed", "failure")]:
            with self.subTest(status=status, conclusion=conclusion):
                api = Fixture()
                other = dict(status=status, conclusion=conclusion)
                api.runs_by_sha["haskell.yml", CURRENT] = [other] if status else []
                with self.assertRaises(Deferred):
                    api.run(apply=True)
                self.assertEqual(api.deleted, [])

    def test_both_host_checks_and_image_smoke_are_required(self):
        for job_index, step_index in [(0, 0), (0, 1), (0, 2), (1, 0)]:
            with self.subTest(job_index=job_index, step_index=step_index):
                api = Fixture()
                api.jobs_by_run[1][job_index]["steps"][step_index] = step("Skipped evidence")
                with self.assertRaises(Deferred):
                    api.run(apply=True)
                self.assertEqual(api.deleted, [])

    def test_protect_custom_tags_and_versions_without_main_provenance(self):
        api = Fixture()
        api.versions_by_id.update({
            3: version(3, f"sha-{OLDER}", "custom-tag"),
            5: version(5, f"sha-{MANUAL}"),
            6: version(6, f"migrate-sha-{MANUAL}"),
            7: version(7, f"sha-{OTHER_BRANCH}"),
            8: version(8, f"migrate-sha-{OTHER_BRANCH}"),
            9: version(9),
        })
        api.runs_by_sha[PUBLICATION, OTHER_BRANCH] = api.runs_by_sha[PUBLICATION, OLDER]
        api.run(apply=True)
        self.assertEqual(api.deleted, [])

    def test_protect_tags_that_predate_their_successful_main_publication(self):
        api = Fixture()
        api.versions_by_id[3] = replace(api.version(3), created_at=timestamp("2026-12-22T10:00:00Z"))
        api.run(apply=True)
        self.assertEqual(api.deleted, [])

    def test_protect_pair_referenced_by_an_index_or_subject(self):
        for kind in ("index", "subject"):
            with self.subTest(kind=kind):
                api = Fixture()
                api.versions_by_id[5] = version(5)
                old_reference = dict(digest=api.version(3).digest)
                if kind == "index":
                    parent = dict(mediaType="application/vnd.oci.image.index.v1+json",
                                  manifests=[old_reference])
                else:
                    parent = dict(mediaType="application/vnd.oci.image.manifest.v1+json",
                                  subject=old_reference)
                api.manifests[api.version(5).digest] = parent
                api.run(apply=True)
                self.assertEqual(api.deleted, [])

    def test_registry_skew_or_incomplete_main_pair_blocks_deletion(self):
        for mutate in [
            lambda api: api.versions_by_id.pop(2),
            lambda api: api.registry_overrides.update(main=api.version(3).digest),
            lambda api: api.versions_by_id.update({2: version(2, "migrate-main", f"migrate-sha-{OLDER}")}),
        ]:
            api = Fixture()
            mutate(api)
            with self.assertRaises(Deferred):
                api.run(apply=True)
            self.assertEqual(api.deleted, [])

    def test_recheck_branch_and_tags_after_building_plan(self):
        class ConcurrentUpdate(Fixture):
            def manifest(self, digest):
                self.head = OTHER_BRANCH
                return super().manifest(digest)

        class ConcurrentRetag(Fixture):
            def manifest(self, digest):
                self.versions_by_id[3] = version(3, f"sha-{OLDER}", "rollback")
                return super().manifest(digest)

        for fixture in (ConcurrentUpdate, ConcurrentRetag):
            with self.subTest(fixture=fixture):
                api = fixture()
                with self.assertRaises(Deferred):
                    api.run(apply=True)
                self.assertEqual(api.deleted, [])

    def test_version_rechecked_immediately_before_delete(self):
        class ConcurrentRetag(Fixture):
            def version(self, version_id):
                return version(version_id, "rollback")

        api = ConcurrentRetag()
        with self.assertRaises(Deferred):
            api.run(apply=True)
        self.assertEqual(api.deleted, [])

    def test_main_advances_between_pair_deletions(self):
        class AdvancingMain(Fixture):
            def delete(self, version_id):
                super().delete(version_id)
                self.head = OTHER_BRANCH

        api = AdvancingMain()
        with self.assertRaisesRegex(RuntimeError, r"interrupted after deleting versions \[3\]"):
            api.run(apply=True)
        self.assertEqual(api.deleted, [3])
        self.assertEqual(set(api.versions_by_id), {1, 2, 4})

    def test_lagging_inventory_retries_only_exact_previous_snapshot(self):
        class LaggingInventory(Fixture):
            stale = None

            def delete(self, version_id):
                self.stale = self.versions()
                super().delete(version_id)

            def versions(self):
                if self.stale is not None:
                    snapshot, self.stale = self.stale, None
                    return snapshot
                return super().versions()

        api = LaggingInventory()
        delays = []
        cleanup(api, CURRENT, apply=True, report=api.messages.append, wait=delays.append)
        self.assertEqual(api.deleted, [3, 4])
        self.assertEqual(delays, [1, 1])

    def test_interrupted_deletion_requires_exact_retired_companion_before_retry(self):
        class ConcurrentChange(Fixture):
            def delete(self, version_id):
                super().delete(version_id)
                self.versions_by_id[5] = version(5, "manual")

        api = ConcurrentChange()
        with self.assertRaisesRegex(RuntimeError, r"interrupted after deleting versions \[3\]"):
            cleanup(api, CURRENT, apply=True, report=api.messages.append,
                    wait=lambda _: self.fail("An unrelated change is not retryable"))
        self.assertEqual(api.deleted, [3])
        api.run(apply=True)
        self.assertEqual(api.deleted, [3])
        self.assertIn(4, api.versions_by_id)
        game = version(3, f"sha-{OLDER}")
        for history in ([replace(game, tags=game.tags | {"custom"})],
                        [replace(game, created_at=timestamp("2025-01-01T00:00:00Z"))],
                        [game, replace(game, id=6)]):
            api.history = history
            api.run(apply=True)
            self.assertEqual(api.deleted, [3])
        api.history = [game]
        api.run(apply=True)
        self.assertEqual(api.deleted, [3, 4])

    def test_partial_api_result_and_mislabeled_run_are_rejected(self):
        with self.assertRaises(Deferred):
            collect_items([dict(total_count=2, jobs=[1])], "jobs")
        api = GitHub()
        for override in [dict(event="workflow_dispatch"), dict(head_branch="fork"),
                         dict(head_repository={"full_name": "other/repo"})]:
            run = dict(path=f".github/workflows/{PUBLICATION}", head_sha=CURRENT,
                       event="push", head_branch="main",
                       head_repository={"full_name": "KiringYJ/ArkhamHorror"})
            run.update(override)
            api.pages = lambda _: [dict(total_count=1, workflow_runs=[run])]
            with self.assertRaises(ValueError):
                api.runs(PUBLICATION, CURRENT)


if __name__ == "__main__":
    unittest.main()
