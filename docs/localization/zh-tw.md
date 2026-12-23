# Traditional Chinese (Taiwan)

Choose **Traditional Chinese (Taiwan)** in Settings. On first launch, the app
recognizes both `zh-TW` and `zh-Hant-TW`. The existing `zh`, `zh-cn` and other
language options remain available. To make Taiwanese Traditional Chinese the
default for a self-hosted deployment, set `VITE_DEFAULT_LANGUAGE=zh-tw` before
building. A language saved in the browser takes precedence.

For setup and invitations, see the [Windows host guide](../../tools/ArkhamHost/docs/hosting.md).
The paths and commands below are relative to `frontend/`.

## Where translations live

- Maintain reviewed UI text and corrections in [the Vue I18n locale](../../frontend/src/locales/zh-tw.ts),
  [base.json](../../frontend/src/locales/zh-tw/base.json) and [campaigns.json](../../frontend/src/locales/zh-tw/campaigns.json).
  Missing messages fall back to English.
- The web client and native locale catalog share `public/cards_zh.json`.
  Leave the source file, images and the `zh` and `zh-cn` locales unchanged.
  Match card faces and printings by card code. A shared name alone is
  insufficient to identify a card.
- The web build can also load `translation-private/zh-tw.generated.json`.
  This Git-ignored file contains only changes and supplemental messages.
  The native locale catalog ignores it. The web client serves its contents
  to site users, so confirm that you have permission to view and distribute
  the material. Here, `private` refers only to exclusion from version control.
- The locale works independently of the Windows control panel. The checked-in
  files provide the UI and existing card data. To reproduce the story text and
  gameplay prompts in the Windows preview, follow the `--dictionary` steps below.

## Generate and check local translations

Run these commands from `frontend/` with the Node version specified in
`package.json`. You can run the first comparison on its own. The script
does not download files.

    node scripts/zh-tw.mjs --report translation-private/base.json
    node scripts/zh-tw.mjs --dictionary ../../opencc --check-primary --apply --report translation-private/play.json
    node scripts/zh-tw.mjs --dictionary ../../opencc --check
    node --test tests/zhTW.test.mjs tests/localeMarkup.test.mjs

Point `--dictionary` at the OpenCC `data/dictionary` directory containing
`STCharacters.txt`, `STPhrases.txt`, `TWVariants.txt` and `TWVariantsPhrases.txt`.
Use [this OpenCC revision](https://github.com/BYVoid/OpenCC/tree/6ec93bf4313c660b3e47ae275670c28eebde6aff/data/dictionary)
to reproduce the preview.

The script fills gaps in selected UI messages and campaigns from the core set
through cycle six. It looks for existing Chinese text first, applying dictionary
conversion and Taiwanese terminology only where needed. Treat automatic output
as a draft. The script leaves card text unconverted and takes scenario menu
titles directly from Chinese scenario reference cards. It checks placeholders
against the English messages and keeps English when they differ.

Review `play.gaps`, `play.provenance` and `play.counts` in the report.
The `ready` count includes symbols and links that need no translation.
The `draft` count includes reused text awaiting review. Coverage alone cannot
establish that a translation conveys the rules correctly.

- `--check-primary` requires `--dictionary`. It checks names and rules text for
  card codes starting with `01` through `05`, plus the selected UI and campaign
  messages from the core set through cycle four. This check excludes Return to
  sets, standalone scenarios and the new Chapter Two release. Cycles seven
  through ten use existing files.
- `--fail-on-missing` additionally requires Chinese names and rules text across
  the entire card list. The initial release does not require this check.

## Compare external data and manual reviews

Use a local copy of `Kamalisk/arkhamdb-json-data` that you have permission to use,
including `pack/`, `translations/zh/pack/` and `translations/zh/packs.json`.
You can also use a review file alone. The following command writes a comparison
report. Only `--apply` writes the file consumed by the build.

    node scripts/zh-tw.mjs --data ../../arkhamdb-json-data --dictionary ../../opencc --review ../../my-review.json --report translation-private/compare.json

Match cards by code, edition, pack code, position, variants and reprint
relationships. Where available, the external English name, type and experience
cost must also match. Reject conflicting sources. Review `rows[].fields`,
`differs`, `edition`, `warnings` and `extraExternalCodes` field by field.
The Han character check detects obvious gaps and can flag proper names or
punctuation.

### Source labels

- `repo-zh-unverified` marks existing Chinese text without field-level
  confirmation against an official edition.
- `repo-zh-face-reviewed` uses the Chinese back field for the front of
  single-sided card `06132` only when both field hashes match.
- `db-zh-community` marks external community data.
- `missing` means the script found no recognizable Chinese text.
- `print-transcription-1943` applies only to the five Chapter Two investigator
  decks in [arkhamdb-json-data PR 1943](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943).
  The contributor reports transcribing and proofreading printed Traditional
  Chinese cards. The script requires matching file fingerprints. This PR does
  not cover the initial release's `01` through `05` codes. Verify other Chinese
  sources individually before labeling them official.

### Review file

The review file is a JSON object with optional `cards` and `guides` arrays.
Every entry needs a traceable `reference` and one of the following `kind` values.

- `official-reviewed` means a reviewer checked the specified official edition.
  These entries can overwrite card fields.
- `community-reviewed` means the community verified the text.
- `contributor` identifies a contributor's own translation.

The last two kinds only fill gaps. If a new upstream translation conflicts
with either, the script stops for review. Manually maintained UI text takes
precedence over external story supplements.

For each `cards` entry, supply `code`, the `edition` copied from the report and
a `fields` object. Include only the fields to change, such as `name`, `text` or
`back_text`.

For each `guides` entry, supply `file` relative to `src/locales/en` (for example,
`nightOfTheZealot/scenarios/theGathering.json`), a dot-separated `key`, translated
`text` and `englishSha256`. Compute the latter as the lowercase hexadecimal
SHA-256 digest of the original English string encoded in UTF-8. Changes to
the English source, mismatched placeholders and duplicate entries stop the
import. Save review inputs and their sources separately. Leave
`zh-tw.generated.json` untouched.

After an upstream update, compare reports using the same arguments, resolve
conflicts manually, then add `--apply`. Replace it with `--check` to verify the
output. Each run rebuilds the entire result, so keep the same `--review`,
`--data` and `--dictionary` inputs throughout.

Consult the [ArkhamDB API](https://arkhamdb.com/api/) and each provider's terms.
Access alone does not grant redistribution rights for full card text, stories
or artwork. Exclude material from pull requests unless you have permission
to redistribute it.

## Compare community coverage

The web client fills remaining Taiwan gaps from `src/locales/taiwan-cards.json`.
Each contributor entry identifies its printing and source. The native card
catalog continues to use the shared Chinese file.

To compare a local copy of the [Matlin99 snapshot](../matlin99.md), run this
from `frontend/` with the path to its original `frontend/public/cards_zh.json`.

    npm run audit:zh-tw -- --compare-zh ../reference/cards_zh.json --report translation-private/comparison.json

The snapshot SHA-256 is `9637a27f03a734658c499c831c2f3a450586f7be97a90161ee4013297ccd6488`.
Inspect `comparison.mismatches` separately. The `comparison.gaps` list includes
only matching editions with a missing field and Han characters in the reference.
This identifies review candidates without importing the reference text. Follow
the review process above for any independently translated or authorized additions.

## Verify the full project

    npm ci --ignore-scripts
    npm run slim-cards
    node --test tests/zhTW.test.mjs tests/language.test.mjs tests/dbCards.test.mjs tests/localeMarkup.test.mjs
    npm run test:locale-catalog
    node scripts/locale-catalog/generator-launcher.mjs generate.mjs
    npm run build
    node scripts/locale-catalog/generator-launcher.mjs verify-dist.mjs --publish

In a browser, switch from `zh-tw` to English, `zh` and `zh-cn`, then back to
`zh-tw`. Test multiplayer separately with two different players. Join the same
room, choose different investigators, complete an action, close the room and
resume with the original accounts. Translation comparisons and simulated tests
cannot establish that live multiplayer works.
