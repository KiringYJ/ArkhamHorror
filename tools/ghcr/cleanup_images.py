"""Retire superseded image pairs published successfully from main."""

import argparse
from dataclasses import dataclass
from datetime import datetime
import json
import re
import subprocess
import sys
import time
from urllib.parse import urlencode


REPOSITORY = "KiringYJ/ArkhamHorror"
PACKAGE = "users/KiringYJ/packages/container/arkham-horror"
IMAGE_REPOSITORY = "ghcr.io/kiringyj/arkham-horror"
PUBLICATION = "publish-image.yml"
WORKFLOWS = (
    PUBLICATION, "haskell.yml", "contracts.yml", "locale-catalog.yml", "hadolint.yml"
)
SHA = re.compile(r"[0-9a-f]{40}\Z")
DIGEST = re.compile(r"sha256:[0-9a-f]{64}\Z")
PAIR_TAG = re.compile(r"(migrate-)?sha-([0-9a-f]{40})\Z")
IMAGE_MANIFESTS = {
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
}
IMAGE_INDEXES = {
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
}


class Deferred(Exception):
    """Required publication or CI evidence is missing or stale."""


def command(*args):
    return subprocess.run(args, check=True, text=True, stdout=subprocess.PIPE,
                          timeout=45).stdout


def timestamp(value):
    when = datetime.fromisoformat(value)
    if when.utcoffset() is None:
        raise ValueError("Timestamp is missing a time zone")
    return when


@dataclass(frozen=True)
class Version:
    id: int
    digest: str
    tags: frozenset[str]
    created_at: datetime
    updated_at: datetime

    @classmethod
    def read(cls, raw):
        tags = raw["metadata"]["container"]["tags"]
        if (type(raw["id"]) is not int or raw["id"] <= 0
                or not DIGEST.fullmatch(raw["name"])
                or not isinstance(tags, list)
                or len(tags) != len(set(tags))
                or any(not isinstance(tag, str) or not tag for tag in tags)):
            raise ValueError("Invalid package version metadata")
        return cls(raw["id"], raw["name"], frozenset(tags),
                   timestamp(raw["created_at"]), timestamp(raw["updated_at"]))


def collect_items(pages, key):
    items = [item for page in pages for item in page[key]]
    if not pages or any(page["total_count"] != len(items) for page in pages):
        raise Deferred(f"Incomplete GitHub {key} history")
    return items


class GitHub:
    def get(self, endpoint):
        return json.loads(command("gh", "api", endpoint))

    def pages(self, endpoint):
        return json.loads(command("gh", "api", "--paginate", "--slurp", endpoint))

    def main(self):
        return self.get(f"repos/{REPOSITORY}/git/ref/heads/main")["object"]["sha"]

    def private_package(self):
        metadata = self.get(PACKAGE)
        return (metadata["visibility"] == "private"
                and metadata["package_type"] == "container"
                and metadata["owner"]["login"] == "KiringYJ"
                and metadata["name"] == "arkham-horror"
                and metadata["repository"]["full_name"] == REPOSITORY)

    def versions(self):
        pages = self.pages(f"{PACKAGE}/versions?state=active&per_page=100")
        items = [Version.read(raw) for page in pages for raw in page]
        versions = {item.id: item for item in items}
        if len(versions) != len(items) or len({item.digest for item in items}) != len(versions):
            raise ValueError("Package version identities are inconsistent")
        return versions

    def version(self, version_id):
        return Version.read(self.get(f"{PACKAGE}/versions/{version_id}"))

    def deleted_versions(self):
        pages = self.pages(f"{PACKAGE}/versions?state=deleted&per_page=100")
        return [Version.read(raw) for page in pages for raw in page]

    def runs(self, workflow, sha):
        query = urlencode(dict(branch="main", event="push", head_sha=sha, per_page=100))
        pages = self.pages(f"repos/{REPOSITORY}/actions/workflows/{workflow}/runs?{query}")
        runs = collect_items(pages, "workflow_runs")
        for run in runs:
            if (run["path"] != f".github/workflows/{workflow}"
                    or run["head_sha"] != sha or run["event"] != "push"
                    or run["head_branch"] != "main"
                    or run["head_repository"]["full_name"] != REPOSITORY):
                raise ValueError(f"Unexpected workflow run identity for {workflow}")
        return runs

    def jobs(self, run):
        endpoint = f"repos/{REPOSITORY}/actions/runs/{run['id']}/attempts/{run['run_attempt']}/jobs"
        return collect_items(self.pages(f"{endpoint}?per_page=100"), "jobs")

    def is_ancestor(self, older, newer):
        comparison = self.get(f"repos/{REPOSITORY}/compare/{older}...{newer}?per_page=1")
        return (comparison["status"] == "ahead"
                and comparison["base_commit"]["sha"] == older
                and comparison["merge_base_commit"]["sha"] == older)

    def manifest(self, digest):
        raw = command("docker", "buildx", "imagetools", "inspect", "--raw",
                      f"{IMAGE_REPOSITORY}@{digest}")
        return json.loads(raw)

    def tag_digest(self, tag):
        raw = command("docker", "buildx", "imagetools", "inspect", "--format",
                      "{{json .Manifest}}", f"{IMAGE_REPOSITORY}:{tag}")
        return json.loads(raw)["digest"]

    def delete(self, version_id):
        response = command("gh", "api", "--method", "DELETE", "--include",
                           f"{PACKAGE}/versions/{version_id}")
        if not re.match(r"HTTP/\S+ 204\b", response):
            raise RuntimeError(f"Unconfirmed deletion for version {version_id}")


def successful(runs):
    return bool(runs) and all(run["status"] == "completed" and run["conclusion"] == "success"
                              for run in runs)


def successful_step(jobs, name):
    matches = [step for job in jobs if job["conclusion"] == "success"
               for step in job["steps"] if step["name"] == name]
    if len(matches) == 1 and matches[0]["conclusion"] == "success":
        return matches[0]
    return None


def push_window(api, run, *, require_host):
    jobs = api.jobs(run)
    publish = [job for job in jobs
               if job["name"] == "Build, smoke test and publish private images"]
    smoke = successful_step(publish, "Smoke test images")
    push = successful_step(publish, "Push images")
    if not smoke or not push:
        return None
    start, end = timestamp(push["started_at"]), timestamp(push["completed_at"])
    if start > end or timestamp(smoke["completed_at"]) > start:
        return None
    if require_host:
        pre_publish = successful_step(publish, "Verify Arkham Host startup")
        post_publish = successful_step(jobs, "Launch published main with Arkham Host")
        if (not pre_publish or not post_publish
                or timestamp(pre_publish["completed_at"]) > start
                or timestamp(post_publish["started_at"]) < end):
            return None
    return start, end


def require_green(api, sha):
    if api.main() != sha:
        raise Deferred("The release is no longer the head of main")
    if not api.private_package():
        raise Deferred("Package ownership or visibility changed")
    for workflow in WORKFLOWS:
        runs = api.runs(workflow, sha)
        if not successful(runs):
            raise Deferred(f"{workflow} has no matching all-green push runs yet")
        if workflow == PUBLICATION and not all(push_window(api, run, require_host=True)
                                               for run in runs):
            raise Deferred("Publication lacks successful smoke, Host or push steps")


def current_pair(api, versions, sha):
    tags = {}
    for version in versions.values():
        for tag in version.tags:
            if tag in tags:
                raise Deferred(f"Package metadata lists {tag} on multiple versions")
            tags[tag] = version
    web, migrate = tags.get("main"), tags.get("migrate-main")
    if (not web or not migrate or web.id == migrate.id
            or tags.get(f"sha-{sha}") != web or tags.get(f"migrate-sha-{sha}") != migrate):
        raise Deferred("The main tags do not identify the exact release pair")
    for tag, version in [("main", web), ("migrate-main", migrate),
                         (f"sha-{sha}", web), (f"migrate-sha-{sha}", migrate)]:
        if api.tag_digest(tag) != version.digest:
            raise Deferred(f"The registry and package metadata disagree for {tag}")
    return web, migrate


def referenced_digests(api, versions):
    """Include indexes and attestations, even if the referencing version is untagged."""
    references = set()
    pending = {version.digest for version in versions.values()}
    seen = set()
    while pending:
        digest = pending.pop()
        seen.add(digest)
        manifest = api.manifest(digest)
        media = manifest["mediaType"]
        children = set()
        if media in IMAGE_INDEXES:
            children = {child["digest"] for child in manifest["manifests"]}
            if not children:
                raise ValueError("Empty image index")
        elif media not in IMAGE_MANIFESTS:
            raise ValueError(f"Unknown manifest type {media}")
        references.update(children)
        if "subject" in manifest:
            references.add(manifest["subject"]["digest"])
        if any(not DIGEST.fullmatch(reference) for reference in references):
            raise ValueError("Invalid manifest reference")
        pending.update(children - seen)
    return references


def retirement_plan(api, sha, versions):
    current = set(current_pair(api, versions, sha))
    pairs = {}
    for version in versions.values():
        if version in current or len(version.tags) != 1:
            continue
        match = PAIR_TAG.fullmatch(next(iter(version.tags)))
        if match and match[2] != sha:
            pairs.setdefault(match[2], {})[bool(match[1])] = version
    eligible = []
    deleted = None
    for revision, pair in sorted(pairs.items()):
        # We always delete web first. Retry the tool only with proof of the
        # matching retired web version, never by guessing from a lone tag.
        if True not in pair or not api.is_ancestor(revision, sha):
            continue
        runs = api.runs(PUBLICATION, revision)
        if not successful(runs):
            continue
        game = pair.get(False)
        if game is None:
            tag = f"sha-{revision}"
            if any(tag in item.tags for item in versions.values()):
                continue
            if deleted is None:
                deleted = api.deleted_versions()
            matches = [item for item in deleted if item.tags == {tag}]
            if len(matches) != 1 or matches[0].id in versions:
                continue
            game = matches[0]
        # The package versions must have been created in a successful main push.
        # A matching immutable tag from a manual build does not establish that.
        for run in runs:
            window = push_window(api, run, require_host=False)
            if window and all(window[0] <= version.created_at <= window[1]
                              for version in (game, pair[True])):
                eligible.append((game, pair[True]) if False in pair else (pair[True],))
                break
    if not eligible:
        return []
    references = referenced_digests(api, versions)
    return [pair for pair in eligible if all(version.digest not in references for version in pair)]


def confirm_deletion(api, before, after, wait):
    # Published package metadata can lag a successful DELETE. Retry only an
    # exact view of the inventory from before that DELETE.
    for attempt in range(4):
        inventory = api.versions()
        if inventory == after:
            return
        if inventory != before:
            raise Deferred("Package inventory changed after deletion")
        if attempt < 3:
            wait(2 ** attempt)
    raise Deferred("GitHub did not confirm the new inventory after deletion")


def cleanup(api, sha, *, apply=False, report=print, wait=time.sleep):
    if not SHA.fullmatch(sha):
        raise ValueError("Expected a full main commit SHA")
    require_green(api, sha)
    snapshot = api.versions()
    plan = retirement_plan(api, sha, snapshot)
    if not plan:
        report("No superseded main image pairs meet the retention rules")
        return
    candidates = [version for pair in plan for version in pair]
    if not apply:
        for version in candidates:
            report(f"Would delete version {version.id} ({next(iter(version.tags))})")
        return
    deleted = []
    try:
        for version in candidates:
            require_green(api, sha)
            inventory = api.versions()
            if inventory != snapshot:
                raise Deferred("Package inventory changed since the deletion plan was made")
            current_pair(api, inventory, sha)
            if api.main() != sha or api.version(version.id) != version:
                raise Deferred("Release or package version changed before deletion")
            api.delete(version.id)
            deleted.append(version.id)
            del snapshot[version.id]
            report(f"Deleted version {version.id} ({next(iter(version.tags))})")
            confirm_deletion(api, inventory, snapshot, wait)
    except Exception as error:
        if deleted:
            raise RuntimeError(f"Cleanup interrupted after deleting versions {deleted}. {error}") from error
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sha", help="full SHA of the published main commit")
    parser.add_argument("--apply", action="store_true", help="delete eligible versions")
    args = parser.parse_args()
    try:
        cleanup(GitHub(), args.sha, apply=args.apply)
    except Deferred as error:
        print(f"Cleanup deferred: {error}")
    except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError, RuntimeError) as error:
        print(f"Cleanup stopped: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
