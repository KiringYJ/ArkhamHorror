# Arkham Host dependencies and sources

## Game and migration images

The [launcher](../src/Images.hs) and Docker Compose share the private
`ghcr.io/kiringyj/arkham-horror:main` and `:migrate-main` images. On a
release launch, the host pulls both tags, resolves their immutable digests
and checks that the Git revision and schema labels match. It builds the
Traditional Chinese client locally from that revision. The client image
stays on the host computer.

After the game passes its startup checks, `config/release.json` records the
pair. If a download fails or the published tags disagree, the host can use
the last verified pair and matching client already in Docker. Keep these
images for offline play. A [local checkout](development.md#build-from-a-checkout)
can supply all three builds without GHCR.

## Native Traditional Chinese localization

- Docker Buildx reads the frontend from the selected game source, prepares
  the data, checks priority coverage and validates the catalog.
- Redistribution rights have not been verified for every item. The client
  contains the Traditional Chinese card supplement, campaign guides, community
  scenarios and optional narrative variants. The base card file comes from
  the selected game source. External ArkhamDB checkouts, private supplements and artwork
  are excluded. The external comparison used the following revision and PR.
  [ArkhamDB revision](https://github.com/Kamalisk/arkhamdb-json-data/tree/390728810c91b27aa3b550c8de420bb1bc14f96b) and
  [pull request #1943](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943).
  The pull request covers only the five Chapter Two investigator decks. Do
  not describe community data as a complete official Traditional Chinese set.
- The interface uses tracked Traditional Chinese messages. Priority checks run offline without a conversion dictionary.
- You may place a review.json file and an arkhamdb folder in [app/native/local](../app/native/local)
  if you have permission to use their contents. Stop the game before updating
  them. The next launch rebuilds the site. Players receive the text, so keep
  passwords and private data out of these files. Both inputs are optional.
  See the [localization guide](../../../docs/localization/zh-tw.md) for developer instructions.

## Differences from upstream

- The main and test databases use PostgreSQL 16.16 Alpine with separate,
  fresh data directories. Upstream tested PostgreSQL 14.6 for this release.
  Do not attach an existing volume from a different major version directly.
  `postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93`
  [PostgreSQL image metadata](https://github.com/docker-library/repo-info/blob/master/repos/postgres/remote/16-alpine.md)
- The database is available only on the internal network. The card game site
  binds to the host's loopback address, normally on port 3000. If that port
  is busy at first launch, the launcher picks another. The admin panel uses
  a separate random local port.
- The image entrypoint stays intact. Inside the container, app/web.sh reads
  the pinned nginx configuration, disables MCP, serves the locally built web
  client, preserves WebSocket upgrades, extends the API idle timeout and
  disables nginx access logs. See [image caching and offline play](asset-cache.md) for artwork storage.
- Each installation generates its own database password and JWT key. Quick
  Tunnel invitations are paused pending a verified fix for #1752. The
  launcher does not automatically email invitations, make payments,
  register domains or change router settings.

## Community contributions

Thanks to [Matlin99](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07)
for Windows hosting and build guidance.

## Host and tunnel

See the [Haskell package](../arkham-host.cabal), [Stack snapshot](../stack.yaml)
and [frontend manifest](../../../frontend/package.json) for build dependencies.
The [tunnel manager](../src/Tunnel.hs) retains these pins for future use.
The paused invitation action does not download or run cloudflared.

- [cloudflared 2026.12.2 Windows amd64](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2)
  SHA-256 `6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264`
- [cloudflared 2026.12.2 Linux amd64](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2)
  SHA-256 `758796d8fdea3c095a6899865e50a7a80b99d12d63a6e0e881ac14dcb1da51c2`

[Cloudflare Quick Tunnels](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/) · [Install Docker Desktop on Windows](https://docs.docker.com/desktop/setup/install/windows-install/)
