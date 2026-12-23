# Traditional Chinese

Choose **Traditional Chinese** in Settings. On first launch, the app
recognizes both `zh-TW` and `zh-Hant-TW`. The existing `zh`, `zh-cn` and other
language options remain available. To make Traditional Chinese the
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
- The web client includes the [campaign guides](../../frontend/src/locales/zh-tw/guides/),
  [optional narrative rewrites](../../frontend/src/locales/zh-tw/narratives/olausWormius/)
  and community translations under each project's `locales/zh-tw/` directory.
  These work without the Windows control panel or external data.

## Traditional Chinese terminology

Translate new prompts from the English message and check the control or rule
that uses it. Keep player-facing text in the tracked locale. Use the printed
card name for a named card and preserve icons, trait markup, placeholders and
plural branches. For example, the English `and` message says “or”, but
`AbilityButton.vue` uses it to join both skills in `AndAbilitySkills`.

| English | Traditional Chinese UI | Usage |
| --- | --- | --- |
| investigator / lead investigator | 調查員 / 調查員隊長 | Player characters |
| campaign / scenario | 戰役 / 劇本 | Game structure |
| act / agenda | 場景 / 密謀 | Add 卡 when referring to the card |
| asset / story asset | 支援卡 / 劇情支援卡 | Card type |
| basic weakness | 基礎弱點 | Random weakness pool |
| deck / draw pile | 牌組 / 牌庫 | Deck construction vs. drawing during play |
| commit / play | 投入 / 打出 | Skill test vs. playing a card |
| skill test / skill value | 技能檢定 / 技能值 | Test and statistic |
| damage / horror | 傷害 / 恐懼 | Separate types of harm |
| round / phase / turn | 輪 / 階段 / 回合 | Timing |
| setup / settings | 設置 / 設定 | Scenario preparation vs. preferences |
| undo / reset | 復原 / 重設 | History vs. defaults |

## Generate and check local translations

Run these commands from `frontend/` with the Node version in `package.json`.
The first command audits the tracked messages without writing an overlay.
The last two generate and verify the optional web supplement used by the host.

    npm run audit:zh-tw -- --check-primary --report translation-private/play.json
    node scripts/zh-tw.mjs --check-primary --apply
    node scripts/zh-tw.mjs --check

The audit checks selected gameplay UI and campaigns from the core set through
cycle six against English. Inspect `play.gaps`, `play.counts` and
`play.simplifiedWarnings`. The warning list flags selected Simplified characters
for review and cannot detect every mixed-script string. The script never
converts text or fills missing prompts from another Chinese locale. The
`ready` count includes symbols and names that need no translation. The overlay
retains scenario titles and catalog aliases. Coverage does not establish
that a translation conveys the rules correctly.

- `--check-primary` checks names and rules text for
  card codes starting with `01` through `05`, plus the selected UI and campaign
  messages from the core set through cycle four. This check excludes Return to
  sets, standalone scenarios and the new Chapter Two release. Cycles seven
  through ten use existing files.
- `--fail-on-missing` requires Chinese names, rules and descriptive fields
  across the entire card list. Narrative coverage is checked separately by
  `tests/zhTWStories.test.mjs`.

## Compare external data and manual reviews

Use a local copy of `Kamalisk/arkhamdb-json-data` that you have permission to use,
including `pack/`, `translations/zh/pack/` and `translations/zh/packs.json`.
You can also use a review file alone. The following command writes a comparison
report. Only `--apply` writes the file consumed by the build.

    node scripts/zh-tw.mjs --data ../../arkhamdb-json-data --review ../../my-review.json --report translation-private/compare.json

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
- `zh-tw-contributor` marks an edition-matched bundled field. For new
  descriptive fields, see the per-field `descriptionSources` codes below.
- `symbolic` identifies punctuation, rune sequences and the retained
  alphabet on 70039. No translation is required for these fields.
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
output. Each run rebuilds the entire result, so keep the same `--review` and
`--data` inputs throughout.

Consult the [ArkhamDB API](https://arkhamdb.com/api/) and each provider's terms.
Access alone does not grant redistribution rights for full card text, stories
or artwork. Exclude material from pull requests unless you have permission
to redistribute it.

## Compare community coverage

The web client fills remaining zh-tw gaps from `src/locales/zh-tw-cards.json`.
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

## Completing the web card catalog

The audit at `bbd8566642` identified 455 distinct printings with 444 missing
names, 399 missing front texts and 129 missing back texts. The zh-tw web
supplement now covers them. It also supplies a front for 06132 without a
private build. The original single-sided export put the translation on the
back. The offline importer still recognizes that exact reviewed export.

Run `npm run audit:zh-tw -- --fail-on-missing` without external inputs to check
the shipped baseline. The web test loads the slim card file and checks every
English name, rules and descriptive field after applying the supplement.
The snapshot has 5,929 names, 7,017 rules fields and 10,884 descriptive
fields. The native card database continues to consume the shared Chinese
export. Coverage checks cannot establish that every translation is accurate.

### Sources and credit

Each entry in [zh-tw-cards.json](../../frontend/src/locales/zh-tw-cards.json)
records the English printing, edition digest and translation reference.
The contributors used AI-assisted independent translation from the local
English card data, with existing zh-tw terminology and the following
references. These drafts have not received a complete human review.

* [ArkhamDB contributors](https://github.com/Kamalisk/arkhamdb-json-data/tree/390728810c91b27aa3b550c8de420bb1bc14f96b/translations/zh/pack)
  provided 46 matching names for this batch. Of these, 30 were from
  [TomatoSoup0126's print transcriptions](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943)
  and 16 from [shkuo's community translation](https://github.com/Kamalisk/arkhamdb-json-data/pull/1733).
  The print transcription also informed the independently worded rules for
  60169 and 60459. Only PR 1943 explicitly reports checking printed Traditional
  Chinese cards. With the pinned local database, the importer selected 32 print
  fields, 16 community fields and 924 bundled fields among the 972 gaps.
  It rejected mismatched external editions for 12193, 87038b and 98013.
* The existing Chinese catalog supplied names and terminology for the paired
  86038a, 86044a and 86049a faces and the nine 870xx story backs. The latter
  use the corresponding front records' Chinese announcements for consistency
  across eras. Compare by code and face, since several versions share a name.
  The local Film Fatale scenario dictionary informed names in the film set.
* [Matlin99 and earlier credits](../matlin99.md) document the previous
  comparison. This final batch came from the English catalog audit, without
  importing Matlin99 text. All original rights and credits remain with the
  game creators, translators and other contributors.

### Rules and transcription decisions

Checked the [FFG Legacy FAQ 2.5, page 6](https://cdn.svc.asmodee.net/production-fantasyflightgames/uploads/2026/08/ahc_faq_v25_february_2026-web.pdf#page=6)
and [Arkham Grimoire 1.1, page 41](https://cdn.svc.asmodee.net/production-fantasyflightgames/uploads/2026/07/Arkham-Grimoire-v1.1_web-1.pdf#page=41)
against local card data and engine definitions. The following decisions
concern displayed rules only.

| Codes | Decision |
| --- | --- |
| 11519, 11520 | Advancing is optional when the objective is met. |
| 11595, 11605 | The unrevealed Core of the Vault blocks entry and flooding. Slitherer in Darkness moves directly to the specified flooded location. |
| 11674, 11691b | Retain doom on immediate advancement. The Final Seal checks defeat from reaching the doom threshold before resolving the alternative. |
| 11689, 11709, 11711 | Match the engine's damage or horror choices and limit Demolition's casualties to the affected rooftop. |
| 72006, 72036, 72045 | Follow the local handlers for the Elite damage condition, symbol-dependent flip and choice of a card to discard. |
| 70033, 72050 | Preserve the deliberately scrambled puzzle and icon positions. Render the source's knowledge token as intellect. |
| 12134, 12173 | Close the incomplete italic parenthesis and repair the broken Objective tag. |
| 71006, 72038, 72049, 90069, 90096 | Label resolution-only backs in Chinese while preserving the destination codes. |

## Descriptions and stories at 494289f6dd

The audit found 2,277 unclassified descriptive fields on 1,142 printings.
Of these, 2,262 needed Chinese wording. The other 15 contain punctuation,
the rune inscriptions or the alphabet puzzle. Their symbols remain playable.
Three additional corrections target the old subtitle on 06079 and English
fragments in the flavor text of 09687 and 09703. They apply only while the
corresponding old fragment is present. The novel versions of 98001, 98007,
98013 and 98019 use the biography for that printing, even when another
investigator card has the same English name.

| English field | Total | Previously unclassified |
| --- | ---: | ---: |
| Front flavor | 2,381 | 481 |
| Back flavor | 1,580 | 319 |
| Subtitle | 1,183 | 291 |
| Traits | 4,774 | 956 |
| Back name | 966 | 230 |

The web supplement records the origin of each new field in
`descriptionSources`. These labels describe the starting point for editorial
work. They do not assert that every word came from that source.

| Code | Meaning |
| --- | --- |
| `adb1943` | A title or trait from TomatoSoup0126's verified file snapshot of the five transcribed decks |
| `adb1733` | A title or trait from shkuo's Core Set 2026 community translation |
| `english` | Translation or correction from the matching English edition |
| `glossary` | Trait list rebuilt in English order using local terminology and ArkhamDB references |
| `local` | Matching repository Chinese edition adapted to Traditional Chinese with OpenCC and editorial changes |
| `title` | Matching title within the same pack, selected only when unambiguous |

With the pinned ArkhamDB checkout, the 2,277-field comparison found 200
print-transcription fields and 98 community fields. Those include 92
flavor fields. The optional importer prefers eligible print data and uses
community data to fill gaps. The shipped supplement uses locally adapted or
independently translated prose. It includes neither an external database
checkout nor a claim that ArkhamDB as a whole is official.

### Campaign coverage and credit

The zh-tw client includes all 13 main campaign scopes, the Return to the
Forgotten Age alias, 22 standalone guides and 15 homebrew projects from this
checkout. It also includes both optional Olaus Wormius narratives by
[Zach Holbrook](https://www.thewitchgame.info/othergaming). They are selected
per game. The original byline, links, notes, art and playtester credits stay
with the corresponding works. The zh-tw locale adds no card artwork.

[The source index](zh-tw-sources.json) identifies the starting Git revision,
the primary source for each scope and exceptions by slash-separated key
relative to that scope. Numeric segments are zero-based array indices.
`english` denotes a direct translation or source-based correction,
`zh` and `zh-cn` denote reuse of existing Chinese text with Traditional
Chinese conversion and editing, `zh-tw` preserves earlier zh-tw entries,
and `literal` denotes symbolic text or a message link. The index covers
15,807 guide, log, label and supporting messages and 394 narrative variant
messages. Its SHA-256 values cover the corresponding parsed JSON trees
serialized as UTF-8 with sorted keys, compact separators and unescaped
Unicode. The English trees are the composed locale modules before icon
normalization. The `zhTwSha256` hashes cover the checked-in guides, the merged
homebrew files per scope, the `core2` and `tooltips` subtrees of the zh-tw
base file, the customization dictionary and the two dedicated variant files.

The `cards_zh` entries use the printed headings of the shared ArkhamDB
upgrade sheets in `frontend/public/cards_zh.json` at `8fc825b0b8`. Match
the 113 choices by card code and option position on 09021–09023, 09040–09042,
09059–09061, 09079–09081, 09099–09101 and 09119. The backend identifiers
include the spelling `IndepedentVariable`. Matching the displayed sheets
preserves existing terminology even where the translation is uncertain.
The global shuffle instruction reuses the zh-tw Smoke and Mirrors setup.
The chaos bag and enemy movement instructions follow the English base
messages. The Elusive keyword uses the zh-tw wording on ArkhamDB sheets
10011 and 10014.
The clock tower and station prompts follow the English effects on 72052
and 09668. Card tooltip aliases and reward links retain the target credits.

The backend coverage update adds eight prompts or reward labels translated
from the English rules and four links to existing messages. It also corrects
the Queen of Ash resolution to match the awarded experience. The original
translation credits and starting revision still apply.

Thanks to the existing Chinese contributors, including Littleku1,
HyperActros, kaixinqi, llwwbb and Jiduo Zhang, and to Matthew Mongeau and
David Jensenius for upstream integration. See the original
[Chinese card changes](https://github.com/halogenandtoast/ArkhamHorror/commit/16ae923eb017e2e29c7822553b2071afbb0feb03)
and [scenario translation work](https://github.com/halogenandtoast/ArkhamHorror/commit/a42e80172dff666a28723bc96868bce4a66011af).
The translations are AI-assisted
drafts and have not received complete human or tabletop review.

The English comparison restored abridged scene text and consequence lists,
including Dream-Eaters progression, Drowned City resolutions and prerequisites
in the Hemlock Vale codex. The Reality Acid lookup table keeps all 52 outcome
rows. Its CSS lives in the web stylesheet so Vue can compile the message.
The Dark Matter K2 choice is in the scenario's label tree because composing
the English base and scenario files otherwise shadows that label.

The 20 previously unsupported zh-tw prompts, logs and resolution bodies
now have explicit backend types for 18 integer slots, seven text slots and
one skill icon slot. The native catalog publishes all 20 under `zh-TW`.
The JSON values and message keys on the wire are unchanged. The full
skill icon vocabulary includes `wildMinus`, rendered as a minus sign and
the wild glyph. The five Passenger Car labels retain the smaller domain
proved by their literal call sites.

See [the native catalog documentation](../locale-catalog.md#unsupported-entries)
and the [remaining gaps](../../frontend/scripts/locale-catalog/known-gaps.json).
An unsupported translation, an untranslated backend key and a missing
variable are separate diagnostics.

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
