# Troubleshooting Arkham Host

## The panel does not open

Run the [script for your system](../README.md) from the repository root.
Check the [host build](development.md#build-the-host) if the executable or
panel files are missing. Your account needs write access to
`%LOCALAPPDATA%\ArkhamHost` on Windows or `~/.local/share/arkham-host`
on Linux.

If the launcher prints a private admin URL, paste it into a browser on the
host computer. Keep the window open. Never share that URL or a screenshot
of the terminal with players.

## Docker is unavailable

Run `docker info` and `docker compose version` from the same account that
started the launcher. Check that Docker uses a local Linux engine.
On Windows, open Docker Desktop and select Linux containers. On Linux,
check that your account can access the local Docker socket.
Select Start game to retry. If you share
text from the panel's activity log, redact private data and URLs first.

## The web build stalls

If the Traditional Chinese site build stalls, save the last error from
the launcher window. Check Docker Buildx and access to GitHub,
npm and Alpine repositories, then select Start game.

## Image downloads fail

The launcher uses your normal Docker settings first. If Docker Hub rejects
the saved login while pulling PostgreSQL or resolving public build images,
the launcher retries once with a temporary anonymous configuration on the
same local engine. It leaves saved credentials unchanged. This retry does
not apply to private GHCR pulls, rate limits or network failures. If Docker
Hub also rejects the retry, check connectivity and your Docker Desktop
sign-in before trying again.

If a GitHub image download fails, check your network, free disk space and
the account used by `docker login ghcr.io`. See [private image access](hosting.md#private-image-access)
for login and retry steps. During publication the two tags may briefly
disagree. Retry once publication finishes. If the host falls back to a
cached release, the panel log reports it. You can also
[build from a checkout](development.md#build-from-a-checkout). Outside a
checkout, a source build resolves the fork's current `main` commit once
and uses it for the game, migrations and client.
This requires Docker Buildx and may take tens of gigabytes and several
hours. If the PostgreSQL download fails, restore Docker Hub access first.

## Card images are missing

The host looks for local files and cached images before contacting the
CDN. Check the image mode in the host panel. Follow the
[artwork guide](asset-cache.md) to prepare a room for offline play or to
diagnose missing images.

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

In a separate test with two local players and one invited browser, the
invited browser registered, signed in and joined through the protected
Quick Tunnel. A minimal browser client reproduced a redirect on public
health and capabilities requests within ten seconds while local requests
still succeeded. A later game update returned HTTP 401 even as an existing
WebSocket continued receiving updates. A successful handshake or campaign
start alone does not establish that play can continue.

If the game asks for invitation verification again, complete the email
check and reopen the original table link in the same browser. If the
prompt keeps returning, stop sharing and compare the checks below before
resuming play. Keep email protection enabled.

1. No response codes were captured during the original incident. The forms now distinguish rejected credentials, registration conflicts and connection failures. If the game reports that the account was created but sign-in failed, sign in with that account. The local three-player test checks registration, password sign-in and account identity directly through the API. It does not exercise the browser forms or the remote access gate.
2. Compare `GET /health` and `GET /api/v1/capabilities` in the local and invited browsers at the same time. Check whether `POST /api/v1/register`, `POST /api/v1/authenticate` and `GET /api/v1/whoami` reach the service. Check the response status and any redirects.
3. Record only timestamps, endpoint paths and status codes. Keep request bodies, headers, credentials, full URLs, personal email addresses and unredacted browser network logs private.
