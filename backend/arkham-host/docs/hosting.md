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
   select Open game. Invitations require no router port forwarding.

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

## Run the three-player self-test before inviting friends

Once the local game starts, run the three-player self-test on your own.
The launcher starts temporary services and seats three temporary accounts
at one table. It checks three distinct seats and three WebSocket handshakes,
imports decks for Roland, Daisy and Wendy, and checks that the campaign
starts. It restores a backup into a fresh database and checks the players,
decks and campaign progress again.

The launcher cleans up the test services and keeps test accounts and rooms
out of your main campaign. The test needs extra memory. It does not cover
remote email delivery, actual player actions or a full campaign.

## Starting a game with friends

See the [open remote registration issue](troubleshooting.md#open-issue-with-remote-registration) if a friend cannot sign in.

1. Each player needs a separate game account on the host computer. Choose
   a unique password and keep it safe. This setup has no password reset
   email service. The default language is Traditional Chinese.
   Returning browsers keep their previous language. To change it, go to
   Settings > Language.

2. As host, select New game > Campaign mode > Night of the Zealot > Full
   campaign. Choose the total number of players, the difficulty and With
   Friends. For yourself and two friends, choose 3. Solo lets one person
   control multiple investigators. In the lobby, use the copy button next
   to Invite other players.

3. Return to Invite friends in the host panel. Enter one complete email
   address per line. You play locally, so leave your own address out.
   Enable invitations. The launcher downloads and verifies cloudflared on
   first use and checks that the external URL requires Cloudflare email
   verification. Invite only trusted friends. The list grants access to
   every page on the game site. Friends' traffic and email verification go
   through Cloudflare. The panel does not send invitations for you.

4. Paste the lobby link into the panel. Check that the field identifies
   this table's invitation URL, then select Copy and send it to your friends.
   The URL starts with `https://` and the domain ends in `.trycloudflare.com`.
   It keeps the original /join or /claim-seat path. Leave the field empty
   to copy the home page link for a returning group. If a link from the
   browser address bar triggers a warning, use the lobby copy button.

5. Friends open the link in a regular browser and receive a one-time code
   at the invited email address. After verification, each friend registers
   or signs in to the game and selects Join or Claim seat. If the home page
   appears, reopen the full invitation in the same browser. Once everyone
   is seated, follow the prompts to choose decks. Friends need no software
   installation or Cloudflare account.

## Core starter decks and resuming play

- Download the core starter decks from the panel. After enabling invitations,
  right-click the starter deck page for friends and copy its public link.
  Never send the 127.0.0.1 address. Sign in to the game first.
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

## Message you can send to friends

> "Open the link I sent in a desktop browser. Enter the email address you gave
> me to get a verification code. Register on your first visit to the game site,
> then use the same game account each time. If you land on the home page, open
> the original link again and choose Join or Claim seat. Your progress stays
> on my computer. I'll send a new link for our next session."

## Ending, resuming and restoring a session

- Select Stop sharing to pause remote access. To change the invitation list,
  stop sharing and enable invitations again.
- At the end of a session, wait for everyone to stop playing. Back up and
  close the game, wait for confirmation, then shut down the panel. Closing
  a browser tab leaves the game running. Friends disconnect if the host
  computer sleeps, shuts down or loses its connection. Closing the launcher
  window directly may interrupt the backup. Check progress after restarting.
- Next time, use the same computer and operating system account. Enable invitations
  and send the new URL. Friends sign in with their existing game accounts
  and open the campaign from the home page. Discard the old temporary URL.
- Use Campaign backups to back up manually during play. Before restoring,
  stop sharing and close game tabs. Leave the local service running. Choose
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
