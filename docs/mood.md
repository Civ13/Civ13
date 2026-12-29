# Mood

Design and implementation notes for the mood number on human characters.
Player-facing guidance lives in the wiki; this file records the rules the code
and tests hold to.

## The scale

Mood is one number from 0 to 120 (`/mob/living/carbon/var/mood`, starting at
100). Every reader goes through the helpers in
`code/game/mob/living/carbon/human/human_needs.dm`, so the stat modifier,
movement delay, HUD icon, mood message, examine text and the in-game Help
category can never disagree. Each boundary value belongs to the higher tier.

| Mood | Tier | Stats (`mood_stat_modifier`) | Movement delay |
| --- | --- | --- | --- |
| below 10 | Horrible | x0.80 | +0.9 |
| 10 up to 20 | Horrible | x0.85 | +0.9 |
| 20 up to 30 | Bad | x0.90 | +0.8 |
| 30 up to 40 | Bad | x0.95 | +0.8 |
| 40 up to 60 | Neutral | x1 | none |
| 60 up to 80 | Good | x1.05 | none |
| 80 up to 90 | Excellent | x1.10 | none |
| 90 and above | Excellent | x1.15 | none |

The sadness flash and its sounds play only in a horrible mood. Neutral carries
no bonus and no penalty of any kind.

## Settling

`mood_drift()` runs once per life tick and moves mood toward the resting level
from either side, stopping exactly on it. Sleep discards the fade and every
other loss (`set_mood`); gains still apply.

| Where mood is | Change per tick |
| --- | --- |
| below the resting level | +`MOOD_RECOVER` (0.03) |
| up to `MOOD_BOOST_BAND` (10) above it | -`MOOD_FADE` (0.015) |
| further above it | -`MOOD_BURN` (0.07) |

So a lift of 10 lasts about eleven minutes, while anything stacked above the
band, including a drug high, burns off at the old fast rate. Repeating a small
pleasure cannot hold mood above the band: music gives at most +3 every two
minutes, far less than the burn.

Earlier the resting point was 40, the bottom edge of Neutral, where overlapping
ranges applied the Bad effects while the icon still showed Neutral, and every
lift faded at 0.07 a tick.

## Resting level

`mood_resting_level()` is `MOOD_REST` (50) plus the lasting conditions, limited
to `MOOD_REST_MIN`..`MOOD_REST_MAX` (30 to 75); a fine or splendid home lifts the top to 77 or 79 (`home_rest_cap_bonus()`). It is refreshed every
`MOOD_REST_CHECK` (10 seconds) by `refresh_mood_rest()`, which calls
`collect_mood_rest_parts(parts)`; each override adds `parts[condition] = change`.
The parts are listed when the player clicks the mood icon, and a new part is
announced in chat at most once every five minutes.

Conditions change where mood settles, never mood itself, so they cannot be
farmed and they stop mattering the moment they end.

| Trait condition (hunger-enabled maps) | Change |
| --- | --- |
| Extroverted with company within 3 tiles / alone | +5 / -8 |
| Introverted alone / with company | +5 / -8 |
| Wanderer settled within 20 tiles for 45 minutes | -6 |
| Recluse Scholar with 3 or more people within 3 tiles | -6 |
| Rallying Voice with nobody within 3 tiles | -6 |

## Living conditions

`code/game/mob/living/carbon/human/mood_living.dm` adds the conditions every
character has. They replace the old per-tick drains for dirt, fleas and
sickness, which could only ever pin mood to the floor.

| Condition | Change | Where |
| --- | --- | --- |
| Last slept on a bedroll / in a proper bed | +2 / +4 | hunger-enabled maps |
| ... a proper bed padded with cloth or leather | +2 more | hunger-enabled maps |
| ... with a bedsheet on the same tile | +2 more | hunger-enabled maps |
| Varied diet: 3 of the 4 food groups adequate | +5 | hunger-enabled maps |
| Warm and dry: temperature icon normal, clothes not wet | +3 | hunger-enabled maps |
| Going hungry (calories below 4,000 kcal) | -8 | hunger-enabled maps |
| Water at a quarter or less | -8 | hunger-enabled maps |
| Malnourished / severely malnourished (25+ / 60+) | -5 / -10 | hunger-enabled maps |
| Scurvy (onset at 3,600) | -6 | hunger-enabled maps |
| Clean (hygiene 200 or more) | +4 | maps with hygiene |
| Filthy (hygiene below 75) | -8 | maps with hygiene |
| Fleas | -5 | maps with hygiene |
| Sick / seriously ill (plague, typhus, malaria, cholera once it worsens) | -8 / -12 | everywhere |
| Lasting pain (traumatic shock 50 or more) | -5 | everywhere |
| Dressed for the weather for 10 minutes (see below) | +3 | hunger-enabled maps |
| Sheltered: a roofed area, or a lit fire within drying range at night | +3 | hunger-enabled maps |
| A cosy / comfortable / fine / splendid home last slept in (replaces sheltered, see docs/home-comfort.md) | +4 / +5 / +6 / +8 | hunger-enabled maps |
| A tame animal within 3 tiles (tamed dog or wolf, tame horse or livestock) | +3 | hunger-enabled maps |
| Art in sight within 4 tiles: paintings, rock art, statues and monuments | +2 each, up to +6 | hunger-enabled maps |
| Having unmet needs (focus below neutral, see docs/needs-focus.md) | -6 | hunger-enabled maps |

A bit dirty (75 up to 200) is neither a lift nor a penalty. The bed is noted
while the character sleeps (`sleep_comfort`, saved with the body; waking from
it also meets the rest need, see docs/needs-focus.md) and counts
from waking until they next sleep; chairs and seats count for nothing.

Dressed for the weather (`mood_dressed_for_weather()`) reads the air of the
season and climate from `get_temp()` and always needs clothes on the body.
Below 10 C the worn layers must keep in at least 0.55 of body heat
(`get_cold_protection()`, so soaked layers count for less): plain clothes with
a coat in a temperate winter, a coat and a warm hat on the tundra. From 27 C it
takes light clothes and shoes, and above 18 C a coat never counts. The clothes
must be worn for `LIVING_DRESSED_TIME` (10 minutes) without a break; the timer
is not saved.

The basics (bed, padding, sheet, diet, clean, warm and dry) add up to 20 and
rest a character at 70: Good. Clothes for the weather, shelter, an animal and art add 15 more, which is over
the cap of 75, so no single lift is required to reach it and conditions alone
never reach Excellent.

## Small pleasures

`mood_leisure(cause, amount, gap)` lifts mood directly, at most once per gap for
each cause. Like every lift it sits in the slow band or burns off above it.

| Pleasure | Lift | Gap |
| --- | --- | --- |
| Reading a book with at least 200 characters in it | +5 | 20 minutes |
| A bite of food you like (or a prepared meal) with a table within 1 tile | +3 | 10 minutes |
| A soothing cup of tea (including iced tea) | +2 | 10 minutes |
| Hot chocolate | +3 | 10 minutes |

Eating with cutlery (`fork`, `spoon`, `chopsticks`) forwards bite hooks
(satisfaction mood, prepared-meal credit, dish credit, table leisure and
`NEED_EAT_WELL` meal credit) just like eating by hand. Pot-cooked prepared
meals (`cooked_meals.dm`) keep `satisfaction = 0` and lift mood via their
quality floor (`50 + 5 * quality`), while also crediting `NEED_EAT_WELL` and
table leisure once `meal_food_credit >= 4`, even if mood is already at or above
the floor. Unpleasant foods with small negative `satisfaction` still apply at
least -1 mood per bite (+1 for orcs, crabs and wolfmen) instead of rounding to
zero.

Food tastes (`code/modules/diet/diet.dm`) also move mood at most once every
10 minutes (`diet_taste_mood_at`): foods with a net liked share (`liked - disliked`)
of `0.3` or higher grant +2 mood (`"a food you enjoy"`), while `-0.3` or lower
applies -2 mood (`"a food you dislike"`).

Board games, music, washing, baths, feasts and herbal teas lift mood through
their own code and cooldowns.

## Needs and focus

Mood and focus are separate scales. `docs/needs-focus.md` covers the nine
personal needs, the focus ratio and words, and the focus skill multiplier
that `getStat`, `getStatCoeff` and `harvest_skills.dm` multiply beside
`mood_modifier`. One of those needs' consequences reaches mood through the
resting level: `having unmet needs` (-6) applies whenever focus is below
neutral. Meeting a need that was below 200 gives one point of mood through
`adjust_mood(1, "meeting a need")`, so sleep and fade rules still apply.

## Tests

`python3 -B -m unittest discover -s tests/mood_sleep -p 'test_*.py'` projects
the real helpers offline. `tests/movement_check/probe.dm` checks in a real
world that mood 40 adds no movement delay, and `tests/mood_living/probe.dm`
checks each living condition, the sleep record and both limits.
