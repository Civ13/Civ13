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
	if (eco_counted_loaded && eco_sim_owner)
		eco_sim_owner.record_claim(eco_zone_key, eco_species_key)
		eco_counted_loaded = FALSE
	eco_sim_owner = null
	eco_zone_key = null
	eco_species_key = null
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

/// Returns TRUE when this animal may be somebody's, so that a character that hunts leaves it alone: someone has a stake in it, or it is of a kind people keep without taming and the land did not bring it forth by itself.
/mob/living/simple_animal/proc/may_be_kept()
	return someones_animal() || hitched_cart || (!on_demand_transient && animal_kept_untamed(type))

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
var/global/eco_suppress_birth_inherit = FALSE

/// Makes this animal transient when a transient animal of the same species stands on its tile.
/mob/living/simple_animal/proc/on_demand_inherit_transient()
	if (eco_suppress_birth_inherit || on_demand_transient || !isturf(loc))
		return
	var/datum/ecology_species/mine = ecology_species_for_type(type)
	if (!mine)
		return
	for (var/mob/living/simple_animal/A in storey_contents(loc, src))
		if (A != src && A.stat != DEAD && A.on_demand_transient && ecology_species_for_type(A.type) == mine)
			on_demand_transient = TRUE
			eco_last_reachable_at = world.time
			if (A.eco_counted_loaded && A.eco_sim_owner && !eco_counted_loaded)
				eco_sim_owner = A.eco_sim_owner
				eco_zone_key = A.eco_zone_key
				eco_species_key = A.eco_species_key ? A.eco_species_key : mine.name
				eco_counted_loaded = TRUE
				eco_sim_owner.record_loaded_birth(eco_zone_key, eco_species_key)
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
	var/tmp/datum/eco_population_sim/sim = null
	var/tmp/list/loaded_animals = null
	var/tmp/reach_checks_left = ECO_REACH_CHECKS_PER_CYCLE
	var/tmp/reach_checks_run = 0

/datum/on_demand_population/land_wildlife/Destroy()
	if (ecology_spawner && ecology_spawner.active_sim == sim)
		ecology_spawner.active_sim = null
	if (sim)
		qdel(sim)
		sim = null
	if (loaded_animals)
		loaded_animals.Cut()
		loaded_animals = null
	kind_table = null
	kind_table_source = null
	return ..()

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
	return ..(A)

/// Returns TRUE when ground turf T is passable for land wildlife reachability checks.
/proc/eco_turf_passable(turf/T, mob/living/simple_animal/A = null)
	if (!isturf(T) || T.density)
		return FALSE
	if (istype(T, /turf/wall) || istype(T, /turf/sky/building/unformed))
		return FALSE
	if (istype(T, /turf/floor/beach/water/deep) && !T.iscovered() && !(A && A.can_cross_deep_water()))
		return FALSE
	if (istype(T, /turf/floor/broken_floor) && !T.iscovered() && !(A && A.flying))
		return FALSE
	for (var/atom/movable/O in T) // any storey: storey_route_other_storey() filters other storeys
		if (ismob(O) || !O.density || storey_route_other_storey(O))
			continue
		if (istype(O, /obj/structure/simple_door) || istype(O, /obj/structure/gate) || istype(O, /obj/structure/grille) || istype(O, /obj/structure/railing))
			continue
		if (istype(O, /obj/covers) && findtext("[O.type]", "door"))
			continue
		if (O.flags & ON_BORDER)
			continue
		return FALSE
	return TRUE

/// Returns TRUE when storey on turf T is passable for land wildlife reachability checks.
/proc/eco_storey_passable(turf/T, storey)
	if (!T)
		return FALSE
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks)
			return FALSE
		floor = L
	if (!floor)
		return FALSE
	for (var/obj/S in T) // any storey: storey_fitting checked below
		if (S.storey_fitting != storey || !S.density || (S.flags & ON_BORDER))
			continue
		if (istype(S, /obj/structure/simple_door) || istype(S, /obj/structure/gate) || istype(S, /obj/structure/grille) || istype(S, /obj/structure/railing))
			continue
		return FALSE
	return TRUE

/// Runs distance-guided best-first reachability from start to any visitor turf within max_nodes expansions.
/proc/eco_turf_reachable_by_any(turf/start, mob/living/simple_animal/A, list/visitors, max_nodes = ECO_REACH_MAX_NODES)
	if (!isturf(start) || !visitors || !visitors.len || max_nodes <= 0)
		return FALSE
	var/list/target_turfs = list()
	var/list/target_keys = list()
	var/start_storey = A ? storey_of(A) : 0
	var/has_storey_target = FALSE
	for (var/turf/V in visitors)
		if (!isturf(V) || V.z != start.z)
			continue
		target_turfs |= V
		var/found_mob = FALSE
		for (var/mob/living/M in V) // any storey: capture visitor's storey if present
			if (M.stat == DEAD)
				continue
			if (M.client || discord_play_session(M) || (M in agent_characters))
				var/vs = storey_of(M)
				if (vs)
					has_storey_target = TRUE
				target_keys["[V.x]:[V.y]:[vs]"] = TRUE
				found_mob = TRUE
		if (!found_mob)
			target_keys["[V.x]:[V.y]:0"] = TRUE
	if (!target_turfs.len)
		return FALSE

	var/start_key = "[start.x]:[start.y]:[start_storey]"
	if (target_keys[start_key])
		return TRUE

	var/check_storeys = (start_storey != 0 || has_storey_target) && length(loft_pieces)
	if ((start_storey != 0 || has_storey_target) && !length(loft_pieces))
		// Disconnected non-ground storey with no loft connectors at all.
		return FALSE

	var/minx = max(1, start.x - 64)
	var/maxx = min(world.maxx, start.x + 64)
	var/miny = max(1, start.y - 64)
	var/maxy = min(world.maxy, start.y + 64)

	var/list/node_turf = list()
	var/list/node_storey = list()
	var/list/g_score = list()
	var/list/closed = list()
	var/list/open_nodes = list()
	var/list/open_scores = list()

	node_turf[start_key] = start
	node_storey[start_key] = start_storey
	g_score[start_key] = 0
	open_nodes += start_key
	open_scores += 0

	var/expansions = 0
	while (open_nodes.len && expansions < max_nodes)
		var/cur_key = open_nodes[1]
		var/last_i = open_nodes.len
		if (last_i > 1)
			open_nodes[1] = open_nodes[last_i]
			open_scores[1] = open_scores[last_i]
			open_nodes.len = last_i - 1
			open_scores.len = last_i - 1
			var/idx = 1
			var/n = open_nodes.len
			while (TRUE)
				var/l = idx << 1
				if (l > n)
					break
				var/r = l + 1
				var/best = (r <= n && open_scores[r] < open_scores[l]) ? r : l
				if (open_scores[idx] <= open_scores[best])
					break
				open_nodes.Swap(idx, best)
				open_scores.Swap(idx, best)
				idx = best
		else
			open_nodes.len = 0
			open_scores.len = 0

		if (closed[cur_key])
			continue
		closed[cur_key] = TRUE
		if (target_keys[cur_key])
			return TRUE
		expansions++

		var/turf/cur_turf = node_turf[cur_key]
		var/cur_storey = node_storey[cur_key]
		var/cur_g = g_score[cur_key]

		if (check_storeys)
			for (var/obj/structure/loft_stairs/S in cur_turf) // any storey: S.from_storey == cur_storey checked below
				if (S.from_storey == cur_storey && !QDELETED(S) && storey_route_stairs_end(S, TRUE) && !storey_trapdoor_lid_refusal(S, TRUE))
					var/turf/ET = S.top_turf()
					if (ET && ET.z == start.z)
						var/ekey = "[ET.x]:[ET.y]:[S.storey]"
						if (!closed[ekey])
							var/eg = cur_g + 20
							if (isnull(g_score[ekey]) || eg < g_score[ekey])
								g_score[ekey] = eg
								node_turf[ekey] = ET
								node_storey[ekey] = S.storey
								var/best_eh = 999999
								for (var/turf/VT in target_turfs)
									var/dx = abs(ET.x - VT.x)
									var/dy = abs(ET.y - VT.y)
									var/h = max(dx, dy) * 10 + min(dx, dy) * 3
									if (h < best_eh)
										best_eh = h
								open_nodes += ekey
								open_scores += eg + best_eh * 2
								var/pidx = open_nodes.len
								while (pidx > 1)
									var/pp = pidx >> 1
									if (open_scores[pp] <= open_scores[pidx])
										break
									open_nodes.Swap(pp, pidx)
									open_scores.Swap(pp, pidx)
									pidx = pp
			if (cur_storey != 0)
				for (var/obj/structure/loft_stairs/S in range(1, cur_turf))
					if (S.storey == cur_storey && S.top_turf() == cur_turf && !QDELETED(S) && storey_route_stairs_end(S, FALSE) && !storey_trapdoor_lid_refusal(S, FALSE))
						var/turf/DT = get_turf(S)
						if (DT && DT.z == start.z)
							var/dkey = "[DT.x]:[DT.y]:[S.from_storey]"
							if (!closed[dkey])
								var/dg = cur_g + 20
								if (isnull(g_score[dkey]) || dg < g_score[dkey])
									g_score[dkey] = dg
									node_turf[dkey] = DT
									node_storey[dkey] = S.from_storey
									var/best_dh = 999999
									for (var/turf/VT in target_turfs)
										var/dx = abs(DT.x - VT.x)
										var/dy = abs(DT.y - VT.y)
										var/h = max(dx, dy) * 10 + min(dx, dy) * 3
										if (h < best_dh)
											best_dh = h
									open_nodes += dkey
									open_scores += dg + best_dh * 2
									var/didx = open_nodes.len
									while (didx > 1)
										var/dp = didx >> 1
										if (open_scores[dp] <= open_scores[didx])
											break
										open_nodes.Swap(dp, didx)
										open_scores.Swap(dp, didx)
										didx = dp

		for (var/d in alldirs)
			var/turf/N = get_step(cur_turf, d)
			if (!N || N.x < minx || N.x > maxx || N.y < miny || N.y > maxy)
				continue
			var/nkey = "[N.x]:[N.y]:[cur_storey]"
			if (closed[nkey])
				continue
			if (cur_storey == 0)
				if (!eco_turf_passable(N, A))
					continue
				if (d in cornerdirs)
					if (!eco_turf_passable(get_step(cur_turf, d & (NORTH|SOUTH)), A) || !eco_turf_passable(get_step(cur_turf, d & (EAST|WEST)), A))
						continue
			else
				if (storey_fitting_edge_blocks(cur_turf, N, cur_storey) || !eco_storey_passable(N, cur_storey))
					continue
				if (d in cornerdirs)
					var/turf/C1 = get_step(cur_turf, d & (NORTH|SOUTH))
					var/turf/C2 = get_step(cur_turf, d & (EAST|WEST))
					if (storey_fitting_edge_blocks(cur_turf, C1, cur_storey) || !eco_storey_passable(C1, cur_storey) || storey_fitting_edge_blocks(cur_turf, C2, cur_storey) || !eco_storey_passable(C2, cur_storey))
						continue
			var/ng = cur_g + ((d in cornerdirs) ? 14 : 10)
			if (!isnull(g_score[nkey]) && g_score[nkey] <= ng)
				continue
			g_score[nkey] = ng
			node_turf[nkey] = N
			node_storey[nkey] = cur_storey
			var/best_h = 999999
			for (var/turf/VT in target_turfs)
				var/dx = abs(N.x - VT.x)
				var/dy = abs(N.y - VT.y)
				var/h = max(dx, dy) * 10 + min(dx, dy) * 3
				if (h < best_h)
					best_h = h
			open_nodes += nkey
			open_scores += ng + best_h * 2
			var/pidx = open_nodes.len
			while (pidx > 1)
				var/pp = pidx >> 1
				if (open_scores[pp] <= open_scores[pidx])
					break
				open_nodes.Swap(pp, pidx)
				open_scores.Swap(pp, pidx)
				pidx = pp
	return FALSE

/datum/on_demand_population/land_wildlife/should_unload(mob/living/A, list/visitors, now, explicit_empty_visitors = FALSE)
	if (keep_anyway(A))
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return TRUE
	var/mob/living/simple_animal/SA = A
	if (ecology_visible_to_players(T, view_margin))
		if (istype(SA))
			SA.eco_last_reachable_at = now
		return FALSE
	if (!visitors || !visitors.len)
		if (explicit_empty_visitors)
			return TRUE
		if (!istype(SA))
			return TRUE
		return (now - SA.eco_last_reachable_at) >= ECO_UNWATCHED_GRACE
	if (unwatched(T, visitors))
		return TRUE
	if (!istype(SA))
		return FALSE
	if ((now - SA.eco_last_reachable_at) < ECO_BARRIER_INACTIVITY)
		return FALSE
	if (reach_checks_left <= 0)
		return FALSE
	reach_checks_left--
	reach_checks_run++
	if (eco_turf_reachable_by_any(T, SA, visitors, ECO_REACH_MAX_NODES))
		SA.eco_last_reachable_at = now
		return FALSE
	return TRUE

/datum/on_demand_population/land_wildlife/prepare_unload(mob/living/A)
	var/mob/living/simple_animal/SA = A
	if (!istype(SA))
		return
	SA.eco_unloading = TRUE
	if (SA.eco_counted_loaded && SA.eco_sim_owner)
		SA.eco_sim_owner.record_unload(SA.eco_zone_key, SA.eco_species_key)
		SA.eco_counted_loaded = FALSE
	SA.ecology_hold_still()
	walk(SA, 0)
	SA.npc_subtile_stop_pursuit()
	SA.npc_subtile_stop_flee()
	SA.npc_subtile_stop_follow()
	SA.npc_subtile_stop_pet_walk()
	SA.npc_subtile_stop_wild_walk()
	SA.LoseTarget()
	SA.stop_feeding()
	SA.end_food_distraction()
	SA.npc_set_following(null)
	SA.stop_pulling()
	if (islist(SA.found_path))
		SA.found_path.Cut()
	else
		SA.found_path = list()
	SET_WEAK_ON(SA, provoked_by, null)
	SET_WEAK_ON(SA, chase_target, null)
	SET_WEAK_ON(SA, chase_given_up_on, null)
	SA.lastattacker = null
	SA.LAssailant = null
	SA.target_obj = null
	SA.eco_sim_owner = null
	SA.eco_zone_key = null
	SA.eco_species_key = null
	if (loaded_animals)
		loaded_animals -= SA

/// Prunes dead, deleted, or claimed entries from loaded_animals and reconciles counters.
/datum/on_demand_population/land_wildlife/proc/prune_loaded_animals()
	if (!loaded_animals)
		loaded_animals = list()
		return
	var/list/keep = list()
	for (var/mob/living/simple_animal/A in loaded_animals)
		if (!istype(A) || QDELETED(A))
			continue
		if (A.stat == DEAD)
			if (A.eco_counted_loaded && !A.eco_unloading && A.eco_sim_owner)
				A.eco_sim_owner.record_loaded_removed(A.eco_zone_key, A.eco_species_key, TRUE)
				A.eco_counted_loaded = FALSE
			A.eco_sim_owner = null
			continue
		if (A.client || !A.on_demand_temporary())
			continue
		keep += A
	loaded_animals = keep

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
		A.eco_last_reachable_at = world.time

/datum/on_demand_population/land_wildlife/cycle(list/visitors = null)
	if (!mob_root || !ready())
		last_report = "not running here"
		return 0
	var/explicit_empty_visitors = !isnull(visitors) && !visitors.len
	if (isnull(visitors))
		visitors = visitors()
	var/now = world.time
	if (!sim)
		sim = new /datum/eco_population_sim()
	if (!loaded_animals)
		loaded_animals = list()
	if (ecology_spawner)
		if (sim.synced_indexed_at != ecology_spawner.indexed_at)
			sim.rebuild_from_index(ecology_spawner)
		ecology_spawner.active_sim = sim

	prune_loaded_animals()
	if (!adopted)
		adopt_standing_wildlife()

	var/unindexed = streamed_ground || !ecology_spawner || !ecology_spawner.habitat_cells || !ecology_spawner.habitat_cells.len
	if (unindexed && visitors.len)
		var/list/sp_list = ecology_spawner ? ecology_spawner.species : null
		for (var/turf/V in visitors)
			if (isturf(V) && !sim.zone_for_turf(V))
				sim.ensure_zone_at(V, sp_list)

	sim.step_slice(now)

	reach_checks_left = ECO_REACH_CHECKS_PER_CYCLE
	reach_checks_run = 0

	var/list/counts = list()
	var/list/alive = list()
	var/removed = 0
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (!istype(A, mob_root) || A.stat == DEAD || A.client || !owns(A))
			continue
		if (should_unload(A, visitors, now, explicit_empty_visitors))
			prepare_unload(A)
			qdel(A)
			removed++
			continue
		loaded_animals |= A
		counts[mob_kind_key(A)] += 1
		alive += A

	var/total = alive.len
	var/limit = cap()
	var/left = budget
	var/placed = 0
	var/zone_query_radius = ring_max + herd_range
	for (var/turf/V in shuffle(visitors.Copy()))
		if (left <= 0 || total >= limit)
			break
		var/list/near = list()
		for (var/mob/living/A in alive)
			if (A.z == V.z && get_dist(A, V) <= local_range)
				near[mob_kind_key(A)] += 1
				near["all"] += 1
		var/list/table = kinds_near(V)
		for (var/datum/on_demand_kind/land/K in shuffle(table.Copy()))
			if (left <= 0 || total >= limit)
				break
			var/key = kind_key(K)
			var/zone_avail = sim.available_for_visitor(V, K.name, zone_query_radius)
			var/deficit = min(K.herd_max - near[key], local_share - near["all"], kind_ceiling(K) - counts[key], limit - total, left, zone_avail)
			if (deficit <= 0)
				continue
			var/turf/site = find_site(K, V)
			if (!site)
				continue
			var/herd = min(deficit, rand(K.herd_min, K.herd_max))
			var/list/used = list()
			for (var/i = 1, i <= herd, i++)
				var/turf/T = site
				if (i > 1)
					T = null
					for (var/try_n = 1, try_n <= 8, try_n++)
						var/turf/C = locate(site.x + rand(-herd_range, herd_range), site.y + rand(-herd_range, herd_range), site.z)
						if (!C || (C in used) || !site_ok(C, K))
							continue
						var/occupied = FALSE
						for (var/mob/living/simple_animal/E in storey_contents(C, null))
							if (E.stat != DEAD && (E.on_demand_transient || istype(E, K.path)))
								occupied = TRUE
								break
						if (!occupied)
							T = C
							break
				if (!T)
					continue
				used += T
				var/datum/eco_zone_state/Z = sim.record_load(T, K.name, null, zone_query_radius)
				if (!Z)
					Z = sim.record_load(V, K.name, null, zone_query_radius)
				if (!Z)
					continue
				var/prev_suppress = eco_suppress_birth_inherit
				eco_suppress_birth_inherit = TRUE
				var/mob/living/simple_animal/A = null
				try
					A = make_animal(K, T, i)
				catch (var/exception/e)
					eco_suppress_birth_inherit = prev_suppress
					sim.record_unload(Z.key, K.name)
					throw e
				eco_suppress_birth_inherit = prev_suppress
				if (!A)
					sim.record_unload(Z.key, K.name)
					continue
				spawned(A, K)
				if (A.eco_counted_loaded)
					// Defensive fallback: reconcile exact prior zone/species if anything tagged A during make_animal().
					var/old_zone = A.eco_zone_key ? A.eco_zone_key : Z.key
					var/old_species = A.eco_species_key ? A.eco_species_key : K.name
					if (A.eco_sim_owner)
						A.eco_sim_owner.record_loaded_removed(old_zone, old_species, FALSE)
				A.eco_sim_owner = sim
				A.eco_zone_key = Z.key
				A.eco_species_key = K.name
				A.eco_counted_loaded = TRUE
				A.eco_last_reachable_at = now
				loaded_animals |= A
				alive += A
				counts[key] += 1
				near[key] += 1
				near["all"] += 1
				total++
				placed++
				left--
	last_report = "[total]/[limit] [name] around [visitors.len] visitor\s, +[placed] -[removed]"
	return placed

// Once per world start: animals loaded from a save or placed by the map that
// are plainly wild (an ecology species, no owner, a domestic kind still wild,
// out in the open) become temporary like the ones this population spawns.
/// Marks existing wild animals as on demand spawns. Returns how many were adopted.
/datum/on_demand_population/land_wildlife/proc/adopt_standing_wildlife()
	adopted = TRUE
	. = 0
	var/now = world.time
	for (var/mob/living/simple_animal/A in living_mob_list)
		if (A.on_demand_transient || !land_wildlife_adoptable(A))
			continue
		A.on_demand_transient = TRUE
		A.eco_last_reachable_at = now
		if (loaded_animals)
			loaded_animals |= A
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
	if (land_wildlife_hunt_kills(T) >= 3)
		return 0
	var/datum/eco_population_sim/S = ecology_spawner ? ecology_spawner.active_sim : null
	if (!S)
		var/datum/on_demand_population/land_wildlife/L = on_demand_population(/datum/on_demand_population/land_wildlife)
		if (L)
			S = L.sim
	if (S && S.zone_for_turf(T))
		return S.offworld_prey_near(T) > 0 ? 1 : 0
	return 1

#undef LAND_WILD_HUNT_BLOCK
#undef LAND_WILD_HUNT_RECOVERY
#undef LAND_WILD_HUNT_REFUSAL
#undef LAND_WILD_HUNT_MAX_REFUSAL
#undef LAND_WILD_QUIET_PRESSURE
#undef LAND_WILD_COLD_TEMP_C
#undef LAND_WILD_WARM_TEMP_C
#undef LAND_WILD_MAX_WEIGHT
#undef LAND_WILD_STORM_AVOID
