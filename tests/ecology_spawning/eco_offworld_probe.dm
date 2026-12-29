// Eco-style off-world wildlife simulation, proximity loading, reachability-based
// unloading, memory cleanup, and counter reconciliation checks (AC2, AC3).
/world
	hub = ""
	hub_password = ""
	maxx = 160
	maxy = 160
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/eco_ow_probe/New()
	return
/mob/living/human/eco_ow_observer/New()
	return
/mob/living/human/eco_ow_observer/update_icons()
	return
// The probe never runs AI or Life ticks from spawned animals, but registers
// them in the live registries so cleanup checks verify real unindexing.
/mob/living/simple_animal/deer/eco_ow_probe/New()
	deer_count |= src
	mob_list |= src
	register_living_mob(src)
	if (isturf(loc))
		npc_spatial_index_mob(src)
/mob/living/simple_animal/deer/eco_ow_herd_probe/New()
	deer_count |= src
	mob_list |= src
	register_living_mob(src)
	if (isturf(loc))
		npc_spatial_index_mob(src)
	on_runtime_spawn()
/mob/living/simple_animal/hostile/wolf/eco_ow_probe/New()
	wolf_count |= src
	mob_list |= src
	register_living_mob(src)
	if (isturf(loc))
		npc_spatial_index_mob(src)

var/eco_ow_failures = 0
var/eco_ow_runtime_error = FALSE
/proc/eco_ow_check(condition, label)
	if (!condition)
		eco_ow_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	eco_ow_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		processes.garbage = new
		processes.garbage.setup()
		map = new /obj/map_metadata/eco_ow_probe
		eco_ow_setup_world()
		eco_ow_offworld_sim_checks()
		eco_ow_proximity_loading_checks()
		eco_ow_unload_reachability_checks()
		eco_ow_memory_cleanup_checks()
		eco_ow_counter_accounting_checks()
		eco_ow_herd_zone_boundary_regression()
	catch(var/exception/e)
		eco_ow_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = eco_ow_failures, "runtime_error" = eco_ow_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/eco_ow_setup_world()
	for (var/z = 1, z <= world.maxz, z++)
		var/area/A = get_area(locate(1, 1, z))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	map.ecology_wildlife = TRUE
	map.ecology_on_demand = TRUE
	map.ecology_wildlife_cap = 450

/proc/eco_ow_clear_mobs()
	for (var/mob/living/simple_animal/A in living_mob_list.Copy())
		if (istype(A, /mob/living/simple_animal/deer) || istype(A, /mob/living/simple_animal/hostile/wolf))
			qdel(A)
	deer_count = list()
	wolf_count = list()

/proc/eco_ow_offworld_sim_checks()
	eco_ow_clear_mobs()
	// 1) Zero-instance off-world progression and largest-remainder rare species allocation.
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 40, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 40, 2, 3)
	var/datum/ecology_species/bear = new("black bear", list(/mob/living/simple_animal/hostile/bear/boar/black), 4, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 4, 1, 1)
	var/datum/ecology_species/wolf = new("wolf", list(/mob/living/simple_animal/hostile/wolf/eco_ow_probe), 10, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 10, 1, 2)
	E.species = list(deer, bear, wolf)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	// Populate 25 zones x 16 cells (400 habitat cells) so naive floor rounding would drop target=4 to 0.
	E.habitat_cells = list()
	var/list/hcells = list()
	for (var/cx = 1, cx <= 20, cx++)
		for (var/cy = 1, cy <= 20, cy++)
			hcells += list(list(1, cx, cy))
	E.habitat_cells["temperate|[ECO_GRASS]"] = hcells
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	for (var/i = 1, i <= 4, i++)
		P.cycle(list())
	eco_ow_check(living_mob_list.len == 0, "off-world simulation spawns zero mob instances when visitors are empty (got [living_mob_list.len])")
	var/datum/eco_population_sim/sim = P.sim
	var/bear_cap_sum = 0
	var/deer_cap_sum = 0
	for (var/k in sim.zone_keys)
		var/datum/eco_zone_state/Z = sim.zones[k]
		bear_cap_sum += Z.capacity["black bear"] || 0
		deer_cap_sum += Z.capacity["deer"] || 0
	eco_ow_check(bear_cap_sum == 4, "largest-remainder allocation preserves rare species target=4 across 25 zones (sum=[bear_cap_sum])")
	eco_ow_check(deer_cap_sum == 40, "largest-remainder allocation matches common species target=40 across 25 zones (sum=[deer_cap_sum])")
	qdel(P)
	E.stop()
	ecology_spawner = null

	// 2) Herbivore regrowth toward capacity (standalone sim).
	var/datum/eco_population_sim/reg_sim = new
	var/datum/ecology_species/s_deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 20, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 20, 2, 3)
	reg_sim.sync_species_table(list(s_deer))
	var/datum/eco_zone_state/RZ = reg_sim.get_or_create_zone(1, 1, 1)
	RZ.dominant_climate = "temperate"
	RZ.habitat_tiles = 1024
	RZ.eligible_species = list("deer")
	RZ.capacity["deer"] = 20
	reg_sim.adjust_offworld(RZ, "deer", 4)
	for (var/i = 1, i <= 25, i++)
		reg_sim.step_zone(RZ, 1 MINUTE, 18)
	var/after_regrow = RZ.offworld["deer"]
	eco_ow_check(after_regrow > 4 && after_regrow <= 20, "herbivore off-world population regrows logistically toward capacity (4 -> [after_regrow])")
	qdel(reg_sim)

	// 3) Overgrazing lowers forage_health even under high pollution.
	var/datum/eco_population_sim/gr_sim = new
	var/datum/ecology_species/g_deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 40, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 40, 2, 3)
	gr_sim.sync_species_table(list(g_deer))
	var/datum/eco_zone_state/GZ = gr_sim.get_or_create_zone(1, 1, 1)
	GZ.dominant_climate = "temperate"
	GZ.habitat_tiles = 1024
	GZ.eligible_species = list("deer")
	GZ.capacity["deer"] = 10
	GZ.forage_health = 0.90
	GZ.pollution_avg = 80
	gr_sim.adjust_offworld(GZ, "deer", 30)
	gr_sim.step_zone(GZ, 2 MINUTES, 18)
	eco_ow_check(GZ.forage_health < 0.90, "overgrazing reduces forage_health even under high pollution ([GZ.forage_health])")
	qdel(gr_sim)

	// 4) Pollution lowers carrying capacity and equilibrium population.
	var/datum/eco_population_sim/pol_sim = new
	var/datum/ecology_species/p_deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 50, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 50, 2, 3)
	pol_sim.sync_species_table(list(p_deer))
	var/datum/eco_zone_state/Z_clean = pol_sim.get_or_create_zone(1, 1, 1)
	var/datum/eco_zone_state/Z_dirty = pol_sim.get_or_create_zone(1, 4, 4)
	for (var/datum/eco_zone_state/Z in list(Z_clean, Z_dirty))
		Z.dominant_climate = "temperate"
		Z.habitat_tiles = 1024
		Z.eligible_species = list("deer")
		Z.capacity["deer"] = 20
		pol_sim.adjust_offworld(Z, "deer", 18)
	Z_clean.pollution_avg = 0
	Z_dirty.pollution_avg = 45
	for (var/i = 1, i <= 30, i++)
		pol_sim.step_zone(Z_clean, 1 MINUTE, 18)
		pol_sim.step_zone(Z_dirty, 1 MINUTE, 18)
	eco_ow_check(Z_dirty.offworld["deer"] < Z_clean.offworld["deer"], "pollution reduces carrying capacity/population (clean=[Z_clean.offworld["deer"]], dirty=[Z_dirty.offworld["deer"]])")
	qdel(pol_sim)

	// 5) Predator-prey growth/predation and predator starvation when prey is zero.
	var/datum/eco_population_sim/pp_sim = new
	var/datum/ecology_species/pp_deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 60, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 60, 2, 3)
	var/datum/ecology_species/pp_wolf = new("wolf", list(/mob/living/simple_animal/hostile/wolf/eco_ow_probe), 20, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 20, 1, 2)
	pp_sim.sync_species_table(list(pp_deer, pp_wolf))
	var/datum/eco_zone_state/Z_prey_only = pp_sim.get_or_create_zone(1, 1, 1)
	var/datum/eco_zone_state/Z_pred_prey = pp_sim.get_or_create_zone(1, 3, 3)
	var/datum/eco_zone_state/Z_starve = pp_sim.get_or_create_zone(1, 5, 5)
	for (var/datum/eco_zone_state/Z in list(Z_prey_only, Z_pred_prey, Z_starve))
		Z.dominant_climate = "temperate"
		Z.habitat_tiles = 1024
		Z.eligible_species = list("deer", "wolf")
		Z.capacity["deer"] = 25
		Z.capacity["wolf"] = 10
	pp_sim.adjust_offworld(Z_prey_only, "deer", 20)
	pp_sim.adjust_offworld(Z_pred_prey, "deer", 20)
	pp_sim.adjust_offworld(Z_pred_prey, "wolf", 2)
	pp_sim.adjust_offworld(Z_starve, "wolf", 6)
	for (var/i = 1, i <= 20, i++)
		pp_sim.step_zone(Z_prey_only, 1 MINUTE, 18)
		pp_sim.step_zone(Z_pred_prey, 1 MINUTE, 18)
		pp_sim.step_zone(Z_starve, 1 MINUTE, 18)
	eco_ow_check(Z_pred_prey.offworld["wolf"] > 2, "predators grow off-world when prey biomass is abundant (2 -> [Z_pred_prey.offworld["wolf"]])")
	eco_ow_check(Z_pred_prey.offworld["deer"] < Z_prey_only.offworld["deer"], "predation reduces off-world prey relative to predator-free zone ([Z_pred_prey.offworld["deer"]] < [Z_prey_only.offworld["deer"]])")
	eco_ow_check(Z_starve.offworld["wolf"] < 6 && pp_sim.total_offworld_deaths > 0, "predators suffer starvation attrition when prey is zero (6 -> [Z_starve.offworld["wolf"]], deaths=[pp_sim.total_offworld_deaths])")
	qdel(pp_sim)

	// 6) Inter-zone migration conserves global_species_total.
	var/datum/eco_population_sim/mig_sim = new
	var/datum/ecology_species/m_deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 24, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 24, 2, 3)
	mig_sim.sync_species_table(list(m_deer))
	var/datum/eco_zone_state/MZ_src = mig_sim.get_or_create_zone(1, 1, 1)
	var/datum/eco_zone_state/MZ_dst = mig_sim.get_or_create_zone(1, 2, 1)
	for (var/datum/eco_zone_state/Z in list(MZ_src, MZ_dst))
		Z.dominant_climate = "temperate"
		Z.habitat_tiles = 1024
		Z.eligible_species = list("deer")
		Z.capacity["deer"] = 12
	MZ_src.forage_health = 0.25
	MZ_dst.forage_health = 1.0
	mig_sim.adjust_offworld(MZ_src, "deer", 12)
	mig_sim.adjust_offworld(MZ_dst, "deer", 2)
	var/global_before = mig_sim.global_species_total["deer"]
	mig_sim.step_zone(MZ_src, 30 SECONDS, 18)
	eco_ow_check(mig_sim.total_offworld_migrations > 0 && MZ_dst.offworld["deer"] > 2 && MZ_src.offworld["deer"] < 12, "disturbed/overgrazed zone migrates population to quiet neighbor (src=[MZ_src.offworld["deer"]], dst=[MZ_dst.offworld["deer"]], migrated=[mig_sim.total_offworld_migrations])")
	eco_ow_check(mig_sim.global_species_total["deer"] == global_before + mig_sim.total_offworld_births - mig_sim.total_offworld_deaths, "inter-zone migration conserves global_species_total ([mig_sim.global_species_total["deer"]] == [global_before])")
	qdel(mig_sim)

/proc/eco_ow_proximity_loading_checks()
	eco_ow_clear_mobs()
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 10, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 10, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	var/datum/eco_population_sim/sim = new
	sim.sync_species_table(list(deer))
	sim.synced_indexed_at = E.indexed_at
	// Seed zone 1:1:1 (1..32 x 1..32) with 5 deer; leave 1:4:4 (97..128) and all surrounding zones at 0.
	for (var/zx = 1, zx <= 5, zx++)
		for (var/zy = 1, zy <= 5, zy++)
			var/datum/eco_zone_state/Z = sim.get_or_create_zone(1, zx, zy)
			Z.dominant_climate = "temperate"
			Z.habitat_tiles = 1024
			Z.eligible_species = list("deer")
			Z.capacity["deer"] = 10
			Z.offworld["deer"] = 0
	var/datum/eco_zone_state/Z1 = sim.zones["1:1:1"]
	sim.adjust_offworld(Z1, "deer", 5)
	P.sim = sim

	var/turf/V = locate(16, 16, 1)
	var/mob/living/human/eco_ow_observer/obs = new(V)
	agent_characters += obs

	var/placed = 0
	for (var/i = 1, i <= 6 && placed < 2, i++)
		placed += P.cycle(list(V))

	var/loaded_count = Z1.loaded["deer"] || 0
	var/offworld_rem = Z1.offworld["deer"] || 0
	eco_ow_check(placed > 0 && loaded_count == placed && offworld_rem == 5 - placed, "proximity loading transfers offworld -> loaded 1:1 (placed=[placed], offworld=[offworld_rem], loaded=[loaded_count])")

	var/out_of_view = TRUE
	var/in_ring = TRUE
	for (var/mob/living/simple_animal/deer/eco_ow_probe/D in living_mob_list)
		if (ecology_visible_to_players(get_turf(D), P.view_margin))
			out_of_view = FALSE
		var/dist = get_dist(D, V)
		if (dist < P.ring_min - P.herd_range || dist > P.ring_max + P.herd_range)
			in_ring = FALSE
	eco_ow_check(out_of_view && in_ring, "proximity-loaded animals spawn outside view_margin within ring bounds")

	// Depleted zone check: visitor moves to (120, 120, 1) where all zones within reach have offworld == 0.
	agent_characters -= obs
	qdel(obs)
	P.cycle(list()) // unload previous
	var/turf/V_depleted = locate(120, 120, 1)
	// Ensure 1:1:1 is also zeroed or out of reach (dist from 120,120 to 32,32 is 88 > 33).
	var/placed_depleted = P.cycle(list(V_depleted))
	eco_ow_check(placed_depleted == 0, "zero animals spawn from depleted zone with offworld == 0 (got [placed_depleted])")

	qdel(P)
	E.stop()
	ecology_spawner = null
	eco_ow_clear_mobs()

/proc/eco_ow_spawn_tracked_deer(datum/on_demand_population/land_wildlife/P, turf/T, datum/eco_zone_state/Z)
	var/datum/eco_population_sim/sim = P.sim
	if (!Z.available_to_load("deer"))
		sim.adjust_offworld(Z, "deer", 1)
	sim.record_load(T, "deer", Z)
	var/mob/living/simple_animal/deer/eco_ow_probe/D = new(T)
	D.on_demand_transient = TRUE
	D.eco_sim_owner = sim
	D.eco_zone_key = Z.key
	D.eco_species_key = "deer"
	D.eco_counted_loaded = TRUE
	D.eco_last_reachable_at = world.time
	P.loaded_animals |= D
	return D

/proc/eco_ow_unload_reachability_checks()
	eco_ow_clear_mobs()
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 20, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 20, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	P.adopted = TRUE
	var/datum/eco_population_sim/sim = new
	sim.sync_species_table(list(deer))
	sim.synced_indexed_at = E.indexed_at
	var/datum/eco_zone_state/Z1 = sim.get_or_create_zone(1, 1, 1)
	Z1.dominant_climate = "temperate"
	Z1.habitat_tiles = 1024
	Z1.eligible_species = list("deer")
	Z1.capacity["deer"] = 20
	sim.adjust_offworld(Z1, "deer", 10)
	P.sim = sim
	P.loaded_animals = list()

	var/turf/V = locate(20, 20, 1)

	// 1) Beyond keep_range unloads immediately and restores offworld.
	var/saved_budget = P.budget
	P.budget = 0
	var/mob/living/simple_animal/deer/eco_ow_probe/D_far = eco_ow_spawn_tracked_deer(P, locate(100, 20, 1), Z1)
	var/off_before = Z1.offworld["deer"]
	P.cycle(list(V))
	eco_ow_check(QDELETED(D_far) && Z1.offworld["deer"] == off_before + 1 && (Z1.loaded["deer"] || 0) == 0, "animal beyond keep_range unloads immediately and restores offworld")

	// 2) Open-field at 30 tiles stays loaded past ECO_BARRIER_INACTIVITY.
	var/mob/living/simple_animal/deer/eco_ow_probe/D_open = eco_ow_spawn_tracked_deer(P, locate(50, 20, 1), Z1)
	D_open.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(!QDELETED(D_open) && P.reach_checks_run >= 1 && D_open.eco_last_reachable_at == world.time, "open-field animal at 30 tiles passes reachability and stays loaded")

	// 3) Player-penned behind fence + closed door stays loaded without altering tame_trust.
	var/list/pen_objs = list()
	for (var/px = 49, px <= 51, px++)
		for (var/py = 19, py <= 21, py++)
			if (px == 50 && py == 20)
				continue
			if (px == 49 && py == 20)
				var/obj/structure/simple_door/door = new(locate(px, py, 1))
				pen_objs += door
			else
				var/obj/structure/grille/fence/fence = new(locate(px, py, 1))
				pen_objs += fence
	D_open.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(!QDELETED(D_open) && D_open.tame_trust == 0 && D_open.on_demand_transient, "player-penned animal behind fence and closed door stays loaded")
	for (var/obj/O in pen_objs)
		qdel(O)

	// 4) Isolated by deep water moat past ECO_BARRIER_INACTIVITY unloads.
	var/list/moat = block(locate(48, 18, 1), locate(52, 22, 1))
	for (var/turf/MT in moat)
		if (MT.x == 48 || MT.x == 52 || MT.y == 18 || MT.y == 22)
			MT.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	D_open.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(QDELETED(D_open), "animal isolated by deep water moat unloads past ECO_BARRIER_INACTIVITY")
	for (var/turf/MT in moat)
		if (istype(MT, /turf/floor/beach/water/deep))
			MT.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

	// 5) Isolated by rockwall ring past ECO_BARRIER_INACTIVITY unloads.
	var/mob/living/simple_animal/deer/eco_ow_probe/D_rock = eco_ow_spawn_tracked_deer(P, locate(50, 20, 1), Z1)
	for (var/turf/MT in moat)
		if (MT.x == 48 || MT.x == 52 || MT.y == 18 || MT.y == 22)
			MT.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
	D_rock.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(QDELETED(D_rock), "animal isolated by rockwall past ECO_BARRIER_INACTIVITY unloads")

	// 6) view_margin protection: animal within view_margin of observer stays loaded even behind rockwall.
	var/mob/living/human/eco_ow_observer/obs = new(locate(46, 20, 1))
	agent_characters += obs
	var/mob/living/simple_animal/deer/eco_ow_probe/D_view = eco_ow_spawn_tracked_deer(P, locate(50, 20, 1), Z1)
	D_view.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(!QDELETED(D_view), "animal inside view_margin stays loaded despite rockwall isolation")
	agent_characters -= obs
	qdel(obs)
	qdel(D_view)
	for (var/turf/MT in moat)
		if (istype(MT, /turf/wall/rockwall))
			MT.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

	// 7) Isolated on disconnected storey (loft without stairs) past ECO_BARRIER_INACTIVITY unloads.
	var/turf/loft_t = locate(50, 20, 1)
	var/obj/structure/loft/L = new(loft_t)
	L.storey = 1
	var/mob/living/simple_animal/deer/eco_ow_probe/D_loft = eco_ow_spawn_tracked_deer(P, loft_t, Z1)
	D_loft.loft_floor = L
	D_loft.eco_last_reachable_at = world.time - ECO_BARRIER_INACTIVITY - 10
	P.cycle(list(V))
	eco_ow_check(QDELETED(D_loft), "animal isolated on disconnected storey without stairs unloads past ECO_BARRIER_INACTIVITY")
	qdel(L)

	// 8) Claimed/tamed and recent combat animals stay loaded even with empty visitors.
	var/mob/living/simple_animal/deer/eco_ow_probe/D_claimed = eco_ow_spawn_tracked_deer(P, locate(50, 20, 1), Z1)
	D_claimed.tame_trust = 1
	var/mob/living/simple_animal/deer/eco_ow_probe/D_combat = eco_ow_spawn_tracked_deer(P, locate(52, 20, 1), Z1)
	D_combat.eco_last_harmed_at = world.time
	P.cycle(list())
	eco_ow_check(!QDELETED(D_claimed) && !D_claimed.on_demand_transient, "claimed/tamed animal becomes permanent and stays loaded")
	eco_ow_check(!QDELETED(D_combat), "animal in recent combat grace stays loaded")
	qdel(D_claimed)
	D_combat.eco_last_harmed_at = 0

	// 9) Unwatched / AFK world (visitors = null when no active clients) unloads after ECO_UNWATCHED_GRACE.
	D_combat.eco_last_reachable_at = world.time
	P.cycle()
	eco_ow_check(!QDELETED(D_combat), "unwatched animal stays loaded before ECO_UNWATCHED_GRACE")
	D_combat.eco_last_reachable_at = world.time - ECO_UNWATCHED_GRACE - 1
	P.cycle()
	eco_ow_check(QDELETED(D_combat), "unwatched/AFK animal unloads after ECO_UNWATCHED_GRACE")

	P.budget = saved_budget
	qdel(P)
	E.stop()
	ecology_spawner = null
	eco_ow_clear_mobs()

/proc/eco_ow_cycle_unload_and_ref(datum/on_demand_population/land_wildlife/P, datum/eco_zone_state/Z, turf/T)
	var/mob/living/human/eco_ow_observer/dummy = new(locate(2, 2, 1))
	// Part 1: transient animal with path/chase/attacker refs unloads via P.cycle(list()).
	var/mob/living/simple_animal/deer/eco_ow_probe/A = eco_ow_spawn_tracked_deer(P, T, Z)
	A.found_path = list(T)
	A.chase_target = dummy
	A.chase_given_up_on = dummy
	A.lastattacker = dummy
	A.LAssailant = dummy
	A.target_obj = dummy
	var/ref_a = "\ref[A]"
	P.cycle(list())
	eco_ow_check(!(A in living_mob_list), "unloaded animal removed from living_mob_list")
	eco_ow_check(!(A in mob_list), "unloaded animal removed from mob_list")
	eco_ow_check(!(A in deer_count), "unloaded animal removed from deer_count")
	eco_ow_check(!npc_mob_spatial_pos || isnull(npc_mob_spatial_pos[A]), "unloaded animal removed from npc_mob_spatial_pos")
	eco_ow_check(islist(A.found_path) && !A.found_path.len, "unloaded animal cut found_path while preserving /list type")
	eco_ow_check(isnull(A.eco_sim_owner), "unloaded animal cleared eco_sim_owner")
	A = null

	// Part 2: prepare_unload + qdel clears following_ref, target_mob, and feeding_on as well.
	var/mob/living/simple_animal/deer/eco_ow_probe/B = eco_ow_spawn_tracked_deer(P, T, Z)
	B.npc_set_following(dummy)
	B.npc_set_combat_target(dummy)
	B.feeding_on = dummy
	B.found_path = list(T)
	var/ref_b = "\ref[B]"
	P.prepare_unload(B)
	qdel(B)
	eco_ow_check(isnull(B.following_ref), "unloaded animal cleared following_ref")
	eco_ow_check(isnull(B.target_mob), "unloaded animal cleared target_mob")
	eco_ow_check(isnull(B.feeding_on), "unloaded animal cleared feeding_on")
	eco_ow_check(islist(B.found_path) && !B.found_path.len, "prepare_unload cut found_path while preserving /list type")
	B = null
	qdel(dummy)
	return list(ref_a, ref_b)

/proc/eco_ow_gc_cycle_ref(datum/on_demand_population/land_wildlife/P, datum/eco_zone_state/Z, turf/T)
	var/mob/living/simple_animal/deer/eco_ow_probe/A = eco_ow_spawn_tracked_deer(P, T, Z)
	var/ref = "\ref[A]"
	A = null
	P.cycle(list())
	return ref

/proc/eco_ow_memory_cleanup_checks()
	eco_ow_clear_mobs()
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 20, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 20, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	P.adopted = TRUE
	var/datum/eco_population_sim/sim = new
	sim.sync_species_table(list(deer))
	sim.synced_indexed_at = E.indexed_at
	var/datum/eco_zone_state/Z = sim.get_or_create_zone(1, 1, 1)
	Z.dominant_climate = "temperate"
	Z.habitat_tiles = 1024
	Z.eligible_species = list("deer")
	Z.capacity["deer"] = 20
	sim.adjust_offworld(Z, "deer", 10)
	P.sim = sim
	P.loaded_animals = list()

	var/hard_before = processes.garbage.hard_dels
	var/list/single_refs = eco_ow_cycle_unload_and_ref(P, Z, locate(20, 20, 1))
	for (var/single_ref in single_refs)
		if (single_ref in processes.garbage.destroyed)
			processes.garbage.destroyed[single_ref] = world.time - 10000
	processes.garbage.fire()
	var/single_leaked = 0
	for (var/single_ref in single_refs)
		if (!isnull(locate(single_ref)))
			single_leaked++
	eco_ow_check(single_leaked == 0 && processes.garbage.hard_dels == hard_before, "unloaded animal with active refs collects cleanly with zero hard_dels")

	var/leaked = 0
	for (var/cycle_i = 1, cycle_i <= 20, cycle_i++)
		var/ref = eco_ow_gc_cycle_ref(P, Z, locate(20, 20, 1))
		if (ref in processes.garbage.destroyed)
			processes.garbage.destroyed[ref] = world.time - 10000
		processes.garbage.fire()
		if (!isnull(locate(ref)))
			leaked++
	eco_ow_check(leaked == 0 && processes.garbage.hard_dels == hard_before, "zero leaked references across 20 repeated load/unload cycles (leaked=[leaked], hard_dels=[processes.garbage.hard_dels - hard_before])")

	qdel(P)
	E.stop()
	ecology_spawner = null
	eco_ow_clear_mobs()

/proc/eco_ow_counter_accounting_checks()
	eco_ow_clear_mobs()
	wildlife_deaths.causes = list()
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_probe), 20, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 20, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	P.adopted = TRUE
	var/datum/eco_population_sim/sim = new
	sim.sync_species_table(list(deer))
	sim.synced_indexed_at = E.indexed_at
	var/datum/eco_zone_state/Z = sim.get_or_create_zone(1, 1, 1)
	Z.dominant_climate = "temperate"
	Z.habitat_tiles = 1024
	Z.eligible_species = list("deer")
	Z.capacity["deer"] = 20
	sim.adjust_offworld(Z, "deer", 5)
	P.sim = sim
	P.loaded_animals = list()

	// Load 2 animals (offworld 5 -> 3, loaded 0 -> 2, global = 5).
	var/mob/living/simple_animal/deer/eco_ow_probe/A1 = eco_ow_spawn_tracked_deer(P, locate(20, 20, 1), Z)
	var/mob/living/simple_animal/deer/eco_ow_probe/A2 = eco_ow_spawn_tracked_deer(P, locate(21, 20, 1), Z)
	eco_ow_check(Z.offworld["deer"] == 3 && Z.loaded["deer"] == 2 && sim.global_species_total["deer"] == 5, "load updates offworld=3, loaded=2, global=5")

	// Birth beside transient parent (offworld=3, loaded=3, global=6).
	var/mob/living/simple_animal/deer/eco_ow_probe/fawn = new(locate(20, 20, 1))
	fawn.on_demand_inherit_transient()
	eco_ow_check(fawn.on_demand_transient && fawn.eco_counted_loaded && Z.loaded["deer"] == 3 && sim.global_species_total["deer"] == 6, "birth beside transient parent increments loaded=3 and global=6")

	// Claiming A1 removes it from transient accounting (loaded=2, global=5).
	A1.tame_trust = 1
	eco_ow_check(A1.on_demand_claimed() && !A1.on_demand_transient && Z.loaded["deer"] == 2 && sim.global_species_total["deer"] == 5, "claim decrements loaded=2 and global=5")

	// Death of A2 decrements loaded once, and subsequent carcass Destroy() does not double-decrement.
	var/deaths_before = wildlife_deaths.causes["other"] || 0
	A2.death()
	eco_ow_check(Z.loaded["deer"] == 1 && sim.global_species_total["deer"] == 4 && (wildlife_deaths.causes["other"] || 0) == deaths_before + 1, "death decrements loaded=1, global=4, and records 1 wildlife_death")
	qdel(A2)
	eco_ow_check(Z.loaded["deer"] == 1 && sim.global_species_total["deer"] == 4, "carcass Destroy() does not double-decrement loaded or global")

	// Unloading remaining fawn returns loaded=0 -> offworld=4, global=4, and does NOT increment wildlife_deaths.
	var/deaths_after_kill = wildlife_deaths.causes["other"] || 0
	P.cycle(list())
	eco_ow_check(QDELETED(fawn) && Z.loaded["deer"] == 0 && Z.offworld["deer"] == 4 && sim.global_species_total["deer"] == 4, "unload reconciles loaded=0, offworld=4, global=4")
	eco_ow_check((wildlife_deaths.causes["other"] || 0) == deaths_after_kill, "unload does NOT increment wildlife_deaths")

	qdel(A1)
	qdel(P)
	E.stop()
	ecology_spawner = null
	eco_ow_clear_mobs()

/proc/eco_ow_herd_zone_boundary_regression()
	eco_ow_clear_mobs()
	var/datum/ecology_spawner/E = new
	var/datum/ecology_species/deer = new("deer", list(/mob/living/simple_animal/deer/eco_ow_herd_probe), 10, list("temperate"), ECO_GRASS | ECO_DIRT, 0, 10, 2, 3)
	E.species = list(deer)
	E.enabled = TRUE
	E.heatmap = new /datum/ecology_activity_heatmap(4096, 60, 1800, 0.25)
	E.indexed_at = world.time
	ecology_spawner = E

	var/datum/on_demand_population/land_wildlife/P = new
	P.adopted = TRUE
	var/datum/eco_population_sim/sim = new
	sim.sync_species_table(list(deer))
	sim.synced_indexed_at = E.indexed_at
	// Seed Z1 (1:1:1, x=1..32, y=1..32) = 1 and adjacent Z2 (1:2:1, x=33..64, y=1..32) = 1;
	// keep all other zones at 0 so herd>=2 spawning must draw 1 from Z1 and 1 from Z2
	// without false on_demand_inherit_transient() births or turf collisions.
	for (var/zx = 1, zx <= 5, zx++)
		for (var/zy = 1, zy <= 5, zy++)
			var/datum/eco_zone_state/Z = sim.get_or_create_zone(1, zx, zy)
			Z.dominant_climate = "temperate"
			Z.habitat_tiles = 1024
			Z.eligible_species = list("deer")
			Z.capacity["deer"] = 10
			Z.offworld["deer"] = 0
	var/datum/eco_zone_state/Z1 = sim.zones["1:1:1"]
	var/datum/eco_zone_state/Z2 = sim.zones["1:2:1"]
	sim.adjust_offworld(Z1, "deer", 1)
	sim.adjust_offworld(Z2, "deer", 1)
	P.sim = sim
	P.loaded_animals = list()

	// Place visitor near the Z1/Z2 boundary (x=18, y=16, z=1) so ring_min..ring_max reaches both Z1 and Z2.
	var/turf/V = locate(18, 16, 1)
	var/mob/living/human/eco_ow_observer/obs = new(V)
	agent_characters += obs

	var/placed = 0
	for (var/i = 1, i <= 10 && placed < 2, i++)
		placed += P.cycle(list(V))

	var/list/spawned_turfs = list()
	var/distinct_turfs = TRUE
	for (var/mob/living/simple_animal/deer/eco_ow_herd_probe/D in living_mob_list)
		var/turf/DT = get_turf(D)
		if (!DT || (DT in spawned_turfs))
			distinct_turfs = FALSE
		else
			spawned_turfs += DT

	eco_ow_check(placed == 2 && spawned_turfs.len == 2 && distinct_turfs, "herd spawning across Z1/Z2 boundary places 2 animals on distinct turfs (placed=[placed], turfs=[spawned_turfs.len])")
	eco_ow_check(sim.total_loaded_births == 0, "herd spawning suppresses false on_demand_inherit_transient births (total_loaded_births=[sim.total_loaded_births])")
	eco_ow_check(Z1.offworld["deer"] == 0 && Z1.loaded["deer"] == 1 && Z2.offworld["deer"] == 0 && Z2.loaded["deer"] == 1 && sim.global_species_total["deer"] == 2, "Z1 and Z2 maintain exact 1:1 offworld/loaded conservation (Z1=[Z1.offworld["deer"]]/[Z1.loaded["deer"]], Z2=[Z2.offworld["deer"]]/[Z2.loaded["deer"]], global=[sim.global_species_total["deer"]])")

	agent_characters -= obs
	qdel(obs)
	P.cycle(list())
	eco_ow_check(Z1.offworld["deer"] == 1 && (Z1.loaded["deer"] || 0) == 0 && Z2.offworld["deer"] == 1 && (Z2.loaded["deer"] || 0) == 0 && sim.global_species_total["deer"] == 2, "unloading boundary-split herd restores Z1/Z2 offworld=1, loaded=0, global=2")

	qdel(P)
	E.stop()
	ecology_spawner = null
	eco_ow_clear_mobs()
