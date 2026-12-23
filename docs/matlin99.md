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
