# Civ13 source API reference

This reference is for DM contributors. It is separate from the player wiki and the official website.
It is generated from `civ13.dme` by SpacemanDMM dmdoc out of the `///` comments in the source,
so it covers what has been commented so far, not every declaration. Use the search box above,
or start from one of the entry points below.

## The object tree

Everything inherits from [/datum]. Things on the map are an [/atom]; those that can move are
an [/atom/movable].

- [/turf] is one map tile: [/turf/floor] for ground and flooring, [/turf/wall] for walls.
- [/area] groups tiles that share indoor, weather, sound and lighting properties.
- [/obj] is any non-living thing: [/obj/item] can be carried, [/obj/structure] is built or placed.
- [/mob] is a creature or a player's presence: [/mob/living] has health, [/mob/living/human]
  is the player character with its [/datum/species], and [/mob/living/simple_animal] is an animal.
- [/obj/map_metadata] holds the rules of the map being played, and [/datum/job] the roles on it.
- [/datum/reagent] is a liquid or chemical held in a container or a body. Materials such as wood
  and iron are `/material` datums in `code/modules/materials/`.

## Things that run over time

- [/process] is a recurring background job, and the [/processScheduler] runs them. Most game
  loops (mobs, weather, time of day, the ticker) are processes under `code/processes/`.
- [/datum/controller/subsystem] is the Master Controller's unit of work, declared with
  [SUBSYSTEM_DEF]. Long loops yield with [MC_TICK_CHECK].
- [/datum/callback] and [/datum/callback/dynamic] store a proc call to run later, synchronously
  or asynchronously.

## Shared defines and helpers

Constants and macros used across files live in `code/__defines/`, and general helper procs in
`code/_helpers/`. Both appear in the module tree with the comments their authors wrote. A define
that another file uses, or that an `#if` tests, belongs in `code/__defines/`.

## Writing documentation

Put `///` directly above a type, proc, var or `#define` to document it, and `//!` at the top of a
file to describe the file. Link to another documented item with `[/type/path]`,
`[/type/proc/name]` or `[MACRO_NAME]`. Put other bracketed text in backticks so it is not read
as a link. The full conventions and the local build steps are in `docs/api/README.md`.
