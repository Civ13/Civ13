// Full-source probe: air ducts, vent grilles and air units (hvac_ducts.dm):
// ducts join into networks across storeys, a furnace serves the grilles on its
// ducts and warms the room, and people crawl along crawlways, climb risers and
// come out through loose grilles.

/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/hvac_ducts_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/hvac_ducts_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/hvac_ducts_probe

/mob/living/human/hvac_ducts_probe/human_subtile_authority(client/owner)
	return TRUE

var/hvac_ducts_probe_checks = 0

/proc/hvac_ducts_probe_assert(ok, label)
	hvac_ducts_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/hvac_ducts_probe_actor(tx, ty, char_name)
	var/mob/living/human/hvac_ducts_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/hvac_ducts_probe_run()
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
	map = new /obj/map_metadata/hvac_ducts_probe
	hvac_ducts_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")


	// A run along y = 5: crawlways at x 5-7, a narrow duct at 8.
	var/list/ducts = list()
	for (var/x in 5 to 7)
		var/obj/structure/hvac_duct/crawlway/C = new(locate(x, 5, 1))
		C.duct_settle()
		ducts += C
	var/obj/structure/hvac_duct/narrow = new(locate(8, 5, 1))
	narrow.duct_settle()
	var/obj/structure/hvac_duct/d5 = ducts[1]
	var/obj/structure/hvac_duct/d6 = ducts[2]
	var/obj/structure/hvac_duct/d7 = ducts[3]
	hvac_ducts_probe_assert(d5.linked_duct(EAST) == d6 && d7.linked_duct(EAST) == narrow && !d5.linked_duct(WEST), "ducts_join_beside")
	hvac_ducts_probe_assert(length(hvac_network(d5)) == 4, "network_of_four")
	hvac_ducts_probe_assert(length(d6.overlays) == 2, "arms_drawn")

	var/obj/structure/hvac_vent/v5 = new(locate(5, 5, 1))
	var/obj/structure/hvac_vent/v7 = new(locate(7, 5, 1))
	var/obj/structure/hvac_vent/v8 = new(locate(8, 5, 1))
	hvac_ducts_probe_assert(v5.fastened && v5.icon_state == "vent_fastened" && v5.vent_duct() == d5 && d7.duct_vent() == v7, "grilles_over_ducts")

	// A lit furnace on the middle duct sends warm air out of all three grilles.
	var/obj/structure/hvac_unit/furnace/F = new(locate(6, 5, 1))
	F.fuel = 100
	F.lit = TRUE
	F.process()
	hvac_ducts_probe_assert(F.running && F.icon_state == "furnace_on" && length(F.served) == 3, "furnace_serves_three")
	hvac_ducts_probe_assert(v8.supplier() == F && v8.blowing && F.hvac_mode() == "heat", "grille_blows_warm")
	hvac_ducts_probe_assert(F.fuel == 98, "furnace_burns_fuel")

	// The room: four tiles, well insulated, three grilles warm it fully, never cool it.
	var/datum/building_room/R = new
	for (var/x in 5 to 8)
		R.turfs += locate(x, 5, 1)
	R.insulation = 1
	building_room_hvac_survey(R)
	hvac_ducts_probe_assert(hvac_room_temperature(R, 0, 0) == 21 && hvac_room_temperature(R, 30, 0) == 30, "warms_not_cools")
	hvac_ducts_probe_assert(hvac_room_temperature(R, 0, 1) == 0, "other_storey_untouched")

	// Damped down: it stops serving.
	F.lit = FALSE
	F.process()
	hvac_ducts_probe_assert(!F.running && !v8.supplier() && !v8.blowing, "damped_stops")

	// Crawling in through a grille.
	var/mob/living/human/hvac_ducts_probe/ann = hvac_ducts_probe_actor(5, 6, "Ann")
	hvac_ducts_probe_assert(v5.crawl_refusal(ann), "fastened_refuses")
	v5.fastened = FALSE
	hvac_ducts_probe_assert(!v5.crawl_refusal(ann) && v8.crawl_refusal(ann), "loose_crawlway_only")
	hvac_ducts_probe_enter(ann, d5)
	hvac_ducts_probe_assert(ann.loc == d5 && storey_of(ann) == 0 && ann.updown_control == d5, "in_the_duct")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(d5.relaymove(ann, EAST) && ann.loc == d6, "crawls_east")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(!d6.relaymove(ann, NORTH) && ann.loc == d6, "no_way_north")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(d6.relaymove(ann, EAST) && ann.loc == d7, "crawls_on")
	v7.fastened = FALSE
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(d7.relaymove(ann, EAST) && ann.loc == locate(7, 5, 1) && !ann.updown_control, "narrow_way_climbs_out_at_grille")

	// Up a crawlway riser to a loft and out onto its floor.
	new /obj/structure/loft(locate(10, 10, 1))
	new /obj/structure/loft(locate(11, 10, 1))
	var/obj/structure/hvac_duct/crawlway/riser/R0 = new(locate(10, 10, 1))
	var/obj/structure/hvac_duct/crawlway/up1 = new(locate(10, 10, 1))
	up1.storey_fitting_put(1)
	var/obj/structure/hvac_duct/crawlway/up2 = new(locate(11, 10, 1))
	up2.storey_fitting_put(1)
	var/obj/structure/hvac_vent/vu = new(locate(11, 10, 1))
	vu.storey_fitting_put(1)
	vu.fastened = FALSE
	R0.duct_settle()
	up1.duct_settle()
	up2.duct_settle()
	hvac_ducts_probe_assert(R0.riser_above() == up1 && up1.riser_below() == R0 && length(hvac_network(R0)) == 3, "riser_joins_up")
	hvac_ducts_probe_assert(!hvac_duct_at(locate(10, 10, 1), 2), "no_storey_two")
	hvac_ducts_probe_enter(ann, R0)
	hvac_ducts_probe_assert(R0.updown_offer(ann, UP) && !R0.updown_offer(ann, DOWN), "offers_up")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(R0.updown_press(ann, UP) && ann.loc == up1 && storey_of(ann) == 1, "climbs_up")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(up1.relaymove(ann, EAST) && ann.loc == up2, "crawls_on_the_loft")
	ann.hvac_next_crawl = 0
	hvac_ducts_probe_assert(up2.relaymove(ann, NORTH) && ann.loc == locate(11, 10, 1) && ann.loft_floor && ann.loft_floor.storey == 1, "out_on_the_loft")

	// A duct taken away with someone in it lets them out on its tile.
	var/mob/living/human/hvac_ducts_probe/bob = hvac_ducts_probe_actor(4, 5, "Bob")
	hvac_ducts_probe_enter(bob, d5)
	qdel(d5)
	hvac_ducts_probe_assert(bob.loc == locate(5, 5, 1) && !bob.updown_control, "broken_duct_lets_out")

	// Laying: not over another duct.
	var/obj/item/hvac_duct_section/S = new(locate(9, 6, 1))
	hvac_ducts_probe_assert(S.lay_refusal(locate(8, 5, 1), bob) && !S.lay_refusal(locate(4, 4, 1), bob), "lay_rules")

/proc/hvac_ducts_probe_enter(mob/living/human/H, obj/structure/hvac_duct/D)
	hvac_enter_duct(H, D)

/world/New()
	OpenPort("none")
	var/error = null
	try
		hvac_ducts_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = hvac_ducts_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
