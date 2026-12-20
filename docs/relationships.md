# Relationships

Design notes for friendships, grudges and marriage on human characters,
ported from Pocket Stronghold 13's Dwarf Fortress relationships (PS13 #92 and
#130) the same way needs and focus came over in #9921. Player guidance is the
wiki's `guides/Guide_to_Friends_and_Grudges.md`; this file records the rules
the code (`code/game/mob/living/carbon/human/relationships.dm`,
`code/__defines/relationships.dm`) and tests hold to.

## Storage

PS13 keeps one fortress-wide table keyed by real name. Civ13 has many regions
and masked names, so each character keeps their own side in
`relationships`, keyed by the hidden identity token (`recognition.dm`):

- `"b"` bond 0..`BOND_MAX` (400); `"g"` grudge; `"s"` spouse; `"ls"` late
  spouse; `"n"` the name or look they were last talked to under; `"gu"`/`"gw"`
  grief until (recognition minutes) and its weight.
- Saved with the body by the generic var save; region travel packs a cleaned
  copy beside the recognition memory (`relationships_travel_pack/restore`).
- `relationship_chat_next` (per-pair gap) is runtime only.
- Runs where `needs_active()` does: hunger maps, ordinary bodies only.

## Talking (PS13 #130)

`relationship_chat(A, B, max_dist)` is the one place a bond grows. It needs
both awake, not disconnected-asleep, within `max_dist` on the same storey, and
the pair's one-minute gap (`RELATIONSHIP_CHAT_GAP`) passed. Callers:

- `relationship_spoke()` from the human `say()` wrapper in
  `playstyle_traits.dm`: everyone within one tile who can hear. Emotes,
  radio/department prefixes and deaf listeners do not count.
- The Relationships verb's **Talk to someone**.
- `leisure_company.dm`: a shared drink at a table and a dealt card (range 2).

A talk is +1, x2 within the same faction (DF's same migrant wave: Civ13 has
no waves, a faction is the people you arrived with and live among), x2 again
in a tavern. Civ13 has no tavern zone, so a tavern is both at a table with one
of them having had "a drink in company" within its 15-minute gap
(`relationship_in_tavern`, reusing #9921's company-drink hook). A talk meets
the company need and gives "a good talk" (+1, at most every 5 minutes).
Standing near someone never bonds (the negative control in
`tests/relationships/run.py` restores that and must fail).

## Grudges

DF clashes personality facets (>60 vs <40). Civ13 has traits, so
`relationship_trait_clashes()` lists opposed trait pairs. PS13 forms the grudge
on the first clashing talk; with player-picked traits that would make every
Introvert/Extrovert pair enemies at once, so here each talk between clashing
characters who are still below `BOND_FRIEND` has a
`RELATIONSHIP_GRUDGE_CHANCE` (15%) chance. Equal temperaments and friends
never fall out. A grudge is permanent: talking still meets company but costs
-2 mood and grows nothing.

## Mood (PS13 #92)

- Friends nearby: a friend or better, or spouse, awake within 3 tiles adds the
  resting condition "friends nearby" (+3), like animal company.
- Grief: on `death()` every living human in this world with an entry for the
  dead grieves: spouse -16 now and -8 resting for 40 minutes; close friend or
  kindred -10/-5 for 20; friend -6/-3 for 20; grudge -2 now. A spouse becomes a
  late spouse so the widow can remarry. People in other regions are not told.
- Marriage: kindred spirits on both sides, both unmarried, within 3 tiles; the
  other player must say yes. +10 mood each.

Out of scope: pet grief (Civ13 tame animals have no owner bond yet), lovers,
children and family, forgetting acquaintances, NPC or Ada initiated chat.
