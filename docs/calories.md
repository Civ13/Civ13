# Calories, the stomach and malnourishment

Val's rework (2026-12-01): players can go a long time without food, overeating
banks energy, the stomach is no longer tied to health, nutrition and
malnourishment are tracked separately with calorie counts, and starving is hard.
Hydration is unchanged. Code: `code/modules/diet/calories.dm`; shared numbers:
`code/__defines/calories.dm`; tests: `tests/calories/`.

## Three things the body tracks

| State | Var | Range | What it does |
|---|---|---|---|
| Calories | `calories` | 0 to 20,000 kcal (new characters 10,000) | Energy. Work burns it, sleep does not. Only an empty store starves. |
| Stomach | `nutrition` | 0 to 150% of `max_nutrition` (600) | How full you are. Empties faster while overfull. Does not trigger hunger warnings or damage. |
| Malnourishment | `malnourishment` | 0 to 100 | Builds while the store is lean or the diet narrow; slows recovery. |

The four diet groups and scurvy are unchanged ([balanced-diet.md](balanced-diet.md)),
except that a group already at plenty stores nothing more.

## Calories

- One food point (`nutriment_factor * units`, the old hunger unit) is 4 kcal, so a
  unit of nutriment is 120 kcal and a full stomach about 2,400 kcal.
- Burn per hour (the old hunger rates times 4): heavy labour about 2,200,
  ordinary work or walking 1,250, light work 1,000, awake and resting 750, idle
  for a minute 125. Asleep, unconscious or logged out: none (only a very cold
  sleeper shivers off a little). Cold adds 30% or 60%. Walking, training,
  worms, blood loss and the cold burn all spend calories through `burn_food()`.
- Refilling missing stamina while awake burns 0.5 kcal a point
  (`KCAL_PER_STAMINA_RECOVERED`), so hard effort costs food by what it spends:
  Push burns more, Conserve less, and the well-fed mining refund saves some.
  Mining and chopping pay stamina up front, so while one runs it burns at the
  ordinary rate instead of the heavy one (`survival_food_workload`); continuous
  Balanced mining still comes to about 2,150 an hour, Push mining about 3,750.
  Heavy work that spends no stamina (smithing, sawing) keeps the heavy rate.
- A full store with no food lasts about 16 hours of ordinary work, 27 hours
  awake and resting, or 9 hours of heavy labour.
- Equilibrium: below 15,000 kcal everything digested is absorbed. From 15,000
  to the 20,000 cap absorption falls steadily to 25%; the rest passes to the
  bowels three times as fast as ordinary waste.

## Stomach and overeating

- A normally full stomach (600 points) empties in about 20 minutes awake or
  about 8 hours asleep, before individual modifiers. Without more food, a
  maximally stuffed stomach takes about 2½ minutes to get back to full awake.
  Only the portion above 100% empties at four times the usual rate; the
  regular rate resumes at 100%. Calorie absorption is unchanged.
- Players may eat to 150% (stuffed); a stuffed player walks a little slower.
  The refusal and vomiting limit is `stomach_capacity() + 180`.
- Oven-baked and pot-cooked snacks recalculate `biteamount` after scaling
  reagent volumes so per-bite fullness and mood stay proportional.
- Brewed alcoholic drinks with `nutriment_factor` (ale, beer, wheat beer,
  cider, mead), `sugar`, dairy (`milk`, `cream`), and fruit/vegetable juices
  digest into `nutrition`, `calories` and balanced-diet reserves alongside
  solid food.

## Starving and malnourishment

- From 2,000 to below 4,000 kcal: a hunger reminder every 5 minutes, even
  if your stomach is full. An empty stomach alone does not warn.
- Below 2,000 kcal: weak, a slower walk and a reminder every 3 minutes.
- At 0 kcal: about 3 toxin damage a minute, occasional stumbling, a reminder
  every minute, slower stamina recovery. Any food stops it.
- Malnourishment rises a point a minute while the store is under 4,000 kcal or
  three groups are depleted, and a point every 6 seconds at 0 kcal. It falls a
  point a minute above 8,000 kcal with three adequate groups. At 25 stamina
  recovers 25% slower; at 60 the stamina cap drops 25% and walking slows.
  Malnourishment gets its own stage notices and appears in Body Status.
  You can be malnourished even when you have plenty of calories.
- Food no longer heals wounds when eaten. The well-fed bonus to blood
  regrowth needs 4,000 kcal and no malnourishment.
- On hunger-enabled maps, resting mood ([mood.md](mood.md)) checks
  `calories < 4,000` kcal (-8) instead of stomach fullness; mild malnourishment
  (25+) adds -5, severe malnourishment (60+) adds -10, and scurvy adds -6.

## Waste and the kidneys

- Absorbed food queues 1 bowel point per 6 food points (half that below 4,000
  kcal), and food the body does not want queues three times as much. Queued
  waste moves into the bowels gradually over time (`BOWEL_DIGEST_RATE`, about
  20 minutes awake for a full meal's waste, and at `STOMACH_ASLEEP_SHARE` while
  asleep) so eating does not immediately trigger the urge to defecate.
- Excess protein costs 0.2 water and adds 0.2 bladder per food point (a roast
  steak eaten on full protein: about 60). Salt costs 2 water and 2 bladder per
  unit on top of its thirst. Water drunk past full goes to the bladder.

## Toilet grace

Warnings no longer raise the bladder or bowels. One message on reaching each
stage (need to go, really need to go, urgent), then reminders every 3, 2 or 1
minutes. At the urgent stage (bladder 400, bowels 450) an accident is a 0.2% a
second chance, 1% from 500, and certain at 550. Holding it in is unchanged.

## Display and travel

The hunger icon, the ConsoleStyle food bar and the doctor's handbook show the
calorie store. Clicking the HUD, Check Diet and the Body Status window show
kcal, hours of work, the stomach, the four groups, malnourishment, bladder,
bowels and recent meals. Disconnect protection (`disconnect_needs.dm`), faction
away workers (`faction_away_work.dm`) and Extraction kitchen raid benefits
(`safehouse_rooms.dm`, filling `nutrition` and topping `calories` up to at
least 8,000 kcal) also check or replenish `calories` rather than relying on
stomach occupancy alone. Calories, malnourishment and the diet reserves are
saved with the body and travel between regions in the travel condition.
