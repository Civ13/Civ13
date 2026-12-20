---
name: civ13-real-life-parity
description: Keep persistent-world gameplay true to real life - no name, faction or account lists standing in for locks, keys, guards or knowledge, and technology only once its era and research make it real. Use when adding or reviewing any access rule, owner check, trap, lock or technology that persistent worlds can reach.
---

# Real-life parity on persistent worlds

On a persistent world (`real_life_parity_world()`, true when
`map.persistence` is set) everything a character can or can't do has a cause
they could meet in real life. Round maps (TDM, events, team maps) may keep
team rules, so gate parity behaviour on `real_life_parity_world()` rather than
deleting the round-map path. Public text (wiki, PRs, commits, player
messages) says "persistent worlds", never the internal server name.

## The rule

A check that reads who someone is - `H.civilization == X`, `H.real_name ==
owner_name`, `H.ckey == owner_ckey`, `faction_text`, an account roster -
must not decide whether a thing opens, works, fires or spares them. Replace it
with the physical thing that would decide it in real life:

| Instead of | Use |
| --- | --- |
| "opens for its faction / owner" | a fitted lock and its keys (`fitted_locks.dm`), a combination, a bar or bolt from inside, a guard who is a player |
| "the owner's people are safe from it" | knowledge learned in play: set it, watched it set, looked it over, was shown it (`hazard_knowledge.dm`: `hazard_set_by`, `hazard_learn`, `point_out_hazards`) |
| "only the owner may use the controls / take the money" | a key to its crank, lid or strongbox (`strait_boom.dm` `owns()`), or a lock on the container that holds it |
| "members see / know it" | something they were told, read or saw; a paper, sign, map or book they hold |
| electronic access list (badge, smart lock, keypad by name) | only in eras and research that have it (modern and later); older eras use keys, combinations, bars and people |

Knowledge lists of real names (`hazard_known_by`, `cover_knowers`,
`known_by` on hidden catches) are fine: each name got there through something
that happened to that character. A list filled from a faction or account is
not.

## Technology gate

Build a full system when it helps (it may serve a later project), but expose
it on a persistent world only when the land's era and research make it real:
gate recipes, verbs and fittings on the research node and `map.ordinal_age`.
A round map may unlock it for its scenario.

## Changing an existing feature

1. Find the identity check and every `istype(..., type)` special case it
   relies on; route them through one proc (for example
   `membership_door()`), true only off persistent worlds.
2. Give existing saved objects a fair start in `after_load()`: what their
   owner would really have had (the builder knows their trap, members from
   before the change find their key once - `faction_door_parity.dm`). Never
   grant anything to someone who joined after the change.
3. Rewrite player text that promised the old rule ("your people can step on
   it safely") for persistent worlds, and update the wiki guide.
4. Add a source test that the identity check is gated
   (`tests/real_life_parity/`) and run it with the focused suites.

## Review checklist

- [ ] No identity check gates access, safety or control on a persistent world.
- [ ] Every way past it is physical and works for anyone: key, pick, force,
      cut, search, climb, bribe or talk to a person.
- [ ] Technology appears only with its era and research.
- [ ] Saved objects migrate without locking out their real users.
- [ ] Round maps still behave as before.
