Read and follow `AI_AGENT_GUIDE.md` before starting work. Open it directly if imports are unavailable.

@AI_AGENT_GUIDE.md

# Project-Specific Agent Context

## Repository language

Use English for filenames, documentation, code, comments, test descriptions,
developer diagnostics and commit messages. This includes the Windows host
guides and documentation embedded in its build patch.

Use the target language for localized app content, including player-facing
launcher messages, card text and campaign text. Keep original strings in
translation dictionaries and test fixtures that exercise localization.
Write explanations of those strings in English. Preserve third-party names,
licenses and attribution. Keep provenance notes to license requirements
and concise credit for borrowed work or ideas. Skip separate source logs
and duplicate credits.

## Language and locale names

Use language and script names in UI labels, documentation, comments, test
descriptions, diagnostics, attribution notes and commit messages. Write
`Traditional Chinese` and `Simplified Chinese`. Never use a country or
region name as shorthand for a language, script, translation or locale.
Add a regional qualifier only when distinguishing regional usage, such as
`Traditional Chinese (Taiwan)`.

Keep technical locale identifiers such as `zh-tw`, `zh-cn` and `zh-Hant-TW`
intact. Use locale codes for locale-specific metadata. Preserve names,
geographic references, original credits and externally defined identifiers.

## Architecture

The Haskell API and game engine live in `backend/arkham-api/`. The Vue 3
and TypeScript client in `frontend/` serves the Living Card Game (LCG).

## Build and test commands

- From `frontend/`, use the Node version in `package.json`. Run `npm run dev`
  for Vite, `npm run tc` for type checking, `npm test` for tests and
  `npm run build` for a production build.
- For Traditional Chinese changes, run `npm run audit:zh-tw` in `frontend/`
  and inspect missing entries and warnings. The default audit reports gaps
  without failing on every missing translation.
- From `backend/` in WSL, run `make api.build` and `make test`.
  See `docs/windows.md` for Windows setup.
- For native client contract changes, follow `CONTRIBUTING.md` and run
  `mise run contracts:validate` from the repository root.

## Docker image cleanup

- For build-only checks, use `docker buildx build --output=type=cacheonly`
  to keep the build cache without loading an image into Docker.
- When tests need a local image, use `--load` with a unique project tag
  per build. Record the tag and image ID. Run disposable containers with
  `docker run --rm`.
- In a `finally` block or shell exit trap, remove temporary tags with
  `docker image rm --no-prune <tag>` after the containers exit, even if
  tests fail. First verify each tag still points to the recorded ID.
  Check for leftovers and report any that could not be removed safely.
- For isolated launcher tests, record the test room ID and newly created
  image IDs. After stopping test containers, remove only verified test-owned
  tags, including the last test build. Preserve shared and pre-existing images.
- The launcher may retire older worktree tags it owns after a successful
  local launch and health checks. Verify the room, source and tag against
  image labels, check running and stopped containers, and recheck the image
  ID before removal. Preserve the selected set, release images, PostgreSQL,
  unowned images, volumes and build caches. Never force removal or run a
  global prune for routine cleanup.

## Localization and contracts

For Traditional Chinese translation and review, follow the
[translation charter](docs/localization/translation-charter.md) and use the
[glossary](docs/localization/zh-tw-glossary.md) for approved terms and names.
Record new terminology decisions in the glossary. Follow the
[maintenance guide](docs/localization/zh-tw.md#translation-references) to
check sources and verify changes. Compare relevant entries with Arkham Cards
before finalizing translations.

Support only `en` and `zh-tw`. The ArkhamDB file `cards_zh.json` supplies Traditional Chinese card data.
Preserve card codes, message keys, interpolation variables and markup.
The backend supplies story keys and typed values through `I18nEntry`.
See `docs/locale-catalog.md` before changing their public representation.
Run `npm run test:locale-catalog` in `frontend/` for catalog changes.

## Workspace configuration

Keep shared workbench configuration, the lockfile, prompts, skills and
routing rules in normal branch history. Edit project instructions here
and select modules in `.agent-workbench.yaml`. Regenerate the guide with
`.agents/prompts/sync-agent-workbench.md`.

Keep local runtime state, credentials, private game exports, official
artwork and `frontend/translation-private/` out of commits.
