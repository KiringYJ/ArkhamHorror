# Contributing

This fork maintains the game, Traditional Chinese client, Windows launcher
and native client contracts together.

## Before opening a pull request

- Search [existing issues](https://github.com/KiringYJ/ArkhamHorror/issues).
- Discuss substantial protocol or runtime changes in an issue first.
- Follow the [security policy](SECURITY.md) for private reports.
- Never commit authentication tokens, private game exports, or official card
  and gaming-mat artwork.

## Contract workflow

Install the pinned tools and run every contract check:

```sh
mise install
mise run contracts:validate
```

The OpenAPI and AsyncAPI validators install from committed lockfiles; see
`tools/contract-validators/README.md` to bump them.

Runtime changes must also pass the relevant Haskell and container checks already
defined in `.github/workflows`.

Backend Haskell tools are opt-in so locale/contract-only CI jobs do not install
GHC or Stack. To install them locally, run:

```sh
MISE_ENV=haskell mise install
```

On macOS, backend builds also need Homebrew `pcre` and keg-only `libpq` visible
to Stack. A typical shell setup is:

```sh
export PATH="/opt/homebrew/opt/libpq/bin:$PATH"
export PKG_CONFIG_PATH="/opt/homebrew/opt/libpq/lib/pkgconfig:/opt/homebrew/lib/pkgconfig:$PKG_CONFIG_PATH"
export CPATH="/opt/homebrew/include:$CPATH"
export LIBRARY_PATH="/opt/homebrew/opt/libpq/lib:/opt/homebrew/lib:$LIBRARY_PATH"
export DYLD_LIBRARY_PATH="/opt/homebrew/opt/libpq/lib:$DYLD_LIBRARY_PATH"
```

## Pull requests

- Branch from the fork's current `main`.
- Keep changes focused and reviewable; aim for no more than 20 hand-written
  files or 2,000 hand-written lines.
- Preserve compatibility with existing web clients unless an issue documents a
  coordinated migration.
- Update OpenAPI, AsyncAPI, JSON Schemas, fixtures, and compatibility metadata
  together when the wire contract changes.
- Prefer independent commits that can be contributed upstream without
  native-client implementation details.
