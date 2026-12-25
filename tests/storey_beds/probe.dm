// Full-source probe: beds on storeys. Sleep, rest, comfort and the saved-bed
// lookups take only a bed on the sleeper's own storey of the tile (a loft bed
// is not the bed of someone standing under it, nor the reverse); a return to
// a bed up on a loft wakes the person on that storey, and something standing
// on the ground under the loft does not block it.

/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_beds_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_beds_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_beds_probe

/obj/structure/storey_beds_probe_block
	density = TRUE
	anchored = TRUE

/mob/living/human/storey_beds_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_beds_probe_checks = 0

/proc/storey_beds_probe_assert(ok, label)
	storey_beds_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_beds_probe_actor(tx, ty)
	var/mob/living/human/storey_beds_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.hygiene = HYGIENE_LEVEL_NORMAL
	H.persistence_owner_ckey = "sleeper"
	return H

/proc/storey_beds_probe_bed(turf/T, storey)
	var/obj/structure/bed/B = new(T)
	B.storey_fitting = storey
	return B

/proc/storey_beds_probe_run()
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
	map = new /obj/map_metadata/storey_beds_probe
	storey_beds_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	for (var/x in 8 to 13)
		for (var/y in 8 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/turf/T = locate(10, 10, 1)
	var/obj/structure/bed/up = storey_beds_probe_bed(T, 1)
	storey_beds_probe_assert(storey_of(up) == 1, "bed_built_on_the_loft")

	// Standing on the ground under a loft bed: no bed here.
	var/mob/living/human/storey_beds_probe/H = storey_beds_probe_actor(10, 10)
	storey_beds_probe_assert(storey_of(H) == 0, "sleeper_on_the_ground")
	storey_beds_probe_assert(!same_storey(up, H), "loft_bed_not_on_the_ground")
	storey_beds_probe_assert(!H.rested_learning_bed_here(), "ground_no_rest_from_loft_bed")
	storey_beds_probe_assert(H.sleeping_place_comfort() == 0, "ground_no_comfort_from_loft_bed")

	// Up on the loft beside it: that is the bed.
	H.loft_board(loft_at(T, 1))
	storey_beds_probe_assert(storey_of(H) == 1, "sleeper_up_on_the_loft")
	storey_beds_probe_assert(same_storey(up, H), "loft_bed_on_the_loft")
	storey_beds_probe_assert(H.rested_learning_bed_here(), "loft_rest_in_loft_bed")
	storey_beds_probe_assert(H.sleeping_place_comfort() > 0, "loft_comfort_in_loft_bed")

	// Assigned loft bed while asleep on the loft: resting there, not from below.
	up.persistence_bed_owner_ckey = "sleeper"
	H.inducedSSD = TRUE
	H.sleeping = 30
	storey_beds_probe_assert(H.character_slot_resting("sleeper"), "resting_in_own_loft_bed")
	H.loft_leave(null, "moved")
	storey_beds_probe_assert(storey_of(H) == 0, "back_on_the_ground")
	storey_beds_probe_assert(!H.character_slot_resting("sleeper"), "not_resting_under_own_loft_bed")

	// Something solid on the ground under the loft bed does not block it.
	new /obj/structure/storey_beds_probe_block(T)
	storey_beds_probe_assert(!persistence_character_turf_safe(T, H, 0), "ground_blocked")
	storey_beds_probe_assert(persistence_character_turf_safe(T, H, 1), "loft_storey_free")
	storey_beds_probe_assert(up.valid_character_bed(H), "loft_bed_valid_over_ground_block")

	// A return to the loft bed wakes the person up on its storey.
	var/mob/living/human/storey_beds_probe/R = storey_beds_probe_actor(3, 3)
	storey_beds_probe_assert(get_turf(persistence_assigned_return_bed("sleeper")) == T, "assigned_bed_found")
	var/bed_storey = storey_bed_return_storey(R, T)
	storey_beds_probe_assert(bed_storey == 1, "return_storey_is_the_beds")
	R.forceMove(T)
	R.loft_wake_on(bed_storey)
	storey_beds_probe_assert(storey_of(R) == 1 && R.invisibility == loft_at(T, 1).hide_level, "wakes_on_the_loft")

	// A ground bed under the loft bed: each storey finds its own.
	var/obj/structure/bed/down = storey_beds_probe_bed(locate(11, 10, 1), 0)
	var/obj/structure/bed/over = storey_beds_probe_bed(locate(11, 10, 1), 1)
	var/mob/living/human/storey_beds_probe/G = storey_beds_probe_actor(11, 10)
	over.persistence_bed_owner_ckey = "other"
	storey_beds_probe_assert(same_storey(down, G) && !same_storey(over, G), "stacked_ground_finds_ground_bed")
	G.loft_board(loft_at(locate(11, 10, 1), 1))
	storey_beds_probe_assert(same_storey(over, G) && !same_storey(down, G), "stacked_loft_finds_loft_bed")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_beds_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_beds_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
