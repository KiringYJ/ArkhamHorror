# Hosting a game on Windows or Linux

For a first game, try The Gathering in Night of the Zealot with the three
included starter decks. Only the host needs Docker.

If an older version is running, back up and close the game, then exit the
old panel. Use the same operating system account and Docker engine to
reuse existing data. Keep your Docker volumes, original settings and backups.

## Upgrading from an earlier launcher

1. In the old panel, select Back up and close. Wait for it to finish, then
   close the panel using the button at the bottom of the page. Closing the
   browser tab alone leaves the old process running. Keep Docker running.
2. Follow the [quick start](../README.md) in your new checkout. Pass
   `--rebuild` once to replace the old launcher and panel. If the old
   panel reopens, exit the old launcher before continuing.
3. Keep using the same Docker account and context for cached images.
   For a new machine, see [private image access](#private-image-access).
4. Select Start game. When ready, run the three-player self-test. The update
   keeps your games, decks, accounts and progress. It reuses existing images
   when available. A routine upgrade does not require a restore. You can run
   the test without an account or friends' email addresses. Afterward, open
   the game and register or sign in.

## First-time setup for hosts

1. On Windows, install [Docker Desktop](https://docs.docker.com/desktop/setup/install/windows-install/)
   and select Linux containers. On Linux, install Docker Engine with the
   Compose and Buildx plugins. Run `docker info`, `docker compose version`
   and `docker buildx version` from your own account to check access.

2. Install the [host build tools](development.md#build-the-host). From the
   repository root, run `./Start-Host.ps1` in PowerShell on Windows or
   `./start-host.sh` on Linux. Keep the launcher window open. Only the host
   should use the panel. Never send friends the admin URL or terminal
   screenshots. To reopen the panel, use the private URL in the terminal.

3. Choose [build from a checkout](development.md#build-from-a-checkout)
   to skip GHCR, or start normally to check the published pair using
   Docker's existing registry login. Start keeps a selected source build
   while its images remain available. Choose the release button to return
   to the published pair.
4. Select Start game. The first launch downloads software and
   dependencies from Docker Hub, GitHub, GitHub Container Registry
   and npm. Docker Buildx builds the Traditional Chinese site automatically.
   Allow time and disk space for this step. Later launches reuse the build.
   Watch progress in the launcher window. When the game is running locally,
   select Open game. Keep the local game on loopback.

See [image caching and offline play](asset-cache.md) to prepare artwork before disconnecting.

## Private image access

The private game and migration images inherit access from
`KiringYJ/ArkhamHorror`. Each collaborator must accept the repository
invitation. Docker authenticates to GHCR separately from the browser
and Docker Hub.

If GHCR denies a download, choose the source build in the panel to continue
without a registry credential. Alternatively, if you already have a
[classic personal access token with read:packages](https://docs.github.com/en/packages/working-with-a-github-packages-registry/working-with-the-container-registry#authenticating-with-a-personal-access-token-classic),
copy `docker login ghcr.io` from the panel and run it in a separate terminal.
Enter your GitHub username and use your own token at the password prompt.
Keep it out of the panel, commands and chat. After Docker reports success,
retry the download in the panel. Only the host needs image access.

## Run the three-player self-test

Once the local game starts, run the three-player self-test on your own.
The launcher starts temporary services and seats three temporary accounts
at one table. It checks password sign-in, account identity, three distinct seats and three WebSocket handshakes,
imports decks for Roland, Daisy and Wendy, and checks that the campaign
starts. It restores a backup into a fresh database and checks the players,
decks and campaign progress again.

The launcher cleans up the test services and keeps test accounts and rooms
out of your main campaign. The test needs extra memory. It does not cover
remote email delivery, actual player actions or a full campaign.

## Starting a game with friends

For remote play, use the [VPS deployment guide](../../../docs/vps.md).
Hosted accounts and local accounts are separate. New players need a
single-use registration link from a VPS administrator before they can
join a table. The invitation is independent of the lobby link.

Quick Tunnel is paused because of [cloudflared #1752](https://github.com/cloudflare/cloudflared/issues/1752).
See [troubleshooting](troubleshooting.md#open-issue-with-remote-registration)
for the observed behavior.

## Core starter decks and resuming play

- Download the core starter decks from the local panel, or open
  `/try-decks/` on your VPS. Never share a loopback URL.
- Roland fights, Daisy investigates and Wendy excels at evasion. Each player
  downloads a different JSON file. Import it under My decks > New deck > File
  and select Save. You can also load a new deck during deck selection. To
  change cards or upgrade, import your own deck or use a supported deck link.
- Each custom starter deck contains 30 regular cards, two signature cards
  and one fixed basic weakness. For a regular campaign, draw a random basic
  weakness according to the rules. If playing with a physical collection,
  check how many copies the whole table uses.
- Try one investigation phase, wait for everyone to sync and note the round
  and investigator locations. Back up and close the game, restart and sign
  in with the same account. Check your progress under Games in progress.
  Normal play resumes without restoring a backup.

## Traditional Chinese coverage

- Hover over a card or press and hold to read its translated text. The
  Traditional Chinese web client includes card names, rules, subtitles, traits and
  flavor text. Card images and deliberately encoded puzzle symbols stay
  unchanged.
- The client includes 13 campaign guides, 22 standalone guides, 15 community
  projects and two optional Olaus Wormius story versions. The original
  English remains available in Settings. The host panel shows the number
  of names in the priority group checked at startup.
- Some prose was adapted from existing Chinese translations. Other entries
  were translated from English. These drafts have not all been checked
  against physical cards. See [sources and credit](dependencies.md).

## Ending, resuming and restoring a local session

- At the end of a session, wait for everyone to stop playing. Back up and
  close the game, wait for confirmation, then shut down the panel. Closing
  a browser tab leaves the game running. Friends disconnect if the host
  computer sleeps, shuts down or loses its connection. Closing the launcher
  window directly may interrupt the backup. Check progress after restarting.
- Next time, use the same computer and operating system account. Sign in
  with your existing game account and open the campaign from the home page.
- Use Campaign backups to back up manually during play. Before restoring,
  close game tabs. Leave the local service running. Choose
  the backup date and restore. This changes every player's account, decks
  and campaigns to the selected snapshot. The launcher backs up the current
  state, retains the old database and imports into a fresh database. Sign in
  again after the restore.
- Docker stores the database in a dedicated volume. Do not delete the
  project's volume or reset Docker Desktop. Each backup contains a `.dump`
  file and a matching `.sha256` file. Regularly copy both files together
  to a secure location. Find them in `%LOCALAPPDATA%\ArkhamHost\backups`
  on Windows or `~/.local/share/arkham-host/backups` on Linux.
- To move to another computer, start the game locally there once. Copy a
  trusted backup pair into the corresponding backups folder, keeping both
  filenames unchanged. Restore from the panel. Save custom images separately.
- Backups are unencrypted and contain account data and password hashes.
  The config folder contains local keys. Keep it private.

See [Troubleshooting](troubleshooting.md) for common problems and the [release notes](../CHANGELOG.md) for verification details.
