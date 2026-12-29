// On-demand land wildlife (docs/on-demand-spawning.md).
//
// Val (2026-11-30): continents and islands should only have wild animals
// where players are. On maps with ecology_on_demand set (every Nomads map),
// the ecology species table no longer keeps a standing map-wide population.
// Instead /datum/on_demand_population/land_wildlife tops up a share of the
// local species around each player and Ada character, out of sight, and
// removes them again once nobody is near.
//
// Owned animals never vanish. Only animals this population spawned (and wild
// young born beside them) are temporary, and an animal stops being temporary
// for good the moment anyone claims it: hand feeding toward taming, a friend,
// a lead, a rider, a buckle, a name, a homing loft, or a domestic animal that
// is no longer wild. Temporary animals are never saved, nor is any other wild
// animal nobody has a stake in (untamed_wildlife). Animals already in a
// save, or placed by the map, are adopted once after the world starts when
// they are plainly wild; anything else is left alone.
//
// Hunting leaves a mark: each wild animal people kill lowers the chance of new
// animals appearing in that part of the map for a few hours, so walking away
// and coming back does not refill a hunted valley.

#define LAND_WILD_HUNT_BLOCK 32
#define LAND_WILD_HUNT_RECOVERY (30 MINUTES) // one kill forgotten per this long
#define LAND_WILD_HUNT_REFUSAL 20 // percent per remembered kill
#define LAND_WILD_HUNT_MAX_REFUSAL 90
#define LAND_WILD_QUIET_PRESSURE 0.05
#define LAND_WILD_COLD_TEMP_C 2
#define LAND_WILD_WARM_TEMP_C 28
#define LAND_WILD_MAX_WEIGHT 3
#define LAND_WILD_STORM_AVOID 85

/obj/map_metadata
	var/ecology_on_demand = FALSE // wild land animals only around players (land_wildlife.dm)

/obj/map_metadata/nomads
	ecology_on_demand = TRUE

/mob/living/simple_animal/var/tmp/on_demand_transient = FALSE

// TRUE when someone has a stake in this animal. Clears the temporary mark for
// good, so the animal is saved and never removed again.
/// Returns TRUE when this animal is no longer a transient spawn, for example when tamed, named or held.
/mob/living/simple_animal/proc/on_demand_claimed()
	if (!on_demand_transient)
		return TRUE
	if (!someones_animal())
		return FALSE
	on_demand_transient = FALSE
	return TRUE

/// Returns TRUE when somebody has a stake in this animal: it is tame, has ever been fed towards taming (even if its trust has faded since), befriended, ridden, led, named, trained to come home, or kept inside something.
/mob/living/simple_animal/proc/someones_animal()
	if (client || key || length(friends) || rider || following_mob || buckled || tame_trust > 0 || (domesticable && !wild) || !isturf(loc))
		return TRUE
	return animal_given_name(type, name, own_colour_name())

/mob/living/simple_animal/pigeon/someones_animal()
	return pigeon_home_id || ..()

/mob/living/simple_animal/pet/cat/someones_animal()
	return !wild || ..()

/// Returns the colour word this animal's own name starts with, or null for a kind whose name never changes.
/mob/living/simple_animal/proc/own_colour_name()
	return null

/mob/living/simple_animal/hostile/wolf/own_colour_name()
	return btype

/mob/living/simple_animal/hostile/bear/own_colour_name()
	return btype

/// Returns TRUE when an animal of type path called name was named by somebody. Wolves and bears change their own name as they grow up.
/proc/animal_given_name(path, name, colour)
	var/atom/A = path
	if (!name || name == initial(A.name))
		return FALSE
	if (ispath(path, /mob/living/simple_animal/hostile/wolf))
		return !(name in list("[colour] wolf", "[colour] she-wolf", "male [colour] wolf cub", "female [colour] wolf cub"))
	if (ispath(path, /mob/living/simple_animal/hostile/bear))
		return !(name in list("[colour] bear boar", "[colour] bear sow", "male [colour] bear cub", "female [colour] bear cub"))
	return TRUE

/// Returns TRUE for a kind people keep but the game has no taming for, so a kept one looks just like a wild one.
/proc/animal_kept_untamed(path)
	return ispath(path, /mob/living/simple_animal/chicken) || ispath(path, /mob/living/simple_animal/rooster) || ispath(path, /mob/living/simple_animal/chick) || ispath(path, /mob/living/simple_animal/turkey_m) || ispath(path, /mob/living/simple_animal/turkey_f) || ispath(path, /mob/living/simple_animal/turkeychick) || ispath(path, /mob/living/simple_animal/camel)

/// Returns TRUE when path is a wild kind this land brings forth again by itself, so no save has to keep one.
/proc/wildlife_returns(path)
	if (!map || !map.ecology_wildlife || !ecology_spawner || !ecology_spawner.enabled || animal_kept_untamed(path))
		return FALSE
	if (ispath(path, /mob/living/simple_animal/mouse))
		return TRUE // mouse_nests.dm
	var/datum/ecology_species/S = ecology_spawner.species_for_type(path)
	return S && S.target > 0

/// Returns TRUE when A is a living wild animal nobody has a stake in, of a kind that returns by itself. World saves leave these out.
/proc/untamed_wildlife(mob/living/simple_animal/A)
	if (!istype(A) || A.stat == DEAD || A.pulledby || A.hitched_cart || A.someones_animal())
		return FALSE
	return wildlife_returns(A.type)

// A temporary wild animal nobody has claimed: removed when unwatched, never saved.
/// Returns TRUE when this animal is a transient spawn that nobody has claimed.
/mob/living/simple_animal/proc/on_demand_temporary()
	return on_demand_transient && !on_demand_claimed()

// Called from on_runtime_spawn (domestication.dm): young born beside a
// temporary wild animal of their kind are temporary too.
/// Makes this animal transient when a transient animal of the same species stands on its tile.
/mob/living/simple_animal/proc/on_demand_inherit_transient()
	if (on_demand_transient || !isturf(loc))
		return
	var/datum/ecology_species/mine = ecology_species_for_type(type)
	if (!mine)
		return
	for (var/mob/living/simple_animal/A in storey_contents(loc, src))
		if (A != src && A.stat != DEAD && A.on_demand_transient && ecology_species_for_type(A.type) == mine)
			on_demand_transient = TRUE
			return

/datum/on_demand_kind/land
	var/datum/ecology_species/species

/datum/on_demand_kind/land/New(datum/ecology_species/S)
	..()
	if (!istype(S) || !length(S.spawn_types))
		return // constructed bare (load-construction sweep): an empty kind
	species = S
	name = S.name
	path = S.spawn_types[1]
	herd_min = S.herd_min
	herd_max = S.herd_max

/datum/on_demand_population/land_wildlife
	name = "wild land animals"
	mob_root = /mob/living/simple_animal
	local_range = 33 // Count herd members scattered up to three tiles beyond the 30-tile ring.
	local_share = 12
	ring_min = 18
	ring_max = 30
	keep_range = 48
	view_margin = 15
	herd_range = 3
	budget = 30
	attempts = 16
	var/tmp/list/kind_table
	var/tmp/list/kind_table_source
	var/tmp/adopted = FALSE

/datum/on_demand_population/land_wildlife/ready()
	return land_wildlife_on_demand()

// TRUE when this map keeps its land wildlife on demand and the habitat index is built.
/// Returns TRUE when land wildlife is spawned on demand on this map.
/proc/land_wildlife_on_demand()
	if (!map || !map.ecology_wildlife || !map.ecology_on_demand)
		return FALSE
	return ecology_spawner && ecology_spawner.enabled && ecology_spawner.indexed_at >= 0

/datum/on_demand_population/land_wildlife/cap()
	return map ? map.ecology_wildlife_cap : 0

/datum/on_demand_population/land_wildlife/kind_ceiling(datum/on_demand_kind/land/K)
	return K.species.target

/datum/on_demand_population/land_wildlife/owns(mob/living/simple_animal/A)
	return istype(A) && A.on_demand_temporary()

/datum/on_demand_population/land_wildlife/keep_anyway(mob/living/simple_animal/A)
	return A.pulledby || A.target_mob || A.feeding_on

/datum/on_demand_population/land_wildlife/mob_kind_key(mob/living/A)
	var/datum/ecology_species/S = ecology_species_for_type(A.type)
	return S ? S.name : "[A.type]"

/datum/on_demand_population/land_wildlife/kind_key(datum/on_demand_kind/K)
	return K.name

// Living players and Ada characters on ground levels (not a practice room).
/datum/on_demand_population/land_wildlife/visitor_at(mob/living/M)
	var/turf/T = get_turf(M)
	if (!T || T.z == practice_room_z)
		return null
	return T

/datum/on_demand_population/land_wildlife/visitors()
	. = ..()
	for (var/mob/living/M in agent_characters)
		if (M.stat == DEAD)
			continue
		var/turf/T = visitor_at(M)
		if (T)
			. |= T

/datum/on_demand_population/land_wildlife/kinds()
	if (!ecology_spawner || !ecology_spawner.species)
		return list()
	if (!kind_table || kind_table_source != ecology_spawner.species)
		kind_table = list()
		kind_table_source = ecology_spawner.species
		for (var/datum/ecology_species/S in ecology_spawner.species)
			if (S.spawn_types.len)
				kind_table += new /datum/on_demand_kind/land(S)
	return kind_table

// Returns the seasonal and thermal migration weight (0 to LAND_WILD_MAX_WEIGHT)
// for species S at ambient temperature temp_c (or null when SSenv_weather is inactive).
/// Returns the seasonal and thermal migration spawn weight for species S at temperature temp_c.
/proc/land_wildlife_migration_weight(datum/ecology_species/S, temp_c = null)
	if (!istype(S))
		return 1
	var/cold_adapted = ("tundra" in S.biomes) || ("taiga" in S.biomes)
	var/warm_adapted = ("desert" in S.biomes) || ("savanna" in S.biomes) || ("jungle" in S.biomes)
	if (cold_adapted == warm_adapted)
		return 1
	var/weight = 1
	if (season == SEASON_WINTER)
		if (cold_adapted)
			weight += 1
	else if (season == SEASON_SUMMER || season == SEASON_DRY)
		if (warm_adapted)
			weight += 1
	if (!isnull(temp_c))
		if (temp_c <= LAND_WILD_COLD_TEMP_C)
			if (cold_adapted)
				weight += 1
			else if (warm_adapted)
				return 0
		else if (temp_c >= LAND_WILD_WARM_TEMP_C)
			if (warm_adapted)
				weight += 1
			else if (cold_adapted)
				return 0
	return clamp(weight, 0, LAND_WILD_MAX_WEIGHT)

// Returns TRUE when turf T has dense walls or structures that act as a windbreak.
/// Returns TRUE when turf T blocks wind for adjacent wildlife.
/proc/wildlife_turf_windbreak(turf/T)
	if (!isturf(T))
		return FALSE
	if (T.density)
		return TRUE
	for (var/obj/structure/S in T) // any storey: outdoor windbreaks stand on the ground
		if (S.density)
			return TRUE
	return FALSE

// Returns TRUE when turf T is under a tree canopy.
/// Returns TRUE when turf T is sheltered by an adjacent or overhead tree canopy.
/proc/wildlife_turf_canopy(turf/T)
	if (!isturf(T))
		return FALSE
	for (var/turf/N in range(1, T))
		for (var/obj/structure/wild/W in N) // any storey: tree canopies stand on the ground
			if (tree_clearance_type(W.type))
				return TRUE
	return FALSE

// Returns a storm shelter score for turf T: 3 roofed/indoor, 2 tree canopy,
// 1 leeward of a windbreak, 0 exposed open sky.
/// Returns the storm shelter score for turf T given wind direction wind_from.
/proc/wildlife_shelter_score(turf/T, wind_from = 0)
	if (!isturf(T))
		return 0
	var/area/A = get_area(T)
	if ((A && A.location == AREA_INSIDE) || (locate(/obj/roof) in T)) // any storey: roofs cover the whole tile
		return 3
	if (wildlife_turf_canopy(T))
		return 2
	if (wind_from)
		var/turf/upwind = get_step(T, wind_from)
		if (wildlife_turf_windbreak(upwind))
			return 1
	return 0

/// Returns TRUE when turf T is sheltered from open-sky storms by a roof, canopy or windbreak.
/proc/wildlife_turf_sheltered(turf/T, wind_from = 0)
	return wildlife_shelter_score(T, wind_from) > 0

// Species whose climate is at the visitor or at the edge of the spawn ring,
// weighted by seasonal and thermal migration when active.
/datum/on_demand_population/land_wildlife/kinds_near(turf/V)
	var/list/climates = list()
	for (var/turf/T in list(V, locate(V.x + ring_max, V.y, V.z), locate(V.x - ring_max, V.y, V.z), locate(V.x, V.y + ring_max, V.z), locate(V.x, V.y - ring_max, V.z)))
		var/area/A = get_area(T)
		if (A && A.climate)
			climates[A.climate] = TRUE
	var/temp_c = null
#ifdef CORE_HAS_ENV_WEATHER
	if (isturf(V))
		temp_c = env_weather_temp_c_at(V)
#endif
	. = list()
	for (var/datum/on_demand_kind/land/K in kinds())
		if (K.species.target <= 0 || !map.wild_here(K.species))
			continue
		var/matched = FALSE
		for (var/climate in K.species.biomes)
			if (climates[climate])
				matched = TRUE
				break
		if (!matched)
			continue
		var/weight = land_wildlife_migration_weight(K.species, temp_c)
		for (var/i = 1, i <= weight, i++)
			. += K

/datum/on_demand_population/land_wildlife/site_ok(turf/T, datum/on_demand_kind/land/K)
	if (!T || ecology_habitat_error(T, K.species.biomes, K.species.grounds))
		return FALSE
	if (!map.wild_site(T, K.species))
		return FALSE
	// Avoid exposed open-sky turfs during extreme storms, preferring canopy or sheltered ground.
	if (weather_at(T) == WEATHER_EXTREME && !wildlife_turf_sheltered(T, weather_wind_dir_at(T)))
		if (prob(LAND_WILD_STORM_AVOID))
			return FALSE
	// Settled and busy ground stays clear of wildlife, as before.
	if (ecology_spawner && ecology_spawner.heatmap)
		var/datum/ecology_activity_heatmap/H = ecology_spawner.heatmap
		var/pressure = H.pressure(round(world.time / 10), ecology_cell_row(T), H.epoch)
		if (!isnull(pressure) && pressure > LAND_WILD_QUIET_PRESSURE)
			return FALSE
	if (animal_spot_crowded(T, K.herd_max))
		return FALSE
	var/refusal = land_wildlife_hunt_refusal(T)
	return !(refusal && prob(refusal))

/datum/on_demand_population/land_wildlife/make_animal(datum/on_demand_kind/land/K, turf/T, index)
	var/list/types = K.species.spawn_types
	var/path = types[((index - 1) % types.len) + 1]
	var/mob/living/simple_animal/A = new path(T)
	if (istype(A))
		A.make_wild()
	return A

/datum/on_demand_population/land_wildlife/spawned(mob/living/simple_animal/A, datum/on_demand_kind/K)
	if (istype(A))
		A.on_demand_transient = TRUE

/datum/on_demand_population/land_wildlife/cycle(list/visitors = null)
	if (ready() && !adopted)
		adopt_standing_wildlife()
	return ..(visitors)

// Once per world start: animals loaded from a save or placed by the map that
// are plainly wild (an ecology species, no owner, a domestic kind still wild,
// out in the open) become temporary like the ones this population spawns.
/// Marks existing wild animals as on demand spawns. Returns how many were adopted.
/datum/on_demand_population/land_wildlife/proc/adopt_standing_wildlife()
	adopted = TRUE
	. = 0
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (A.on_demand_transient || !land_wildlife_adoptable(A))
			continue
		A.on_demand_transient = TRUE
		.++
	npc_lod_drop_wildlife()
	if (.)
		log_game("Ecology: [.] standing wild animals now live on demand.")

/// Returns TRUE when A is a wild land animal that can be adopted as an on demand spawn.
/proc/land_wildlife_adoptable(mob/living/simple_animal/A)
	if (!ecology_wild_animal(A) || A.someones_animal() || animal_kept_untamed(A.type))
		return FALSE
	if (istype(A, /mob/living/simple_animal/hostile/human))
		return FALSE
	if (!isturf(A.loc) || !ecology_outdoor_climate(A.loc))
		return FALSE
	return ecology_species_for_type(A.type) ? TRUE : FALSE

// ---- Hunting memory ----
// "z:bx:by" -> list(kills, world.time of the last kill). Lazy; never saved.
var/global/list/land_wildlife_hunted = null

/// Returns the hunting block key of turf T.
/proc/land_wildlife_hunt_key(turf/T)
	return "[T.z]:[round((T.x - 1) / LAND_WILD_HUNT_BLOCK)]:[round((T.y - 1) / LAND_WILD_HUNT_BLOCK)]"

// Kills still remembered in T's part of the map.
/// Returns how many recent kills were made in the hunting block of T, decayed over time.
/proc/land_wildlife_hunt_kills(turf/T)
	if (!T || !land_wildlife_hunted)
		return 0
	var/key = land_wildlife_hunt_key(T)
	var/list/entry = land_wildlife_hunted[key]
	if (!entry)
		return 0
	var/kills = entry[1] - round((world.time - entry[2]) / LAND_WILD_HUNT_RECOVERY)
	if (kills <= 0)
		land_wildlife_hunted -= key
		return 0
	return kills

/// Returns the chance that spawning near T is refused because of recent hunting.
/proc/land_wildlife_hunt_refusal(turf/T)
	return min(LAND_WILD_HUNT_MAX_REFUSAL, land_wildlife_hunt_kills(T) * LAND_WILD_HUNT_REFUSAL)

// Called from wildlife_deaths.record: people killed a temporary wild animal.
/// Records a kill of A by people in its hunting block. Returns TRUE when it was counted.
/proc/land_wildlife_record_kill(mob/living/simple_animal/A, cause)
	if (cause != "people" || !A.on_demand_transient)
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	if (!land_wildlife_hunted)
		land_wildlife_hunted = list()
	var/kills = land_wildlife_hunt_kills(T)
	land_wildlife_hunted[land_wildlife_hunt_key(T)] = list(kills + 1, world.time)
	return TRUE

// ---- Traps ----
// Trap lines roll their catches when someone looks, and the animals around
// them only exist while someone is near. On wildlife ground away from
// settlements a trap counts one unseen animal, unless the area is hunted out.
/// Returns 1 when T may hold unseen game, or 0 when it has been hunted out or is not suitable.
/proc/land_wildlife_unseen_game(turf/T)
	if (!T || !land_wildlife_on_demand() || !ecology_outdoor_climate(T) || !ecology_ground(T))
		return 0
	return land_wildlife_hunt_kills(T) >= 3 ? 0 : 1

#undef LAND_WILD_HUNT_BLOCK
#undef LAND_WILD_HUNT_RECOVERY
#undef LAND_WILD_HUNT_REFUSAL
#undef LAND_WILD_HUNT_MAX_REFUSAL
#undef LAND_WILD_QUIET_PRESSURE
#undef LAND_WILD_COLD_TEMP_C
#undef LAND_WILD_WARM_TEMP_C
#undef LAND_WILD_MAX_WEIGHT
#undef LAND_WILD_STORM_AVOID
