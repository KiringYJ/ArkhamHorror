# Arkham Horror LCG

![Screenshot](./docs/img/screenshot.png)

The goal of this project is to implement a web version of Arkham Horror with as
many of the rules implemented as possible.

## Warning

This is very much a work in progress. Things may break at any time, but if they do,
please [file a bug](https://github.com/KiringYJ/ArkhamHorror/issues/new/choose).

## Features

* Multiplayer up to 4 players
* Multiplayer solitaire
* Tarot Readings
* Deck import from ArkhamDB and arkham.build

## Finished Content

### Player Cards

* All player cards before 2026

### Campaigns

* Night of the Zealot
  * Return to Night of the Zealot
* The Dunwich Legacy
  * Return to The Dunwich Legacy
* The Path To Carcosa
  * Return to The Path To Carcosa
* The Forgotten Age
  * Return to The Forgotten Age
* The Circle Undone
  * Return to The Circle Undone
* The Dream-Eaters
* The Innsmouth Conspiracy
* Edge of the Earth
* The Scarlet Keys
* The Feast of Hemlock Vale
* Brethren of Ash
* The Drowned City (Beta)

### Side Stories

* The Curse of the Rougarou
* Carnevale of Horrors
* The Labyrinths of Lunacy (Beta)
* Murder at the Excelsior Hotel
* Guardians of the Abyss (Beta)
* The Blob That Ate Everything
* War of the Outer Gods (Beta)
* Machinations Through Time (Beta)
* Fortune and Folly
* The Midwinter Gala
* Film Fatale

### Challenge Scenarios

* Read or Die
* All or Nothing
* Bad Blood
* By the Book
* Red Tide Rising
* Laid to Rest
* Relics of the Past
* Enthralling Encore

## Playing with friends

- **Direct VPS hosting** is available for remote games. Follow the
  [VPS deployment guide](docs/vps.md) to run the game behind HTTPS.
  Administrators share single-use registration links privately. Once
  registered, players use ordinary game accounts and lobby links.
- **Arkham Host with Quick Tunnel** is temporarily unavailable for
  remote invitations due to [cloudflared #1752](https://github.com/cloudflare/cloudflared/issues/1752).
  Local play, backups and the three-player self-test remain available.
  Keep the local installation private. Its registration is open by default.

## I just want to try this out on my computer

### Arkham Host for Windows and Linux

Run `.\Start-Host.ps1` in Windows PowerShell or `./start-host.sh` on Linux.
The default mode depends on where the script is installed.

- **Repository checkout** opens the [Docker host panel](backend/arkham-host/README.md)
  with Traditional Chinese controls, backups and local multiplayer tests.
- **Extracted Linux x86_64 package** starts the game directly without Docker.
  Windows requires an existing x64 Ubuntu installation on [WSL 2][wsl2].
  From a checkout, append `--offline DIR` to use the extracted directory
  containing `game/`. This mode uses a separate database. See the
  [offline guide](offline/README.md#using-the-distribution-package) for
  startup, backups and updates.

See [Traditional Chinese localization](docs/localization/zh-tw.md) to work
on the translations.

### Linux Users

The published images target `linux/amd64`. Install [Docker][docker].
Both images share a private GHCR package. Sign in with
`docker login ghcr.io` using an account with package read access before
running the installer. Without package access, build from a checkout using
the [manual setup](#manual-setup-alternative).

Run the installer with:

```
curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/install.sh | bash
```

This creates an `arkham-horror/` directory, downloads the required files, generates
a database password, and starts the app. Open http://localhost:3000 when it's done.

The script will ask if you want to download game images (~2.9 GB). If you skip
this step, the app loads images from the CDN automatically — no extra setup needed.

### Windows Users

For the Compose installation through WSL, follow these steps.

- Install Docker, specifically the version of Docker known as [Docker Desktop](https://docs.docker.com/desktop/).
- Install a "terminal only" version of Ubuntu that can be run inside of Windows, for which the easiest available method is to [install from the Microsoft Store](https://documentation.ubuntu.com/wsl/latest/howto/install-ubuntu-wsl2/#method-3-install-from-the-microsoft-store). You may choose any Linux distro other than Ubuntu if you know what you are doing.
- In Docker Desktop, go to `Settings > Resources > WSL Integration` and enable integration with Ubuntu Linux distro that you installed in the previous step. This allows us to access Docker from inside Ubuntu.
- Start the Ubuntu terminal and run:
  ```
  curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/install.sh | bash
  ```
- The app should start being served at http://localhost:3000, if nothing went wrong.
- Every time you want to start the app, you can use `docker compose up`
- If you get around to figuring out how to use Docker Desktop, you could also press buttons to start and stop the app instead of typing commands to run it.

#### Things that can go wrong

If the app doesnt start at all, or it starts but you cannot create a user account, or any other issue due to Murphy's Law, you have to check the logs of the Docker container to find the error messages. In Docker Desktop, you can access this by clicking on the `arkham-horror` "compose stack" found in the `Containers` list.

Possible problems:

| Problem | Solution |
| ------------- | ------------- |
| Error involving `docker-credential-desktop.exe` | Try restarting your computer |
| When clicking on the "REGISTER" button, the error `password authentication failed` is logged| Stop the app using `docker compose down` and then refetch the app using `docker compose pull`

### Manual setup (alternative)

For a fresh checkout, create the database password once. Keep the existing
password when upgrading. Use the same Docker login for both private images.

```sh
mkdir -p config frontend/public/img
chmod 700 config
(set -C && openssl rand -hex 32 > config/postgres_password.txt && chmod 644 config/postgres_password.txt)
```

With package access, start the published release.

```sh
docker compose pull db web migrate && docker compose up -d --no-build
```

Use `./upgrade.sh` for updates. It checks the image pair before migration.
To build locally, run `docker compose pull db`, then `docker compose build web migrate`
and `docker compose up -d --pull never`.

The app automatically detects whether local images are present:
- **No local images** (default after install) → images load from the CDN automatically
- **Local images present** (after running the fetch service) → images served locally

The production image also auto-advertises the built native-client locale catalog
when none of the `ARKHAM_LOCALE_CATALOG_*` environment variables are set. To opt
out and let the backend omit `i18n.locale-catalog.v1`, set any one of those
variables to an empty value, for example `ARKHAM_LOCALE_CATALOG_MANIFEST_URL=`.

The [publish workflow](.github/workflows/publish-image.yml) smoke-tests
both images before publishing them in `ghcr.io/kiringyj/arkham-horror`.
The web image uses `sha-<full commit>` and the database tool uses
`migrate-sha-<full commit>`. Compose defaults to `main` for the web image
and `migrate-main` for the database tool. A push to `main` updates both
tags only if the branch head still has the same build inputs, ignoring
launcher and Markdown changes. Manual builds publish SHA tags only.
The migration image includes the baseline SQL and migration plan.
During a build the branch may contain newer control files than the published
images. To install an exact release, set both `ARKHAM_SOURCE_REF` and
`ARKHAM_IMAGE_TAG` on every invocation using the same full commit SHA.

For Kubernetes, set `domain` to a hostname you control. Terraform defaults to
the same branch tag. Custom Make deployments publish separate `deploy-…` tags.
After a successful rollout, save the printed `app_image` value in your
[Terraform variables](terraform/README.md#app-image) before the next plan or
apply. Provide your own
`V2_ASSET_BUCKET` or set `ARKHAM_SKIP_ASSET_SYNC=1` to skip asset uploads.
Set `ARKHAM_BUNDLE_HOST` on the web container to your own HTTPS CDN hostname
if old browser tabs need bundles from earlier releases. Missing bundles
otherwise return 404. Artwork uploads with `make sync-images` require distinct
`V2_ASSET_BUCKET` (public) and `V2_ORIGINALS_BUCKET` (private) destinations.

Sign-in cookies are scoped to the current hostname by default. To share sign-in
across subdomains, build the Docker image with
`--build-arg SHARED_LOGIN_DOMAIN=example.com` or pass that flag in
`V2_BUILD_ARGS` for a Make deployment. Direct frontend builds use
`VITE_SHARED_LOGIN_DOMAIN`. This public setting is compiled into the frontend.
Enable it only for a parent domain whose subdomains are all trusted.
When upgrading a shared-login deployment, pass the previous
`AUTH_COOKIE_DOMAIN` value as `SHARED_LOGIN_DOMAIN` (or replace
`VITE_AUTH_COOKIE_DOMAIN` with `VITE_SHARED_LOGIN_DOMAIN` for direct builds).
Leaving it unset makes new cookies host-only. Signing out also expires
older shared login cookies visible on the current host.

### Image retention

Arkham Host and Compose use the same `main` and `migrate-main` pair.
The [cleanup workflow](.github/workflows/cleanup-images.yml) retires older
pairs from successful main pushes only after CI and both Host startup
checks pass for the new pair. It verifies the current tags and digests
before deletion. Manual builds, custom tags and versions with uncertain
ownership are retained.

SHA tags identify a build but do not guarantee permanent availability.
If you need a particular build for rollback or a pinned deployment, keep a
private copy of **both** images before updating. Cleanup leaves local Docker
images, game data and backups alone.

### Local artwork

To fetch images locally, use the `fetch-images` Docker service.
Once fetched, restart with `docker compose restart web` and the app will switch to local images.

```
# English only (~1.3 GB) — portraits, tokens, icons, card images
docker compose --profile fetch-images run --rm fetch-images en

# English + a specific language (recommended for non-English play)
docker compose --profile fetch-images run --rm fetch-images en+fr   # French
docker compose --profile fetch-images run --rm fetch-images en+es   # Spanish
docker compose --profile fetch-images run --rm fetch-images en+ita  # Italian
docker compose --profile fetch-images run --rm fetch-images en+ko   # Korean
docker compose --profile fetch-images run --rm fetch-images en+zh   # Chinese

# A single language's card translations only (English assets still load from CDN)
docker compose --profile fetch-images run --rm fetch-images fr

# Everything (~2.9 GB)
docker compose --profile fetch-images run --rm fetch-images all
```

Images are stored in `frontend/public/img/` and mounted into the container.
After fetching, run `docker compose restart web` to pick them up.

To switch back to CDN at any time, add this to the `web` service environment in `docker-compose.yml`:

```yaml
    environment:
      - ASSET_HOST=https://assets.arkhamhorror.app
```

### Updating a Docker installation

Use the upgrade script. It auto-detects your install type (Docker or git
checkout), refreshes control files, pulls the latest images, applies database
migrations, recreates the containers, and re-syncs local images if you have
them.

Run it from anywhere:

```
curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/upgrade.sh | bash
```

For a standalone installation with an outdated updater, run the command
above from the installation directory to replace its saved script. Clear
any obsolete source or image overrides in your shell and `.env` first.
For a Git checkout, switch to `main` before upgrading.

For routine upgrades from the installation directory or checkout, run:

```
./upgrade.sh
```

Options (environment variables):

| Variable | Purpose |
| --- | --- |
| `ARKHAM_INSTALL_DIR` | Install directory to upgrade (default: `arkham-horror`). Set this if you installed somewhere else. |
| `ARKHAM_SOURCE_REF` | Git ref for standalone control files. Defaults to `main`. Use a full commit SHA to pin it. |
| `ARKHAM_IMAGE_TAG` | Shared tag for web and migration images. Defaults to `main`. Use `sha-<full commit>` with the same source revision. |
| `ARKHAM_IMAGE_TARGET` | Force an image-sync target (e.g. `en`, `en+fr`, `all`) instead of auto-detecting from what's already on disk. |

```
# Upgrade an install in a custom directory
curl -fsSL https://raw.githubusercontent.com/KiringYJ/ArkhamHorror/main/upgrade.sh | ARKHAM_INSTALL_DIR=~/games/arkham bash

# Force re-syncing English + French images
ARKHAM_IMAGE_TARGET=en+fr ./upgrade.sh
```

## Local dev

### Dependencies

* Stack for GHC
* Node
* Postgresql
* Sqitch (optional: for migrations)

### Local Setup

#### Running via Docker

The image is setup to use an external database passed via the `DATABASE_URL` environment variable. Follow the steps below to setup the database and then run the following commands

```
docker build -t arkham .
docker run -t -i -e PORT=3000 -e DATABASE_URL="postgres://docker:docker@host.docker.internal:5432/arkham-horror-backend" -p 3000:3000 arkham
```

#### Backend

Run `stack setup` in the `backend` directory, then run `stack build --fast` (note: this will still take a long time)

#### Frontend

Run `npm install` in the `frontend` directory

#### Images

Image assets (~2.9 GB) are **not stored in the git repository**. They are hosted
on CloudFront and the app loads them from the CDN by default in both development
and production — no extra setup needed.

If you need local copies (e.g. for offline development), use the fetch script
(requires `aws` CLI and `curl`):

```
make fetch-images     # Everything (~2.9 GB)
make fetch-cards      # English card images only (~755 MB)

# Or use the script directly:
./scripts/fetch-assets.sh en        # All English/static images (~1.3 GB)
./scripts/fetch-assets.sh en+fr     # English + French (recommended for French play)
./scripts/fetch-assets.sh en+es     # English + Spanish
./scripts/fetch-assets.sh en+ita    # English + Italian
./scripts/fetch-assets.sh en+ko     # English + Korean
./scripts/fetch-assets.sh en+zh     # English + Chinese
./scripts/fetch-assets.sh fr        # French card translations only
```

If you only have Docker (no local AWS CLI), use the Docker-based targets instead:

```
make fetch-images-docker    # Everything via Docker (~2.9 GB)
make fetch-cards-docker     # English card images only via Docker

# Or run directly with the same targets as above:
docker compose --profile fetch-images run --rm fetch-images en
docker compose --profile fetch-images run --rm fetch-images en+fr
docker compose --profile fetch-images run --rm fetch-images fr
```

To use local images instead of CDN in local dev, create `frontend/.env.development.local`:
```
VITE_ASSET_HOST=
```

To revert to CDN, remove the file or set `VITE_ASSET_HOST=https://assets.arkhamhorror.app`.

If you add new images, sync them to S3 and regenerate the manifest:
```
make sync-and-manifest
```

To install a git hook that warns if you forget to update the manifest:
```
make install-hooks
```

#### Database
Create the local database:

```
createdb arkham-horror-backend
cd migrations
sqitch deploy db:pg:arkham-horror-backend
```

If you do not have sqitch you can `cat migrations/deploy/*` to see the create
table statements and run them manually, you will want to specifically run the
`users` and `arkham_games` create table statements first.

### Running the server

* start the backend with `cd backend && make api.watch`
* start the frontend with `cd frontend && npm run dev`

Or start both at once with `./dev.up` (also `make dev.up`). It checks the
prerequisites, runs the API and Vite with their output labelled, waits until both
answer, and stops both on Ctrl-C. It always runs the frontend with an empty
`VITE_ASSET_HOST`, so images come from `frontend/public` rather than the CDN, and
passes `DEBUG` through to the API when it is set — `DEBUG=1 ./dev.up` turns on
the API's info logging (see `Arkham.Debug`). `API_TARGET=api.watch.entr ./dev.up`
picks a different backend watch target.

## Homebrew content

Want to build your own campaign, scenario, or custom content? See
[Writing homebrew content](./docs/homebrew.md) — a hands-on guide to adding
cards, campaigns, traits, actions, tokens, and more without touching the base
game.

## Community credits

Thanks to [Matlin99 (mac)](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07) for
[skill-test timing reports](docs/matlin99.md), investigator replacement and
card display findings, Chinese translation comparisons and Windows hosting fixes.

## Copyright Disclaimer

The information presented in this app about [Arkham Horror: The Card Game™][arkham], both textual and graphical, is © Fantasy Flight Games 2024. This app is a fan project and is not produced, endorsed, or supported by, or affiliated with Fantasy Flight Games.

All artwork and illustrations are the intellectual property of their respective creators. All Arkham Horror: The Card Game™ images and graphics are copyrighted by Fantasy Flight Games.

[arkham]: https://www.fantasyflightgames.com/en/products/arkham-horror-the-card-game/
[docker]: https://www.docker.com/
[wsl2]: https://learn.microsoft.com/en-us/windows/wsl/install
