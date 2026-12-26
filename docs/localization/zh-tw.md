# Traditional Chinese

Choose **Traditional Chinese** in Settings. On first launch, the app
maps Chinese language tags to Traditional Chinese. English is the other
available language. To make Traditional Chinese the
default for a self-hosted deployment, set `VITE_DEFAULT_LANGUAGE=zh-tw` before
building. A language saved in the browser takes precedence.

For setup and invitations, see the [Arkham Host guide](../../backend/arkham-host/docs/hosting.md).
The paths and commands below are relative to `frontend/`.

## Where translations live

- Maintain reviewed UI text and corrections in [the Vue I18n locale](../../frontend/src/locales/zh-tw.ts),
  [base.json](../../frontend/src/locales/zh-tw/base.json) and [campaigns.json](../../frontend/src/locales/zh-tw/campaigns.json).
  Missing messages fall back to English.
- The web client and native locale catalog share `public/cards_zh.json`.
  The `zh` suffix identifies the ArkhamDB source for Traditional Chinese.
  Match card faces and printings by card code. A shared name alone is
  insufficient to identify a card.
- Maintain web card corrections in [zh-tw-cards.json](../../frontend/src/locales/zh-tw-cards.json).
  All web builds use these corrections and the shared locale. Old files in
  `translation-private/` or the Host's `app/native/local/` have no effect.
  To carry a local correction forward, review it and update the appropriate
  shared translation file.
- The web client includes the [campaign guides](../../frontend/src/locales/zh-tw/guides/),
  [optional narrative rewrites](../../frontend/src/locales/zh-tw/narratives/olausWormius/)
  and community translations under each project's `locales/zh-tw/` directory.
  These work without the Windows control panel or external data.

## Translation charter

**Use minimal repair.** Keep established names, voice, imagery and rhythm.
Revise the smallest passage that fixes a mistranslation, restores an omission,
removes an unsupported addition or resolves an ambiguity introduced by the
translation. Preserve deliberate ambiguity in the original. A smoother
sentence or a preferred synonym alone is no reason to change a translation.

Prefer the official Traditional Chinese wording when you can verify the
edition. Otherwise, prefer the matching wording in ArkhamDB and Arkham Cards.
Treat both as community references even when they agree. A clear error in
either source still warrants a correction, including in a published title.
Keep a condensed subtitle if it preserves the central image and players
can still identify the right card or version.

**Localize for Traditional Chinese (Taiwan).** In `zh-tw`, established local
usage can justify a change to a character, term or idiom even when ArkhamDB
and Arkham Cards agree. Check the sense and register in a Ministry of
Education dictionary or a relevant specialist source. For Gothic architecture,
including in location names, prefer 哥德式. The [dictionary entry](https://dict.revised.moe.edu.tw/dictView.jsp?ID=67958&la=0&powerMode=0)
also lists 哥特式 as a variant. Where both forms are natural locally and
there is no established preference, keep the existing wording.

**Use one name for the same rule or game object.** When adopting a term,
update every reference to that concept in the same change. Keep the surrounding
prose intact. For example, use 敵人階段 for every Enemy phase, even on cards
outside the cycle under review. Leave unrelated uses of 敵軍 in stories alone.

Keep the same root for a card's action and its state. Translate the verb
“ready” as 準備 and the state “ready” as 準備狀態. For example, “ready Duke”
is 準備杜克 and “if Duke is ready” is 如果杜克處於準備狀態. Apply this rule
to card mechanics only. Read lobby prompts and narrative prose in context.

Search for both the old and new wording across card faces, linked copies,
reprints, supplements, UI choices, guides, achievements and campaign logs.
Check that instructions and conditions use the names players see on cards
and in the log. Confirm matches by card code, message key and context.
Review remaining hits for distinct meanings, intentional aliases or quotations.
If a rename cannot be completed consistently, defer it as a whole.

In review, identify the misunderstanding or local convention behind each
change. Keep a justified term change separate from edits to the surrounding
prose. Check meaning against the English text, applicable errata and gameplay.
For example, “fail by 2 or less” includes failing by zero. Keep the upper
bound even if listing the usual outcomes sounds clearer. If the evidence
leaves more than one plausible reading, keep the existing one if it fits
and flag the uncertainty.

## Translation references

- For card names, text and upgrade headings, match the code, printing and
  face in [ArkhamDB](https://github.com/Kamalisk/arkhamdb-json-data/tree/master/translations/zh/pack).
- Compare campaign names, scenarios, achievements and rules with
  [Arkham Cards](https://github.com/zzorba/arkham-cards-data/tree/master/i18n/zh).
  For achievements, match the English `msgid` in the relevant `campaign.po`
  under `campaigns/` or `return_campaigns/` and read its `msgstr` in context.

Use the [translation charter](#translation-charter) to review differences.
Where neither source supplies a translation, work from the English original
and the glossary below. Apply confirmed project terminology only to the
concept it names.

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
| Campaign Log | 戰役紀錄 | Use the same name when recording and checking entries |
| Victory Display | 勝利區 | The English zone name does not specify cards. Use the same term throughout. |
| trait / Warden | 屬性 / 監守 | Match printed investigator traits and deck restrictions |
| Concealed / concealed mini-card | 隱匿 / 隱匿小卡 | Keyword and the cards it places |
| shroud | 隱藏值 | Location statistic |
| Massive / Elusive | 龐大 / 避戰 | Enemy keywords |
| exhaust / exhausted | 消耗 / 消耗狀態 | Card action and state |
| ready (verb) / ready (adjective) | 準備 / 準備狀態 | Card action and state |
| Parley | 談判 | Action designator |
| Ultimatums / Boons | 究極試煉 / 恩惠 | Game setup, deck rules and achievements |
| act / agenda | 場景 / 密謀 | Add 卡 when referring to the card |
| asset / story asset | 支援卡 / 劇情支援卡 | Card type |
| basic weakness | 基礎弱點 | Random weakness pool |
| deck / draw pile | 牌組 / 牌庫 | Deck construction vs. drawing during play |
| commit / play | 投入 / 打出 | Skill test vs. playing a card |
| skill test / skill value | 技能檢定 / 技能值 | Test and statistic |
| damage / horror | 傷害 / 恐懼 | Separate types of harm |
| round / phase / turn | 輪 / 階段 / 回合 | Timing |
| Enemy phase | 敵人階段 | Use this phase name consistently, including where a source uses 敵軍階段 |
| setup / settings | 設置 / 設定 | Scenario preparation vs. preferences |
| undo / reset | 復原 / 重設 | History vs. defaults |
| Elder Sign | 遠古印記 | Chaos token and investigator ability |
| Swarming X / swarm card / host card | 蜂擁 X / 蜂擁卡牌 / 頭領卡牌 | Keyword and card roles in The Dream-Eaters |

### Card and scenario names

Use these names in card text, setup, choices, logs and achievements.
Preserve version suffixes and use the card code to distinguish namesakes.

| English | Traditional Chinese | Codes |
| --- | --- | --- |
| Sanguine Shadows | 血色陰影 | 09545 and its encounter set |
| The Sanguine Watcher | 血色監視者 | 09563, 09754 |
| Hypochondria | 疑病症 | 01100, 01600 |
| Box Office | 售票處 | 03054 |
| Mercurial and Mischievous | 調皮搗蛋 | 03081 subtitle, also referenced by 52021 |
| What Must Be Done | 必行之事 | 05331, 54057 (version II) |
| Extinguished Light | 光明靜熄 | 10610b, 10611b |

For these five scenarios in *The Feast of Hemlock Vale*, follow the
[Arkham Cards scenario choices](https://github.com/zzorba/arkham-cards-data/blob/33d8154a057bfffafc3aa618de88846a79d2d516/i18n/zh/campaigns/fhv/01_prologue.po#L421-L446).

| English | Traditional Chinese | Code |
| --- | --- | --- |
| Written in Rock | 銘刻於石 | 10501 |
| Hemlock House | 鐵杉之家 | 10523 |
| The Silent Heath | 靜寂荒原 | 10549 |
| The Lost Sister | 迷途姊妹 | 10569 |
| The Thing in the Depths | 池底之物 | 10588 |

### Legacy game choices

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
every combination of game state and player names.

## Check the shipped translations

Run the audit from `frontend/` with the Node version in `package.json`.

    npm run audit:zh-tw -- --check-primary --fail-on-missing

By default the audit only reads the shipped translations. To save diagnostics, add
`--report <path>` with a path outside the source and public directories.
Arkham Host uses this report to display coverage. Its build and the VPS
build use the same translations when built from the same game revision.

- `--check-primary` checks names and rules text for card codes starting with
  `01` through `05`, plus selected UI and campaign messages from the core set
  through cycle four. This check excludes Return to sets, standalone scenarios
  and the new Chapter Two release.
- `--fail-on-missing` requires Chinese names, rules and descriptive fields
  across the entire card list. Narrative coverage is checked separately by
  `tests/zhTWStories.test.mjs`.

The report compares the selected gameplay UI and campaigns through cycle
six with English. Inspect `play.gaps`, `play.counts` and `play.simplifiedWarnings`.
Missing symbols and brand names count as gaps too. A warning flags selected
Simplified characters for review. This check cannot detect every mixed-script
string or establish that the text conveys the rules correctly.

### Card sources

Each entry in `rows` identifies a printing by code and edition. The
`fields` object records which source supplies each field.

- `repo-zh-unverified` marks existing Chinese text without field-level
  confirmation against an official edition.
- `zh-tw-contributor` marks an edition-matched correction. For descriptive
  fields, see the per-field `descriptionSources` codes below.
- `symbolic` identifies punctuation, rune sequences and the retained
  alphabet on 70039. No translation is required for these fields.
- `missing` means the script found no recognizable Chinese text.

For a card correction, match the printing, copy its `edition` from the report
and include the source in `reference`. Keep the changed fields in `fields`.
The audit checks the edition against the English card. Confirm permission
to redistribute any text or artwork before adding it to the repository.

## Compare community coverage

The web client fills remaining zh-tw gaps from `src/locales/zh-tw-cards.json`.
Each contributor entry identifies its printing and source. The native card
catalog continues to use the shared Chinese file.

To compare a local copy of the [Matlin99 snapshot](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07), run this
from `frontend/` with the path to its original `frontend/public/cards_zh.json`.

    npm run audit:zh-tw -- --compare-zh ../reference/cards_zh.json --report ../reference/comparison.json

Inspect `comparison.mismatches` separately. The `comparison.gaps` list includes
only matching editions with a missing field and Han characters in the reference.
The comparison reports codes and field names only. It never imports the reference text.

## Completing the web card catalog

The shared export places the translated text of single-sided card 06132 in
`back_text`. The web client uses the tracked correction for its front, as it
does for other untranslated fields.

Run `npm run audit:zh-tw -- --fail-on-missing` to check the shipped baseline.
The web test loads the slim card file and checks every English name,
rules field and descriptive field after applying the corrections.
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

In a browser, switch from `zh-tw` to English, then back to
`zh-tw`. Test multiplayer separately with two different players. Join the same
room, choose different investigators, complete an action, close the room and
resume with the original accounts. Translation comparisons and simulated tests
cannot establish that live multiplayer works.
