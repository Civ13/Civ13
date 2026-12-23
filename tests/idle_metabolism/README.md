# Idle food and water consumption

Awake food and water use follows the workload: resting 0.6, light work 0.8
(reading, writing, sewing, study), ordinary work, walking and fighting 1.0, and
heavy labour 1.75 food / 2.0 water (mining, digging, felling, smithing) times
0.0864 per second. Overlapping timed actions count the heaviest still running. A chilled body
burns 1.3x food (1.6x when 15 K below normal); dry heat costs 2.2x water and an
overheated body another 1.5x. Pools are 600 food and 500 water.

Conscious connected players consume 10% of their awake food/water rate after
60 seconds without input, movement or a timed action. Movement, clicks, client
input, combat cooldowns, training and `do_after`/`do_mob` keep normal rates.
Timed actions count independently, including overlapping unrestricted actions;
finishing/cancelling one starts a new 60-second grace period. No world scan or
per-mob timer is added. Only a wait that acquired the repeat lock can release it. NPC/disconnected, induced SSD and trait rules retain
their existing rates; any other sleep or unconsciousness, in a bed or not, burns no
calories (unless the sleeper is freezing) and uses the slow sleep rate for water and the stomach. Hot-weather/desert thirst is still
proportionally higher while idle. This applies only where Life already enables
hunger and thirst; it does not change survival-mode selection.

The factor and threshold are Civ13 tuning choices. The read-only local reference
`D:/GitHub/Pocket-Stronghold-13` at
`a354dae33450a698deeb48238896615f072a5369`,
`code/modules/mob/living/carbon/human/species.dm:1138-1157`, suppresses hunger
while sleeping and applies mood/satiety modifiers. That inspected code does not
establish equivalent awake-idle behavior or water tuning.

Run with the BYOND version pinned in tools/byond/version.json and a fresh output directory:

```text
<verified-python> tests/idle_metabolism/run.py --byond-bin <pinned-BYOND-bin> --output <new-directory>
```

Repeat with `--negative-control idle`, `action`, `persistence`, `workload` and `repeat` in separate
output directories. Controls must fail their specific production contract;
compile errors, unrelated failures and runtime diagnostics are rejected.
The runner extracts the actual Life consumption block, activity helpers,
do_after/do_mob bodies and inherited runtime exclusions. It adapts clock/input,
traits and unrelated infrastructure in a tiny offline world with temporary
storage, disabled hub and a closed listening port. No game startup, live save,
client or external service is used. Hashes, tested head, dirty diff and logs are
recorded. These checks establish isolated arithmetic/activity/exclusion behavior,
not full-game player acceptance or a disk save round trip. Normal PR compilation
checks the complete game; new-suite CI runs the positive case and the idle,
action and persistence controls. Use the workload and repeat controls to
check that the new final-state assertions distinguish the former behavior.

Food is what the calorie store burns, in food points (4 kcal each). The
stomach empties on its own at 0.5 a call whatever the work, and at a 24th of
that asleep ([calories](../../docs/calories.md)); traits change both.

Per Life call, unmodified ordinary food/water loss is 0.0864 each, compared with
0.00864 once idle. Hot-weather water loss is 0.224 active / 0.0224 idle. These
are production arithmetic, not measured elapsed starvation times. Asleep or
unconscious (bed or floor, any weather) is 0.0032 water and no calories unless freezing, and induced SSD remains zero. Runtime activity clocks/counts
are explicitly excluded on save export and import while forwarding parent rules.
