// Full-source probe: storeys on an airship (naval/air_hull.dm,
// naval/below_deck.dm, naval/hull_storeys.dm). A cabin under her deck and an
// upper deck over it build on an airship as on a ship afloat, but she has no
// bilge; her storeys weigh against her gas cells; and a voyage packs them and
// builds them again where she arrives, with what stood on them.
// Run: python3 tests/below_deck/run.py --byond-bin <dir> --probe airship_probe.dm
/world
	hub = ""
	visibility = 0
	maxx = 40
	maxy = 40
	maxz = 2
	fps = 20
	turf = /turf/floor/dirt
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/airship_storey_probe/New()
	map = src

var/airship_storey_probe_checks = 0

/proc/airship_storey_probe_assert(ok, label)
	airship_storey_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/airship_storey_probe_count(list/entries, kind, path)
	. = 0
	for (var/list/E in entries)
		if (E[1] == kind && (!path || ispath(text2path(E[2]), path)))
			.++

/proc/airship_storey_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.global_listen_count = list()
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	map = new /obj/map_metadata/airship_storey_probe
	airship_storey_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/sky/building(locate(x, y, 2))

	// A 3 by 5 airship deck in the open air, bow north, helm at her stern corner.
	for (var/x = 10 to 12)
		for (var/y = 10 to 14)
			new /obj/covers/airship_deck(locate(x, y, 2))
	for (var/y = 10 to 13)
		var/obj/structure/airship_gas_cell/G = new(locate(12, y, 2))
		G.gas = "helium"
		G.gas_amount = AIR_DRAUGHT_CELL_GAS
		G.update_icon()
	var/obj/structure/airship_helm/helm = new(locate(10, 10, 2))
	var/why = helm.commission("Gull", NORTH)
	airship_storey_probe_assert(isnull(why) && helm.craft && !helm.craft.ledger, "airship_commissioned_without_a_ledger ([why])")
	var/datum/craft_body/built/air/B = helm.craft.body
	airship_storey_probe_assert(istype(B) && !B.landed(), "she_hangs_in_the_open_air")
	var/bare = B.load()

	// ---- A cabin under her deck, but no bilge ----
	var/turf/hatch_at = locate(11, 11, 2)
	var/hatch_why = tile_build_refusal(hatch_at, /obj/structure/loft_stairs/below_deck)
	airship_storey_probe_assert(isnull(hatch_why), "companionway_on_an_airship_deck ([hatch_why])")
	var/obj/structure/loft_stairs/below_deck/S = new(hatch_at)
	S.set_dir(NORTH)
	var/turf/cabin_a = locate(11, 12, 2)
	var/turf/cabin_b = locate(11, 13, 2)
	airship_storey_probe_assert(isnull(tile_build_refusal(cabin_a, /obj/structure/loft/below_deck)), "planking_at_the_ladder_foot")
	new /obj/structure/loft/below_deck(cabin_a)
	airship_storey_probe_assert(isnull(tile_build_refusal(cabin_b, /obj/structure/loft/below_deck/hold)), "a_hold_floor_beside_it")
	new /obj/structure/loft/below_deck/hold(cabin_b)
	airship_storey_probe_assert(findtext(tile_build_refusal(cabin_a, /obj/structure/loft/below_deck/bilge), "no bilge"), "no_bilge_boards_on_an_airship")
	airship_storey_probe_assert(findtext(tile_build_refusal(cabin_a, /obj/structure/loft_stairs/below_deck/hatch/bilge), "no bilge"), "no_bilge_hatch_on_an_airship")
	airship_storey_probe_assert(below_deck_flood_share(cabin_a, -1) == 0 && below_deck_flood_share(cabin_a) == 0, "nothing_floods_below_an_airship_deck")
	airship_storey_probe_assert(B.load() == bare + 3, "planking_weighs_a_tile_and_steel_two ([B.load()] vs [bare])")

	// ---- An upper deck over her deck ----
	var/turf/roofed = locate(11, 14, 2)
	airship_storey_probe_assert(building_roof_error(roofed), "her_roofs_still_need_holding_up")
	new /obj/structure/roof_support(locate(10, 14, 2))
	airship_storey_probe_assert(hull_storey_roof_level(roofed) == 1 && isnull(hull_storey_roof_refusal(roofed, 1)), "a_roof_over_her_deck_floors_an_upper_deck ([hull_storey_roof_refusal(roofed, 1)])")
	hull_storey_roof_build(roofed, 1, /obj/roof/wood)
	airship_storey_probe_assert(istype(loft_at(roofed, 1), /obj/structure/loft/upper_deck) && (locate(/obj/roof) in roofed), "upper_deck_and_roof_built")
	airship_storey_probe_assert(B.load() == bare + 4, "the_upper_deck_weighs_a_tile")

	// What stands below and on the upper deck.
	var/obj/item/stack/material/rope/below = new(cabin_a, 2)
	below.loft_item_put_up(-1)
	var/obj/item/stack/material/rope/above = new(roofed, 3)
	above.loft_item_put_up(1)
	airship_storey_probe_assert(storey_of(below) == -1 && storey_of(above) == 1, "items_put_down_on_storeys")
	var/obj/structure/bed/bunk = new(cabin_a)
	bunk.storey_fitting_put(-1)
	airship_storey_probe_assert(storey_of(bunk) == -1, "a_bunk_built_in_her_cabin")

	// ---- Rain on her gas cells ----
	airship_storey_probe_assert(isnum(B.wet_load()) && B.wet_load() >= 0, "wet_load_is_a_number")

	// ---- A voyage packs her storeys and builds them again ----
	var/list/packed = helm.airship_voyage_pack(list(), WEST, 0.5)
	airship_storey_probe_assert(islist(packed), "her_storeys_pack ([istext(packed) ? packed : "ok"])")
	var/list/R = packed["record"]
	var/list/all = list()
	for (var/list/tile in R["tiles"])
		all += tile[6]
	airship_storey_probe_assert(airship_storey_probe_count(all, "d", /obj/structure/loft/below_deck) == 2 && airship_storey_probe_count(all, "d", /obj/structure/loft_stairs/below_deck) == 1 && airship_storey_probe_count(all, "d", /obj/structure/loft/upper_deck) == 1, "loft_pieces_packed_as_d_entries")
	airship_storey_probe_assert(airship_storey_probe_count(all, "u") == 1, "the_roof_packed_as_a_u_entry")
	airship_storey_probe_assert(airship_storey_probe_count(all, "y") >= 2, "items_on_storeys_carry_y_markers")
	airship_storey_probe_assert(airship_voyage_record_ok(json_decode(json_encode(R))), "the_record_survives_json_and_validates")
	var/turf/pivot = locate(30, 10, 2)
	var/obj/structure/airship_helm/arrived = airship_voyage_build(json_decode(json_encode(R)), pivot, md5("airship storey probe"))
	airship_storey_probe_assert(istype(arrived), "she_is_built_again_where_she_arrives")
	var/dx = pivot.x - helm.x
	var/turf/new_a = locate(cabin_a.x + dx, cabin_a.y, 2)
	var/turf/new_b = locate(cabin_b.x + dx, cabin_b.y, 2)
	var/turf/new_roofed = locate(roofed.x + dx, roofed.y, 2)
	airship_storey_probe_assert(istype(loft_at(new_a, -1), /obj/structure/loft/below_deck) && istype(loft_at(new_b, -1), /obj/structure/loft/below_deck/hold) && below_deck_companionway_at(locate(hatch_at.x + dx, hatch_at.y, 2)), "her_cabin_and_hold_arrive")
	airship_storey_probe_assert(istype(loft_at(new_roofed, 1), /obj/structure/loft/upper_deck) && (locate(/obj/roof) in new_roofed), "her_upper_deck_and_roof_arrive")
	var/obj/item/stack/material/rope/new_below = locate() in new_a
	var/obj/item/stack/material/rope/new_above = locate() in new_roofed
	var/obj/structure/bed/new_bunk = locate() in new_a
	airship_storey_probe_assert(new_bunk && storey_of(new_bunk) == -1 && (locate(/obj/structure/roof_support) in locate(10 + dx, 14, 2)), "her_bunk_and_roof_support_arrive")
	airship_storey_probe_assert(new_below && storey_of(new_below) == -1 && new_above && storey_of(new_above) == 1, "what_stood_on_her_storeys_is_back_on_them")
	var/datum/craft_body/built/air/B2 = arrived.craft.body
	airship_storey_probe_assert(B2.load() == B.load(), "she_weighs_the_same_on_arrival ([B2.load()] vs [B.load()])")

	// ---- Changing height with someone below ----
	var/mob/living/human/H = new(hatch_at)
	H.canmove = TRUE
	H.stat = CONSCIOUS
	airship_storey_probe_assert(H.loft_climb(S) && H.loft_floor && H.loft_floor.storey == -1 && H.loc == cabin_a, "down_into_her_cabin")
	var/weighed = B.load()
	airship_storey_probe_assert(B.shift_level(1), "she_sinks_a_level")
	var/turf/low_cabin = locate(cabin_a.x, cabin_a.y, 1)
	airship_storey_probe_assert(H.loc == low_cabin && H.loft_floor && H.loft_floor.loc == low_cabin && loft_at(low_cabin, -1) && loft_at(locate(roofed.x, roofed.y, 1), 1), "her_cabin_upper_deck_and_the_person_below_go_with_her")
	airship_storey_probe_assert(B.load() == weighed, "her_load_is_unchanged_by_height")
	// Down on the ground, her own upper deck's roof does not keep her there.
	airship_storey_probe_assert(B.landed() || !istype(low_cabin, /turf/sky), "she_rests_on_the_ground_level")
	var/datum/craft/air/flyer = helm.craft
	flyer.anchored = TRUE
	var/lift_why = flyer.lift_off_refusal()
	airship_storey_probe_assert(isnull(lift_why), "her_own_upper_deck_roof_does_not_stop_lift_off ([lift_why])")

/world/New()
	OpenPort("none")
	var/error = null
	try
		airship_storey_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = airship_storey_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
