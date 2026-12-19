# Needs and focus

Design and implementation notes for the personal needs and focus axis on
human characters, ported from Pocket Stronghold 13's Dwarf Fortress needs
system (PR #129) onto Civ13's own mood scale. Player-facing guidance lives in
the wiki; this file records the rules the code and tests hold to.

## What it adds

Mood (`docs/mood.md`) is how a character feels from moment to moment. Focus
is a second, slower axis: how much they are getting what they need over
weeks of game time. A character can be in a good mood and still be badly
distracted, or be having a hard day and still be very focused.

- Every human has nine needs (`/datum/personality_need`,
  `code/__defines/needs.dm`).
- A need starts at `NEED_VALUE_MAX` (400) and falls to
  `NEED_DISTRACTED_THRESHOLD` (-1000). Satisfying it puts it back to 400.
- A need's weight sets how fast it falls and comes from the character's
  traits: weight 1, 2, 5 or 10, the same tiers as DF and PS13.
- `need_focus()` is the total of met need value over the total of unmet
  need value, times `FOCUS_NEUTRAL` (100), clamped to 0..140. It reads
  Very focused (140 and up), Quite focused (120 up to 140), Focused (101 up
  to 120), Untroubled (100), Distracted (61 up to 101) and Badly distracted
  (below 61).
- `focus_skill_multiplier()` is 1 plus (focus - 100) over 100, times
  `FOCUS_SKILL_SWING` (0.5), clamped to 0.5..1.5. Focus itself stops at 140,
  so the multiplier in play runs from 0.5 (focus 0) to 1.2 (focus 140).

Every point of focus above neutral adds half a percent to stat lookups
(`getStat` and `getStatCoeff` in `human_stats.dm`) and to harvest yield
(`harvest_skills.dm`), so crafted quality, which reads the crafting
coefficient, follows the same swing. Magic has no mood or focus input. Focus
never touches skill gain rates; it changes what a skill is worth right now,
like the mood modifier it sits beside. `getStatCoeff` is used by 275 call
sites, so one multiplier there reaches combat, crafting, medicine and the
rest without editing each call.

## The nine needs

| Need | Weight | Trait changing it | Satisfied by |
| --- | --- | --- | --- |
| Praying | 5 | none | praying (`pray.dm`), attending worship (`faith_worship.dm`) |
| Company | 2 | Extroverted 5, Introverted 1 | cards and football with someone, a drink in company (`leisure_company.dm`) |
| A drink | 2 | Glutton 5 | drinking alcohol, alone or in company (`Chemistry-Reagents-Compounds.dm`); the company need is met by a drink shared in company |
| Crafting | 2 | Tinkerer 5 | finishing a crafted or forged item (`stack.dm`, blacksmithing benches) |
| Learning | 2 | Bookworm 5 | reading a good book (`mood_leisure.dm`), any skill gain (`human_stats.dm`) |
| Martial practice | 2 | Hardened Fighter 10 | any fighting, movement or fitness skill gain |
| A good meal | 2 | Glutton 5 | a meal that lifts your mood, at a table or not (`mood_leisure.dm`) |
| Creating | 2 | Tinkerer 5 | the same crafting hooks as Crafting |
| Taking it easy | 2 | Wanderer 5, ADHD 10 | waking from a sleep in a bed (`mood_living.dm`, `human_helpers.dm`) |

Weights follow DF's rule that a need tied to a character's nature is worth
more (Extroverted raises company; Glutton raises food and drink; Tinkerer
raises craft and creating; Bookworm raises learning; Hardened Fighter raises
martial practice; Wanderer and ADHD raise rest) and one against their nature
is worth least: Introverted, whose mood settles higher alone, lowers company
to weight 1, as DF does for a character low in gregariousness. A need's
`heavy_traits` give weight 10 and are checked first, then its `light_traits`
(weight 1), then its single `trait`.
Civ13 has no personality facets to re-weight, so its existing character
traits fill that role; the weights and the tier table are otherwise DF's.

## Drain

`handle_needs()` runs once per life tick inside the `!inducedSSD` block of
`human_life.dm`, after `handle_mood()`, and only where `mood_needs_mode()`
is true: hunger-enabled maps, for ordinary human forms (droids, werewolves,
gorillamen, orcs, goblins, ants, lizards, wolfmen and crabs are excluded).
The mob process (`code/processes/mob.dm`) calls `Life()`, and so
`handle_needs()`, once a second, and each call charges
`NEED_LIFE_TICK_MINUTES` (one sixtieth of a minute) of
`need_drain_per_minute()`:

    (NEED_VALUE_MAX - NEED_DISTRACTED_THRESHOLD) / (NEED_DRAIN_WEIGHT_1_MINUTES / weight)

`NEED_DRAIN_WEIGHT_1_MINUTES` is 720 game minutes: DF fulfils a weight-1
need about every two game years, and a Civ13 world year is four 90-minute
seasons, so two game years is 12 real hours. Weight 2 takes about 6 hours to
drain from 400 to -1000, weight 5 about 2.4 hours and weight 10 about 72
minutes. A need reads as unmet below 100, which is 77 minutes after it was
last met at weight 2, 31 minutes at weight 5 and 15 minutes at weight 10.
Needs do not drain while the body sleeps in a bed (`inducedSSD`), which is
also how a character waits while their player is away.

When a need first falls below `NEED_UNMET_FROM` (100) the player is told
once per slide what they have gone without and what meets it ("You have gone
too long without a drink. Drink alcohol, with company at a table if you
can."). A need that recovers to 100 or more and falls below it again is
announced again: the once-per-slide set is cleared on recovery, with or
without a player in the body, as well as on load. A body with no player is
never marked as told.

Satisfying a need whose old value was below `NEED_SATISFIED_RELIEF` (200)
also gives one point of mood (`adjust_mood(1, "meeting a need")`), once,
through the shared setter so sleep rules still hold.

## Focus effects

- Skill lookups: `getStat` returns `stats[stat][1] * mood_modifier *
  focus_skill_multiplier() + divine_favour_stat()` for every stat except
  magic, which stays at `stats["magic"][1] + divine_favour_stat()`.
  `getStatCoeff` multiplies every branch except magic by the same
  multiplier.
- Harvest yield: `harvest_skills.dm` multiplies the skill pair by
  `mood_modifier * focus_skill_multiplier()`.
- Resting mood: `mood_living.dm` adds `having unmet needs` at -6 to the
  resting level whenever focus is below neutral; `mood_living.dm`'s
  `note_rest_on_wake()` meets the rest need when a sleeper wakes from a bed
  (both `mob_wakeup` and `finish_wake_up` in `human_helpers.dm`).
- Display: the Character stat tab shows a Needs heading with focus and each
  need's value word and weight; the mood print lines (`print_mood()`) list
  the same lines after the resting-level parts; the personal MFD's needs
  reading carries `focus` and `focus_word`, shown beside the mood word on
  the page and in its spoken summary. Where needs do not run (a map without
  hunger, a droid or an animal form) the reading leaves both out and the
  page shows no focus.

`focus_skill_multiplier()` caches its value in `needs_focus_cache`, cleared
whenever `set_need()` changes a need and on load, because `getStatCoeff` is
called from hot paths such as combat.

## Saving

In production the generic character save writes the `needs` field through
the field exporter in `code/modules/persistence/saving.dm`, which skips the
`persistence_runtime_var()` fields `needs_told` and `needs_focus_cache`, and
`code/modules/persistence/loading.dm` restores the decoded list onto the mob
directly. `needs_save_entry()` and `needs_load_entry()` are the record-shaped
helpers the tests use to check the round trip and clamping; their numeric
filtering and the load-time clamping in `needs_load_entry()` are not applied
on the production load path. Every read and write of a need goes through
`get_need()` / `set_need()` (or the `clamp` in `handle_needs()`), so values are
kept inside `NEED_DISTRACTED_THRESHOLD..NEED_VALUE_MAX` as the life tick
rewrites them. `after_load()` clears the cache and the once-per-slide
announcement set (`needs_told`, runtime only). Characters saved before this
feature have no `needs` list and are initialised to 400 on their first life
tick, which reads as untroubled.

## Reading a need

`need_value_word()` turns a need value into a word, for the Character stat tab
and the mood print lines:

| Value | Word |
| --- | --- |
| 300 or more | Unfettered |
| 200 up to 299 | Level-headed |
| 100 up to 199 | Untroubled |
| 0 up to 99 | Not distracted |
| -250 up to -1 | Unfocused |
| -600 up to -251 | Distracted |
| below -600 | Badly distracted |

A need runs from 400 to -1000, so the lower words cover the whole range the
floor allows. Zero reads as met here because `need_focus()` counts it as met.

## Limits and tuning notes

The drain span is a pure function of the weight, so a world with longer
seasons would need `NEED_DRAIN_WEIGHT_1_MINUTES` adjusted, and a mob process
on another interval would need `NEED_LIFE_TICK_MINUTES` to match it. As in
PS13's port, a character with nothing below zero is neutral (100%), and
focus above neutral appears only once at least one need has drained below
zero while most value remains: the ratio has no denominator before that.
The highest reading, 140%, is worth 20% more effective skill; the lowest,
0%, costs 50%.

In `stack.dm` a build is credited once, beside `accolade_crafted()`, before
the branches that finish placing particular results, so a result that
returns early (tank parts, magazines, curtains, signs, doors, stalls) is
never missed. A research bench refused at its faction's cap after that point
still counts as crafting practice, as it does for accolades.

## Tests

`tests/needs_focus/test_needs_focus.py` is the offline suite (source
contracts for the table, drain arithmetic, focus ratio and words, the skill
multiplier reaching stats and harvest, every hook, the resting-level
condition, readings and saving). `tests/needs_focus/run.py` compiles the
production game and runs `probe.dm` on a 6x4x1 world: the same rules
executed in BYOND, including the one-second drain rate, the trait weights
both ways, a stat coefficient at neutral, high and floor focus, the warning
set with no player in the body, and `--negative-control no-focus-in-stat`
which restores the old stat coefficient and must fail.
