# Developing Arkham Host

- This standalone Windows launcher uses the Traditional Chinese localization from 1.2. The original 1.2.1 distribution contained 32 files. Keep the database and keys on the host computer. Never commit settings, logs or backups.
- Make and test localization changes in the frontend. Follow the [Traditional Chinese localization guide](../../../docs/localization/zh-tw.md). Keep build-generated translations and external card data out of version control.

## Build from a checkout

Run `tools/ArkhamHost/Start.cmd` inside a Git checkout with Git on PATH.
Back up the game and stop the room before switching builds. Select the local
source build button. The launcher stages the current game sources, including
uncommitted edits and non-ignored new files in build directories. Review
`git status` first. Keep private files outside those directories. Docker
builds the API, migration tool and Traditional Chinese client from that
same snapshot. It can still download toolchains, packages and base images.

Start reuses the selected local build. Choose the local build button again
after editing files. The source fingerprint determines which images can be
reused. To switch back, stop the room and choose the release button. The
launcher refuses a database with unknown migrations. It preserves the
retired Third Edition migration record from older installations.

For a standalone release, publish the matching image pair first. Update
the revision, schema and both image references together in
[stack.py](../app/stack.py). The frontend uses that same fork revision
directly. No translation patch needs to be generated or applied.

## Offline tests

Use Python 3.11 or later and Node.js 22 or later. Run the offline tests from `tools/ArkhamHost/`.

```sh
python -I -B -m unittest discover -s tests
node --test tests/panel.test.cjs
```

Use the three-player self-test in the panel to check the real local services against a separate database. See the [release notes](../CHANGELOG.md) for previous results and [troubleshooting](troubleshooting.md#open-issue-with-remote-registration) for the remote registration investigation.
