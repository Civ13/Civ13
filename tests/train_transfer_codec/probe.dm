// Native checks of the production bounded structure-state projection.
// Does not exercise network custody or authorize production departure.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 24
	maxz = 2
	turf = /turf/floor/dirt
	area = /area/caribbean
/world/OpenPort(port)
	if(port == "none") return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Closed train codec fixture"
var/global/list/train_codec_checks = list()
var/global/list/train_codec_failed = list()
var/global/train_codec_runtime_error = FALSE
/world/Error(exception/E)
	train_codec_runtime_error = TRUE
	world.log << "Unexpected fixture runtime: [E] at [E.file]:[E.line]"
	return ..()
/proc/train_codec_check(label, passed)
	train_codec_checks += list(list("label" = label, "passed" = !!passed))
	if(!passed) train_codec_failed += label
// Diagnostic only: never broadens production admission or skips failed checks.
/proc/train_codec_diagnose(obj/structure/A)
	var/list/fields = train_transfer_structure_fields(A.type)
	var/list/ignored = list("train_transfer_id", "train_transfer_journey", "train_transfer_digest", "loc", "locs", "pixloc", "contents", "x", "y", "z")
	world.log << "CODEC DIAG type=[A.type] buckled=[!!A.buckled_mob] fields=[fields ? fields.len : 0]"
	for(var/key in A.get_saved_vars())
		if(!(key in fields) && !(key in ignored))
			var/value = A.vars[key]
			world.log << "CODEC DIAG unprojected key=[key] value=[value] list=[islist(value)] datum=[istype(value, /datum)] length=[length(value)] baseline=[train_transfer_structure_baseline(A, key)]"
			if(key == "animate_movement") world.log << "CODEC DIAG animation initial=[initial(A.animate_movement)] current=[A.animate_movement]"
	var/list/raw = list()
	for(var/key in fields)
		if(!(key in A.vars))
			world.log << "CODEC DIAG absent key=[key]"
			continue
		var/value = A.vars[key]
		if(key in list("material", "padding_material"))
			var/material/M = value
			raw[key] = istype(M) ? M.name : null
			world.log << "CODEC DIAG material key=[key] canonical=[istype(M) && get_material_by_name(M.name) == M]"
		else
			raw[key] = value
		world.log << "CODEC DIAG field=[key] value=[raw[key]] null=[isnull(raw[key])] num=[isnum(raw[key])] text=[istext(raw[key])]"
	world.log << "CODEC DIAG raw_valid=[train_transfer_structure_state_valid(A.type, raw)] raw_count=[raw.len]"
// A rider made without a species (it never needs one here).
/mob/living/human/train_codec_rider/New()
	return
/mob/living/human/train_codec_rider/update_icons()
	return
// A train driven over the east edge (x 20) of the fixture
// (train_edge_crossing.dm): where it lands, and the record its driver carries.
/proc/train_codec_edge_probe()
	for(var/x = 13 to 20)
		track_make_rail(locate(x, 4, 1), EAST, FALSE)
	train_codec_check("edge_run", train_edge_run("east", 4) == 8)
	var/list/centres = train_edge_strip_at("east", 4, 4, TRUE)
	train_codec_check("edge_strip_on_line", islist(centres) && centres.len == 4 && centres[1] == locate(16, 4, 1) && centres[4] == locate(19, 4, 1))
	train_codec_check("edge_strip_too_long", !train_edge_strip_at("east", 4, 8, TRUE))
	train_codec_check("edge_strip_needs_line", !train_edge_strip_at("east", 12, 3, TRUE))
	var/mob/living/human/train_codec_rider/bystander = new(locate(17, 5, 1))
	train_codec_check("edge_strip_bystander_blocks", !train_edge_strip_at("east", 4, 4, TRUE))
	// The line is blocked: fresh track is laid beside it, never through the bystander.
	var/list/landing = train_edge_landing_between("east", 2, 23, 4, 4)
	var/list/laid = islist(landing) ? landing[1] : null
	train_codec_check("edge_fresh_track", islist(laid) && landing[2] && laid[1] == locate(16, 3, 1) && rail_straight_along(locate(20, 3, 1), WEST) && rail_straight_along(locate(16, 3, 1), WEST))
	qdel(bystander)
	landing = train_edge_landing_between("east", 2, 23, 3, 4)
	train_codec_check("edge_line_preferred", islist(landing) && !landing[2] && islist(landing[1]) && landing[1][1] == locate(16, 3, 1))
	// A bend one tile before the tail of the receiving consist finishes moving.
	for(var/x = 18 to 20)
		track_make_rail(locate(x, 10, 1), EAST, FALSE)
	var/obj/structure/rails/turn/right/bend = new(locate(17, 10, 1))
	bend.set_dir(WEST)
	track_make_rail(locate(17, 11, 1), NORTH, FALSE)
	track_make_rail(locate(17, 12, 1), NORTH, FALSE)
	var/list/curve = train_edge_tracked_landing("east", 10, 5)
	train_codec_check("edge_curve_advertised", train_edge_run("east", 10) == 6)
	train_codec_check("edge_curve_centres", islist(curve) && curve[1][1] == locate(17, 12, 1) && curve[1][3] == locate(17, 10, 1) && curve[1][5] == locate(19, 10, 1))
	train_codec_check("edge_curve_facings", islist(curve) && curve[2][1] == NORTH && curve[2][3] == NORTH && curve[2][5] == WEST)
	var/mob/living/human/train_codec_rider/bend_blocker = new(locate(16, 11, 1))
	train_codec_check("edge_curve_deck_blocked", !train_edge_tracked_landing("east", 10, 5))
	qdel(bend_blocker)
	track_make_rail(locate(20, 16, 1), EAST, FALSE)
	track_make_rail(locate(18, 16, 1), EAST, FALSE)
	track_make_rail(locate(19, 15, 1), EAST, FALSE)
	track_make_rail(locate(18, 15, 1), EAST, FALSE)
	var/obj/structure/rails/split/switcher/SW = new(locate(19, 16, 1))
	SW.set_dir(WEST)
	var/list/straight = train_edge_tracked_landing("east", 16, 2)
	var/obj/structure/train_lever/lever = new(locate(19, 16, 1))
	var/serial_before = rail_network_serial
	lever.throw_switch("split")
	var/list/branch = train_edge_tracked_landing("east", 16, 3)
	train_codec_check("edge_switch_aligned", straight && straight[1][1] == locate(18, 16, 1))
	train_codec_check("edge_switch_branch", branch && branch[1][1] == locate(18, 15, 1) && branch[2][3] == WEST && rail_network_serial > serial_before)
	// The record: the rider is collected, never encoded; the crate is.
	var/obj/structure/trains/locomotive/L = new(locate(14, 20, 1))
	L.dir = EAST
	var/obj/structure/closet/crate/C = new(locate(14, 20, 1))
	var/mob/living/human/train_codec_rider/R = new(locate(14, 20, 1))
	var/list/riders = list()
	var/list/capture = train_transfer_capture(L, "ckey:trainfixture", "alpha", "beta", "edge", null, riders)
	if(capture["error"]) world.log << "CODEC DIAG edge capture error: [capture["error"]]"
	var/list/M = capture["manifest"]
	train_codec_check("edge_rider_collected", islist(M) && riders.len == 1 && riders[1][1] == R && riders[1][2] == 1 && riders[1][3] == 2 && !length(M["accounts"]) && length(M["entities"]) == 1 && M["entities"][1]["kind"] == "crate")
	if(!islist(M)) return
	var/list/record = list("manifest" = M, "from" = list(list(14, 20, 1)), "heading" = EAST, "edge" = list("east", 0.5, "beta"))
	train_codec_check("edge_record_ok", train_edge_record_ok(record))
	var/list/P = list("rail_trip" = M["journey"], "rail_seat" = list(1, 2), "train" = record)
	train_codec_check("edge_payload_ok", train_edge_payload_ok(json_decode(json_encode(P))))
	P["rail_seat"] = list(1, 4)
	train_codec_check("edge_bad_seat_refused", !train_edge_payload_ok(P))
	P["rail_seat"] = list(1, 2)
	P["rail_trip"] = md5("another trip")
	train_codec_check("edge_other_trip_refused", !train_edge_payload_ok(P))
	train_codec_check("edge_rider_only_ok", train_edge_payload_ok(list("rail_trip" = M["journey"], "rail_seat" = list(1, 2))))
	var/list/bad = json_decode(json_encode(record))
	bad["from"] = list()
	train_codec_check("edge_short_from_refused", !train_edge_record_ok(bad))
	// Stripped, then built again facing inland on the laid track.
	train_edge_strip(capture)
	train_codec_check("edge_stripped", QDELETED(L) && QDELETED(C) && !QDELETED(R))
	var/list/one = list(locate(19, 3, 1))
	var/obj/structure/trains/B = train_transfer_build(M, one, WEST, TRUE)
	train_codec_check("edge_built_inland", istype(B) && B != L && B.loc == one[1] && B.dir == WEST && (locate(/obj/structure/closet/crate) in B.loc))
	train_codec_check("edge_seat_turf", train_edge_seat_in(train_consist_list(B), 1, 2) == one[1])
	var/list/corner_manifest = json_decode(json_encode(M))
	var/list/sections = corner_manifest["segments"]
	var/list/tail = sections[1].Copy()
	tail["id"] = "[tail["id"]]:tail"
	sections += list(tail)
	var/obj/structure/trains/corner = train_transfer_build(corner_manifest, list(locate(17, 12, 1), locate(19, 10, 1)), WEST, TRUE, list(NORTH, WEST))
	var/obj/structure/closet/crate/curve_load = corner ? (locate(/obj/structure/closet/crate) in corner.loc) : null
	train_codec_check("edge_rebuild_facings", corner && corner.dir == NORTH && corner.connected && corner.connected.dir == WEST && curve_load && curve_load.dir == turn(M["entities"][1]["dir"], 90))
	train_codec_check("edge_railheads_clean", length(train_edge_clean_railheads(list(list("east", "beta", 0.4, 9, 0.05), list("up", "beta", 0.4, 9, 0.05), list("east", "beta", 2, 9, 0.05)))) == 1)
// Journeys between lands (train_journeys.dm): lines, the planner over
// lands given by hand, the record and the end of a journey.
/proc/train_codec_journey_probe()
	for(var/x = 2 to 7)
		track_make_rail(locate(x, 20, 1), EAST, FALSE)
		track_make_rail(locate(x, 23, 1), EAST, FALSE)
	var/a = rail_journey_line(locate(2, 20, 1))
	var/b = rail_journey_line(locate(2, 23, 1))
	train_codec_check("journey_lines_apart", a && b && a != b && rail_journey_line(locate(7, 20, 1)) == a)
	train_codec_check("journey_no_rail_no_line", !rail_journey_line(locate(2, 21, 1)))
	var/obj/structure/train_lineside/station/board = new(locate(4, 19, 1))
	board.set_station("Alpha Halt")
	var/list/stations = rail_journey_stations()
	var/advertised = FALSE
	for(var/list/S in stations)
		if(S[1] == "Alpha Halt" && S[2] == a)
			advertised = TRUE
	train_codec_check("journey_station_advertised", advertised)
	var/list/lands = list(
		"alpha" = list(list(list("east", "beta", 0.52, 9, 0.05)), list(a), list(list("Alpha Halt", a))),
		"beta" = list(list(list("west", "alpha", 0.5, 9, 0.05), list("north", "gamma", 0.3, 9, 0.05)), list(1, 1), list(list("Beta Junction", 1))),
		"gamma" = list(list(list("south", "beta", 0.31, 9, 0.05)), list(2), list(list("Gamma Terminus", 2), list("Elsewhere", 3))))
	var/list/plans = rail_journey_plan(locate(4, 20, 1), "Alpha Halt", lands.Copy(), "alpha")
	train_codec_check("journey_plans_over_lands", plans.len == 2 && plans["Beta Junction (beta)"] && plans["Gamma Terminus (gamma)"] && !plans["Alpha Halt"])
	var/list/J = plans["Gamma Terminus (gamma)"]
	var/list/legs = J ? J["legs"] : null
	train_codec_check("journey_legs_in_order", legs && legs.len == 2 && legs[1][1] == "alpha" && legs[1][2] == "east" && legs[1][3] == "beta" && legs[2][1] == "beta" && legs[2][2] == "north" && legs[2][3] == "gamma" && J["to"] == "gamma" && J["station"] == "Gamma Terminus")
	train_codec_check("journey_other_line_left_out", !plans["Elsewhere (gamma)"])
	var/list/apart = lands.Copy()
	apart["beta"] = list(list(list("west", "alpha", 0.9, 9, 0.05), list("north", "gamma", 0.3, 9, 0.05)), list(1, 1), list(list("Beta Junction", 1)))
	train_codec_check("journey_railheads_must_meet", !length(rail_journey_plan(locate(4, 20, 1), "Alpha Halt", apart, "alpha")))
	train_codec_check("journey_other_track_not_joined", !length(rail_journey_plan(locate(4, 23, 1), null, lands.Copy(), "alpha")))
	train_codec_check("journey_record_ok", J && rail_journey_ok(json_decode(json_encode(J))))
	var/list/bad = json_decode(json_encode(J))
	bad["legs"][1][2] = "up"
	train_codec_check("journey_bad_leg_refused", !rail_journey_ok(bad))
	train_codec_check("journey_needs_the_train", !train_edge_payload_ok(list("rail_trip" = md5("a trip"), "rail_seat" = list(1, 2), "rail_journey" = J)))
	var/list/clean = rail_journey_clean_advert(list("stations" = list(list("Alpha Halt", a), list("", 1), list("Far", 999)), "heads" = list(1, 2)), list(list("east", "beta", 0.5, 9, 0.05)))
	train_codec_check("journey_advert_cleaned", length(clean["stations"]) == 1 && !length(clean["heads"]))
	var/obj/structure/trains/locomotive/engine = new(locate(5, 20, 1))
	engine.dir = EAST
	rail_journey_arrived(engine, list("to" = "here", "station" = "Somewhere Else", "legs" = list()), null)
	train_codec_check("journey_rides_on_the_engine", engine.rail_journey && engine.rail_journey["station"] == "Somewhere Else")
	rail_journey_sighted(engine, board)
	var/kept = !!engine.rail_journey
	var/here = shard_group && shard_group.enabled ? shard_group.region : "here"
	engine.rail_journey = list("to" = here, "station" = "Alpha Halt", "legs" = list())
	rail_journey_sighted(engine, board)
	train_codec_check("journey_ends_at_its_station", kept && !engine.rail_journey)
	qdel(engine)
	qdel(board)
	for(var/x = 2 to 7)
		for(var/obj/structure/rails/R in locate(x, 20, 1))
			qdel(R)
		for(var/obj/structure/rails/R in locate(x, 23, 1))
			qdel(R)
/proc/train_codec_probe()
	var/obj/structure/closet/crate/C = new(locate(3, 3, 1))
	C.name = "Journey cargo"
	C.health = 731
	C.locked = TRUE
	C.custom_code = 1793
	train_codec_diagnose(C)
	var/list/state = train_transfer_structure_state(C)
	train_codec_check("crate_capture", islist(state))
	var/list/wire_state = islist(state) ? json_decode(json_encode(state)) : null
	train_codec_check("crate_wire_valid", train_transfer_structure_state_valid(C.type, wire_state))
	var/obj/structure/closet/crate/restored = new(locate(6, 6, 1))
	var/applied = train_transfer_apply_structure_state(restored, wire_state)
	train_codec_check("crate_state_roundtrip", applied && restored.name == C.name && restored.health == C.health && restored.locked == C.locked && restored.custom_code == C.custom_code)
	C.alpha = 123
	train_codec_check("unknown_durable_field_refused", !train_transfer_structure_state(C))
	C.alpha = initial(C.alpha)
	var/list/missing = islist(state) ? state.Copy() : list()
	missing -= "custom_code"
	train_codec_check("missing_field_refused", !train_transfer_structure_state_valid(C.type, missing))
	var/list/extra = islist(state) ? state.Copy() : list()
	extra["unexpected"] = "bad"
	train_codec_check("unknown_wire_field_refused", !train_transfer_structure_state_valid(C.type, extra))
	var/list/mistyped = islist(state) ? state.Copy() : list()
	mistyped["health"] = "healthy"
	train_codec_check("invalid_scalar_refused", !train_transfer_structure_state_valid(C.type, mistyped))
	train_codec_check("crate_subtype_supported", !!train_transfer_structure_fields(/obj/structure/closet/crate/large))
	train_codec_check("non_closet_path_refused", !train_transfer_closet_path("/obj/structure/bed") && !train_transfer_closet_path("/obj/item/weapon/crowbar"))
	var/obj/structure/bed/B = new(locate(2, 2, 1))
	B.persistence_bed_owner_ckey = "trainfixture"
	train_codec_diagnose(B)
	var/list/bed_state = train_transfer_structure_state(B)
	train_codec_check("bed_owner_and_material", islist(bed_state) && bed_state["persistence_bed_owner_ckey"] == "trainfixture" && bed_state["material"] == B.material.name)
	train_codec_check("legacy_berth_without_placer", islist(bed_state) && !("persistence_bed_placed_by" in bed_state) && train_transfer_structure_state_valid(B.type, bed_state))
	B.persistence_bed_placed_by = "@2trainfixture"
	var/list/placed = train_transfer_structure_state(B)
	train_codec_check("placed_berth_wire", placed?["persistence_bed_placed_by"] == "@2trainfixture")
	B.persistence_bed_placed_by = null
	train_codec_check("placed_berth_restores_owner", train_transfer_apply_structure_state(B, placed) && B.persistence_bed_placed_by == "@2trainfixture")
	train_codec_check("legacy_berth_clears_placement", train_transfer_apply_structure_state(B, bed_state) && isnull(B.persistence_bed_placed_by))
	var/list/bad_material = islist(bed_state) ? bed_state.Copy() : list()
	bad_material["material"] = "not-a-real-material"
	train_codec_check("unknown_material_refused", !train_transfer_structure_state_valid(B.type, bad_material))
/proc/train_codec_baseline_probe()
	var/obj/structure/closet/crate/C = new(locate(4, 4, 1))
	for(var/key in list("paths", "climbers"))
		var/list/values = C.vars[key]
		values += "custom"
		train_codec_check("active_[key]_refused", !train_transfer_structure_state(C))
		values.Cut()
	var/obj/structure/closet/crate/other = new(locate(5, 5, 1))
	C.vis_contents += other
	train_codec_check("vis_contents_refused", !train_transfer_structure_state(C))
	train_codec_check("vis_locs_refused", !train_transfer_structure_state(other))
	C.vis_contents.Cut()
	C.underlays += image(C.icon, "custom")
	train_codec_check("underlays_refused", !train_transfer_structure_state(C))
	C.underlays.Cut()
	C.animate_movement = 1
	train_codec_check("animation_refused", !train_transfer_structure_state(C))
	C.animate_movement = 2
	C.vars["override"] = 1
	train_codec_check("override_refused", !train_transfer_structure_state(C))
	C.vars["override"] = 0
	C.transform = matrix(2, 0, 0, 0, 1, 0)
	train_codec_check("transform_refused", !train_transfer_structure_state(C))
	C.transform = matrix()
	C.filters += filter(type="blur", size=1)
	train_codec_check("filters_refused", !train_transfer_structure_state(C))
	C.filters = null
	C.overlays += image(C.icon, "custom")
	train_codec_check("crate_overlay_refused", !train_transfer_structure_state(C))
	C.overlays.Cut()
	train_codec_check("baseline_restored_admitted", islist(train_transfer_structure_state(C)))
	var/obj/structure/bed/B = new(locate(7, 7, 1))
	B.overlays += image(B.icon, "custom")
	train_codec_check("custom_bed_overlay_refused", !train_transfer_structure_state(B))
/proc/train_codec_kit(kind, x, y, z = 1)
	var/obj/structure/train_car_kit/K = new(locate(x, y, z))
	K.set_kind(kind)
	K.furnished = TRUE
	return K.assemble(NORTH)
/proc/train_codec_chain(obj/structure/trains/head)
	var/list/cars = list()
	while(head && cars.len < 64)
		cars += head
		head = head.connected
	return cars
// A copy of the manifest with one change made by the caller, as wire text.
/proc/train_codec_refused(list/M)
	return !train_transfer_decode(json_encode(M))
// A main-line diesel and a loaded hopper: capture, wire, build and the
// manifests a hostile or stale sender could offer instead.
/proc/train_codec_heavy_probe()
	var/obj/structure/trains/locomotive/heavy_diesel/mainline/E = train_codec_kit("loco_dieselmain", 3, 22)
	var/list/unit = train_codec_chain(E)
	train_codec_check("heavy_engine_assembled", istype(E) && unit.len == 6)
	var/obj/structure/trains/platform/last = unit[unit.len]
	var/obj/structure/trains/platform/H = train_codec_kit("hopper", 3, 16)
	last.connected = H
	var/list/cars = train_codec_chain(E)
	E.fuel = 321.4
	E.sand = 7
	E.mileage = 1234
	E.front_coupling = 40
	last.rear_auto = TRUE
	H.front_auto = TRUE
	H.bulk_path = "/obj/item/stack/ore/coal"
	H.bulk_amount = 300
	H.update_bulk()
	H.handbrake = TRUE
	H.axle_oil = -20.6
	H.brake_shoes = 120
	var/list/capture = train_transfer_capture(E, "ckey:trainfixture", "alpha", "beta", "station")
	if(capture["error"]) world.log << "CODEC DIAG capture error: [capture["error"]]"
	var/list/M = capture["manifest"]
	train_codec_check("heavy_capture", islist(M) && M["version"] == 2 && length(M["segments"]) == cars.len)
	if(!islist(M)) return
	var/text = json_encode(M)
	var/list/wire = train_transfer_decode(text)
	train_codec_check("heavy_wire_valid", islist(wire))
	if(!islist(wire)) return
	var/list/S1 = wire["segments"][1]
	train_codec_check("heavy_engine_segment", S1["type"] == "[E.type]" && S1["car_kind"] == "loco_dieselmain" && S1["seg_index"] == 1 && S1["fuel"] == 321 && S1["car_id"] == E.car_id)
	var/levers = 0
	for(var/list/entity in wire["entities"])
		var/list/payload = entity["payload"]
		if(entity["kind"] == "fitting" && payload["type"] == "/obj/structure/train_hopper_lever") levers++
	train_codec_check("hopper_lever_travels", levers == 1)
	// The source is removed before the destination builds; the fixture has no
	// garbage collector, so the removed objects' tags are cleared by hand.
	var/list/gone = capture["cars"] + capture["loads"]
	train_transfer_remove(M["id"], M["journey"])
	for(var/atom/movable/A in gone) A.train_transfer_id = null
	var/list/centres = list()
	for(var/i in 1 to cars.len) centres += locate(8, 23 - i, 1)
	var/obj/structure/trains/locomotive/heavy_diesel/mainline/B = train_transfer_build(wire, centres)
	var/list/built = train_codec_chain(B)
	train_codec_check("heavy_build", istype(B) && B != E && built.len == cars.len && B.loc == centres[1] && B.car_id == S1["car_id"] && length(B.body_parts) >= 2)
	if(!istype(B) || built.len != cars.len) return
	var/sections = TRUE
	for(var/i in 2 to 6)
		var/obj/structure/trains/platform/P = built[i]
		if(!istype(P) || P.seg_index != i || P.car_id != B.car_id || P.car_kind != "loco_dieselmain" || !length(P.deck_parts) || P.car_engine() != B) sections = FALSE
	train_codec_check("heavy_body_sections", sections && B.rear_cab() == built[6])
	train_codec_check("engine_state_roundtrip", B.fuel == 321 && B.sand == 7 && B.mileage == 1234 && B.front_coupling == 40 && !B.on)
	var/obj/structure/trains/platform/BL = built[6]
	var/obj/structure/trains/platform/BH = built[7]
	train_codec_check("car_state_roundtrip", BL.rear_auto && BH.front_auto && BH.bulk_path == "/obj/item/stack/ore/coal" && BH.bulk_amount == 300 && BH.bulk_fill == 1 && BH.handbrake && BH.axle_oil == -21 && BH.brake_shoes == 120)
	var/rebuilt = 0
	for(var/obj/structure/train_hopper_lever/lever in range(1, BH)) rebuilt++
	train_codec_check("lever_rebuilt", rebuilt == 1)
	var/list/X = json_decode(text)
	var/list/segments = X["segments"]
	segments.Cut(6, 7)
	train_codec_check("truncated_body_refused", train_codec_refused(X))
	X = json_decode(text)
	segments = X["segments"]
	segments.Cut(1, 2)
	train_codec_check("headless_body_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][1]["state"]["front_coupling"] = 101
	train_codec_check("state_range_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][1]["state"]["icon"] = "custom"
	train_codec_check("unknown_state_refused", train_codec_refused(X))
	X = json_decode(text)
	var/list/stateless = X["segments"][7]
	stateless -= "state"
	train_codec_check("missing_state_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][7]["state"]["bulk_path"] = "/obj/item/weapon/gun"
	train_codec_check("bad_bulk_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][7]["state"]["bulk_amount"] = 801
	train_codec_check("overload_refused", train_codec_refused(X))
	X = json_decode(text)
	X["version"] = 1
	train_codec_check("old_version_refused", train_codec_refused(X))
	X = json_decode(text)
	for(var/i in 7 to cars.len) X["segments"][i]["car_id"] = S1["car_id"]
	train_codec_check("shared_car_id_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][1]["fuel"] = 601
	train_codec_check("fuel_limit_refused", train_codec_refused(X))
	X = json_decode(text)
	X["segments"][1]["type"] = "/obj/structure/trains/locomotive"
	train_codec_check("plain_engine_body_refused", train_codec_refused(X))
	train_codec_check("unchanged_copy_admitted", !train_codec_refused(json_decode(text)))
	BL.derailed = TRUE
	var/list/again = train_transfer_capture(B, "ckey:trainfixture", "beta", "alpha", "station")
	train_codec_check("derailed_refused", istext(again["error"]))
	BL.derailed = FALSE
	B.broken_down = TRUE
	again = train_transfer_capture(B, "ckey:trainfixture", "beta", "alpha", "station")
	train_codec_check("broken_engine_refused", istext(again["error"]))
	B.broken_down = FALSE
	var/obj/structure/trains/locomotive/coal/mainline/steam = new(locate(11, 22, 1))
	steam.water = 55.5
	steam.pressure = 40
	steam.clinker = 30
	steam.plug_dropped = TRUE
	steam.injector = FALSE
	var/list/steam_state = train_transfer_car_state(steam)
	var/list/steam_wire = islist(steam_state) ? json_decode(json_encode(steam_state)) : null
	var/obj/structure/trains/locomotive/coal/mainline/other = new(locate(11, 10, 1))
	train_codec_check("steam_state_roundtrip", train_transfer_apply_car_state(other, steam_wire) && other.water == 56 && other.pressure == 40 && other.clinker == 30 && other.plug_dropped && !other.injector)
// Replay a departure against an earlier checkpoint with different stock at the edge.
/proc/train_codec_departure_probe()
	var/turf/dock = locate(3, 1, 1)
	var/turf/earlier = locate(8, 1, 1)
	var/mob/living/human/train_codec_rider/H = new(dock)
	H.persistence_owner_ckey = "driver"
	H.real_name = "Alex Driver"
	var/obj/structure/trains/locomotive/engine = new(earlier)
	engine.dir = EAST
	var/obj/structure/closet/crate/crate = new(earlier)
	var/obj/item/weapon/crowbar/taken = new(crate)
	var/obj/item/weapon/crowbar/spare = new(crate)
	var/savefile/F = new("train-checkpoint.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/crate_ref = map_storage.BuildVarDirectory(F, crate, 1)
	var/ref = map_storage.BuildVarDirectory(F, engine, 1)
	var/spare_id = spare.train_edge_source_id
	var/taken_id = taken.train_edge_source_id
	train_codec_check("two identical checkpoint tools have distinct IDs", train_edge_source_id_valid(spare_id) && spare_id != taken_id && train_edge_source_id_valid(taken_id))
	map_storage.clear_bookkeeping()
	spare.forceMove(earlier)
	crate.forceMove(dock)
	engine.forceMove(dock)
	var/list/captured = train_transfer_capture(engine, "ckey:driver", "alpha", "beta", "edge", null, list())
	var/list/M = captured["manifest"]
	train_codec_check("production capture accepts the train", islist(M))
	if (!M)
		world.log << "Capture refused: [captured["error"]]"
		return
	var/list/record = list("manifest" = M, "from" = list(list(dock.x, dock.y, dock.z)), "heading" = EAST, "edge" = list("east", 0.5, "beta"))
	var/list/P = json_decode(json_encode(list("train" = record, "rail_trip" = M["journey"], "rail_seat" = list(1, 2))))
	train_codec_check("the train journal payload is valid", train_edge_payload_ok(P))
	train_edge_strip(captured)
	qdel(spare)
	crate = map_storage.Load_Entry(F, crate_ref, null, earlier)
	if (crate)
		crate.after_load()
		crate.persistence_restore_finished()
	spare = null
	taken = null
	for (var/obj/item/weapon/crowbar/I in crate)
		if (I.train_edge_source_id == spare_id)
			spare = I
		if (I.train_edge_source_id == taken_id)
			taken = I
	train_codec_check("the checkpoint restores the crate and both tools", crate && taken && spare)
	if (!crate || !taken || !spare) return
	engine = map_storage.Load_Entry(F, ref, null, earlier)
	if (engine)
		engine.after_load()
		engine.persistence_restore_finished()
	train_codec_check("production loader restores the engine to its earlier tile", engine && engine.loc == earlier)
	if (!engine) return
	var/obj/structure/trains/locomotive/other = new(dock)
	var/obj/item/weapon/crowbar/bar = new(dock)
	var/list/bad = json_decode(json_encode(P))
	bad["train"]["manifest"]["entities"][1]["payload"]["items"][1]["edge_source_id"] = 17
	train_codec_check("invalid crate item identity is rejected", !train_edge_payload_ok(bad))
	var/list/legacy = json_decode(json_encode(P))
	legacy["train"]["manifest"]["segments"][1]["id"] = "[M["id"]]:s1"
	train_codec_check("legacy positional manifests still decode", train_edge_payload_ok(legacy))
	train_edge_replayed(H, legacy)
	train_codec_check("a legacy journal preserves both trains", !QDELETED(engine) && !QDELETED(other))
	other.train_edge_source_id = engine.train_edge_source_id
	train_edge_replayed(H, P)
	train_codec_check("duplicate checkpoint IDs preserve both trains", !QDELETED(engine) && !QDELETED(other))
	other.train_edge_source_id = null
	var/obj/structure/trains/locomotive/tail = new(get_step(earlier, WEST))
	var/list/segments = M["segments"].Copy()
	var/list/second = segments[1].Copy()
	second["id"] = tail.ensure_train_edge_source_id()
	segments += list(second)
	engine.connected = tail
	var/list/pair = train_edge_checkpoint_cars(segments)
	train_codec_check("both identified sections of a coupled train match", length(pair) == 2 && pair[1] == engine && pair[2] == tail)
	engine.connected = other
	train_codec_check("a same-type replacement tail of the same length does not match", !train_edge_checkpoint_cars(segments))
	train_edge_replayed(H, P)
	train_codec_check("a changed consist is left intact", !QDELETED(engine) && !QDELETED(other))
	engine.connected = null
	var/obj/item/weapon/crowbar/extra = new(earlier)
	train_edge_replayed(H, P)
	train_codec_check("another locomotive and its cargo survive at the recorded departure tile", !QDELETED(other) && !QDELETED(bar))
	train_codec_check("the reloaded locomotive at its earlier position leaves", QDELETED(engine))
	train_codec_check("only the crate and the tool that crossed leave the checkpoint", QDELETED(crate) && QDELETED(taken) && !QDELETED(spare) && spare.loc == earlier)
	train_codec_check("uncaptured cargo stays on the restored deck tile", !QDELETED(extra) && extra.loc == earlier)
	var/obj/structure/trains/returning = train_transfer_build(M, list(earlier), EAST, TRUE)
	train_codec_check("the returning train rebuilds from the same manifest", istype(returning))
	train_edge_replayed(H, P)
	train_codec_check("a repeated departure preserves the rebuilt train and the bystander", returning && !QDELETED(returning) && !QDELETED(other))

/proc/train_codec_storage_wagon_probe()
	var/list/types = list(/obj/structure/trains/storage, /obj/structure/trains/storage/miningcart, /obj/structure/trains/storage/tender, /obj/structure/trains/storage/closed)
	var/turf/engine_tile = locate(10, 22, 1)
	var/turf/wagon_tile = get_step(engine_tile, WEST)
	for (var/path in types)
		var/obj/structure/trains/locomotive/engine = new(engine_tile)
		var/obj/structure/trains/storage/wagon = new path(wagon_tile)
		engine.dir = EAST
		wagon.dir = EAST
		wagon.handbrake = TRUE
		engine.connected = wagon
		var/list/capture = train_transfer_capture(engine, "ckey:storagefixture", "alpha", "beta", "edge", null, list())
		var/list/manifest = capture["manifest"]
		var/list/wire = manifest ? train_transfer_decode(json_encode(manifest)) : null
		var/list/segments = wire?["segments"]
		var/list/wagon_segment = length(segments) == 2 ? segments[2] : null
		train_codec_check("[path] empty wagon and coupled locomotive fit the existing manifest without freight",
			wagon_segment?["type"] == "[path]" && !length(wire?["entities"]))
		var/obj/structure/trains/rebuilt = wire ? train_transfer_build(wire, list(locate(10, 23, 1), locate(9, 23, 1)), EAST, TRUE) : null
		var/obj/structure/trains/storage/rebuilt_wagon = rebuilt?.connected
		var/obj/item/weapon/storage/internal/original_bin = wagon.storage
		var/obj/item/weapon/storage/internal/rebuilt_bin = train_transfer_wagon_storage(rebuilt_wagon)
		train_codec_check("[path] rebuilds its own empty bin and retains its handbrake",
			rebuilt_wagon?.type == path && rebuilt_wagon.handbrake && rebuilt_bin && rebuilt_bin != original_bin && !length(rebuilt_bin.contents) && rebuilt_bin.storage_slots == original_bin.storage_slots && rebuilt_bin.can_hold.len == original_bin.can_hold.len)
		var/obj/item/stack/ore/coal/coal = new(original_bin, 2)
		var/list/loaded = train_transfer_capture(engine, "ckey:storagefixture", "alpha", "beta", "edge", null, list())
		var/list/bin_extra = loaded["manifest"] ? loaded["manifest"]["segments"][2]["extra"] : null
		train_codec_check("[path] carries loaded internal storage in its bin extra, the consist and coal intact",
			!loaded["error"] && islist(bin_extra) && length(bin_extra["bin"]) == 1 && engine.connected == wagon && wagon.loc == wagon_tile && coal.loc == original_bin && coal.amount == 2)
		qdel(coal)
		var/obj/item/stack/ore/coal/extra = new(wagon, 1)
		var/list/unsupported = train_transfer_capture(engine, "ckey:storagefixture", "alpha", "beta", "edge", null, list())
		train_codec_check("[path] rejects a second direct child without moving it",
			istext(unsupported["error"]) && extra.loc == wagon && length(wagon.contents) == 2)
		qdel(extra)
		qdel(wagon)
		qdel(engine)
		qdel(rebuilt_wagon)
		qdel(rebuilt)

/proc/train_codec_storage_replay_probe()
	var/turf/earlier = locate(3, 22, 1)
	var/turf/departure = locate(20, 22, 1)
	var/obj/structure/trains/storage/closed/wagon = new(earlier)
	wagon.dir = EAST
	var/obj/item/stack/ore/coal/coal = new(wagon.storage, 2)
	var/savefile/F = new("wagon-checkpoint.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, wagon, 1)
	map_storage.clear_bookkeeping()
	coal.forceMove(locate(5, 23, 1))
	wagon.forceMove(departure)
	var/list/capture = train_transfer_capture(wagon, "ckey:storagefixture", "alpha", "beta", "edge", null, list())
	var/list/M = capture["manifest"]
	var/list/record = list("manifest" = M, "from" = list(list(departure.x, departure.y, departure.z)), "heading" = EAST, "edge" = list("east", 0.5, "beta"))
	var/list/payload = list("train" = record, "rail_trip" = M?["journey"], "rail_seat" = list(1, 2))
	train_codec_check("the emptied closed wagon enters the replay journal", M && train_edge_payload_ok(payload))
	if (!M)
		return
	train_edge_strip(capture)
	qdel(coal)
	wagon = map_storage.Load_Entry(F, ref, null, earlier)
	if (wagon)
		wagon.after_load()
		wagon.persistence_restore_finished()
	coal = locate() in wagon?.storage
	train_codec_check("the earlier checkpoint still contains its original coal", wagon?.loc == earlier && coal && coal.amount == 2)
	if (!wagon || !coal)
		return
	var/mob/living/human/train_codec_rider/H = new(departure)
	train_edge_replayed(H, payload)
	train_codec_check("replayed departure removes only the wagon and sets down its uncaptured coal", QDELETED(wagon) && !QDELETED(coal) && coal.loc == earlier && coal.amount == 2)

// Only the wires' energised state is supplied here; arrival uses the actual
// catenary geometry, rail trace and production vehicle reconstruction.
/obj/structure/train_catenary/train_codec_live/line_live()
	return TRUE

/obj/map_metadata/train_codec_arrival
	edge_crossing_z = 2
/obj/map_metadata/train_codec_arrival/New()
	return

/proc/train_codec_electric_probe()
	var/x = 6
	for (var/kind in list("loco_electric", "loco_tram"))
		var/obj/structure/trains/locomotive/electric/source = train_codec_kit(kind, x, 23, 2)
		var/list/cars = train_codec_chain(source)
		train_codec_check("[kind]_complete_body", source && cars.len == 4)
		if (!source || cars.len != 4)
			continue
		var/obj/structure/train_catenary/mast = new(source.loc)
		mast.anchored = TRUE
		source.on = TRUE
		source.sand = 4
		source.line_live = TRUE
		var/list/capture = train_transfer_capture(source, "ckey:trainfixture", "alpha", "beta", "edge")
		var/list/wire = train_transfer_decode(json_encode(capture["manifest"]))
		train_codec_check("[kind]_fixed_mast_stays_source", wire && !train_platform_carries(mast) && mast.loc == source.loc)
		if (!wire)
			world.log << "Electric crossing capture: [capture["error"]]"
			for (var/obj/structure/bed/chair/comfy/blue/seat in range(3, source))
				if (!train_transfer_structure_state(seat))
					train_codec_diagnose(seat)
					break
			continue
		var/list/parts = wire["segments"]
		var/list/first = parts[1]
		train_codec_check("[kind]_wire_has_engine_and_body", first["type"] == "[source.type]" && first["car_kind"] == kind && parts.len == 4)
		var/list/truncated = json_decode(json_encode(wire))
		var/list/short_body = truncated["segments"]
		short_body.Cut(4)
		train_codec_check("[kind]_incomplete_body_refused", train_codec_refused(truncated))
		var/list/destination = list(locate(x, 16, 2), locate(x, 17, 2), locate(x, 18, 2), locate(x, 19, 2))
		var/obj/structure/trains/locomotive/electric/arrived = train_transfer_build(wire, destination, SOUTH, TRUE)
		var/seat_count = 0
		for (var/obj/structure/bed/chair/comfy/blue/seat in range(3, destination[1]))
			if (seat.train_transfer_id == arrived?.train_transfer_id)
				seat_count++
		train_codec_check("[kind]_rebuilds_same_type_and_whole_body", arrived && arrived.type == source.type && arrived.loc == destination[1] && train_codec_chain(arrived).len == 4 && seat_count == (kind == "loco_tram" ? 4 : 0))
		train_codec_check("[kind]_collector_and_power_not_carried", arrived && !arrived.on && !arrived.line_live && !arrived.line_net && arrived.sand == 4)
		var/problem = arrived?.start_problem()
		train_codec_check("[kind]_dead_destination_requires_a_wire", findtext(problem, "no overhead line"))
		x += 9
	map = new /obj/map_metadata/train_codec_arrival
	for (var/tile_x = 14 to 20)
		track_make_rail(locate(tile_x, 7, 2), EAST, FALSE)
		track_make_rail(locate(tile_x, 13, 2), EAST, FALSE)
	var/obj/structure/train_catenary/train_codec_live/live = new(locate(16, 15, 2))
	live.anchored = TRUE
	live.dir = SOUTH
	train_catenary |= live
	var/list/ordinary = train_edge_landing_between("east", 7, 13, 7, 4)
	var/list/electric = train_edge_landing_between("east", 7, 13, 7, 4, list(1))
	train_codec_check("diesel_uses_nearest_clear_line", ordinary && ordinary[1][1] == locate(16, 7, 2))
	train_codec_check("electric_prefers_powered_receiving_track", electric && electric[1][1] == locate(16, 13, 2) && !electric[2])
	if (!electric || electric[1][1] != locate(16, 13, 2))
		world.log << "Electric landing fixture: powered trace=[!!train_edge_tracked_landing("east", 13, 4)] mast=[train_catenary_over(locate(16, 13, 2))] actual=[electric?[1]?[1]]"
	train_catenary -= live
	electric = train_edge_landing_between("east", 7, 13, 7, 4, list(1))
	train_codec_check("electric_without_wire_stays_intact_on_existing_track", electric && electric[1][1] == locate(16, 7, 2) && !electric[2])

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new
	try
		train_codec_probe()
		train_codec_baseline_probe()
		train_codec_heavy_probe()
		train_codec_journey_probe()
		train_codec_edge_probe()
		train_codec_departure_probe()
		train_codec_storage_wagon_probe()
		train_codec_storage_replay_probe()
		train_codec_electric_probe()
	catch(var/exception/E)
		train_codec_runtime_error = TRUE
		world.log << "Fixture aborted: [E] at [E.file]:[E.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "check_count" = train_codec_checks.len, "failed_labels" = train_codec_failed, "runtime_error" = train_codec_runtime_error, "checks" = train_codec_checks)), "result.json")
	world.log << "COMPLETE train codec fixture"
	del(world)
