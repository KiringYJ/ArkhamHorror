# Traditional Chinese

Choose **Traditional Chinese** in Settings. On first launch, the app
recognizes both `zh-TW` and `zh-Hant-TW`. The existing `zh`, `zh-cn` and other
language options remain available. To make Traditional Chinese the
default for a self-hosted deployment, set `VITE_DEFAULT_LANGUAGE=zh-tw` before
building. A language saved in the browser takes precedence.

For setup and invitations, see the [Arkham Host guide](../../backend/arkham-host/docs/hosting.md).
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

## Translation references

Use [Arkham Cards Traditional Chinese translations](https://github.com/zzorba/arkham-cards-data/tree/master/i18n/zh)
as a key reference when translating or reviewing campaign names, scenarios,
achievements and rules. For achievements, look in the relevant `campaign.po`
under `campaigns/` or `return_campaigns/`. Match the English `msgid` to the
entry in this project and compare the corresponding `msgstr`.

Treat these as community translations. Preserve confirmed project terminology
and check gameplay conditions against the English source and game behavior.
If a translation is missing or conflicts with the current rules, translate
from the English source using the glossary below.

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
| Ultimatums / Boons | 究極試煉 / 恩惠 | Game setup, deck rules and achievements |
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
| Elder Sign | 遠古印記 | Chaos token and investigator ability |
| Swarming X / swarm card / host card | 蜂擁 X / 蜂擁卡牌 / 頭領卡牌 | Keyword and card roles in The Dream-Eaters |

Some older game choices arrive as complete English phrases, without a
translation key. The web client recognizes these in
[`questionLabels.ts`](../../frontend/src/arkham/questionLabels.ts) and renders
[`questionLabels.json`](../../frontend/src/locales/zh-tw/questionLabels.json)
through the same components as keyed choices. Prefer the target's card code
when resolving a name. Preserve the original label and choice index for
submission, and leave ambiguous card titles unchanged.

Run `node --test tests/questionLabels.test.mjs tests/dynamicI18n.test.mjs`
from `frontend/` to check merged locale coverage, legacy choice rendering and
generated examples of dynamic translation keys. These checks cannot cover
every combination of game state, player names and custom card text.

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

To compare a local copy of the [Matlin99 snapshot](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07), run this
from `frontend/` with the path to its original `frontend/public/cards_zh.json`.

    npm run audit:zh-tw -- --compare-zh ../reference/cards_zh.json --report translation-private/comparison.json

Inspect `comparison.mismatches` separately. The `comparison.gaps` list includes
only matching editions with a missing field and Han characters in the reference.
This identifies review candidates without importing the reference text. Follow
the review process above for any independently translated or authorized additions.

## Completing the web card catalog

The supplement supplies the front of 06132. The offline importer recognizes
the original single-sided export with the translation on the back.

Run `npm run audit:zh-tw -- --fail-on-missing` without external inputs to check
the shipped baseline. The web test loads the slim card file and checks every
English name, rules and descriptive field after applying the supplement.
The snapshot has 5,929 names, 7,017 rules fields and 10,884 descriptive
fields. The native card database continues to consume the shared Chinese
export. Coverage checks cannot establish that every translation is accurate.

### Sources and credit

The [web supplement](../../frontend/src/locales/zh-tw-cards.json) uses the
English card data, existing Chinese translations and terminology from
[ArkhamDB contributors](https://github.com/Kamalisk/arkhamdb-json-data/tree/390728810c91b27aa3b550c8de420bb1bc14f96b/translations/zh/pack),
including [TomatoSoup0126’s print transcriptions](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943)
and [shkuo’s Core Set 2026 community translation](https://github.com/Kamalisk/arkhamdb-json-data/pull/1733).
The transcriptions also informed the wording of 60169 and 60459.
Matlin99’s comparison identified gaps without supplying card prose.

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
| 12082 | Scrape By succeeds by zero. Automatic success is a different result. Follow the English erratum in `Arkham.Event.Cards.Core2026`. |
| 12099 | Translate the remaining English Spawn label and retain the empty-location requirement. |
| 60562, 60563 | Decoy Trap evades the entering enemy. Glassing investigates the attached location even when triggered remotely. |
| 60566 | Lie in Wait offers the discard for extra damage only on success. See `Arkham.Event.Cards.MiguelDeLaCruz` for the three trap errata. |
| 12074, 60574 | Discard Hunter's Instinct when its supplies run out. Preserve the distinct event level limits. See `Arkham.Asset.Cards.Core2026` and `Arkham.Asset.Cards.MiguelDeLaCruz`. |
| 60565 | Hidden Shelter uses a reaction at round end in the local English, print transcription and engine. The pinned external English labels it forced. |
| 60578 | Rope Trap triggers after entry in the print transcription and `Arkham.Event.Events.RopeTrap2`. The local English says when. The zh-tw text follows the implemented timing. |
| 10503, 10609, 10697 | Close a malformed Ally trait, close a page reference and drop an unmatched bracket before the action icon, respectively. |

The importer rejects the two problematic Core Set text values by SHA-256,
retaining names and unrelated fields. Revised text can be imported normally.

## Descriptions and stories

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

### Campaign coverage and credit

The zh-tw client includes all 13 main campaign scopes, the Return to the
Forgotten Age alias, 22 standalone guides and 15 homebrew projects from this
checkout. It also includes both optional Olaus Wormius narratives by
[Zach Holbrook](https://www.thewitchgame.info/othergaming). They are selected
per game. The original byline, links, notes, art and playtester credits stay
with the corresponding works. The zh-tw locale adds no card artwork.

Campaign translations draw on the English originals and existing `zh`,
`zh-cn` and `zh-tw` translations. Upgrade headings follow the shared
ArkhamDB sheets in `frontend/public/cards_zh.json`. Match choices by card
code and option position, preserving backend identifiers such as
`IndepedentVariable`.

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
