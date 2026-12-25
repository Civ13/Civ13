// Full-source probe: tile lookups observe storeys (storey_world_queries.dm
// storey_contents/storey_locate). Someone up on a loft does not stand on the
// trapdoor below, lie on the operating table below or block a closet below,
// and a closet, cable or table on one storey does not count for the other.

/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_traps_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_traps_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_traps_probe

/obj/structure/storey_traps_probe_block
	density = TRUE
	anchored = TRUE

/mob/living/human/storey_traps_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/storey_traps_probe/proc/probe_bleed()
	return new /obj/effect/decal/cleanable/blood(loc)

/obj/structure/storey_traps_probe_maker
	anchored = TRUE

/obj/structure/storey_traps_probe_maker/proc/probe_make()
	return new /obj/item/weapon/paper(loc)

var/storey_traps_probe_checks = 0

/proc/storey_traps_probe_assert(ok, label)
	storey_traps_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_traps_probe_actor(tx, ty)
	var/mob/living/human/storey_traps_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.hygiene = HYGIENE_LEVEL_NORMAL
	H.persistence_owner_ckey = "sleeper"
	return H


/proc/storey_traps_probe_run()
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
	map = new /obj/map_metadata/storey_traps_probe
	storey_traps_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	for (var/x in 8 to 14)
		for (var/y in 8 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	// A bear trap on open ground still catches someone walking there.
	var/obj/item/weapon/beartrap/control = new(locate(10, 7, 1))
	control.deployed = TRUE
	control.anchored = TRUE
	var/mob/living/human/storey_traps_probe/g = storey_traps_probe_actor(9, 7)
	g.Move(locate(10, 7, 1), EAST)
	storey_traps_probe_assert(!control.deployed, "ground_trap_catches_ground_walker")
	// Under a loft, a ground walker is still caught.
	var/obj/item/weapon/beartrap/under = new(locate(12, 9, 1))
	under.deployed = TRUE
	under.anchored = TRUE
	var/mob/living/human/storey_traps_probe/low = storey_traps_probe_actor(11, 9)
	low.Move(locate(12, 9, 1), EAST)
	storey_traps_probe_assert(get_turf(low) == locate(12, 9, 1) && !storey_of(low), "walked_under_the_loft")
	storey_traps_probe_assert(!under.deployed, "trap_under_loft_catches_ground_walker")
	// Someone walking across the loft above a ground trap is not caught.
	var/obj/item/weapon/beartrap/trap = new(locate(10, 10, 1))
	trap.deployed = TRUE
	trap.anchored = TRUE
	var/mob/living/human/storey_traps_probe/up = storey_traps_probe_actor(9, 10)
	up.loft_board(loft_at(locate(9, 10, 1), 1))
	storey_traps_probe_assert(storey_of(up) == 1, "boarded_the_loft")
	var/hp = up.getBruteLoss()
	up.loft_step(EAST, 1)
	storey_traps_probe_assert(get_turf(up) == locate(10, 10, 1) && storey_of(up) == 1, "walked_on_the_loft")
	storey_traps_probe_assert(trap.deployed, "ground_trap_left_alone_by_loft_walker")
	storey_traps_probe_assert(up.getBruteLoss() == hp, "loft_walker_unhurt")
	// A mine on the ground under the loft stays put for the loft walker too.
	var/obj/item/mine/M = new(locate(11, 10, 1))
	M.anchored = TRUE
	up.loft_step(EAST, 1)
	storey_traps_probe_assert(get_turf(up) == locate(11, 10, 1), "walked_over_the_mine")
	storey_traps_probe_assert(!M.triggered, "ground_mine_left_alone_by_loft_walker")
	// A shovel used up on the loft can't dig the ground under it.
	var/obj/item/weapon/material/shovel/spade = new(locate(11, 10, 1))
	storey_traps_probe_assert(spade.dig_refusal(up, get_turf(up), "Grave") == "Only on the ground", "no_grave_dug_from_the_loft")
	storey_traps_probe_assert(isnull(spade.dig_refusal(g, get_turf(g), "Grave")) || spade.dig_refusal(g, get_turf(g), "Grave") != "Only on the ground", "ground_digger_not_refused_for_storey")
	storey_traps_notes["checks"] = storey_traps_probe_checks

var/list/storey_traps_notes = list()

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_traps_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("error" = error, "notes" = storey_traps_notes, "byond_build" = byond_build)), "receipt.json")
	text2file(error ? "FAIL [error]" : "DONE", "result.txt")
	del(world)
