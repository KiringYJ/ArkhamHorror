# Arkham Host 1.2.1 dependencies and sources

## Game and migration images

[Pinned game revision](https://github.com/KiringYJ/ArkhamHorror/tree/0a42eb823c174c6189c035f82673fb1f80b369c3)

The fork and upstream djensenius/ArkhamHorror pointed to the same commit when
checked. The expected schemaRevision is 0.1.65 with 52 planned migrations.

[Upstream build, startup checks and image publication](https://github.com/djensenius/ArkhamHorror/actions/runs/42798296099) · [Job log](https://github.com/djensenius/ArkhamHorror/actions/runs/42798296099/job/129788527254)

By default, the launcher pins both images from that release by digest and
checks the commit and schema labels.

```text
ghcr.io/djensenius/arkham-horror@sha256:c9ebdb5fcd5d45676dfbff64448403d581f2eb022fdf78de29be86024187120d
ghcr.io/djensenius/arkham-horror-migrate@sha256:310e2b97ee6de94bbbfe4e0422a8c49be68b4d72ed0fe2fa31e7b27b81b4c2a4
```

If the images are unavailable, Docker can build the same commit from the
KiringYJ fork. The launcher uses neither the original installer nor a rolling
latest tag.

## Native Traditional Chinese (Taiwan) localization

- [app/native/zh-tw.patch](../app/native/zh-tw.patch) applies independently to the commit above. Docker
  Buildx applies it, prepares the data, checks priority coverage and generates
  and validates the catalog during the build. The host panel leaves browser
  content unchanged.
- Redistribution rights have not been verified for every item. The client
  patch contains the Taiwan card supplement, campaign guides, community
  scenarios and optional narrative variants. The base card file comes from
  the pinned game. External ArkhamDB checkouts, private supplements and artwork
  are excluded. The external comparison used the following revision and PR.
  [ArkhamDB revision](https://github.com/Kamalisk/arkhamdb-json-data/tree/390728810c91b27aa3b550c8de420bb1bc14f96b) and
  [pull request #1943](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943).
  The pull request covers only the five Chapter Two investigator decks. Do
  not describe community data as a complete official Traditional Chinese set.
- Local drafts use OpenCC dictionaries under the Apache License 2.0. See
  [app/native/opencc](../app/native/opencc) for the original dictionaries and notices.
  [OpenCC revision](https://github.com/BYVoid/OpenCC/tree/6ec93bf4313c660b3e47ae275670c28eebde6aff)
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
  disables nginx access logs. Card images come from the original project's
  CDN or a host-supplied directory.
- Each installation generates its own database password and JWT key. Remote
  access starts only at the host's request. The email list applies only to
  the current session. The launcher does not automatically email invitations,
  make payments, register domains or change router settings.

## Community contributions

Thanks to [Matlin99](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07)
for the Windows hosting notes, the Chinese coverage comparison and the reports
on stale card text, investigator replacement and skill-test timing. The web
client uses independently written fixes and Taiwan translations. See the
[integration notes](../../../docs/matlin99.md) in the source repository for
specific commits and translation provenance.

## Windows runtime

- [Python 3.14.11 Windows embeddable package (64-bit)](https://www.python.org/downloads/release/python-31411/)
  SHA-256 `52b9775fe08eb7344068fb2ea161482cd78fdccbbe921603271cd60aaaec5964`
- [cloudflared 2026.12.2 Windows amd64](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2)
  SHA-256 `6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264`

[Cloudflare Quick Tunnels](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/) · [Install Docker Desktop on Windows](https://docs.docker.com/desktop/setup/install/windows-install/)
