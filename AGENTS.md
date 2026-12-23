Read and follow `AI_AGENT_GUIDE.md` before starting work. Open it directly if imports are unavailable.

@AI_AGENT_GUIDE.md

# Project-Specific Agent Context

## Architecture

The Haskell API and game engine live in `backend/arkham-api/`. The Vue 3
and TypeScript client in `frontend/` serves the Living Card Game (LCG).
Third Edition uses `backend/ah3e/` and `frontend-3ed/` separately.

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

## Localization and contracts

Keep `frontend/src/locales/zh-tw/` distinct from `zh-cn/` and `zh/`.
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
