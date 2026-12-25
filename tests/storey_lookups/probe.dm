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
	turf = /turf/floor/plating/storey_lookups_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_lookups_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_lookups_probe

/obj/structure/storey_lookups_probe_block
	density = TRUE
	anchored = TRUE

/mob/living/human/storey_lookups_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/storey_lookups_probe/proc/probe_bleed()
	return new /obj/effect/decal/cleanable/blood(loc)

/obj/structure/storey_lookups_probe_maker
	anchored = TRUE

/obj/structure/storey_lookups_probe_maker/proc/probe_make()
	return new /obj/item/weapon/paper(loc)

var/storey_lookups_probe_checks = 0

/proc/storey_lookups_probe_assert(ok, label)
	storey_lookups_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_lookups_probe_actor(tx, ty)
	var/mob/living/human/storey_lookups_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.hygiene = HYGIENE_LEVEL_NORMAL
	H.persistence_owner_ckey = "sleeper"
	return H


/proc/storey_lookups_probe_run()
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
	map = new /obj/map_metadata/storey_lookups_probe
	storey_lookups_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	for (var/x in 8 to 14)
		for (var/y in 8 to 12)
			new /obj/structure/loft(locate(x, y, 1))

	// storey_contents: only what shares the asker's storey.
	var/turf/T = locate(9, 9, 1)
	var/mob/living/human/storey_lookups_probe/up = storey_lookups_probe_actor(9, 9)
	up.loft_board(loft_at(T, 1))
	var/mob/living/human/storey_lookups_probe/down = storey_lookups_probe_actor(9, 9)
	storey_lookups_probe_assert(storey_of(up) == 1 && storey_of(down) == 0, "one_up_one_down")
	var/list/seen_down = list()
	for (var/mob/living/L in storey_contents(T, down))
		seen_down += L
	storey_lookups_probe_assert((down in seen_down) && !(up in seen_down), "ground_sees_ground_only")
	var/list/seen_up = list()
	for (var/mob/living/L in storey_contents(T, up))
		seen_up += L
	storey_lookups_probe_assert((up in seen_up) && !(down in seen_up), "loft_sees_loft_only")

	// A ground trapdoor under someone up on the loft is not stood on; under someone on the ground it is (canOpen refuses on both).
	var/turf/TT = locate(10, 10, 1)
	var/obj/structure/simple_door/key_door/anyone/trapdoor/trap = new(TT)
	var/mob/living/human/storey_lookups_probe/walker = storey_lookups_probe_actor(10, 10)
	walker.loft_board(loft_at(TT, 1))
	storey_lookups_probe_assert(!trapdoor_stood_on(trap), "loft_walker_not_on_ground_trapdoor")
	storey_lookups_probe_assert(!storey_locate(/mob/living, TT, trap), "nobody_on_the_trapdoors_storey")
	walker.loft_leave(null, "moved")
	storey_lookups_probe_assert(trapdoor_stood_on(trap) && storey_locate(/mob/living, TT, trap) == walker, "trapdoor_shut_under_ground_walker")

	// Operating table on the ground: nobody lying on it when the patient lies up on the loft.
	var/turf/OT = locate(11, 10, 1)
	var/obj/structure/optable/table = new(OT)
	var/mob/living/human/storey_lookups_probe/patient = storey_lookups_probe_actor(11, 10)
	patient.loft_board(loft_at(OT, 1))
	patient.lying = TRUE
	storey_lookups_probe_assert(!table.check_victim(), "optable_no_victim_from_loft")
	patient.loft_leave(null, "moved")
	patient.lying = TRUE
	storey_lookups_probe_assert(table.check_victim(), "optable_victim_on_ground")

	// A closet up on the loft does not stop the one below from closing.
	var/turf/CT = locate(12, 10, 1)
	var/obj/structure/closet/below = new(CT)
	var/obj/structure/closet/above = new(CT)
	above.storey_fitting = 1
	storey_lookups_probe_assert(below.can_close() && above.can_close(), "closets_on_two_storeys_close")
	var/obj/structure/closet/beside = new(CT)
	storey_lookups_probe_assert(!below.can_close(), "two_closets_on_one_storey_still_refuse")
	qdel(beside)

	// A cable laid up on the loft is not under a ground machine.
	var/turf/PT = locate(13, 10, 1)
	var/obj/structure/cable/wire = new(PT)
	wire.storey_fitting = 1
	var/obj/structure/table/ground_table = new(PT)
	storey_lookups_probe_assert(!storey_locate(/obj/structure/cable, PT, ground_table), "loft_cable_not_under_ground_table")
	wire.storey_fitting = 0
	storey_lookups_probe_assert(storey_locate(/obj/structure/cable, PT, ground_table) == wire, "ground_cable_under_ground_table")

/proc/storey_lookups_probe_gaps()
	// A machine up on the loft puts what it makes on the loft; one on the ground, on the ground.
	var/turf/MT = locate(9, 11, 1)
	var/obj/structure/storey_lookups_probe_maker/up_maker = new(MT)
	up_maker.storey_fitting_put(1)
	var/obj/item/made_up = up_maker.probe_make()
	storey_lookups_probe_assert(storey_of(made_up) == 1, "loft_machine_output_on_the_loft")
	var/obj/structure/storey_lookups_probe_maker/down_maker = new(MT)
	var/obj/item/made_down = down_maker.probe_make()
	storey_lookups_probe_assert(storey_of(made_down) == 0, "ground_machine_output_on_the_ground")

	// Blood from someone up on the loft stays on the loft; from someone below, on the ground.
	var/mob/living/human/storey_lookups_probe/bleeder = storey_lookups_probe_actor(10, 11)
	bleeder.loft_board(loft_at(locate(10, 11, 1), 1))
	var/obj/effect/decal/cleanable/up_blood = bleeder.probe_bleed()
	storey_lookups_probe_assert(storey_of(up_blood) == 1 && up_blood.invisibility == loft_at(locate(10, 11, 1), 1).hide_level, "loft_blood_on_the_loft")
	bleeder.loft_leave(null, "moved")
	var/obj/effect/decal/cleanable/down_blood = bleeder.probe_bleed()
	storey_lookups_probe_assert(storey_of(down_blood) == 0, "ground_blood_on_the_ground")
	storey_lookups_probe_assert(!same_storey(up_blood, bleeder) && same_storey(down_blood, bleeder), "blood_storeys_apart")

	// A heap on the ground is not the one a casing from up on the loft joins.
	var/turf/HT = locate(11, 11, 1)
	var/obj/item/weapon/paper/ground_sheet = new(HT)
	var/obj/item/weapon/paper/loft_sheet = new(HT)
	loft_sheet.loft_item_put_up(1)
	var/list/up_items = list()
	for (var/obj/item/I in storey_contents(HT, loft_sheet))
		up_items += I
	storey_lookups_probe_assert((loft_sheet in up_items) && !(ground_sheet in up_items), "heap_search_on_own_storey")

	// Build markers on the ground ignore a door built up on the loft.
	var/turf/DT = locate(12, 11, 1)
	var/obj/structure/simple_door/loft_door = new(DT)
	loft_door.storey_fitting_put(1)
	storey_lookups_probe_assert(!build_marker_built("door", DT, 0), "ground_marker_ignores_loft_door")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_lookups_probe_run()
		storey_lookups_probe_gaps()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_lookups_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
