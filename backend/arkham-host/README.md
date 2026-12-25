# Arkham Host for Windows and Linux

From a checkout, the launchers open the Docker control panel by default.
To run a packaged game directly, see [Offline package](#offline-package).

For remote multiplayer, use [direct VPS hosting](../../docs/vps.md).
Quick Tunnel sharing is paused pending a verified fix for
[cloudflared #1752](https://github.com/cloudflare/cloudflared/issues/1752).
The panel cannot open new tunnels. Do not expose the local game or
management port to work around this restriction.

## Docker control panel

The panel needs a local x64 Linux Docker engine with Compose and Buildx.

1. Start Docker Desktop in Linux container mode on Windows or Docker Engine
   on Linux. If you have an older launcher, [back up and close it first](docs/hosting.md#upgrading-from-an-earlier-launcher).
2. For this unreleased version, use a checkout with [Node.js, npm and
   Haskell Stack](docs/development.md#build-the-host). Run the script for
   your system from the repository root.

   | System | Command |
   | --- | --- |
   | Windows PowerShell | [`.\Start-Host.ps1`](../../Start-Host.ps1) |
   | Linux | [`./start-host.sh`](../../start-host.sh) |

3. Release launches check the same `main` and `migrate-main` images as
   Docker Compose using Docker's existing GHCR login. Keep the last
   successfully launched images for offline use.
   Without registry credentials, [build from a checkout](docs/development.md#build-from-a-checkout)
   or see [private image access](docs/hosting.md#private-image-access).
4. Start the game and run the local three-player self-test.
   Keep the launcher window open and the admin URL private.

Open the help button at the top of the host panel for instructions in
Traditional Chinese. If the panel fails to open, see the
[startup checks](docs/troubleshooting.md#the-panel-does-not-open).

## Offline package

Extract the Linux x86_64 archive into its own directory. From that directory,
run `.\Start-Host.ps1` in PowerShell or `./start-host.sh` on Linux. Both
start the bundled game without building the panel or starting Docker.
Windows requires an existing WSL 2 x64 Ubuntu distribution with a non-root
user.

From a checkout, point `--offline` at the extracted directory containing
`game/`. For example, run `.\Start-Host.ps1 --offline "C:\Games\Arkham"`
or `./start-host.sh --offline "$HOME/Games/Arkham"`. Add `--status`,
`--stop` or `--update` to select an action, or `--no-browser` when starting.

The offline database and backups are separate from Docker's. Stop one mode
before starting the other. See the [package guide](../../offline/README.md#using-the-distribution-package)
for WSL user selection, backup locations and versioned archive updates.

## Guides

- [Hosting](docs/hosting.md) covers setup, starter decks, backups and restores.
- [Image caching and offline play](docs/asset-cache.md) explains how to play without the artwork CDN.
- [Troubleshooting](docs/troubleshooting.md) covers startup, artwork and remote access, including an open registration issue.
- [Development](docs/development.md) explains how to build and test the host and select a game build.
- [Dependencies](docs/dependencies.md) lists image sources, runtime checksums and translation sources.
- [Release notes](CHANGELOG.md) record the 1.2.1 fixes and verification results.
