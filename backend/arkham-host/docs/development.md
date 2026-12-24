# Developing Arkham Host

The [Vue panel](../../../frontend/src/host) uses a [separate Vite entry](../../../frontend/vite.host.config.js).
The Haskell manager serves the panel and its local `/state` and `/action`
endpoints on a private loopback port. Cloudflare routes invited players
to the game port. Keep the manager independent of the game server so the
host can start and stop the game from the panel.

Keep the database and keys on the host computer. Never commit settings,
logs or backups. Follow the [Traditional Chinese localization guide](../../../docs/localization/zh-tw.md)
for game translations.

## Build the host

Install the Node.js version in [package.json](../../../frontend/package.json),
npm and Haskell Stack. [stack.yaml](../stack.yaml) selects GHC 9.14.1.
The [launcher for your platform](../README.md) builds missing components
and reuses existing builds. Pass `--rebuild` after editing the host. Pass
`--no-browser` to open the private URL yourself. To build both components
manually, start in the repository root.

```sh
cd frontend
npm ci
npm run build:host
cd ../backend/arkham-host
stack build --copy-bins --local-bin-path bin
cd ../..
```

Keep `frontend/dist-host/`, `backend/arkham-host/app/` and the native
`backend/arkham-host/bin/arkham-host` executable (`.exe` on Windows)
in place when using the scripts. The root `start.sh` runs inside the
game container. Use `start-host.sh` for the Linux host.

## Build from a checkout

Open the [host panel](../README.md) inside a Git checkout with Git on PATH.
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
[Images.hs](../src/Images.hs). The frontend uses that same fork revision
directly. No translation patch needs to be generated or applied.

## Offline tests

After installing the build dependencies, run these checks from the repository root.

```sh
cd frontend
npm run tc
npm test
cd ../backend/arkham-host
stack test
```

Use the three-player self-test in the panel to check the real local services against a separate database. See the [release notes](../CHANGELOG.md) for previous results and [troubleshooting](troubleshooting.md#open-issue-with-remote-registration) for the remote registration investigation.
