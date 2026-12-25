# Developing Arkham Host

The [Vue panel](../../../frontend/src/host) uses a [separate Vite entry](../../../frontend/vite.host.config.js).
The Haskell manager serves the panel and its local `/state` and `/action`
endpoints on a private loopback port. Quick Tunnel sharing is disabled.
Keep the manager independent of the game server so the host can start and
stop the game from the panel.

Keep the database and keys on the host computer. Never commit settings,
logs or backups. Follow the [Traditional Chinese localization guide](../../../docs/localization/zh-tw.md)
for game translations.

## Build the host

Install the Node.js version in [package.json](../../../frontend/package.json),
npm and Haskell Stack. [stack.yaml](../stack.yaml) selects GHC 9.14.1.
The [launcher for your platform](../README.md) builds missing components
and reuses existing builds. It rebuilds when `Images.hs`, `Controller.hs`,
`Tunnel.hs` or `Verify.hs` in `src/` is newer than the manager binary.
Pass `--rebuild` after other host edits or when copying a checkout with
preserved timestamps. Pass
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

## Isolated host checks

Both launchers accept `--data-dir ABSOLUTE_PATH`. Use a newly created,
private local directory for each test and pass the same path when checking
a restart. The launcher stores its keys, backups, image settings and private
control URL there. It never deletes the directory on exit. Leave the user's
home and profile environment variables unchanged.

With `--no-browser`, read the private URL from `control.url.txt` in that
directory. Check that the panel project matches `config/room.json` before
starting the game. Run the three-player test, back up, restore, stop the
game, exit the panel and relaunch with the same directory. Check that the
restored database and backups persist. Stopping retains the Docker project
and its named volumes. Only remove resources whose ownership and identity
you recorded for this test. Launcher images and build caches are shared.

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

After a local build starts and passes the game checks, the launcher removes
obsolete worktree tags created by this room. It skips images referenced by
running or stopped containers, other rooms' builds and older images without
an ownership label. Release launches do not trigger cleanup. A cleanup
failure leaves the game running and the next local launch retries it.
For isolated tests, record new image IDs and the test project before
disposing of the test directory. Remove the test project's remaining new
tags only after checking their IDs, ownership and container references.

## Re-enabling Quick Tunnel

Keep `shareUnavailable` in `src/Tunnel.hs` set until
[cloudflared #1752](https://github.com/cloudflare/cloudflared/issues/1752)
is resolved and the fix has been verified with email protection enabled.
Check registration, sign-in, game writes after idle time and a fresh
WebSocket connection during an extended game. Keep the signed-out
redirect check. Then set `shareUnavailable` to `Nothing`, update the
pause tests and guides, and rebuild both launchers. The panel reads the
manager's availability rather than querying GitHub at runtime.

## Published releases

The [publication workflow](../../../.github/workflows/publish-image.yml)
starts the candidate pair with the Host Compose files before publishing.
On a fresh runner, it then launches the published pair through the Haskell
manager with a private test project and an in-memory database. The test
requires the published commit, matching schema, migration ledger, HTML,
health endpoint and Traditional Chinese coverage report. No release digest
needs to be edited into the launcher.

The [cleanup workflow](../../../.github/workflows/cleanup-images.yml) checks
the successful main push runs and both startup tests before retiring older
image pairs. See the [deployment guide](../../../docs/setup.md#image-retention)
before depending on an old image tag.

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
