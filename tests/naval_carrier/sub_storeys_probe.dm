// Multi-storey submarines, phase 1 (code/modules/naval/sub_storeys.dm): a
// slipway-style steel hull with an upper deck and a hold as storeys of her
// own tiles, on a synthetic open sea with no clients. Rooms per storey,
// plating, free-flooding decks above, and diving with her storeys.
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 10
	maxz = 4
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/sub_storeys_probe/New()
	return

/obj/map_metadata/sub_storeys_probe_fixture
	building_levels = TRUE
/obj/map_metadata/sub_storeys_probe_fixture/New()
	return

var/sub_storeys_failures = 0
var/sub_storeys_runtime_error = FALSE
/proc/sub_storeys_check(condition, label)
	if (!condition)
		sub_storeys_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sub_storeys_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sub_storeys_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/sub_storeys_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-sub-storeys"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/wall/rockwall : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE

/proc/sub_storeys_count_keys(list/rooms, storey)
	. = 0
	for (var/key in rooms)
		if (text2num(splittext(key, ",")[1]) == storey)
			.++

/proc/sub_storeys_probe()
	sub_storeys_world()
	// A 5x5 steel hull: every tile plated, the rim watertight bulkheads round
	// a 3x3 compartment, a watertight door east. Commissioned bare.
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			if (x == 7 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 3 || x == 7 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(5, 5, 3))
	sub_storeys_check(isnull(H.commission("Storey test", NORTH)) && H.craft && H.craft.ledger, "a bare steel hull commissions")
	var/datum/craft/C = H.craft
	var/datum/craft_body/built/B = C.body
	var/datum/hull_ledger/L = C.ledger
	new /obj/structure/hull_dive_station(locate(4, 4, 3))
	new /obj/structure/hull_ballast(locate(6, 6, 3))
	// The same physical level without a constructed upper deck keeps ordinary bilge behavior.
	L.add_water(1)
	var/flat_water = L.water
	L.step_storey_water(1)
	sub_storeys_check(flat_water > 0 && L.water == flat_water && !length(L.storey_drip_patches), "ordinary water on a flat hull does not make a false overhead drip")
	L.remove_water(flat_water)

	// ---- Her upper deck: roofs over her deck are storey 1 of her own tiles ----
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/wood, null)
	var/turf/mid = locate(5, 5, 3)
	var/obj/structure/loft/upper = loft_at(mid, 1)
	sub_storeys_check(istype(upper, /obj/structure/loft/upper_deck) && !upper.pressure_tight && world.maxz == 4, "a roof over her deck is her upper deck, storey 1, no level added")
	var/list/spot = L.unsealed_spot()
	sub_storeys_check(spot && spot[2] == 0 && findtext(L.dive_refusal(), "main deck"), "bare upper deck planking leaves her main deck's ceiling open ([L.dive_refusal()])")

	// ---- Plating ----
	var/mob/living/human/sub_storeys_probe/hand = new(mid)
	sub_storeys_check(findtext(upper.sub_storey_plate_job(hand), "Stand on this deck"), "plating is done standing on that deck")
	hand.loft_floor = upper
	sub_storeys_check(upper.sub_storey_plate_job(hand) == "floor", "on her upper deck the bare planking is plated first")
	for (var/turf/T in block(locate(3, 3, 3), locate(7, 7, 3)))
		var/obj/structure/loft/D = loft_at(T, 1)
		D.pressure_tight = TRUE
	sub_storeys_check(upper.sub_storey_plate_job(hand) == "overhead", "then the deckhead over the top storey")
	hand.loft_floor = null
	qdel(hand)
	L.pressure_mapped_at = -1
	sub_storeys_check(isnull(L.unsealed_spot()) && L.pressure_room_intact(mid), "plated upper deck planking seals her main deck's ceiling")
	var/list/open_above = L.unsealed_spot(TRUE)
	sub_storeys_check(open_above && open_above[2] == 1, "her upper deck, open all round, is free-flooding")
	sub_storeys_check(isnull(L.dive_refusal()), "free-flooding rooms above her main deck do not stop her diving ([L.dive_refusal()])")

	// ---- Rooms per storey ----
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			var/obj/structure/loft/P = loft_at(T, 1)
			P.overhead_sealed = TRUE
			if (x == 3 || x == 7 || y == 3 || y == 7)
				var/obj/structure/hull_bulkhead/W = new(T)
				W.storey_fitting_put(1)
	L.pressure_mapped_at = -1
	L.pressure_scan()
	var/key0 = L.pressure_key(mid, 0)
	var/key1 = L.pressure_key(mid, 1)
	sub_storeys_check(L.pressure_rooms[key1] && !(key1 in L.pressure_rooms[key0]) && sub_storeys_count_keys(L.pressure_rooms[key1], 1) == 9, "walled in and plated overhead, her upper deck is a sealed room of its own")
	var/turf/fit_only = locate(4, 7, 3)
	for (var/obj/structure/hull_bulkhead/W in fit_only)
		if (!W.storey_fitting)
			qdel(W)
	sub_storeys_check(hull_pressure_barrier(fit_only, 1) && !hull_pressure_barrier(fit_only, 0), "a bulkhead built up there walls that storey only")
	L.pressure_mapped_at = -1
	sub_storeys_check(findtext(L.dive_refusal(), "main deck"), "so her deck there is open again ([L.dive_refusal()])")
	new /obj/structure/hull_bulkhead(fit_only)
	var/obj/structure/loft_stairs/deck_ladder/ladder = new(locate(5, 4, 3))
	ladder.set_dir(NORTH)
	L.pressure_mapped_at = -1
	L.pressure_scan()
	sub_storeys_check(L.pressure_rooms[key0] && (key1 in L.pressure_rooms[key0]), "a ladder up joins her deck and upper deck into one room")

	// ---- A watertight scuttle parts the rooms it joins when dogged shut ----
	qdel(ladder)
	var/obj/structure/loft_stairs/deck_ladder/watertight/scuttle = new(locate(5, 4, 3))
	scuttle.set_dir(NORTH)
	L.pressure_mapped_at = -1
	L.pressure_scan()
	sub_storeys_check(scuttle.watertight && !scuttle.lid_shut && (key1 in L.pressure_rooms[key0]), "an open watertight scuttle joins her deck and upper deck")
	var/mob/living/human/sub_storeys_probe/far = new(locate(4, 6, 3))
	sub_storeys_check(findtext(scuttle.sub_storey_lid_refusal(far), "reach"), "its wheel is worked from beside it or from its top")
	qdel(far)
	sub_storeys_check(scuttle.icon_state == "wt_scuttle", "an open scuttle is drawn open")
	sub_storeys_check(scuttle.sub_storey_set_lid(TRUE), "the scuttle is dogged shut")
	sub_storeys_check(scuttle.icon_state == "wt_scuttle_shut", "and is drawn shut")
	var/obj/structure/loft_stairs/below_deck/hatch/watertight/wt = new(locate(9, 9, 3))
	wt.hatch_view_show()
	wt.lid_shut = TRUE
	wt.sub_storey_lid_icon()
	sub_storeys_check(wt.icon_state == "wt_hatch_shut" && wt.view && wt.view.icon_state == "wt_hatch_below_shut", "a shut deck hatch is drawn shut from above and below")
	qdel(wt)
	L.pressure_scan()
	sub_storeys_check(L.pressure_rooms[key0] && L.pressure_rooms[key1] && !(key1 in L.pressure_rooms[key0]), "dogged shut, it parts the two rooms")
	sub_storeys_check(findtext(scuttle.climb_refusal(null), "dogged shut") && findtext(scuttle.descent_refusal(null), "dogged shut"), "and nobody climbs through it")

	// ---- A hold under her deck ----
	var/obj/structure/loft_stairs/below_deck/hatch/down = new(locate(6, 5, 3))
	var/obj/structure/loft/below_deck/hold/hf = below_deck_hold_lay(locate(6, 5, 3))
	below_deck_hold_lay(locate(6, 4, 3))
	L.pressure_mapped_at = -1
	L.pressure_scan()
	var/keyh = L.pressure_key(locate(6, 4, 3), -1)
	sub_storeys_check(down && hf && hf.pressure_tight && L.pressure_rooms[keyh] && (keyh in L.pressure_rooms[key0]), "her hold under the steel deck is sealed and joined through the hatch")
	sub_storeys_check(isnull(L.dive_refusal()), "a hold as a storey no longer stops her diving ([L.dive_refusal()])")

	// ---- No cap: a third storey maps like the rest ----
	var/obj/structure/loft/upper_deck/third = new(mid)
	third.storey = 3
	L.pressure_mapped_at = -1
	L.pressure_scan()
	sub_storeys_check(L.pressure_key(mid, 3) in (L.pressure_rooms + flatten_open(L.pressure_open, L)), "a storey above her second maps as well")
	qdel(third)

	// ---- Saving room air per storey ----
	L.depth_disabled = TRUE
	L.pressure_from_list(list("1,0,0" = 12, "-1,1,-1" = 7, "0,0,0" = 30, "1,99,99" = 5, "x,0,0" = 4))
	sub_storeys_check(L.pressure_air && L.pressure_air["1,0,0"] == 12 && L.pressure_air["-1,1,-1"] == 7 && isnull(L.pressure_air["1,99,99"]) && isnull(L.pressure_air["x,0,0"]), "room air of every storey loads back, off-hull keys are dropped ([json_encode(L.pressure_air)])")
	L.depth_disabled = FALSE
	L.pressure_clear()

	// ---- Plating crosses the sea ----
	sub_storeys_check(sub_storey_plating_flags(upper) == 3 && sub_storey_plating_flags(hf) == 0, "plating goes as flags, and a hold's own steel is not noted")
	var/obj/structure/loft/upper_deck/blank = new(locate(1, 1, 3))
	sub_storey_plating_restore(blank, 3)
	sub_storeys_check(blank.pressure_tight && blank.overhead_sealed, "and comes back on arrival")
	qdel(blank)

	// ---- Diving with her storeys ----
	var/why = L.dive()
	sub_storeys_check(isnull(why) && L.dived && L.dive_storey == -1 && B.z == 3, "she dives down the water storeys on her own level ([why])")
	var/turf/down_mid = locate(5, 5, 3)
	var/turf/down_hold = locate(6, 4, 3)
	sub_storeys_check(loft_at(down_mid, 1) && loft_at(down_mid, 1).pressure_tight && loft_at(down_hold, -1), "her upper deck and hold go down with her, plating and all")
	sub_storeys_check(L.pressure_air && isnum(L.pressure_air[L.pressure_key(down_mid, 1)]) && isnum(L.pressure_air[L.pressure_key(down_hold, -1)]), "each storey's rooms start with air")
	// ---- Each storey breathes its own room ----
	var/mob/living/human/sub_storeys_probe/up_crew = new(down_mid)
	up_crew.loft_floor = loft_at(down_mid, 1)
	var/mob/living/human/sub_storeys_probe/deck_crew = new(down_mid)
	sub_storeys_check(storey_of(up_crew) == 1 && down_mid.outside_air_breathable(up_crew) && down_mid.outside_air_breathable(deck_crew), "both decks breathe while sealed")
	for (var/key in L.pressure_air)
		if (text2num(splittext(key, ",")[1]) == 1)
			L.pressure_air[key] = 0
	sub_storeys_check(!sunken_hull_pressure_breath(down_mid, FALSE, 1) && sunken_hull_pressure_sheltered(down_mid, 1) && sunken_hull_pressure_breath(down_mid, FALSE, 0), "with the scuttle shut, her upper deck's air runs out on its own")
	sub_storeys_check(!down_mid.outside_air_breathable(up_crew) && down_mid.outside_air_breathable(deck_crew), "the crew up there run short, the crew on deck do not")
	var/obj/structure/loft/corner = loft_at(locate(4, 6, 3), 1)
	corner.overhead_sealed = FALSE
	L.pressure_mapped_at = -1
	sub_storeys_check(!sunken_hull_pressure_sheltered(down_mid, 1) && sunken_hull_pressure_breath(down_mid, FALSE, 0), "an open deckhead floods her upper deck, but not her deck under the shut scuttle")
	corner.overhead_sealed = TRUE
	// Something set up on her upper deck while dived is drawn on that deck, not her main deck.
	aloft_mark(up_crew, L.craft)
	aloft_mark(deck_crew, L.craft)
	var/obj/structure/hull_bulkhead/built_up = new(locate(4, 5, 3))
	built_up.storey_fitting_from_builder(up_crew)
	sub_storeys_check(built_up.storey_fitting == 1 && sea_dived_rel_storey(built_up) == 1 && !sea_dived_view_hidden(up_crew, down_mid, 2)[built_up] && sea_dived_view_hidden(deck_crew, down_mid, 2)[built_up], "set up on her upper deck while dived, it shows on that deck ([built_up.storey_fitting], [sea_dived_rel_storey(built_up)])")
	qdel(built_up)
	deck_crew.aloft_in = null
	up_crew.aloft_in = null
	up_crew.loft_floor = null
	qdel(up_crew)
	qdel(deck_crew)
	L.pressure_mapped_at = -1
	why = L.surface()
	sub_storeys_check(isnull(why) && !L.dived && B.z == 3 && loft_at(mid, 1) && loft_at(locate(6, 4, 3), -1), "she surfaces with her storeys ([why])")

	// ---- Phase 3: water between storeys ----
	// A sealed second storey over the middle of her upper deck room: one
	// plated floor walled round in steel, a ladder up from the upper deck.
	for (var/x = 4 to 6)
		for (var/y = 4 to 6)
			var/obj/structure/loft/upper_deck/P2 = new(locate(x, y, 3))
			P2.storey = 2
			P2.pressure_tight = TRUE
			if (x != 5 || y != 5)
				P2.blocks = TRUE
			else
				P2.overhead_sealed = TRUE
	var/obj/structure/loft_stairs/deck_ladder/upper/up2 = new(locate(5, 6, 3))
	up2.set_dir(SOUTH)
	L.pressure_mapped_at = -1
	L.pressure_scan()
	key1 = L.pressure_key(mid, 1)
	var/key2 = L.pressure_key(mid, 2)
	sub_storeys_check(L.pressure_rooms[key2] && (key1 in L.pressure_rooms[key2]), "a ladder up joins her second storey to the upper deck room")
	L.storey_water = list("[key2]" = 1)
	L.step_storey_water(2)
	var/w1 = L.storey_water_at(mid, 1)
	sub_storeys_check(!L.storey_water_at(mid, 2) && abs(w1 - 1 / 9) < 0.01, "water on her second storey runs down the ladder and spreads over the room below ([json_encode(L.storey_water)])")
	var/obj/loft_patch
	for (var/obj/F in L.storey_drip_patches)
		var/list/drip = L.storey_drip_patches[F]
		if (drip[1] == 1)
			loft_patch = F
			break
	var/turf/drip_turf = get_turf(loft_patch)
	var/obj/main_patch = L.storey_drip_floor(mid, 0)
	sub_storeys_check((loft_patch in L.storey_drip_patches) && !(main_patch in L.storey_drip_patches), "the open ladder marks only the newly damp receiving floor")
	var/patch_count = L.storey_drip_patches.len
	var/mob/living/human/sub_storeys_probe/listener = new(mid)
	sub_storeys_check(storey_of(listener) == 0 && !L.storey_drip_listener(mid, 1, listener), "a listener on bare deck beneath the receiving room gets no drip")
	listener.loft_floor = upper
	sub_storeys_check(L.storey_drip_listener(mid, 1, listener), "a nearby listener on the wet floor gets the drip cue")
	listener.loc = locate(mid.x, mid.y, mid.z + 1)
	sub_storeys_check(!L.storey_drip_listener(mid, 1, listener), "a listener on a different physical level gets no drip cue")
	listener.loft_floor = null
	qdel(listener)
	sub_storeys_check(!L.storey_drip_show(drip_turf, 1) && L.storey_drip_patches.len == patch_count, "a second drip in an already damp spot does not replay the cue")
	if (loft_patch)
		var/list/drip = L.storey_drip_patches[loft_patch]
		var/obj/effect/storey_drip_patch/patch = drip[2]
		loft_patch.update_icon()
		sub_storeys_check(!patch.loc && (patch in loft_patch.vis_contents) && !length(patch.vis_contents), "floor redraw preserves a non-map wet patch")
	L.step_storey_water(10)
	sub_storeys_check(abs(L.storey_water_at(mid, 1) - w1) < 0.001, "a sealed room on the surface keeps its water while the scuttle under it is dogged shut")
	sub_storeys_check(!(main_patch in L.storey_drip_patches), "a dogged scuttle leaves no leak cue on the dry deck underneath")
	var/bilge_before = L.water
	scuttle.sub_storey_set_lid(FALSE)
	L.pressure_mapped_at = -1
	L.step_storey_water(0.1)
	var/deck_marked = FALSE
	for (var/obj/F in L.storey_drip_patches)
		var/list/drip = L.storey_drip_patches[F]
		if (drip[1] == 0)
			deck_marked = TRUE
			break
	sub_storeys_check(L.water > bilge_before && deck_marked, "opening the scuttle marks the deck as soon as the first water reaches it")
	L.step_storey_water(10)
	sub_storeys_check(!L.storey_water_at(mid, 1) && L.water > bilge_before, "opened, the scuttle lets it down into her bilge ([L.water] from [bilge_before])")
	sub_storeys_check(!(loft_patch in L.storey_drip_patches), "the upper wet patch is removed after it drains into her bilge")
	L.remove_water(L.water)
	scuttle.sub_storey_set_lid(TRUE)
	L.step_storey_water(1)
	sub_storeys_check(!length(L.storey_drip_patches), "pumped-out receiving floors lose their wet patch")
	// Open the upper deck room to the sea on one side, and dive.
	var/turf/gap = locate(3, 5, 3)
	for (var/obj/structure/hull_bulkhead/W in gap)
		if (W.storey_fitting == 1)
			qdel(W)
	L.pressure_mapped_at = -1
	why = L.dive()
	sub_storeys_check(isnull(why) && L.dived, "with a free-flooding upper deck she still dives ([why])")
	L.step_storey_water(5)
	sub_storeys_check(L.storey_water_at(down_mid, 1) >= 0.5 && L.storey_water_at(down_mid, 2) >= 0.5, "dived, the free-flooding rooms above her deck fill ([json_encode(L.storey_water)])")
	L.step_storey_water(10)
	sub_storeys_check(L.storey_water_at(down_mid, 1) >= STOREY_WATER_FULL && storey_water_share(down_mid, 2) >= STOREY_WATER_FULL && findtext(storey_water_text(1), "ceiling"), "and fill to the deckhead")
	sub_storeys_check(sunken_hull_pressure_breath(down_mid, FALSE, 0), "her main deck under the dogged scuttle stays dry and breathing")
	var/obj/structure/hull_bulkhead/patch = new(locate(3, 5, 3))
	patch.storey_fitting_put(1)
	L.pressure_mapped_at = -1
	sub_storeys_check(L.pressure_room_intact(down_mid, 1) && isnull(L.pressure_room_air(down_mid, 1)), "walled in again, a room full of water is sealed but holds no air")
	// ---- Phase 5: a lock-out trunk shut again is blown dry ----
	var/bank_before = L.air_bank
	L.step_storey_water(10)
	sub_storeys_check(!L.storey_water_at(down_mid, 1) && bank_before - L.air_bank == 100, "her air bank blows the sealed room dry, 10 air a tile ([L.air_bank] from [bank_before], [json_encode(L.storey_water)])")
	L.top_up_air()
	sub_storeys_check(L.pressure_room_air(down_mid, 1), "and the blown room is filled with air again")
	qdel(patch)
	L.pressure_mapped_at = -1
	why = L.surface()
	sub_storeys_check(isnull(why) && !L.dived, "she surfaces ([why])")
	L.step_storey_water(30)
	sub_storeys_check(!L.storey_water_at(mid, 1) && !L.storey_water_at(mid, 2), "on the surface the open rooms shed their water over the side ([json_encode(L.storey_water)])")
	// ---- Phase 4: a periscope on her highest deck ----
	var/obj/structure/hull_periscope/scope = new(mid)
	sub_storeys_check(scope.icon_state == "periscope", "a periscope stands lowered")
	scope.storey_fitting_put(2)
	var/obj/structure/hull_periscope/low_scope = new(locate(4, 4, 3))
	low_scope.storey_fitting_put(1)
	sub_storeys_check(findtext(scope.scope_refusal(null), "surface"), "on the surface her periscope stays lowered ([scope.scope_refusal(null)])")
	sub_storeys_check(findtext(low_scope.scope_refusal(null), "deck over it"), "a periscope with a deck over it cannot be raised")
	why = L.dive()
	sub_storeys_check(isnull(why) && L.dived, "she dives again ([why])")
	var/turf/scope_at = get_turf(scope)
	sub_storeys_check(isnull(scope.scope_refusal(null)) && scope.scope_view() == locate(scope_at.x, scope_at.y, 3) && scope.scope_view(NORTH) == locate(scope_at.x, scope_at.y + 3, 3), "dived, it looks at the surface straight above her, and trains ahead ([scope.scope_refusal(null)])")
	var/mob/living/human/sub_storeys_probe/looker = new(scope_at)
	aloft_mark(looker, L.craft) // came aboard down here
	sub_storeys_check(findtext(scope.scope_refusal(looker), "eyepiece"), "it is worked only from the deck it stands on")
	looker.loft_floor = loft_at(scope_at, 2)
	sub_storeys_check(isnull(scope.scope_refusal(looker)), "standing on her highest deck beside it, the crew can look ([scope.scope_refusal(looker)])")
	looker.loft_floor = null
	qdel(looker)
	why = L.surface()
	sub_storeys_check(isnull(why) && !L.dived, "she surfaces again ([why])")
	qdel(scope)
	qdel(low_scope)
	// ---- Phase 6: adding a storey at a berth ----
	sub_storeys_check(findtext(H.storey_upgrade_level(TRUE), "berth"), "a storey is added only at a berth ([H.storey_upgrade_level(TRUE)])")
	sub_storeys_check(B.storey_extent(TRUE) == 2 && B.storey_extent(FALSE) == -1 && B.storey_beam() == 5 && B.storey_count() == 3, "she knows her top and bottom storeys, her beam and how many storeys she has ([B.storey_extent(TRUE)], [B.storey_extent(FALSE)], [B.storey_beam()], [B.storey_count()])")
	var/list/up_cost = H.storey_upgrade_cost(TRUE)
	var/list/down_cost = H.storey_upgrade_cost(FALSE)
	sub_storeys_check(up_cost["wood"] == 8 && down_cost["steel"] == 4, "each storey she has makes the next dearer ([json_encode(up_cost)] [json_encode(down_cost)])")
	var/list/up_tiles = H.storey_upgrade_tiles(3)
	sub_storeys_check(up_tiles.len == 1 && (mid in up_tiles), "a storey above is laid over the floor of her top storey only")
	var/obj/structure/loft/third_deck = H.storey_upgrade_lay(mid, 3)
	sub_storeys_check(third_deck && third_deck.storey == 3 && third_deck.hide_level == storey_hide_level(3) && loft_at(mid, 3) == third_deck, "a third storey is laid at once")
	var/list/down_tiles = H.storey_upgrade_tiles(-2)
	sub_storeys_check(down_tiles.len == 2, "a storey below is laid under her lowest one ([down_tiles.len])")
	for (var/turf/T in down_tiles)
		H.storey_upgrade_lay(T, -2)
	var/obj/structure/loft_stairs/bilge_way = H.storey_upgrade_join(-2)
	sub_storeys_check(bilge_way && bilge_way.from_storey == -1 && bilge_way.storey == -2 && B.storey_extent(FALSE) == -2, "and a hatch is fitted down to it")
	L.pressure_mapped_at = -1
	L.pressure_scan()
	sub_storeys_check(L.pressure_key(locate(6, 4, 3), -2) in (L.pressure_rooms + flatten_open(L.pressure_open, L)), "the new storeys are mapped into her rooms")
	qdel(bilge_way)
	for (var/turf/T in down_tiles)
		qdel(loft_at(T, -2))
	qdel(third_deck)

	// ---- Saving storey water ----
	L.storey_water_from_list(list("1,0,0" = 0.5, "0,0,0" = 0.3, "1,99,99" = 0.2, "2,0,0" = 2, "x,0,0" = 1))
	sub_storeys_check(L.storey_water && L.storey_water["1,0,0"] == 0.5 && L.storey_water["2,0,0"] == 1 && L.storey_water.len == 2, "storey water loads back for storeys above her deck only, on her own tiles ([json_encode(L.storey_water)])")
	sub_storeys_check(L.to_list()["storey_water"], "and saves with her ledger")
	L.storey_water = null
	// ---- Storeys on land ----
	sub_storeys_check(!storey_water_share(locate(20, 8, 3), 1) && !storey_water_share(locate(20, 8, 3), -1) && !storey_water_share(mid, 0), "a storey with no flood under it is dry")

	// ---- A hull roofed before she was commissioned ----
	for (var/x = 12 to 14)
		for (var/y = 3 to 5)
			var/turf/T = locate(x, y, 3)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 12 to 14)
		for (var/y = 3 to 5)
			var/turf/T = locate(x, y, 3)
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
	sub_storeys_check(locate(/obj/covers) in locate(13, 4, 4), "roofed before commission, her deck above stands on the level above")
	var/obj/structure/hull_tiller/H2 = new(locate(13, 4, 3))
	sub_storeys_check(isnull(H2.commission("Early roof", NORTH)), "she commissions")
	var/obj/roof/R2 = locate() in locate(13, 4, 3)
	sub_storeys_check(loft_at(locate(13, 4, 3), 1) && !(locate(/obj/covers) in locate(13, 4, 4)) && R2 && !R2.building_floor(), "commissioning brings that deck down onto her as a storey at once")
	sub_storeys_check(hull_pressure_shell(locate(13, 4, 3)) && storey_floor_plated(loft_at(locate(13, 4, 3), 1)), "a concrete roof is her deck's ceiling and her upper deck's sealed floor")

/// Returns the keys of the open spots of a scan (probe helper).
/proc/flatten_open(list/spots, datum/hull_ledger/L)
	. = list()
	for (var/list/S in spots)
		. += L.pressure_key(S[1], S[2])

/world/New()
	OpenPort("none")
	try
		sub_storeys_check(!world.port, "fixture has no listening port")
		sub_storeys_probe()
	catch (var/exception/e)
		sub_storeys_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sub_storeys_failures, "runtime_error" = sub_storeys_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
