# Troubleshooting Arkham Host

## The panel does not open

Extract the entire archive to a local folder. Keep `Start.cmd` beside the
`app` directory and run it from there. On first launch, check that Windows
can download the [Python runtime](dependencies.md#windows-runtime) from
Python.org and write to `%LOCALAPPDATA%\ArkhamHost`. If verification fails,
check the download and retry without bypassing the checksum.

If the launcher prints a private admin URL, paste it into a browser on the
host computer. Keep the window open. Never share that URL or a screenshot
of the terminal with players.

## Docker Desktop is unavailable

If Docker Desktop is missing or unresponsive, check that it is running
with Linux containers selected. Select Start game to retry. If you share
text from the panel's activity log, redact private data and URLs first.

## The web build stalls

If the Traditional Chinese site build stalls, save the last error from
the launcher window. Check Docker Desktop's Buildx and access to GitHub,
npm and Alpine repositories, then select Start game.

## Image downloads fail

If a GitHub image download fails, check your network, free disk space and
access to GitHub Container Registry. After a failed download, you can
build from KiringYJ's source using the Dockerfile at the pinned commit.
This requires Docker Buildx and may take tens of gigabytes and several
hours. If the PostgreSQL download fails, restore Docker Hub access first.

## Card images are missing

If the game opens without images, check the original project's CDN, the
default image source. This archive contains no card artwork. If you have
permission to use a complete set matching the original paths, close the
game and place it under `%LOCALAPPDATA%\ArkhamHost\img\arkham\`, preserving
the cards, portraits and other subfolders. The `arkham\cards` folder enables
local images. Leave it absent if your collection is incomplete. Check the
activity log after restarting to see which image source is active.

## Friends cannot connect

If the panel cannot verify remote access, it stops sharing. Check access
to GitHub Releases, Cloudflare and trycloudflare.com, then enable sharing
again. If friends disconnect, first try refreshing in the same browser.
Send a new URL after restarting sharing. Quick Tunnel provides a temporary
address for each session.

To test remote access alone, add your own email address, turn off Wi-Fi
on your phone and open the new link over mobile data. Check email delivery
and sign-in. Use a second game account to test a second seat.

## Open issue with remote registration

An invited player passed email verification and reached the registration page. In one attempt, submitting the form left the player on that page. Sign-in attempts also produced an incorrect email or password message and repeated connection errors. Two remote players still need to verify that they can take seats and continue playing together.

1. [SignUp.vue](../../../frontend/src/views/SignUp.vue) sets `signUpError` on failure, but the template does not display it. [SignIn.vue](../../../frontend/src/views/SignIn.vue) checks `/health` every five seconds and reports any authentication request exception as invalid credentials. No response codes were captured to identify the cause.
2. Compare `GET /health` and `GET /api/v1/capabilities` in the local and invited browsers at the same time. Check whether `POST /api/v1/register`, `POST /api/v1/authenticate` and `GET /api/v1/whoami` reach the service. Check the response status and any redirects.
3. Record only timestamps, endpoint paths and status codes. Keep request bodies, headers, credentials, full URLs, personal email addresses and unredacted browser network logs private.
