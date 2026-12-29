# Civ13 source API reference

This reference is for DM contributors. It is generated from `civ13.dme` and the shared `core/`
submodule by SpacemanDMM `dmdoc` out of the `///` and `//!` comments in the source, so it covers
what has been documented so far rather than every declaration. Use the search box above, or start
from one of the entry points below.

Companion references: [UML Atlas](https://civ13.github.io/architecture/) (source-pinned
component, runtime and persistence architecture) - [Crafting Atlas](https://civ13.github.io/Civ13/crafting/)
(compiled recipes and sprites) - [Player wiki](https://civ13.github.io/Civ13/wiki/) -
[Civ13 website](https://civ13.github.io/).

## The object tree

Everything inherits from [/datum]. Things on the map are an [/atom]; those that can move are
an [/atom/movable]. Connected players own a [/client] attached to the global [/world].

- [/turf] is one map tile: [/turf/floor] for ground and flooring, [/turf/wall] for walls.
- [/area] groups tiles that share indoor, weather, sound and lighting properties.
- [/obj] is any non-living thing: [/obj/item] can be carried, [/obj/structure] is built or placed
  (such as multi-storey [/obj/structure/loft] pieces and [/obj/structure/research_bench] stations).
- [/mob] is a creature or a player's presence: [/mob/living] has health, [/mob/living/human]
  is the player character with its [/datum/species] and [/datum/limb_routine] actions, and
  [/mob/living/simple_animal] is an animal or non-human creature.
- [/obj/map_metadata] holds the rules, factions, research state and epoch of the map being played,
  and [/datum/job] describes the roles on it.
- [/datum/reagent] is a liquid or chemical held in a [/datum/reagents] container or body. Materials
  such as wood and iron are [/material] datums under `code/modules/materials/`.

## Scheduling, movement and the shared core

- [/process] is a recurring background job, and [/processScheduler] runs them within a per-tick
  CPU ceiling. Most game loops (mobs, objects, map ticks, weather, time of day, research benches,
  projectiles, the ticker) live under `code/processes/`.
- [/movementMachine] drives held-key and click-route player movement alongside `client.Move()`.
- [/datum/subsystem] is a job the shared core's [/datum/scheduler] runs within its share of each
  tick (including `addtimer()` callbacks); see the [shared core overview](core.html) and
  [scheduler guide](core/docs/scheduler.html).
- [/datum/callback] stores a proc call to run later, synchronously (`Invoke`) or asynchronously
  (`InvokeAsync`).
- [/datum/core_hooks] defines the game-neutral boundary between `core/` and Civ13 (answered in
  `code/datums/core_hooks_civ13.dm`), alongside [/datum/component] and [/datum/element]
  ([components guide](core/docs/components.html)), [/datum/lazy_ref]
  ([lazy references](core/docs/lazy-references.html)) and [/datum/repository]
  ([repositories](core/docs/repositories.html)).

## UI, views and vehicles

- [/datum/nanoui] and its [/datum/nanoui/tgui] transport manage interactive browser windows under
  [/datum/topic_state] reach and authority policies.
- [/datum/mfd] drives multi-function cockpit, helm and workstation displays; [/datum/free_view] and
  [/datum/side_view] power the 2.5D and side-view cameras ([side-view guide](core/docs/side-view.html),
  [storey maps](core/docs/storey-maps.html)).
- [/datum/craft] and [/datum/vessel] coordinate multi-tile land, air and naval vehicles and hulls.

## Persistence, region groups and host endpoints

- [/map_storage] coordinates world saves and loads across native [/savefile] formats and the
  `savestream` 64-bit stream helper ([savestream guide](core/tools/savestream.html)), paired with
  [/datum/transfer_bridge] for cross-region travel effects.
- [/datum/world_topic_router] dispatches incoming `world.Topic()` requests to [/datum/world_topic]
  handlers, including loopback [/datum/nomads_lifecycle_control] (shard-group saves, standby
  handovers and player routing) and authenticated agent control ([/datum/agent_character],
  [/mob/agent_proxy]).

## Shared defines and helpers

Constants and macros used across files live in `code/__defines/` and `core/core/__defines/`, and
general helper procs in `code/_helpers/`. Both appear in the module tree with the comments their
authors wrote. A define that another file uses, or that an `#if` tests, belongs in
`code/__defines/`.

## Writing documentation

Put `///` or `/** ... */` directly above a type, proc, var or `#define` to document it, and `//!`
at the top of a file to describe the file. Link to another documented item with `[/type/path]`,
`[/type/proc/name]` or `[MACRO_NAME]`. Put other bracketed text in backticks so it is not read
as a link. The full conventions, admin proc browser integration and local build steps are in
`docs/api/README.md`.
