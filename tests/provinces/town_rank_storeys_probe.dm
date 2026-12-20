// Native probe: the town rank checks on a land of storeys (province_ranks.dm).
// A land of storeys has one level, so the watchtower (rank 3) and the murder
// hole over a gate (rank 4) are looked for on the storeys over the ground, and
// what stands on another storey is no part of the wall ring.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/provinces/town_rank_storeys_probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 40
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean/town_rank_probe

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/area/caribbean/town_rank_probe
	location = AREA_OUTSIDE
	climate = "temperate"

/obj/map_metadata/town_rank_probe/New()
	map = src

var/town_rank_failures = 0
var/town_rank_runtime = FALSE

/world/Error(exception/e)
	town_rank_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/town_rank_check(ok, label)
	if (!ok)
		town_rank_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/town_rank_probe
		map.storeys_replace_levels = TRUE
		building_collapse_running = TRUE
		town_rank_checks()
	catch(var/exception/e)
		town_rank_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = town_rank_failures, "runtime_error" = town_rank_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/town_rank_roof(x, y)
	var/turf/T = locate(x, y, 1)
	new /obj/roof/wood(T)
	return storey_roof_top_lay(T)

/proc/town_rank_checks()
	town_rank_check(world.byond_version == 516 && world.byond_build == 1693, "pinned native engine")
	town_rank_check(!multiz_level_above(1), "the land has no level above")
	var/turf/gate = locate(10, 10, 1)
	var/list/gates = list(gate)
	town_rank_check(!province_watchtower(gates), "bare ground: no watchtower")

	// A roofed room beside the gate: its walkable roof is not a tower room.
	var/turf/tower = locate(14, 10, 1)
	var/obj/structure/loft/built/roof_top/top = town_rank_roof(14, 10)
	town_rank_check(top && top.storey == 1 && province_indoors(tower), "a roof lays its rooftop and makes the tile indoors")
	town_rank_check(!province_roofed_storey(tower) && !province_watchtower(gates), "a one-storey house with a walkable roof is no watchtower")

	// A cellar under it is no upper floor either.
	var/obj/structure/loft/cellar/dug = new(tower)
	town_rank_check(dug.storey == -1 && !province_watchtower(gates), "a cellar is no watchtower")

	// A floor laid under the roof is: the rooftop goes up over it.
	var/obj/structure/loft/built/floor = storey_migration_piece(tower, /obj/structure/loft/built, 1)
	storey_roof_top_fit(tower)
	town_rank_check(floor.storey == 1 && top.storey == 2, "a loft floor under the roof lifts the rooftop")
	town_rank_check(province_roofed_storey(tower) && province_watchtower(gates), "a roofed upper floor 4 tiles from the gate is a watchtower")

	// Within 10 tiles of a gate, not further.
	town_rank_check(province_watchtower(list(locate(24, 10, 1))), "10 tiles away still counts")
	town_rank_check(!province_watchtower(list(locate(25, 10, 1))), "11 tiles away does not")
	town_rank_check(province_watchtower(list(locate(25, 10, 1), gate)), "any gate in range will do")

	// A loft wall alone, and a loft open to the sky, are not roofed floors.
	var/turf/open = locate(34, 16, 1)
	var/list/far_gates = list(locate(34, 12, 1))
	var/obj/structure/loft/built/bare = storey_migration_piece(open, /obj/structure/loft/built, 1)
	town_rank_check(!province_indoors(open) && !province_watchtower(far_gates), "an upper floor open to the sky is no watchtower")
	qdel(bare)
	town_rank_roof(34, 16)
	var/obj/structure/loft/built/wall = storey_migration_piece(open, /obj/structure/loft/built, 1)
	wall.blocks = TRUE
	town_rank_check(!province_watchtower(far_gates), "a wall up there without a floor is no watchtower")
	wall.blocks = FALSE
	town_rank_check(province_watchtower(far_gates), "the same piece as a floor is")

	// Rank 4: a murder hole over the gateway is one cut in a storey's floor.
	town_rank_check(province_strong_gates(gates) == 0, "a plain gate is not strong")
	var/obj/structure/murder_hole/hole = new(get_step(gate, NORTH))
	town_rank_check(province_strong_gates(gates) == 0, "a murder hole lying on the ground is not above the gate")
	hole.storey_fitting_put(1)
	town_rank_check(storey_of(hole) == 1 && province_strong_gates(gates) == 1, "a murder hole in the storey over the gateway makes the gate strong")
	var/turf/gate2 = locate(10, 4, 1)
	town_rank_check(province_strong_gates(list(gate, gate2)) == 1, "the second gate still needs its own")
	var/obj/structure/murder_hole/low = new(gate2)
	low.storey_fitting_put(-1)
	town_rank_check(province_strong_gates(list(gate, gate2)) == 1, "a murder hole in a cellar under the gate does not count")
	new /obj/structure/castle_gate/portcullis(get_step(gate2, EAST))
	town_rank_check(province_strong_gates(list(gate, gate2)) == 2, "a portcullis beside the gate still does")

	// The ring: only what stands on the ground is a gate or a wall.
	var/turf/ring = locate(4, 16, 1)
	var/obj/structure/simple_door/door = new /obj/structure/simple_door/key_door/anyone/wood(ring)
	town_rank_check(province_ring_door(ring) == door, "a door on the ground is a gate")
	door.storey_fitting = 1
	town_rank_check(isnull(province_ring_door(ring)), "a door up on a storey is not")
	door.storey_fitting = -1
	town_rank_check(isnull(province_ring_door(ring)), "nor is a cellar door")
	var/turf/ring2 = locate(6, 16, 1)
	var/obj/structure/barricade/fence = new /obj/structure/barricade/stone_h(ring2)
	town_rank_check(province_ring_wall(ring2) == fence, "a stone barricade on the ground is ring wall")
	fence.storey_fitting = 2
	town_rank_check(isnull(province_ring_wall(ring2)), "one built two storeys up is not")
