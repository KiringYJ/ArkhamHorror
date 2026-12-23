# Matlin99 contributions and integration notes

Thanks to [Matlin99](https://github.com/Matlin99/ArkhamHorror) for documenting
player-visible failures, translation gaps and Windows hosting fixes. The
[comparison snapshot](https://github.com/Matlin99/ArkhamHorror/tree/bd619a1dff836834a42219990982dc169f550c07)
uses the Git author name `mac` on the skill-test and replacement commits.
The original commits retain their own author and co-author records, including
Claude Opus 4.7 and Claude Sonnet 4.6 where credited. Our engine baseline is
[djensenius 0a42eb823c](https://github.com/djensenius/ArkhamHorror/tree/0a42eb823c174c6189c035f82673fb1f80b369c3).

## Skill tests

Matlin99's [40-file change](https://github.com/Matlin99/ArkhamHorror/commit/2235cf6320a19869a3dd8a2e5d58043e95a3b110) identifies timing risks for bonus damage,
friendly fire and clue discovery. The following comparison is a source audit.
It does not establish that all 40 cards passed gameplay tests.

* Four skill cards already use priority through upstream `eedf23b44a` —
  BruteForce1, Deduction2, SharpVision1 and ViciousBlow2.
* Three implementations diverged. BaseballBat2 applies extra damage after
  the ST.8 choice. BerettaM19184 uses modifySkillTest. SawedOffShotgun5
  computes the damage from a bounded margin.
* The other 33 files retain the corresponding original lines. Their timing
  depends on the handlers below.

| Result path | Modules |
| --- | --- |
| Damage on successful fight, sometimes after a choice | Bonesaw, BrandOfCthugha1, BrandOfCthugha4, BrokenBottle, ButterflySwords5, CosmicFlame, CyclopeanHammer5, EnchantedBladeGuardian3, FortyOneDerringer, FortyOneDerringer2, HandHook, Katana, Kukri, Sledgehammer3, Switchblade, Switchblade2, TrustyBullwhip, TrustyBullwhipAdvanced, Marksmanship1 |
| Clues on successful investigation | ChemistrySet, DamningTestimony, OldKeyring3, SecondSight |
| Option before the original result | IcePick3, Machete, NauticalCharts |
| Blocking option with a condition | MarinersCompass, MarinersCompass2 |
| When notification or priority choice | CustomModifications, Glassing |
| Margin-dependent damage on success and failure | OldShotgun2, Shotgun4, WinchesterModel125 |

The newer ST.7 flow in `Arkham.SkillTest.Runner` emits priority notifications
and collects result options last. `Arkham.Enemy.Runner` and
`Arkham.Location.Runner` register the attack or investigation as the original
option. Normal modifier messages go ahead of collection. Forcing individual
messages ahead of their own costs or choices could change the outcome.
See upstream `f2ea1c5b48` and the pre-original options on IcePick3 and Machete.

Missed attacks use a separate path. Shotgun4 acts during the When notification.
For OldShotgun2, SawedOffShotgun5 and WinchesterModel125 the enemy queues
FailedAttackEnemy before the asset handler prepends its modifiers. The
investigator runner checks whether a different investigator is engaged with
the target. The damage is not automatically dealt to the attacker.

Keep the current engine ordering. Run the Switchblade, Shotgun4, ChemistrySet
and SawedOffShotgun5 specs with the backend suite. The latter two cover the
exact success margin for the extra clue and damage to the engaged investigator.

## Web client and hosting

* [Investigator replacement](https://github.com/Matlin99/ArkhamHorror/commit/b56d32beda9851eb25e795ead45821b434371549) motivated tests for labelled upgrade
  prompts, crossed-out records and missing portraits. Historical records may
  have no player seat. The client retains active deck ownership and uses the
  shared portrait helper. StoryQuestion and Question already handle missing
  portraits.
* [Overlay visibility](https://github.com/Matlin99/ArkhamHorror/commit/894a5ccd5d8c36c5bc876aace7641ed433fcb570) and [stale card data](https://github.com/Matlin99/ArkhamHorror/commit/3f318bc31242cd31d040d5482141fc26e4084c27) informed the
  review. Taiwan uses the base image with localized text. Revalidate the
  stable JSON URL once on load and keep the in-memory index.
* [Portable file sizes](https://github.com/Matlin99/ArkhamHorror/commit/a2c3c72f2fe4e831e13097a0c8ba477f111f5bf9) prompted the use of POSIX byte counts for
  asset sync. [Low-memory builds](https://github.com/Matlin99/ArkhamHorror/commit/0e01d4c3a5f0657d29edb67a447ae99f61da7345) motivated the optional
  `docker build --build-arg ARKHAM_BUILD_JOBS=2 .` setting for Stack and GHC.
  Omitting it retains the normal build defaults.
* See Matlin99's [Windows guide](https://github.com/Matlin99/ArkhamHorror/commit/3fe203689fb45741987442938a1a145d8e1b89f2) and [database readiness change](https://github.com/Matlin99/ArkhamHorror/commit/c6f8a26bc49c1b0199546ec14d2cfbc09d7a9123).
  This project already ships a [Windows host](../tools/ArkhamHost/docs/hosting.md)
  with Docker Desktop and tunnel invitations, and Compose has a database health
  check. The launcher uses its pinned upstream game and a separate frontend patch.

## Translation provenance

Matlin99's [Hemlock Vale work](https://github.com/Matlin99/ArkhamHorror/commit/7113972f843b9ac13f3e2d1167db73c96aafb388), [additional translations](https://github.com/Matlin99/ArkhamHorror/commit/d0bf41642d36306eb145b331d473e4c3d75cc838)
and [273-card update](https://github.com/Matlin99/ArkhamHorror/commit/3f318bc31242cd31d040d5482141fc26e4084c27) helped locate gaps. The
[Chinese README](https://github.com/Matlin99/ArkhamHorror/blob/bd619a1dff836834a42219990982dc169f550c07/README.zh.md)
credits ArkhamDB and describes machine translation for some entries. It
references upstream terms without specifying a separate redistribution grant
for that text. No external translation file, artwork or implementation patch
is bundled here.

The web edition uses [independently translated fields](../frontend/src/locales/taiwan-cards.json)
with English edition hashes and per-card references. Matching local Chinese
names retain their source codes. Lobby titles use local scenario references
and English catalog entries. The Taiwan game creation options follow the
English Ultimatums and Boons catalog with local Chinese terminology.
Existing Chinese card text and authorized private
overrides take precedence. Treat new contributor translations as drafts.
See the [Taiwan guide](localization/zh-tw.md) for offline comparison and review.

### Remaining fields at 5ebab26973

The [coverage fixture](../frontend/tests/fixtures/taiwan-coverage.json) records
only the codes and field names identified by comparison with Matlin99. The
768 matched printings needed 692 names, 761 front rules and 111 back rules.
Another 34 records failed the edition checks and were excluded. Some cards
already had a contributed title, so their new rules share that entry.

Contributors translated the rules independently from the repository's
`frontend/public/cards_en.json`, with the corrections below. These AI-assisted
translations have not received a full human review. The English designs and
game content belong to their respective rights holders. Matlin99 provided
the comparison baseline. No Matlin99 card prose was imported.

Names and terminology were checked against [ArkhamDB](https://arkhamdb.com/)
and its [pinned data](https://github.com/Kamalisk/arkhamdb-json-data/tree/390728810c91b27aa3b550c8de420bb1bc14f96b/translations/zh/pack).

| Source | Target codes | Use and attribution |
| --- | ---: | --- |
| [TomatoSoup0126, PR 1943](https://github.com/Kamalisk/arkhamdb-json-data/pull/1943) | 130 | Five Chapter Two investigator decks. The contributor reports checking Traditional Chinese printings against photographs. All five normalized file hashes match the submission. |
| [shkuo, PR 1733](https://github.com/Kamalisk/arkhamdb-json-data/pull/1733) | 59 | Core Set 2026 community translation. The PR description does not establish official transcription. |
| Other packs | 579 | Independent translations with local Chinese names where applicable. No matching Chinese rules from these submissions. |

Of the 145 requested titles in the two ArkhamDB groups, 143 match the Chinese
data verbatim. The remaining two use local punctuation for Jim Culver (12060)
and the quoted title of 12079. When supplied as an authorized local `--data`
input, the pinned snapshot provided 232 target fields from PR 1943 and 98
community fields. The other 1,234 fields used the bundled translations.
Conflicting promotional records and mismatched editions were not imported.

### Rules and source corrections

| Code | Decision |
| --- | --- |
| 12082 | Scrape By succeeds by zero. Automatic success is a different result. Follow the English erratum in `Arkham.Event.Cards.Core2026`. |
| 12099 | Translate the remaining English Spawn label and retain the empty-location requirement. |
| 60562, 60563 | Decoy Trap evades the entering enemy. Glassing investigates the attached location even when triggered remotely. |
| 60566 | Lie in Wait offers the discard for extra damage only on success. See `Arkham.Event.Cards.MiguelDeLaCruz` for the three trap errata. |
| 12074, 60574 | Discard Hunter's Instinct when its supplies run out. Preserve the distinct event level limits. See `Arkham.Asset.Cards.Core2026` and `Arkham.Asset.Cards.MiguelDeLaCruz`. |
| 60565 | Hidden Shelter uses a reaction at round end in the local English, print transcription and engine. The pinned external English labels it forced. |
| 60578 | Rope Trap triggers after entry in the print transcription and `Arkham.Event.Events.RopeTrap2`. The local English says when. The Taiwan text follows the implemented timing. |
| 10503, 10609, 10697 | Close a malformed Ally trait, close a page reference and drop an unmatched bracket before the action icon, respectively. |

The importer rejects the two problematic Core Set text values by SHA-256,
retaining the names and unrelated fields. Revised source text can be imported
normally. These decisions affect displayed text only. The engine and original
English exports are unchanged.
