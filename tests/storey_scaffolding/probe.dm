// Full-source probe: climbable scaffolding (storey_scaffolding.dm). A section
// built from the ground or a platform puts its frame on the builder's storey
// and its platform a storey up; the frame climbs both ways; towers stop at
// their height; hammers take sections down from the top; a section that goes
// takes the ones over it and drops whoever stood on them.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_scaffolding_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_scaffolding_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/storey_scaffolding_probe

/mob/living/human/storey_scaffolding_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_scaffolding_probe_checks = 0

/proc/storey_scaffolding_probe_assert(ok, label)
	storey_scaffolding_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_scaffolding_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_scaffolding_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/// Builds a section of path on user's tile as the crafting window does. Returns the frame.
/proc/storey_scaffolding_probe_build(mob/user, path = /obj/structure/loft_stairs/scaffold)
	var/obj/structure/loft_stairs/scaffold/F = new path(get_turf(user))
	storey_fitting_settle(F, user)
	return F

/proc/storey_scaffolding_probe_run()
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
	map = new /obj/map_metadata/storey_scaffolding_probe
	storey_scaffolding_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/storey_scaffolding_probe/ann = storey_scaffolding_probe_actor(5, 5, "Ann")
	var/wood = /obj/structure/loft_stairs/scaffold

	// From the ground: the frame on the ground, its platform a storey up.
	storey_scaffolding_probe_assert(isnull(tile_build_refusal(T, wood, ann)), "ground_build_allowed")
	var/obj/structure/loft_stairs/scaffold/f1 = storey_scaffolding_probe_build(ann)
	var/obj/structure/loft/built/scaffold/p1 = loft_at(T, 1)
	storey_scaffolding_probe_assert(f1.from_storey == 0 && f1.storey == 1 && !f1.storey_fitting && f1.top_turf() == T, "first_frame_on_ground")
	storey_scaffolding_probe_assert(istype(p1) && p1.invisibility == storey_hide_level(1), "first_platform_up_one")
	storey_scaffolding_probe_assert(p1.storey_supported(), "frame_holds_platform")
	storey_scaffolding_probe_assert(tile_build_refusal(T, wood, ann), "no_second_section_from_the_same_spot")

	// Click the frame: up onto the platform.
	f1.attack_hand(ann)
	storey_scaffolding_probe_assert(ann.loft_floor == p1 && storey_of(ann) == 1, "climbs_up")
	storey_scaffolding_probe_assert(isnull(storey_build_refusal(ann, wood)) && isnull(tile_build_refusal(T, wood, ann)), "next_section_from_platform")

	// The next section stacks: frame on platform 1, platform 2.
	var/obj/structure/loft_stairs/scaffold/f2 = storey_scaffolding_probe_build(ann)
	var/obj/structure/loft/built/scaffold/p2 = loft_at(T, 2)
	storey_scaffolding_probe_assert(f2.from_storey == 1 && f2.storey == 2 && f2.storey_fitting == 1 && istype(p2), "second_section_stacks")
	storey_scaffolding_probe_assert(p2.storey_supported(), "stacked_platform_held")
	storey_scaffolding_probe_assert(ann.updown_loft_stairs(UP) == f2 && ann.updown_loft_stairs(DOWN) == f1, "updown_buttons_take_frames")

	// Click the upper frame from platform 1: up to 2. Click the platform: back down.
	f2.attack_hand(ann)
	storey_scaffolding_probe_assert(ann.loft_floor == p2, "climbs_to_second")
	p2.attack_hand(ann)
	storey_scaffolding_probe_assert(ann.loft_floor == p1, "platform_click_climbs_down")
	f2.attack_hand(ann)
	storey_scaffolding_probe_assert(ann.loft_floor == p2, "climbs_to_second_again")

	// How high it stands: wood three storeys, bare earth two.
	var/strength = building_ground_strength(T)
	var/why = tile_build_refusal(T, wood, ann)
	if (strength < 3)
		storey_scaffolding_probe_assert(why && findtext(why, "ground"), "unfounded_ground_stops_at_two")
	else
		storey_scaffolding_probe_assert(isnull(why), "third_section_allowed")
		var/obj/structure/loft_stairs/scaffold/f3 = storey_scaffolding_probe_build(ann)
		f3.attack_hand(ann)
		storey_scaffolding_probe_assert(storey_of(ann) == 3, "climbs_to_third")
		why = tile_build_refusal(T, wood, ann)
		storey_scaffolding_probe_assert(why && findtext(why, "storeys at most"), "wood_stops_at_three")
		storey_scaffolding_probe_assert(findtext(tile_build_refusal(T, /obj/structure/loft_stairs/scaffold/iron, ann), "weakest"), "iron_on_wood_only_as_strong_as_wood")
		scaffold_climb_down(ann)
		storey_scaffolding_probe_assert(storey_of(ann) == 2, "alt_down_from_third")
		qdel(f3)
		storey_scaffolding_probe_assert(!loft_at(T, 3), "top_section_down")

	// A walkway: a section beside it, built from the ground, joins platform 1.
	var/mob/living/human/storey_scaffolding_probe/bob = storey_scaffolding_probe_actor(6, 5, "Bob")
	storey_scaffolding_probe_build(bob)
	storey_scaffolding_probe_assert(istype(loft_walkable(locate(6, 5, 1), ann, 1), /obj/structure/loft/built/scaffold), "side_by_side_walkway")

	// Taking down: only from the top, with nobody on the platform.
	storey_scaffolding_probe_assert(f1.scaffold_dismantle_refusal(), "not_from_under_a_section")
	storey_scaffolding_probe_assert(findtext(f2.scaffold_dismantle_refusal(), "Ann"), "not_with_someone_on_it")
	scaffold_climb_down(ann)
	storey_scaffolding_probe_assert(ann.loft_floor == p1 && isnull(f2.scaffold_dismantle_refusal()), "clear_top_can_come_down")

	// A loft wall on the platform: no section up through it.
	var/obj/structure/loft/wall/built/lw = new(T)
	lw.storey = 1
	storey_scaffolding_probe_assert(findtext(scaffold_build_refusal(T, wood, ann), "wall"), "not_up_through_a_loft_wall")
	qdel(lw)

	// A fitting on platform 2 drops to platform 1 when platform 2 goes.
	var/obj/structure/closet/crate/box = new(T)
	box.storey_fitting_put(2)
	qdel(p2)
	storey_scaffolding_probe_assert(box.storey_fitting == 1 && QDELETED(f2), "fitting_drops_a_storey")
	qdel(box)

	// Not through a wall.
	var/turf/W = locate(9, 9, 1)
	W.density = TRUE
	storey_scaffolding_probe_assert(scaffold_build_refusal(W, wood, null), "wall_refused")
	W.density = FALSE

	// The bottom frame goes (a fire, a blast): the tower comes down, Ann falls to the ground.
	qdel(f1)
	storey_scaffolding_probe_assert(QDELETED(p1) && !loft_at(T, 1) && !loft_at(T, 2), "tower_comes_down")
	storey_scaffolding_probe_assert(!ann.loft_floor && storey_of(ann) == 0, "ann_falls")
	storey_scaffolding_probe_assert(loft_at(locate(6, 5, 1), 1), "neighbour_section_stays")

	// Iron stands five storeys on a founded floor.
	var/turf/I = locate(12, 12, 1)
	var/mob/living/human/storey_scaffolding_probe/cal = storey_scaffolding_probe_actor(12, 12, "Cal")
	if (building_ground_strength(I) >= 5)
		for (var/n in 1 to 5)
			storey_scaffolding_probe_assert(isnull(tile_build_refusal(I, /obj/structure/loft_stairs/scaffold/iron, cal)), "iron_section_[n]")
			var/obj/structure/loft_stairs/scaffold/iron/fi = storey_scaffolding_probe_build(cal, /obj/structure/loft_stairs/scaffold/iron)
			fi.attack_hand(cal)
			storey_scaffolding_probe_assert(storey_of(cal) == n, "iron_climb_[n]")
		storey_scaffolding_probe_assert(findtext(tile_build_refusal(I, /obj/structure/loft_stairs/scaffold/iron, cal), "storeys at most"), "iron_stops_at_five")

	// Animals don't climb scaffolding.
	var/mob/living/simple_animal/A = new(locate(20, 20, 1))
	var/obj/structure/loft_stairs/scaffold/side = locate(/obj/structure/loft_stairs/scaffold) in locate(6, 5, 1)
	storey_scaffolding_probe_assert(!A.npc_storey_can_take(side) && side.climb_refusal(A) && side.descent_refusal(A), "animals_dont_climb")
	storey_scaffolding_probe_assert(isnull(side.climb_refusal(ann)), "people_climb")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_scaffolding_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_scaffolding_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
