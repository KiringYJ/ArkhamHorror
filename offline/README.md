# Arkham Horror LCG: Offline Build System

## Background

[Arkham Horror LCG](https://github.com/halogenandtoast/ArkhamHorror) is a web-based implementation of the Arkham Horror LCG card game.

The offline build bundles the API, frontend, PostgreSQL and nginx for local
play without Docker. Windows runs the Linux package through WSL 2. Missing
artwork may still need a network connection. See the [artwork FAQ](#faq)
before playing without internet access.

The original project source must not be modified permanently. Frontend source patches are allowed only temporarily during the build and must be restored before the build finishes.

## Original Project Architecture (Docker-based)

```text
                    ┌──────────────────────────────────┐
                    │      Nginx (:3000)               │
                    │  ├─ /            → Static files  │
                    │  ├─ /api/*       → Backend :3002 │
                    │  └─ /health      → Backend :3002 │
                    └──────────┬───────────────────────┘
                               │ proxy_pass
                    ┌──────────▼────────────────────┐
                    │   arkham-api (:3002)          │
                    │   (Yesod/Warp Haskell backend)│
                    │   └─ DATABASE_URL → PG        │
                    └──────────┬────────────────────┘
                               │
                    ┌──────────▼──────────────────┐
                    │   PostgreSQL (:5433)        │
                    │   Initialized via setup.sql │
                    │   + pending migrations     │
                    └─────────────────────────────┘
```

Key files:

- `start.sh` → `PORT=3002 arkham-api & nginx ...`
- `web-entrypoint.sh` → sets `ASSET_HOST` + `DATABASE_URL`
- `prod.nginxconf` → Nginx config (`root /opt/arkham/src/frontend/dist`)
- `setup.sql` supplies the PostgreSQL baseline, including `uuid-ossp`. The bundled migration plan supplies later changes.
- `Dockerfile` → multi-stage build: frontend (Vite) + backend (Stack/GHC 9.14.1)

## Offline Distribution Architecture

The Linux x86_64 archive contains these files at its root.

```text
├── Start-Host.ps1              # Windows PowerShell launcher for WSL 2
├── start-host.sh               # Linux launcher
├── backup/                     # Logical database dumps
├── cards/                      # User-supplied card images
├── cards_en/                   # English fallback images
└── game/
    ├── bin/                    # arkham-api and nginx
    ├── lib/                    # Runtime libraries
    ├── frontend/dist/          # Frontend static files
    ├── pgsql/                  # PostgreSQL binaries, libraries and shared files
    ├── config/                 # nginx and API configuration
    ├── data/                   # setup.sql, migrate.sh, migrations and runtime logs
    ├── start.sh                # Service startup, status and shutdown
    └── update.sh               # Package updater
```

`game/start.sh` starts PostgreSQL, runs migrations, starts the API, then
starts nginx. The default web address is <http://localhost:3000>.

## Tech Stack and Versions

The offline build uses the versions below.

| Component | Technology | Version | Source |
| --- | --- | --- | --- |
| Backend | Haskell (GHC) | 9.14.1 | `downloads.haskell.org` bindist |
| Build Tool | Stack | 3.7.1 | GitHub Releases prebuilt binary |
| Frontend | Node.js + Vite | Exact `engines.node` from `frontend/package.json` | `nodejs.org` prebuilt binary |
| Database | PostgreSQL | 14.15 | `ftp.postgresql.org` source build |
| Proxy | Nginx | 1.26.2 | `nginx.org` source build (minimal) |

GHC / Stack / Node.js use official prebuilt binaries. PostgreSQL and Nginx are built from source to avoid hard-coded paths inside prebuilt packages.

## Directory Layout

```text
offline/
├── build_all.sh
├── README.md
├── scripts/
│   ├── utils.sh
│   ├── 01-check-project-deps.sh
│   ├── 02-verify-deps.sh
│   ├── 03-build-frontend.sh
│   ├── 04-build-backend.sh
│   └── 05-package.sh
├── _tmp/                        # Download cache (gitignored)
├── _deps/                       # Toolchains and intermediate artifacts (gitignored)
│   ├── ghcup/
│   ├── node/
│   ├── postgres/
│   ├── nginx/
│   ├── npm-cache/
│   ├── frontend/
│   ├── stack-work/
│   └── arkham-api
└── _dist/                       # Distribution packages (gitignored)
    └── ArkhamHorror-{platform}/
```

## Usage

### Local Build

```bash
cd offline
chmod +x build_all.sh scripts/*.sh
./build_all.sh
./build_all.sh --skip-deps
./build_all.sh --clean
./build_all.sh --verbose
```

### Using the Distribution Package

Extract the archive into a new, writable directory. The release archive
contains `game/` directly. The examples below use that directory as the
**package root**. A local build produces the same layout under
`offline/_dist/ArkhamHorror-{platform}/`.

#### Linux and Windows

Use the Linux x86_64 package for both systems. Run the command for your
system from the package root. In a repository checkout the same scripts
open the [Docker control panel](../backend/arkham-host/README.md) by default,
so pass `--offline DIR` there. Supply the directory containing `game/`.

| Where | Windows PowerShell | Linux |
| --- | --- | --- |
| Extracted package | `.\Start-Host.ps1` | `./start-host.sh` |
| Repository checkout | `.\Start-Host.ps1 --offline "C:\Games\Arkham"` | `./start-host.sh --offline "$HOME/Games/Arkham"` |

On Windows, extract the package to a local folder such as `C:\Games\Arkham`.
PowerShell may reject an unsigned script run directly from a WSL network
share. Keep your normal execution policy in place.

Windows requires a working x64 Ubuntu distribution on WSL 2. Complete
Ubuntu's first-run setup before launching. Run `wsl.exe --list --verbose`
to check the distribution name and WSL version. If Ubuntu is not your
default distribution, specify it with `--distribution NAME`. The launcher prefers an
existing `arkham` Linux account and otherwise uses the distribution's default
non-root user. You can select the distribution and user explicitly with
`--distribution NAME` and `--user NAME`. For example, if both names exist:

```powershell
.\Start-Host.ps1 --distribution Ubuntu-24.04 --user arkham
```

The launcher does not install WSL or Ubuntu, create accounts or terminate
the distribution. Use the same distribution and user for each action so
the launcher finds the same database.

Keep the startup terminal open and visit the address printed by the game.
Append `--no-browser` to skip opening a browser. From another terminal, use
the same launcher and package selection with `--status` or `--stop`. For
example, run `.\Start-Host.ps1 --status` or `./start-host.sh --stop` from
the package root. Stop the Docker game before switching to the package
because the default ports overlap.

#### Direct Linux and macOS launch

Linux users can also run the service script directly. On macOS use the
matching macOS archive. From the package root:

```bash
bash game/start.sh
```

Use `bash game/start.sh --status` or `bash game/start.sh --stop` in another
terminal.

#### Data and backups

On first run with no existing data or backup, the launcher initializes
PostgreSQL and imports `setup.sql`. Before starting the API on every launch,
it applies pending migrations to the local database, including databases
restored from backup.

Before applying pending migrations to an existing database, the launcher
saves a verified recovery copy at `backup/pre-migration.pending.dump`.
Failed starts preserve this copy and both normal backups. After a healthy
start, the launcher renames it to `backup/pre-migration.dump` and keeps it
until the next successful shutdown backup. If validation or renaming fails,
startup stops. Keep the pending file and check available space and backup
directory permissions. Preserve a copy outside the package if you need to
return to the earlier version.

The offline database is separate from Docker's database. Its location
depends on the operating system account, so two copies of the package run
by the same user can share a live database.

- Linux and WSL use `~/.local/share/ArkhamHorror/pgdata/`.
- macOS uses `~/Library/Application Support/ArkhamHorror/pgdata/`.

On normal shutdown the launcher attempts to export the live database to
`backup/latest.dump` at the package root and rotate the earlier dump to
`backup/previous.dump`. Check for warning 4006 and verify that the dump
is current before copying it to a safe location outside the package.
When the live cluster is missing or invalid, startup tries the pending
pre-migration dump first, then `latest.dump`, `previous.dump`, and the
pre-migration archive. If none can be restored, it tries a legacy
`game/data/pgdata/` cluster before initializing a fresh database.

#### Updating the Linux package

1. Stop the game and save a copy of the latest backup outside the package.
2. Place the new, trusted `ArkhamHorror-linux-x86_64-vYYYYMMDD.N.tar.gz`
   archive beside `game/`. Leave it compressed and keep other release
   archives out of that directory. The updater needs a versioned filename.
3. From the package root, run `.\Start-Host.ps1 --update` or
   `./start-host.sh --update`. From a checkout, include `--offline DIR`.
4. Start the game again after a successful update. The updater replaces
   `game/` and leaves `backup/`, `cards/` and `cards_en/` in place. Keep
   custom artwork in those card directories because files inside `game/`
   can be replaced.

## Error Code Quick Reference

### `game/start.sh` (1xxx: environment preparation)

| Code | Meaning | Related Log |
| --- | --- | --- |
| 1002 | `game/bin/arkham-api` missing or not executable | — |
| 1003 | `game/bin/nginx` missing or not executable | — |
| 1004 | `game/pgsql/bin/` not found | — |
| 1005 | `game/frontend/dist/` not found | — |
| 1008 | Failed to create a required directory | — |
| 1010 | A required port is occupied or a service is already running | — |
| 1099 | Unknown command-line argument | — |

### `game/start.sh` (2xxx: PostgreSQL)

| Code | Meaning | Related Log |
| --- | --- | --- |
| 2001 | Failed to create the OS user data directory | — |
| 2002 | Old data migration (`cp`) failed | — |
| 2003 | `initdb` initialization failed | `initdb.log` |
| 2004 | `pg_ctl` start failed | `pg.log` |
| 2005 | `pg_ready` wait timed out | `pg.log` |
| 2006 | `CREATE DATABASE` failed | `psql.log` |
| 2007 | `setup.sql` import or database migration failed | `psql.log` |
| 2008 | Invalid PostgreSQL cluster cleanup failed | — |
| 2009 | A different PostgreSQL instance is using the port | — |
| 2010 | Another startup is already in progress | — |

### `game/start.sh` (3xxx: application services)

| Code | Meaning | Related Log |
| --- | --- | --- |
| 3002 | nginx failed to start | `error.log` |
| 3003 | API health check timed out | `arkham-api.log` |
| 3004 | PostgreSQL crashed after startup validation | `pg.log` |
| 3005 | API crashed after startup validation | `arkham-api.log` |
| 3006 | nginx crashed after startup validation | `error.log` |

### `game/start.sh` (4xxx: stop / cleanup, warning level)

| Code | Meaning |
| --- | --- |
| 4004 | The package's PostgreSQL process did not stop |
| 4006 | Logical backup export failed |

Look for service logs in `game/data/` under the package root.

- `pg.log` (PostgreSQL)
- `initdb.log` (initialization)
- `psql.log` (SQL import and migrations)
- `pg_dump.log` (logical backup export)
- `pg_restore.log` (logical backup restore)
- `arkham-api.log` (backend API)
- `error.log` (nginx errors)
- `access.log` (nginx access log)

Logs are cleared automatically after a normal Ctrl+C shutdown. They are preserved when startup fails.

## FAQ

**Q: Where are image assets loaded from?**

A: nginx implements a hybrid strategy: local-first with CDN fallback. Requests under `/img/` are served from disk if the file exists locally; otherwise nginx transparently proxies the request to the CDN. Local images live under `game/frontend/dist/img/` inside the distribution package, and user-supplied card overrides live under `cards/` and `cards_en/`.

```text
cards/
└── ...              # User-supplied language-agnostic card overrides (highest priority)

cards_en/
└── ...              # User-supplied English fallback card overrides

game/frontend/dist/img/arkham/
├── cards/            # English cards (for example 01116.avif)
├── zh/cards/         # Chinese translated cards
├── fr/cards/         # French translated cards
├── es/cards/         # Spanish translated cards
├── ko/cards/         # Korean translated cards
├── ita/cards/        # Italian translated cards
├── xx/cards/         # Other built-in translated cards, if the frontend adds them later
├── portraits/        # Investigator portraits
├── encounter-sets/   # Encounter cards
├── icons/            # Icons
├── tokens/           # Tokens
└── ...
```

The offline package keeps nginx minimal, but now leaves the regex-related support enabled so card routes can stay simple. Card image requests are resolved in this order:

1. `cards/`
2. `cards_en/`
3. `game/frontend/dist/img/arkham/<language>/cards/`
4. `game/frontend/dist/img/arkham/cards/`
5. CDN fallback

The current frontend generates these card image request forms:

- `/img/arkham/cards/...` for English or when no translated card image is available
- `/img/arkham/zh/cards/...`
- `/img/arkham/fr/cards/...`
- `/img/arkham/es/cards/...`
- `/img/arkham/ko/cards/...`
- `/img/arkham/ita/cards/...`

nginx matches those paths with regex locations in `game/start.sh` and applies the local-first fallback chain directly.

To fetch images, run `scripts/fetch-assets.sh en` (English, about 1.3 GB) or `scripts/fetch-assets.sh en+zh` (English + Chinese, about 1.5 GB) from the repository root, then copy `frontend/public/img/` into `game/frontend/dist/img/` in the distribution package. You do not have to download everything; nginx automatically falls back to the CDN for missing files.

**Q: What if `initdb` reports `invalid permissions` on WSL/NTFS?**

A: NTFS does not provide Unix file permissions by default. In the current design, `pgdata` has been moved into WSL ext4 (`~/.local/share/ArkhamHorror/pgdata/`), so the old NTFS metadata fix path is no longer required for normal usage. If the package still lives on an unsupported filesystem such as exFAT or FAT32, move the whole folder to an NTFS partition first.
