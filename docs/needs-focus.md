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
  `FOCUS_SKILL_SWING` (0.5), clamped to 0.5..1.5.

Every point of focus above neutral adds half a percent to stat lookups
(`getStat` and `getStatCoeff` in `human_stats.dm`) and to harvest yield
(`harvest_skills.dm`), so crafted quality, which reads the crafting
coefficient, follows the same swing. Magic has no mood or focus input. Focus
never touches skill gain rates; it changes what a skill is worth right now,
like the mood modifier it sits beside. `getStatCoeff` is used by 275 call
sites, so one multiplier there reaches combat, crafting, medicine and the
rest without editing each call.

## The nine needs

| Need | Weight | Trait raising it | Satisfied by |
| --- | --- | --- | --- |
| Praying | 5 | none | praying (`pray.dm`), attending worship (`faith_worship.dm`) |
| Company | 2 | Extroverted 5, Introverted 10 | cards and football with someone, a drink in company (`leisure_company.dm`) |
| A drink | 2 | Glutton 5 | drinking alcohol, alone or in company (`Chemistry-Reagents-Compounds.dm`); the company need is met by a drink shared in company |
| Crafting | 2 | Tinkerer 5 | finishing a crafted or forged item (`stack.dm`, blacksmithing benches) |
| Learning | 2 | Bookworm 5 | reading a good book (`mood_leisure.dm`), any skill gain (`human_stats.dm`) |
| Martial practice | 2 | Hardened Fighter 10 | any fighting, movement or fitness skill gain |
| A good meal | 2 | Glutton 5 | a meal that lifts your mood, at a table or not (`mood_leisure.dm`) |
| Creating | 2 | Tinkerer 5 | the same crafting hooks as Crafting |
| Taking it easy | 2 | Wanderer 5, ADHD 10 | waking from a sleep in a bed (`mood_living.dm`, `human_helpers.dm`) |

Weights follow DF's rule that a need tied to a character's nature is worth
more (Extroverted raises company, Introverted raises it more; Glutton raises
food and drink; Tinkerer raises craft and creating; Bookworm raises learning;
Hardened Fighter raises martial practice; Wanderer and ADHD raise rest).
Civ13 has no personality facets to re-weight, so its existing character
traits fill that role; the weights and the tier table are otherwise DF's.

## Drain

`handle_needs()` runs once per life tick inside the `!inducedSSD` block of
`human_life.dm`, after `handle_mood()`, and only where `mood_needs_mode()`
is true: hunger-enabled maps, for ordinary human forms (droids, werewolves,
gorillamen, orcs, goblins, ants, lizards, wolfmen and crabs are excluded).
Each tick (2 deciseconds, so 2/600 minutes) every need falls by
`need_drain_per_minute()`:

    (NEED_VALUE_MAX - NEED_DISTRACTED_THRESHOLD) / (NEED_DRAIN_WEIGHT_1_MINUTES / weight)

`NEED_DRAIN_WEIGHT_1_MINUTES` is 720 game minutes: DF fulfils a weight-1
need about every two game years, and a Civ13 world year is four 90-minute
seasons, so two game years is 12 real hours. Weight 2 takes about 6 hours to
drain from 400 to -1000, weight 5 about 2.4 hours and weight 10 about 72
minutes. The mob process calls `Life()` (and so `handle_needs()`) once a
second, and one tick charges `2 / 600` minutes, so the drain per second is
`need_drain_per_minute() / 5`.

When a need first falls below `NEED_UNMET_FROM` (100) the player is told
once per slide with its title, its unmet word and what meets it. A need
that recovers to 100 or more and falls below it again is announced again:
the once-per-slide set is cleared on recovery as well as on load.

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
  the page and in its spoken summary.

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
| 1 up to 99 | Not distracted |
| -250 up to 0 | Unfocused |
| -600 up to -251 | Distracted |
| below -600 | Badly distracted |

A need runs from 400 to -1000, so the lower words cover the whole range the
floor allows.

## Limits and tuning notes

The drain span is a pure function of the weight, so a world with longer
seasons or a slower life tick would need `NEED_DRAIN_WEIGHT_1_MINUTES`
adjusted; the constant is the single tuning point. High focus is reachable
only by having at least one need drain below zero while most value remains,
which rewards meeting the needs the character is shortest on; the nine
weights are chosen so a character with no traits drains all needs on a
roughly even schedule.

## Tests

`tests/needs_focus/test_needs_focus.py` is the offline suite (source
contracts for the table, drain arithmetic, focus ratio and words, the skill
multiplier reaching stats and harvest, every hook, the resting-level
condition, readings and saving). `tests/needs_focus/run.py` compiles the
production game and runs `probe.dm` on a 6x4x1 world: the same rules
executed in BYOND, including a stat coefficient at neutral, high and floor
focus, and `--negative-control no-focus-in-stat` which restores the old
stat coefficient and must fail.
