# Arkham Host 1.2.1 · Windows x64

Host Arkham Horror: The Card Game on your Windows PC. Only the host needs
Docker Desktop. Friends join in a browser.

1. Start Docker Desktop in Linux container mode.
2. Extract the entire release into a new folder and double-click [Start.cmd](Start.cmd).
3. Use `docker login ghcr.io` for the private images or
   [build from source](docs/development.md#build-from-a-checkout).
4. Start the game and run the three-player self-test before inviting friends.
   Keep the launcher window open and the admin URL private.

Open the help button at the top of the host panel for instructions in
Traditional Chinese. If the panel fails to open, see the
[startup checks](docs/troubleshooting.md#the-panel-does-not-open).

Upgrading from 1.2? [Back up and close the old game first](docs/hosting.md#upgrading-from-12).

## Guides

- [Hosting](docs/hosting.md) covers setup, invitations, starter decks, backups and restores.
- [Image caching and offline play](docs/asset-cache.md) explains how to play without the artwork CDN.
- [Troubleshooting](docs/troubleshooting.md) covers startup, artwork and remote access, including an open registration issue.
- [Development](docs/development.md) explains how to build from your working tree and run offline tests.
- [Dependencies](docs/dependencies.md) lists image sources, runtime checksums and translation sources.
- [Release notes](CHANGELOG.md) record the 1.2.1 fixes and verification results.
