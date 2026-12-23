# Skill-test timing

[Matlin99 (mac)](https://github.com/Matlin99/ArkhamHorror/commit/2235cf6320a19869a3dd8a2e5d58043e95a3b110)
flagged timing risks for bonus damage, friendly fire and clue discovery.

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
