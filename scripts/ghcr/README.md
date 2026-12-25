# GHCR image retention

The cleanup workflow runs after main push workflows finish. It requires a
successful publication, both Arkham Host startup tests, Haskell CI, Contract
CI, Locale catalog, and Hadolint for the same commit. The registry must resolve
both moving tags to their matching commit tags.

Cleanup retires earlier game and migration pairs with only their commit tags.
Each pair must have been created during a successful main push publication,
and the commit must be in the current main history. This preserves custom
tags, untagged versions, builds with insufficient publication evidence, and
images referenced by other manifests. A manual request for an old commit
image may require republishing that commit after cleanup.

To preview cleanup, authenticate `gh` and Docker for read access to the
private package and run this command with the full published main SHA.

```sh
python3 -B scripts/ghcr/cleanup_images.py <main-sha>
```

Only the workflow passes `--apply` during routine operation. If deletion
stops after the web version, a later run can retire the migration version
only if GitHub still lists a unique deleted web counterpart from the same
verified push. Otherwise it preserves the remaining version for inspection.
