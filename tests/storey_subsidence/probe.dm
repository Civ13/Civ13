// Full-source probe: subsidence of the land above wide unpropped workings
// (storey_rock_subsidence.dm). Which workings move the land, by width, bed,
// props and depth; cracks, then a hollow; a building on the land takes the
// damage instead and comes down, while the ground never opens; the chance per
// face broken; and the mark's look after a load.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_subsidence_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_subsidence_probe/New()
	map = src

/turf/floor/plating/storey_subsidence_probe
	is_diggable = TRUE

var/storey_subsidence_probe_checks = 0

/proc/storey_subsidence_probe_assert(ok, label)
	storey_subsidence_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/// Sets the land's seed to the first probe seed whose top rock storey at T is (soft) or is not (hard) a soft bed.
/proc/storey_subsidence_probe_seed(turf/T, soft)
	for (var/i = 1 to 200)
		map.ID = "subsidence-probe-[i]"
		if (!!rock_roof_fall_bed_chance(rock_strata_at(T, ROCK_STOREY_TOP)) == !!soft)
			return map.ID
	return null

/proc/storey_subsidence_probe_dig(x1, y1, x2, y2, storey)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		rock_storey_open(T, storey)

/proc/storey_subsidence_probe_run()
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
	map = new /obj/map_metadata/storey_subsidence_probe
	map.rock_caverns = FALSE
	storey_subsidence_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	var/turf/centre = locate(17, 17, 1)
	storey_subsidence_probe_assert(storey_subsidence_probe_seed(centre, TRUE), "a_seed_with_a_soft_top_bed")
	var/top = ROCK_STOREY_TOP

	// Only the shallow rock moves the land: -3 most, -5 least, nothing deeper or in the cellars.
	storey_subsidence_probe_assert(rock_subsidence_chance(top) == 30 && rock_subsidence_chance(top - 1) == 20 && rock_subsidence_chance(top - 2) == 10, "shallow_storeys_move_the_land")
	storey_subsidence_probe_assert(!rock_subsidence_chance(top - 3) && !rock_subsidence_chance(-2) && !rock_subsidence_chance(0), "deeper_rock_and_cellars_do_not")

	// A two-wide drift is not a wide working.
	storey_subsidence_probe_dig(4, 4, 12, 5, top)
	var/turf/drift = locate(8, 4, 1)
	storey_subsidence_probe_assert(!rock_gallery_held(drift, top) && !rock_subsidence_wide(drift, top) && isnull(rock_subsidence_spot(drift, top)), "a_two_wide_drift_moves_nothing")
	storey_subsidence_probe_assert(isnull(rock_subsidence_roll(drift, top)), "a_drift_never_rolls")

	// A five-by-five hall is.
	storey_subsidence_probe_dig(15, 15, 19, 19, top)
	storey_subsidence_probe_assert(rock_subsidence_dug(centre, top) == 9 && rock_subsidence_wide(centre, top), "a_hall_is_a_wide_working")
	var/turf/corner = locate(15, 15, 1)
	var/turf/spot = rock_subsidence_spot(corner, top)
	storey_subsidence_probe_assert(spot && get_dist(spot, corner) <= 1 && rock_subsidence_dug(spot, top) == 9, "the_widest_tile_round_the_break_moves")
	storey_subsidence_probe_assert(rock_subsidence_active(centre) && !rock_subsidence_active(locate(25, 25, 1)), "active_only_over_the_hall")

	// A prop on the storey stops it; a prop on another storey does not.
	var/obj/structure/mine_support/prop = new(centre)
	prop.storey_fitting_put(top - 1)
	storey_subsidence_probe_assert(rock_subsidence_wide(centre, top), "a_prop_on_another_storey_holds_nothing")
	prop.storey_fitting_put(top)
	storey_subsidence_probe_assert(!rock_subsidence_wide(centre, top) && !rock_subsidence_active(centre) && isnull(rock_subsidence_spot(centre, top)), "a_prop_stops_the_land_moving")
	qdel(prop)
	storey_subsidence_probe_assert(rock_subsidence_active(centre), "taking_the_prop_away_starts_it_again")

	// Cracks first, then a hollow; the gallery under it stays as dug.
	var/obj/structure/land_subsidence/mark = rock_subsidence_settle(centre)
	storey_subsidence_probe_assert(istype(mark) && mark.loc == centre && mark.stage == 1 && mark.icon_state == "cracks1" && !mark.density && storey_of(mark) == 0, "first_the_ground_cracks")
	storey_subsidence_probe_assert(rock_subsidence_settle(centre) == mark && mark.stage == 2 && mark.icon_state == "cracks3" && mark.name == "sunken ground", "then_it_sinks")
	storey_subsidence_probe_assert(rock_subsidence_settle(centre) == mark && mark.stage == 2, "a_hollow_sinks_no_further")
	var/marks = 0
	for (var/obj/structure/land_subsidence/M in centre)
		marks++
	storey_subsidence_probe_assert(marks == 1, "one_mark_a_tile")
	storey_subsidence_probe_assert(loft_at(centre, top) && !rock_face_at(centre, top) && istype(centre, /turf/floor/plating/storey_subsidence_probe), "the_ground_never_opens_and_the_gallery_stays")

	// A building on the land takes the damage instead, and comes down; then the ground sinks.
	var/turf/built = locate(16, 16, 1)
	var/obj/covers/wall = new(built)
	wall.wall = TRUE
	wall.health = 100
	wall.maxhealth = 100
	storey_subsidence_probe_assert(rock_subsidence_building(built), "a_wall_cover_is_a_building")
	var/obj/structure/land_subsidence/under_wall = rock_subsidence_settle(built)
	storey_subsidence_probe_assert(under_wall.stage == 1 && wall.health == 100, "cracks_harm_nothing")
	rock_subsidence_settle(built)
	storey_subsidence_probe_assert(under_wall.stage == 1 && wall.health == 60, "the_building_takes_the_damage_not_the_ground")
	rock_subsidence_settle(built)
	rock_subsidence_settle(built)
	storey_subsidence_probe_assert(QDELETED(wall) && !rock_subsidence_building(built), "the_building_comes_down")
	rock_subsidence_settle(built)
	storey_subsidence_probe_assert(under_wall.stage == 2 && loft_at(built, top), "then_the_bare_ground_sinks")
	var/turf/hill = locate(18, 18, 1)
	hill = hill.ChangeTurf(/turf/wall/rockwall)
	storey_subsidence_probe_assert(istype(hill, /turf/wall/rockwall) && !rock_subsidence_building(hill), "natural_rock_is_not_a_building")

	// The roll: about the depth's chance per face broken over a wide working, none over a narrow one.
	var/moved = 0
	for (var/i = 1 to 300)
		if (rock_subsidence_roll(corner, top))
			moved++
	storey_subsidence_probe_assert(moved >= 60 && moved <= 120, "about_thirty_in_a_hundred [moved]")
	storey_subsidence_probe_dig(15, 15, 19, 19, top - 3)
	storey_subsidence_probe_assert(!rock_subsidence_wide(centre, top - 3) && isnull(rock_subsidence_roll(centre, top - 3)), "a_hall_six_down_moves_nothing")

	// The mark's look comes back from its stage after a load.
	mark.icon_state = "cracks1"
	mark.name = "cracked ground"
	mark.after_load()
	storey_subsidence_probe_assert(mark.icon_state == "cracks3" && mark.name == "sunken ground", "look_follows_the_stage_after_a_load")

	// Hard rock at the top stands: the same hall moves nothing.
	storey_subsidence_probe_assert(storey_subsidence_probe_seed(centre, FALSE), "a_seed_with_a_hard_top_bed")
	storey_subsidence_probe_assert(!rock_subsidence_wide(centre, top) && isnull(rock_subsidence_spot(centre, top)), "hard_rock_holds_the_land")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_subsidence_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_subsidence_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
