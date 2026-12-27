// House plan probe (tests/house_plans/run.py). A small world with soft ground
// and open air above it, where every plan is first judged as drawn and then
// really built: each wall, window, door and pillar as the object a builder
// would place, each roof tile through building_design_error() and
// building_construct_roof(). The plan's verdict on every roof tile must be
// the game's.

/world
	maxx = HOUSE_PLAN_SIDE + 2
	maxy = HOUSE_PLAN_SIDE + 2
	maxz = HOUSE_PLAN_STOREYS + 1
	turf = /turf/floor/dirt
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/house_tester/New()
	return

var/global/house_probe_checks = 0

/proc/house_assert(condition, message)
	if (!condition)
		throw EXCEPTION(message)
	house_probe_checks++
	world.log << "HOUSE PASS: [message]"

// The turf of a plan tile: the sheet's north is the world's.
/proc/house_probe_turf(s, x, y)
	return locate(x + 1, HOUSE_PLAN_SIDE + 2 - y, s)

/proc/house_probe_clear()
	// A new roof looks at its tile a tick after it is built: let it.
	sleep(3)
	for (var/turf/T in world)
		for (var/atom/movable/A in T)
			if (istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))
				continue
			qdel(A)
	sleep(1)

// Whether a real floor of the storey below lies under a tile.
/proc/house_probe_floor_under(turf/T)
	if (T.z <= 1)
		return TRUE
	for (var/obj/covers/C in T)
		if (C.building_roof())
			return TRUE
	return FALSE

// Sets the braces of storey s of plan D against their walls, facing them as
// the plan reads them.
/proc/house_probe_braces(datum/house_plan/D, s)
	var/list/pieces = house_plan_pieces()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			var/key = D.piece_key(s, x, y)
			if (!key || pieces[key]["kind"] != "brace")
				continue
			var/turf/T = house_probe_turf(s, x, y)
			if (!house_probe_floor_under(T))
				continue
			var/brace_type = pieces[key]["type"]
			var/obj/structure/building_brace/B = new brace_type(T)
			var/list/side = D.brace_side(s, x, y)
			if (side)
				B.set_dir(side[2] < 0 ? NORTH : (side[2] > 0 ? SOUTH : (side[1] > 0 ? EAST : WEST)))

// Builds plan D storey by storey and compares every roof tile. Returns the
// roof tiles the game and the plan both refused.
/proc/house_probe_build(datum/house_plan/D, label)
	house_probe_clear()
	var/list/pieces = house_plan_pieces()
	var/list/floors = house_plan_floors()
	var/refused = 0
	var/built = 0
	for (var/s = 1, s <= D.top_storey(), s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				var/turf/T = house_probe_turf(s, x, y)
				if (!house_probe_floor_under(T))
					continue
				var/key = D.floor_key(s, x, y)
				if (key && s == 1)
					var/floor_type = floors[key]["type"]
					new floor_type(T)
				key = D.piece_key(s, x, y)
				if (key && pieces[key]["tier"])
					var/piece_type = pieces[key]["type"]
					new piece_type(T)
		house_probe_braces(D, s)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!D.has_roof(s, x, y))
					continue
				var/turf/T = house_probe_turf(s, x, y)
				var/error = building_design_error(T)
				var/fault = D.roof_fault(s, x, y)
				if (!error != !fault)
					throw EXCEPTION("[label]: storey [s] tile [x],[y]: the plan says [fault ? fault : "sound"], the game says [error ? error : "sound"]")
				if (error)
					refused++
					continue
				if (!building_construct_roof(T, /obj/roof/wood, null))
					throw EXCEPTION("[label]: storey [s] tile [x],[y]: the roof would not build")
				built++
	world.log << "HOUSE BUILT: [label]: [built] roof tiles built, [refused] refused by both"
	return refused

// The faults a plan's roofs have, as "fault" = count.
/proc/house_probe_faults(datum/house_plan/D)
	. = list()
	for (var/s = 1, s <= D.top_storey(), s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!D.has_roof(s, x, y))
					continue
				var/fault = D.roof_fault(s, x, y)
				if (fault)
					.[fault]++

// A box of walls w by h with its top left tile at 6,6 on storey s, roofed all
// over with wood. key is the wall; floor goes under the walls.
/proc/house_probe_box(datum/house_plan/D, s, w, h, key, floor = null)
	for (var/y = 6, y < 6 + h, y++)
		for (var/x = 6, x < 6 + w, x++)
			var/edge = x == 6 || y == 6 || x == 5 + w || y == 5 + h
			D.set_cell(s, x, y, edge ? floor : null, edge ? key : null, "w")

/proc/house_probe_texts(datum/house_plan/D, level)
	var/datum/design_report/R = D.check_design()
	. = jointext(R.texts(level), " | ")
	qdel(R)

// Builds what storey s of plan D draws, as a builder following its pegs
// would: floors, every piece (stairs too) and, with roofs, the roofing.
/proc/house_probe_follow(datum/house_plan/D, s, roofs = FALSE)
	var/list/pieces = house_plan_pieces()
	var/list/floors = house_plan_floors()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			var/turf/T = house_probe_turf(s, x, y)
			if (!house_probe_floor_under(T))
				continue
			if (roofs)
				if (D.has_roof(s, x, y) && !building_construct_roof(T, /obj/roof/wood, null))
					throw EXCEPTION("pegs: storey [s] tile [x],[y]: the roof would not build")
				continue
			var/key = D.floor_key(s, x, y)
			if (key)
				var/floor_type = floors[key]["type"]
				new floor_type(T)
			key = D.piece_key(s, x, y)
			if (key)
				var/piece_type = pieces[key]["type"]
				new piece_type(T)
	if (roofs)
		sleep(3)

// The probe's cave level: the top level of its world, rock under a roof.
/proc/house_probe_cave(x, y)
	return locate(x + 1, HOUSE_PLAN_SIDE + 2 - y, world.maxz)

/proc/house_probe_cave_fill()
	var/area/caribbean/roofed/under = locate() in world
	if (!under)
		under = new
	for (var/turf/T in block(locate(1, 1, world.maxz), locate(world.maxx, world.maxy, world.maxz)))
		for (var/atom/movable/A in T)
			if (!istype(A, /atom/movable/lighting_overlay) && !istype(A, /atom/movable/lighting_fullbright))
				qdel(A)
		T.ChangeTurf(/turf/floor/dirt/underground)
		under.contents += T

// Digs plan D's cellar out of the cave level in the plan's own order, setting
// each support as its tile opens. Every tile but a shaft must stand as the
// game reads it (mine_supported()) when it is dug.
/proc/house_probe_dig(datum/house_plan/D, label)
	house_probe_cave_fill()
	var/list/pieces = house_plan_pieces()
	var/list/dig = D.dig_order()
	for (var/id in dig["order"])
		var/list/at = splittext(id, ",")
		var/x = text2num(at[1])
		var/y = text2num(at[2])
		var/turf/floor/T = house_probe_cave(x, y)
		T.ChangeTurf(/turf/floor/dirt)
		T = house_probe_cave(x, y)
		// A support, masonry wall or brace goes up on its tile before the cave-in check looks.
		if (D.mine_support(x, y))
			new /obj/structure/mine_support(T)
		else
			var/key = D.piece_key(0, x, y)
			if (key)
				var/list/P = pieces[key]
				if (P["kind"] == "wall" && P["masonry"])
					var/wall_type = P["type"]
					new wall_type(T)
				else if (P["kind"] == "brace")
					var/brace_type = P["type"]
					var/obj/structure/building_brace/B = new brace_type(T)
					var/list/side = D.brace_side(0, x, y)
					if (side)
						B.set_dir(side[2] < 0 ? NORTH : (side[2] > 0 ? SOUTH : (side[1] > 0 ? EAST : WEST)))
		if (!D.shaft(x, y) && !T.mine_supported())
			throw EXCEPTION("[label]: cellar tile [id] caves in, though the plan dug it in order")
	for (var/id in dig["caved"])
		var/list/at = splittext(id, ",")
		var/turf/floor/T = house_probe_cave(text2num(at[1]), text2num(at[2]))
		T.ChangeTurf(/turf/floor/dirt)
		T = house_probe_cave(text2num(at[1]), text2num(at[2]))
		if (T.mine_supported())
			throw EXCEPTION("[label]: cellar tile [id] stands in the game, though the plan says it caves in")
		T.ChangeTurf(/turf/floor/dirt/underground)
	world.log << "HOUSE DUG: [label]: [length(dig["order"])] tiles dug, [length(dig["caved"])] cave in"

/proc/house_probe_cellar()
	var/datum/house_plan/C = new
	house_assert(!C.set_cell(0, 5, 5, null, null, "w") && !C.set_piece(0, 5, 5, "U") && !C.set_floor(1, 5, 5, "d"), "a cellar takes no roofing and no stairs, and only a cellar is dug out")
	house_assert(C.set_piece(0, 5, 5, "Y") && C.floor_key(0, 5, 5) == "d" && C.set_cell(0, 5, 5, null, null, null) && !C.has_cellar(), "a piece in the cellar is on a dug-out tile")
	for (var/y = 8, y <= 10, y++)
		for (var/x = 8, x <= 10, x++)
			C.set_floor(0, x, y, "d")
	C.set_piece(0, 8, 8, "H")
	C.set_piece(0, 9, 8, "Y")
	var/list/dig = C.dig_order()
	house_assert(length(dig["order"]) == 9 && !length(dig["caved"]) && !length(dig["unreached"]) && !length(C.problems()), "a cellar three tiles across with a mine support beside its ladder can be dug: [jointext(C.problems(), " | ")]")
	house_assert(!length(house_probe_texts(C, DESIGN_WARNING)), "it draws no warning: [house_probe_texts(C, DESIGN_WARNING)]")
	house_probe_dig(C, "propped cellar")
	var/datum/house_plan/traced_cellar = new
	house_assert(house_plan_trace(traced_cellar, 0, house_probe_cave(8, 8), 1, HOUSE_PLAN_SIDE + 2) == 9 && traced_cellar.piece_key(0, 9, 8) == "Y" && traced_cellar.dug(10, 10) && !traced_cellar.dug(11, 10), "tracing the dug cellar draws its nine tiles and its support")
	qdel(traced_cellar)
	house_assert(findtext(C.summary_text(), "and a cellar") && findtext(C.parts_text(), "9 dug-out floors"), "the summary counts the cellar")
	var/code = C.to_code()
	var/datum/house_plan/again = house_plan_from_code(code)
	house_assert(again && again.to_code() == code && findtext(code, "0,8,8,1,dH-"), "the cellar survives its design code")
	house_assert(jointext(C.tile_wants(0, 9, 8), ";") == "pillar=mine support;dig=dug-out floor", "a cellar tile's peg asks for digging and its support")
	house_assert(!length(C.tile_wants(1, 9, 9)) && jointext(C.tile_wants(1, 8, 8), ";") == "shaft=shaft down to the cellar", "the ground floor's peg over the ladder asks for the shaft")
	var/turf/rock = house_probe_cave(12, 12)
	house_assert(!build_marker_built("dig", rock) && build_marker_built("dig", house_probe_cave(9, 9)), "a dug tile answers its peg and rock does not")
	// A support too far from the ladder: nothing can be dug.
	C.set_piece(0, 9, 8, null)
	C.set_piece(0, 10, 10, "Y")
	dig = C.dig_order()
	house_assert(length(dig["caved"]) == 8 && findtext(house_probe_texts(C, DESIGN_ERROR), "cave in as drawn"), "with no support beside the ladder the cellar caves in: [json_encode(dig)]")
	house_probe_dig(C, "unpropped cellar")
	// Rock beside a tile holds nothing in the game.
	C.set_piece(0, 10, 10, null)
	C.set_cell(0, 9, 9, null, null, null)
	C.set_cell(0, 10, 9, null, null, null)
	C.set_cell(0, 8, 10, null, null, null)
	C.set_cell(0, 9, 10, null, null, null)
	C.set_cell(0, 10, 10, null, null, null)
	C.set_cell(0, 8, 9, null, null, null)
	house_assert(length(C.dig_order()["caved"]) == 2, "a corridor with no support caves in, rock beside it or not")
	house_probe_dig(C, "bare corridor")
	for (var/y = 8, y <= 10, y++)
		for (var/x = 8, x <= 10, x++)
			if (!C.cell(0, x, y))
				C.set_floor(0, x, y, "d")
	C.set_piece(0, 9, 8, "Y")
	// A tile no dug tile leads to, a cellar with no way down, a shaft under a wall.
	C.set_floor(0, 15, 15, "d")
	house_assert(findtext(house_probe_texts(C, DESIGN_WARNING), "cannot be dug to from its ladder"), "a tile cut off from the ladder is warned of")
	C.set_cell(0, 15, 15, null, null, null)
	C.set_piece(1, 8, 8, "T")
	house_assert(findtext(house_probe_texts(C, DESIGN_WARNING), "comes up under a wall"), "a shaft under a wall is warned of")
	C.set_piece(0, 8, 8, null)
	house_assert(findtext(house_probe_texts(C, DESIGN_WARNING), "Nothing leads down to the cellar"), "a cellar with no ladder is warned of")
	// A load-bearing buttress or flying buttress braced against a masonry wall
	// extends cellar support by 2 tiles, matching mine_supported(); a corbel does not.
	var/datum/house_plan/BC = new
	for (var/x = 8, x <= 14, x++)
		BC.set_floor(0, x, 8, "d")
	BC.set_piece(0, 8, 8, "H")
	BC.set_piece(0, 9, 8, "Y")
	BC.set_piece(0, 11, 8, "S")
	BC.set_piece(0, 12, 8, "B")
	var/list/bdig = BC.dig_order()
	house_assert(length(bdig["order"]) == 7 && !length(bdig["caved"]), "a buttress braced against a cellar stone wall extends range-2 support")
	house_probe_dig(BC, "buttressed cellar")
	// Swap the buttress for a corbel (brace_tier = 0): tiles beyond the mine support cave in.
	BC.set_piece(0, 12, 8, "K")
	bdig = BC.dig_order()
	house_assert(length(bdig["caved"]) == 3, "a corbel does not hold up cellar tiles beyond the mine support")
	house_probe_dig(BC, "corbelled cellar")
	// Swap for a flying buttress (distance = 2, brace_tier = 1) at x=13 bracing stone wall at x=11:
	// x=12 is open (propped only if reached: move stone wall to x=10 so x=12 holds F).
	BC.set_piece(0, 12, 8, null)
	BC.set_piece(0, 11, 8, null)
	BC.set_piece(0, 10, 8, "S")
	BC.set_piece(0, 12, 8, "F")
	bdig = BC.dig_order()
	house_assert(length(bdig["order"]) == 7 && !length(bdig["caved"]), "a flying buttress braced against a cellar stone wall extends range-2 support")
	house_probe_dig(BC, "flying buttressed cellar")
	// Site /turf/wall or AREA_OUTSIDE at range 1 supports adjacent cellar tiles when passed in.
	var/datum/house_plan/SC = new
	SC.set_floor(0, 8, 8, "d")
	SC.set_floor(0, 9, 8, "d")
	SC.set_piece(0, 8, 8, "H")
	house_assert(length(SC.dig_order()["caved"]) == 1, "without a site wall an unpropped cellar tile caves in")
	house_assert(!length(SC.dig_order(list("10,8" = TRUE))["caved"]), "a pre-existing site wall within range 1 supports an adjacent cellar tile")
	house_assert(!length(SC.dig_order(null, list("9,9" = TRUE))["caved"]), "an outdoor tile within range 1 supports an adjacent cellar tile")
	qdel(SC)
	qdel(BC)
	qdel(again)
	qdel(C)
	house_probe_cave_fill()
	for (var/turf/T in block(locate(1, 1, world.maxz), locate(world.maxx, world.maxy, world.maxz)))
		new /turf/sky/building(T)

// Builds plan E as its pegs would, traces each storey from inside it, and
// compares the tracing with the drawing (every roof is built of wood).
/proc/house_probe_trace(datum/house_plan/E, sx, sy)
	house_probe_clear()
	for (var/s = 1, s <= E.top_storey(), s++)
		house_probe_follow(E, s)
		house_probe_follow(E, s, TRUE)
	var/datum/house_plan/T = new
	for (var/s = 1, s <= E.top_storey(), s++)
		house_plan_trace(T, s, house_probe_turf(s, sx, sy), 1, HOUSE_PLAN_SIDE + 2)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				// The pegs build nothing over open air, so nothing is there to trace.
				if (!house_probe_floor_under(house_probe_turf(s, x, y)))
					continue
				if (E.floor_key(s, x, y) != T.floor_key(s, x, y) || E.piece_key(s, x, y) != T.piece_key(s, x, y) || !E.has_roof(s, x, y) != !T.has_roof(s, x, y))
					throw EXCEPTION("trace of [E.name]: storey [s] tile [x],[y]: drawn [E.cell(s, x, y)], traced [T.cell(s, x, y)]")
	qdel(T)

/proc/house_probe_look(set_id)
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		M.look()

/world/New()
	OpenPort("none")
	sleep(1)
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		map = new /obj/map_metadata/house_tester
		map_storage.record_compiled_dimensions()
		for (var/turf/T in world)
			if (T.z > 1)
				new /turf/sky/building(T)

		// ---- The tables say what the built things do ----
		var/turf/bench = locate(3, 3, 1)
		var/list/pieces = house_plan_pieces()
		for (var/key in pieces)
			var/list/P = pieces[key]
			if (!P["tier"])
				continue
			var/piece_type = P["type"]
			var/atom/A = new piece_type(bench)
			house_assert(A.building_support_tier() == P["tier"], "[P["name"]] carries [P["tier"]] storeys as built")
			house_assert(building_support_reach(A) == P["reach"], "[P["name"]] reaches [P["reach"]] tile\s as built")
			qdel(A)
		var/list/floors = house_plan_floors()
		for (var/key in floors)
			var/list/F = floors[key]
			var/floor_type = F["type"]
			if (!floor_type)
				house_assert(F["cellar"], "only the cellar's dug-out floor is built as nothing")
				continue
			var/atom/A = new floor_type(bench)
			house_assert(!building_founded(A) == !F["foundation"], "[F["name"]] is [F["foundation"] ? "a" : "no"] foundation as built")
			qdel(A)
		house_assert(!building_founded(bench), "the probe's ground is soft")
		var/list/roofs = house_plan_roofs()
		for (var/key in roofs)
			house_assert(ispath(roofs[key]["type"], /obj/roof), "[roofs[key]["name"]] is a roof")

		// ---- The ready-made plans ----
		var/list/dump = list()
		for (var/datum/house_plan/E in house_plan_examples())
			var/code = E.to_code()
			var/datum/house_plan/again = house_plan_from_code(code)
			house_assert(again && again.to_code() == code, "[E.name] survives its design code")
			house_assert(again.notes.len == E.notes.len && again.notes.len >= 1 && again.notes[1][4] == E.notes[1][4], "[E.name] keeps its note")
			house_assert(!length(E.problems()), "[E.name] can be built as drawn: [jointext(E.problems(), " | ")]")
			house_assert(!length(house_probe_texts(E, DESIGN_WARNING)), "[E.name] draws no warning: [house_probe_texts(E, DESIGN_WARNING)]")
			house_assert(house_probe_build(again, E.name) == 0, "[E.name] stands when really built")
			house_assert(length(E.materials_text()) && length(E.summary_text()), "[E.name] has its bill of materials")
			dump += list(list("data" = house_designer_data(null, E), "answer" = house_designer_answer(E), "code" = code))
			qdel(again)

		// ---- Braces do what the plan says ----
		for (var/key in pieces)
			var/list/P = pieces[key]
			if (P["kind"] != "brace")
				continue
			for (var/wall in list("T", "S", "C"))
				house_probe_clear()
				var/datum/house_plan/braced = new
				braced.set_piece(1, 10, 10, wall)
				braced.set_piece(1, 10 - P["distance"], 10, key)
				house_probe_build(braced, "[P["name"]] by a [pieces[wall]["name"]]")
				var/atom/W = null
				for (var/obj/covers/C in house_probe_turf(1, 10, 10))
					W = C
				house_assert(W && W.building_support_tier() == braced.support_tier(1, 10, 10), "a [pieces[wall]["name"]] with a [P["name"]] carries [braced.support_tier(1, 10, 10)] storeys as built")
				house_assert(building_support_reach(W) == braced.support_reach(1, 10, 10), "a [pieces[wall]["name"]] with a [P["name"]] reaches [braced.support_reach(1, 10, 10)] tile\s as built")
				house_assert(!braced.brace_side(1, 10 - P["distance"], 10) == (P["masonry"] && !pieces[wall]["masonry"]), "a [P["name"]] [P["masonry"] && !pieces[wall]["masonry"] ? "does not brace" : "braces"] a [pieces[wall]["name"]]")
				qdel(braced)
		house_assert(house_plan_pieces()["S"]["tier"] == BUILDING_TIER_STONE && house_plan_pieces()["T"]["tier"] == BUILDING_TIER_WOOD && house_plan_pieces()["C"]["tier"] == BUILDING_TIER_CONCRETE, "the pieces carry what their materials do")
		// A hall three tiles across, its middle tile two from the walls: a
		// flying buttress lets the west wall reach it.
		var/datum/house_plan/hall = new
		house_probe_box(hall, 1, 5, 5, "S")
		hall.set_piece(1, 8, 10, "D")
		house_assert(hall.roof_fault(1, 8, 8) == "none", "the middle of a stone hall three tiles across has no support")
		hall.set_piece(1, 4, 8, "F")
		house_assert(house_plan_side_name(hall.brace_side(1, 4, 8)) == "east" && !length(hall.problems()), "a flying buttress two tiles west of the wall mends it: [jointext(hall.problems(), " | ")]")
		house_assert(house_probe_build(hall, "buttressed hall") == 0, "the game builds the same roof")
		house_assert(jointext(hall.tile_wants(1, 4, 8), ";") == "brace_F=flying buttress, facing the wall to the east", "the peg says which way the flying buttress faces")
		var/list/brace_peg_wants = hall.tile_wants(1, 4, 8)
		house_assert(build_marker_built(build_marker_want_kind(brace_peg_wants[1]), house_probe_turf(1, 4, 8)), "the built flying buttress answers its peg")
		hall.set_piece(1, 4, 8, null)
		hall.set_piece(1, 3, 3, "K")
		house_assert(findtext(house_probe_texts(hall, DESIGN_WARNING), "no wall. A buttress"), "a corbel by no wall is warned of")
		qdel(hall)

		// ---- The cellar ----
		house_probe_cellar()

		// ---- Tracing a standing building ----
		var/list/traceable = house_plan_examples()
		house_probe_trace(traceable[1], 9, 9)
		house_assert(TRUE, "the cabin traced from inside is the cabin drawn")
		var/datum/house_plan/outside = new
		house_plan_trace(outside, 1, house_probe_turf(1, 10, 13), 1, HOUSE_PLAN_SIDE + 2)
		house_assert(outside.piece_key(1, 10, 11) == "D" && outside.piece_key(1, 8, 8) == "T" && !outside.cell(1, 9, 9), "traced from outside its shut door, the cabin shows its walls and door but not its room")
		qdel(outside)
		house_probe_trace(traceable[2], 9, 9)
		house_assert(TRUE, "the two-storey house traced storey by storey is the house drawn")
		house_probe_clear()

		// ---- Faults the game refuses ----
		// A room three tiles across: the middle tile is two from every wall.
		var/datum/house_plan/wide = new
		house_probe_box(wide, 1, 5, 5, "T")
		wide.set_piece(1, 8, 10, "D")
		var/list/faults = house_probe_faults(wide)
		house_assert(faults.len == 1 && faults["none"] == 1 && wide.roof_fault(1, 8, 8) == "none", "the middle of a room three tiles across has no support")
		house_assert(house_probe_build(wide, "wide room") == 1, "the game refuses the same tile")
		house_assert(findtext(house_probe_texts(wide, DESIGN_ERROR), "nothing holding it up"), "the check says so")
		wide.set_piece(1, 8, 8, "R")
		house_assert(!length(wide.problems()) && house_probe_build(wide, "propped room") == 0, "a roof support in the middle mends it")

		// Three storeys of stone on bare ground: soft ground carries two.
		var/datum/house_plan/soft = new
		for (var/s = 1, s <= 3, s++)
			house_probe_box(soft, s, 4, 4, "S")
		// The same with a wide ground floor and no stairs, for the window's pictures.
		var/datum/house_plan/soft_shot = house_plan_from_code(soft.to_code())
		soft_shot.name = "tall stone house"
		house_probe_box(soft_shot, 1, 6, 5, "S")
		soft_shot.set_piece(1, 8, 10, "D")
		soft_shot.set_note(1, 8, 8, "Hall")
		dump += list(list("data" = house_designer_data(null, soft_shot), "answer" = house_designer_answer(soft_shot), "code" = soft_shot.to_code()))
		faults = house_probe_faults(soft)
		house_assert(faults.len == 1 && faults["soft"] == 16, "the third storey of a stone house on bare ground needs a foundation")
		house_assert(house_probe_build(soft, "stone on soft ground") == 16, "the game refuses the same sixteen tiles")
		house_assert(findtext(house_probe_texts(soft, DESIGN_ERROR), "needs a foundation") || findtext(house_probe_texts(soft, DESIGN_ERROR), "need a foundation"), "the check names the foundation")
		for (var/y = 6, y <= 9, y++)
			for (var/x = 6, x <= 9, x++)
				if (soft.piece_key(1, x, y))
					soft.set_floor(1, x, y, "s")
		house_assert(!length(soft.problems()) && house_probe_build(soft, "stone on a stone floor") == 0, "a stone floor under the walls mends it")

		// Four storeys of timber stand; a fifth is one more than timber carries.
		var/datum/house_plan/timber = new
		for (var/s = 1, s <= BUILDING_TIER_WOOD, s++)
			house_probe_box(timber, s, 4, 4, "T", "s")
		house_assert(!length(timber.problems()) && house_probe_build(timber, "four timber storeys") == 0, "timber carries four storeys: [jointext(timber.problems(), " | ")]")
		house_probe_box(timber, BUILDING_TIER_WOOD + 1, 4, 4, "T", "s")
		faults = house_probe_faults(timber)
		house_assert(faults.len == 1 && faults["weak"] == 16, "timber does not carry a fifth storey")
		house_assert(house_probe_build(timber, "five timber storeys") == 16, "the game refuses the same sixteen tiles")
		// Stone over timber is as weak as the timber.
		for (var/y = 6, y <= 9, y++)
			for (var/x = 6, x <= 9, x++)
				if (timber.piece_key(3, x, y))
					for (var/s = 3, s <= BUILDING_TIER_WOOD + 1, s++)
						timber.set_piece(s, x, y, "S")
		faults = house_probe_faults(timber)
		house_assert(faults["weak"] == 16, "stone over timber is as weak as the timber")
		house_assert(house_probe_build(timber, "stone over timber") == 16, "the game agrees")

		// A wall upstairs with no roof under it.
		var/datum/house_plan/adrift = new
		house_probe_box(adrift, 1, 4, 4, "T")
		house_probe_box(adrift, 2, 4, 4, "T")
		for (var/x = 6, x <= 9, x++)
			adrift.set_roof(1, x, 6, null)
		house_assert(findtext(house_probe_texts(adrift, DESIGN_ERROR), "nothing under"), "a wall on open air is refused")
		house_probe_build(adrift, "walls on open air")
		// Only supports on nothing in reach: the roof over the unroofed row,
		// with the walls of the next row taken away.
		for (var/x = 6, x <= 9, x++)
			adrift.set_piece(2, x, 7, null)
		house_assert(adrift.roof_fault(2, 7, 6) == "air", "supports on open air hold nothing")
		house_probe_build(adrift, "walls on open air, bare row")

		// One stone pillar upstairs holds only the tiles beside it.
		var/datum/house_plan/span = new
		for (var/y = 6, y <= 10, y++)
			for (var/x = 6, x <= 10, x++)
				span.set_cell(1, x, y, (x == 8 && y == 8) ? "s" : null, (x == 8 && y == 8) ? "P" : null, "w")
				span.set_cell(2, x, y, null, (x == 8 && y == 8) ? "P" : null, "w")
		faults = house_probe_faults(span)
		house_assert(faults.len == 1 && faults["span"] == 16, "a lone pillar upstairs holds only the nine tiles round it")
		house_assert(house_probe_build(span, "lone pillar") == 16, "the game refuses the same sixteen tiles")

		// A wall upstairs with nothing beneath it on the floor below.
		var/datum/house_plan/column = new
		for (var/y = 6, y <= 12, y++)
			for (var/x = 6, x <= 12, x++)
				column.set_cell(1, x, y, null, (x == 9 && y == 9) ? "R" : null, "w")
		column.set_cell(2, 12, 12, null, "T", "w")
		house_assert(column.roof_fault(2, 12, 12) == "column", "a wall upstairs needs a support beneath it")
		house_probe_build(column, "wall over nothing")

		// ---- What the game allows and a builder regrets ----
		var/datum/house_plan/shut = new
		house_probe_box(shut, 1, 4, 4, "T")
		house_probe_box(shut, 2, 4, 4, "T")
		var/warnings = house_probe_texts(shut, DESIGN_WARNING)
		house_assert(findtext(warnings, "walled in with no way in"), "a room with no door draws a warning")
		house_assert(findtext(warnings, "Nothing leads up to the second storey"), "a storey with no stairs draws a warning")
		house_assert(!length(shut.problems()), "neither stops the building")
		shut.set_piece(1, 7, 9, "D")
		shut.set_piece(1, 7, 7, "U")
		warnings = house_probe_texts(shut, DESIGN_WARNING)
		house_assert(findtext(warnings, "roofed over"), "stairs under a roof draw a warning")
		shut.set_roof(1, 7, 7, null)
		shut.set_roof(2, 7, 7, null)
		warnings = house_probe_texts(shut, DESIGN_WARNING)
		house_assert(!findtext(warnings, "roofed over") && !findtext(warnings, "Nothing leads up") && findtext(warnings, "no roof over it on any storey"), "an open stairwell lets the rain in")
		shut.set_roof(2, 7, 7, "w")
		house_assert(!length(house_probe_texts(shut, DESIGN_WARNING)), "roofed over on the top storey it is sound: [house_probe_texts(shut, DESIGN_WARNING)]")
		house_assert(house_probe_build(shut, "house with stairs") == 0, "and stands when built")
		// A gap in the wall leaves the room open to the weather.
		shut.set_piece(1, 9, 7, null)
		house_assert(findtext(house_probe_texts(shut, DESIGN_NOTE), "not closed in"), "a gap in the wall draws a note")
		// Stone on bare ground, two storeys: advice about a third.
		var/datum/house_plan/two = new
		house_probe_box(two, 1, 4, 4, "S")
		house_probe_box(two, 2, 4, 4, "S")
		house_assert(findtext(house_probe_texts(two, DESIGN_NOTE), "third storey"), "stone on soft ground draws the foundation advice")
		// An upper floor wider than its walls has open edges.
		var/datum/house_plan/terrace = new
		house_probe_box(terrace, 1, 5, 4, "T")
		house_probe_box(terrace, 2, 4, 4, "T")
		house_assert(findtext(house_probe_texts(terrace, DESIGN_NOTE), "open edge"), "a terrace draws the drop note")
		var/datum/house_plan/blank = new
		house_assert(length(blank.problems()) == 1 && !blank.top_storey(), "a blank sheet says to start drawing")

		// ---- Notes and codes ----
		house_assert(house_plan_clean_note("Keep_the <b>grain</b>; dry, up/here!") == "Keep the bgrainb dry uphere!", "a note keeps only plain characters")
		var/datum/house_plan/noted = new
		noted.set_piece(1, 5, 5, "T")
		for (var/i = 1, i <= HOUSE_PLAN_NOTES_MAX, i++)
			house_assert(noted.set_note(1, i, 1, "Note [i]"), "note [i] pins")
		house_assert(!noted.set_note(1, 1, 2, "One too many"), "a plan holds [HOUSE_PLAN_NOTES_MAX] notes")
		house_assert(noted.set_note(1, 1, 1, "") && noted.notes.len == HOUSE_PLAN_NOTES_MAX - 1, "an empty note takes one off")
		var/datum/house_plan/read = house_plan_from_code(noted.to_code())
		house_assert(read && read.note_at(1, 2, 1) == "Note 2" && read.notes.len == noted.notes.len, "notes travel in the code")
		var/datum/house_plan/slab = new
		for (var/y = 1, y <= 10, y++)
			for (var/x = 1, x <= 10, x++)
				slab.set_cell(1, x, y, "s", null, "w")
		house_assert(length(slab.to_code()) < 200, "runs keep a code short: [length(slab.to_code())] characters for 100 tiles")
		for (var/bad in list(
			"C13HOUSE/1/x/1,1,1,1,-T-",            // no notes field
			"C13HOUSE/1/x/1,21,1,1,-T-/",          // off the sheet
			"C13HOUSE/1/x/1,19,1,3,-T-/",          // a run off the sheet
			"C13HOUSE/1/x/7,1,1,1,-T-/",           // no such storey
			"C13HOUSE/1/x/1,1,1,1,-Z-/",           // no such piece
			"C13HOUSE/1/x/1,1,1,1,zT-/",           // no such floor
			"C13HOUSE/1/x/1,1,1,1,---/",           // an empty tile
			"C13HOUSE/1/x/1,1,1,2,-T-;1,2,1,1,-S-/", // a tile written twice
			"C13HOUSE/1/x/1,1,1,1,-T-/1,1,1,a;1,1,1,b", // two notes on one tile
			"C13HOUSE/2/x/1,1,1,1,-T-/",           // another version
			"C13SHIP/1/x/1,1,1,1,-T-/",            // another kind
			))
			house_assert(!house_plan_from_code(bad), "refuses [bad]")
		var/list/kind = draught_kinds["HOUSE"]
		house_assert(kind && call(kind["read"])(wide.to_code()), "the sheet reads a house code")
		var/obj/item/ship_draught/sheet = new(bench)
		sheet.take_house(wide)
		house_assert(sheet.house_plan_kind() && findtext(sheet.name, "house plan") && !sheet.station_plan() && !sheet.draught(), "a sheet holding a house is a house plan and nothing else")

		// ---- Loft storeys (house_plan.dm) ----
		var/datum/house_plan/lofted = new
		house_probe_box(lofted, 1, 4, 4, "T")
		house_probe_box(lofted, 2, 4, 4, "T")
		house_probe_box(lofted, 3, 4, 4, "T")
		house_assert(!lofted.set_loft(1, TRUE) && !lofted.set_loft(7, TRUE), "only storeys 2 to 6 can be lofts")
		house_assert(lofted.set_loft(2, TRUE) && lofted.is_loft(2) && !lofted.is_loft(3), "storey 2 lays as a loft")
		house_assert(lofted.stack_base(2) == 1 && lofted.stack_top(1) == 2 && lofted.stack_base(3) == 3, "a loft stacks on the storey below")
		house_assert(findtext(lofted.to_code(), "/2", -2), "the lofts travel at the end of the code: [lofted.to_code()]")
		var/datum/house_plan/relofted = house_plan_from_code(lofted.to_code())
		house_assert(relofted && relofted.is_loft(2) && !relofted.is_loft(3), "a code with lofts reads back")
		lofted.set_loft(2, FALSE)
		house_assert(length(splittext(lofted.to_code(), "/")) == 5, "a plan with no lofts keeps the short code")
		lofted.set_loft(2, TRUE)
		var/list/at2 = lofted.place(2, 5)
		var/list/at1 = lofted.place(1, 5)
		house_assert(at1 && at1[1] == 5 && at1[2] == 0, "the ground floor is storey 0 of the ground level")
		house_assert(at2 && at2[1] == 5 && at2[2] == 1, "a loft lies on the same level, one storey up")
		house_assert(lofted.storey_at(5, 1, 5) == 2, "the loft storey maps back to its plan storey")
		house_assert(!house_plan_from_code("C13HOUSE/1/x/1,1,1,1,-T-//1"), "the ground floor cannot be a loft in a code")

		// ---- Pegging a plan out (build_markers.dm, house_plan_pegs.dm) ----
		house_probe_clear()
		var/list/examples = house_plan_examples()
		var/datum/house_plan/pegged = examples[2]
		var/datum/house_plan/keep = examples[3]
		house_assert(jointext(keep.tile_wants(1, 8, 8), ";") == "wall=stone wall;floor=stone floor;roof=clay tile roof", "a tile asks for its piece, its floor and its roof")
		// Tile x,y of the sheet falls on house_probe_turf(): the sheet's 0,0 is at 1, HOUSE_PLAN_SIDE + 2.
		var/list/laid = house_plan_peg_out(pegged, 1, 1, HOUSE_PLAN_SIDE + 2, 1, "probe")
		house_assert(laid && laid["pegs"] == 42 && !laid["skipped"] && !laid["blocked"], "the ground floor takes a peg on each of its 42 tiles")
		var/obj/effect/build_marker/door_peg = build_marker_at(house_probe_turf(1, 10, 12), "probe")
		house_assert(door_peg && door_peg.icon_state == "door" && door_peg.name == "peg (door)" && door_peg.wants == "door=door;roof=wood roof" && door_peg.set_name == pegged.name, "the door's peg is tagged with the door and still asks for its roof")
		house_assert(!door_peg.density && door_peg.anchored && !door_peg.opacity, "a peg stops nobody and hides nothing")
		for (var/tag_kind in build_marker_kinds())
			house_assert((build_marker_kinds()[tag_kind]["state"] in icon_states('icons/obj/build_markers.dmi')), "the [tag_kind] tag is drawn")
		house_assert(("note" in icon_states('icons/obj/build_markers.dmi')) && ("peg" in icon_states('icons/obj/build_markers.dmi')), "the bare peg and the note tag are drawn")
		laid = house_plan_peg_out(pegged, 1, 1, HOUSE_PLAN_SIDE + 2, 1, "probe")
		house_assert(laid["pegs"] == 42 && length(build_markers_of("probe")) == 42, "pegging a storey again replaces its pegs")
		door_peg = build_marker_at(house_probe_turf(1, 10, 12), "probe")
		house_assert(door_peg && door_peg.invisibility == 101 && !door_peg.mouse_opacity && door_peg.tag_image && door_peg.tag_image.icon_state == "door", "nobody sees a peg itself, only its tag image")
		house_assert(build_marker_set_owner("house-someone-1-2") == "someone" && build_marker_set_owner("probe") == "", "a marking-out's owner is the ckey in its set")
		laid = house_plan_peg_out(pegged, 1, 1, HOUSE_PLAN_SIDE + 2, 1, "house-probeowner-1-2")
		house_assert(laid["pegs"] == 42 && build_marker_owner_counts()["probeowner"] == 42 && !build_markers_full("probeowner"), "a player's pegs count against their own fill, not the world's")
		var/obj/effect/build_marker/owned = build_marker_at(house_probe_turf(1, 10, 12), "house-probeowner-1-2")
		house_assert(owned && owned.owner == "probeowner" && !length(owned.share_civ), "a marking-out is its owner's alone at first")
		build_markers_share("house-probeowner-1-2", "Probe Civ")
		house_assert(owned.share_civ == "Probe Civ" && build_markers_shared_with("house-probeowner-1-2") == "Probe Civ", "a marking-out can be shared with a faction")
		build_markers_pull("house-probeowner-1-2")
		house_assert(!build_marker_owner_counts()["probeowner"] && length(build_markers_of("probe")) == 42, "pulling a player's pegs gives back their fill and leaves others' pegs")
		house_assert(!house_plan_peg_out(pegged, 1, 10, HOUSE_PLAN_SIDE + 2, 1, "edge") && !length(build_markers_of("edge")), "a plan that runs off the land is not pegged")
		house_assert(house_peg_level(1, 2) == 2 && house_peg_level(1, 1) == 1, "the storey above the ground is the level above")
		laid = house_plan_peg_out(pegged, 2, 1, HOUSE_PLAN_SIDE + 2, 2, "probe")
		house_assert(laid && !laid["pegs"] && laid["skipped"] == 42, "a storey with no floor under it yet takes no pegs")
		house_probe_follow(pegged, 1)
		house_probe_look("probe")
		var/list/left = build_markers_left("probe")
		house_assert(left.len == 1 && left["wood roof"] == 41 && length(build_markers_of("probe")) == 41, "with the walls up the pegs ask only for the roof: [json_encode(left)]")
		house_assert(!build_marker_at(house_probe_turf(1, 8, 8), "probe"), "the stairs' peg went when the stairs and their floor were built")
		var/obj/effect/build_marker/roof_peg = build_marker_at(house_probe_turf(1, 9, 9), "probe")
		house_assert(roof_peg && roof_peg.icon_state == "roof" && roof_peg.name == "peg (wood roof)", "a tile's tag moves on to what is left")
		house_probe_follow(pegged, 1, TRUE)
		house_probe_look("probe")
		house_assert(!length(build_markers_of("probe")), "every peg of the ground floor goes when it is built")
		laid = house_plan_peg_out(pegged, 2, 1, HOUSE_PLAN_SIDE + 2, 2, "probe")
		house_assert(laid["pegs"] == 41 && laid["skipped"] == 1, "the storey above is pegged on its floor, all but the stairwell: [json_encode(laid)]")
		var/obj/effect/build_marker/note_peg = build_marker_at(house_probe_turf(2, 12, 8), "probe")
		house_assert(note_peg && note_peg.note == "Beds upstairs" && note_peg.icon_state == "roof", "a note rides on its tile's peg")
		house_probe_follow(pegged, 2)
		house_probe_follow(pegged, 2, TRUE)
		house_probe_look("probe")
		house_assert(length(build_markers_of("probe")) == 1 && !QDELETED(note_peg) && note_peg.icon_state == "note" && !length(note_peg.wants), "with the house built only the note's peg stands")
		var/obj/item/ship_draught/site = new(bench)
		site.take_house(pegged)
		site.peg_set = "probe"
		site.peg_x = 1
		site.peg_y = HOUSE_PLAN_SIDE + 2
		site.peg_z = 1
		house_assert(site.house_peg_storey(1) == 1 && site.house_peg_storey(2) == 2, "the sheet knows which storey of its site a level is")
		house_assert(findtext(site.house_pegs_text(), "nothing its pegs ask for is left"), "the sheet says when its pegs are done")
		house_assert(build_markers_pull("probe") == 1 && !length(build_marker_registry()), "pulling the pegs leaves none standing")
		// A peg whose floor is gone goes too.
		var/turf/sky = house_probe_turf(3, 3, 3)
		var/obj/effect/build_marker/lost_peg = new(sky)
		lost_peg.wants = "wall=timber wall"
		lost_peg.look()
		house_assert(QDELETED(lost_peg), "a peg over open air goes")
		house_assert(!build_marker_place(sky, list("nonsense=thing"), "probe", "x", null), "a peg asks only for work it knows")

		// ---- Furniture ----
		house_probe_clear()
		var/list/furniture = house_plan_furniture()
		var/turf/spot = house_probe_turf(1, 5, 5)
		for (var/key in furniture)
			var/list/F = furniture[key]
			var/thing_type = F["type"]
			var/obj/thing = new thing_type(spot)
			house_assert(build_marker_built("furniture_[key]", spot) && !build_marker_built("furniture_[key]", spot, 1), "a built [F["name"]] answers its peg, on its own storey only")
			house_assert(house_trace_furniture(spot) == key, "a [F["name"]] is traced as one, not [house_trace_furniture(spot)]")
			house_assert(!thing.density == !F["solid"], "a [F["name"]] [F["solid"] ? "stands in the way" : "can be walked past"] as built")
			house_assert(("blocks" in house_plan_marks(F)) == !!F["solid"], "a [F["name"]] carries the marker for what blocks the way")
			qdel(thing)
			for (var/obj/left_over in spot)
				qdel(left_over)
		var/list/marks = design_marks_data()
		house_assert(length(marks) && marks[1][1] == "blocks" && marks[1][2] == "blocks the way", "the markers are listed for the windows")
		var/window_page = house_designer_html(null, house_plan_examples()[1])
		house_assert(!findtext(window_page, "@@") && findtext(window_page, "function drawMark"), "the window page has its data and marker script")
		var/datum/house_plan/furnished = house_plan_examples()[1]
		house_assert(furnished.set_furniture(1, 9, 9, "d") && furnished.set_furniture(1, 11, 9, "t"), "a bare tile takes furniture")
		house_assert(!furnished.set_furniture(1, 8, 8, "t") && !furnished.furniture_key(1, 8, 8), "a wall's tile takes none")
		house_assert(furnished.roof_key(1, 9, 9) == "t" && furnished.furniture_key(1, 9, 9) == "d", "furniture leaves the roofing over it")
		var/furnished_code = furnished.to_code()
		var/datum/house_plan/refurnished = house_plan_from_code(furnished_code)
		house_assert(refurnished && refurnished.to_code() == furnished_code && refurnished.furniture_key(1, 11, 9) == "t", "furniture survives the design code: [furnished_code]")
		house_assert(jointext(refurnished.tile_wants(1, 9, 9), ";") == "roof=thatch roof;furniture_d=bed", "a furnished tile's peg asks for the furniture last")
		var/list/furnished_parts = refurnished.parts()
		house_assert(furnished_parts["bed"] == 1 && furnished_parts["table"] == 1 && refurnished.materials()["wood"] == furnished.materials()["wood"], "furniture is counted")
		house_assert(!length(refurnished.problems()) && !length(house_probe_texts(refurnished, DESIGN_WARNING)), "a furnished cabin draws no warning: [house_probe_texts(refurnished, DESIGN_WARNING)]")
		refurnished.set_furniture(1, 10, 10, "c")
		house_assert(findtext(house_probe_texts(refurnished, DESIGN_WARNING), "Furniture shuts off"), "a crate inside the door shuts the room off")
		refurnished.set_piece(1, 10, 10, "R")
		house_assert(refurnished.piece_key(1, 10, 10) == "R" && !refurnished.furniture_key(1, 10, 10), "a piece takes the place of furniture")
		refurnished.set_cell(0, 9, 9, null, null, null, "l")
		house_assert(refurnished.floor_key(0, 9, 9) == "d", "furniture in the cellar stands on a dug-out tile")
		refurnished.set_furniture(2, 3, 3, "t")
		house_assert(findtext(jointext(refurnished.problems(), " "), "nothing under"), "furniture upstairs needs a floor under it")
		for (var/bad in list("-T-t", "--t-", "--tz", "----"))
			house_assert(!house_plan_from_code("C13HOUSE/1/x/1,1,1,1,[bad]/"), "[bad] is no tile")
		qdel(refurnished)
		qdel(furnished)

		// ---- Ready rooms ----
		var/list/choices = room_plan_choices()
		var/rooms_read = 0
		for (var/list/room_kind in choices["kinds"])
			for (var/list/size in choices["sizes"])
				var/list/seen = list()
				for (var/layout = 0, layout < room_plan_layouts(room_kind[1], size[1]), layout++)
					var/side = list("S", "N", "E", "W")[layout % 4 + 1]
					var/datum/house_plan/room = room_plan(room_kind[1], size[1], layout, side, layout % 3 == 0, layout % 3 == 1)
					var/what = "[size[1]] [room_kind[1]] [layout] [side]"
					house_assert(room && room.top_storey() == room_kind[3], "ready room [what] is drawn")
					var/list/room_faults = room.problems()
					house_assert(!length(room_faults) && !length(house_probe_texts(room, DESIGN_WARNING)), "ready room [what] draws no error or warning: [jointext(room_faults, " ")] [house_probe_texts(room, DESIGN_WARNING)]")
					var/room_code = room.to_code()
					house_assert(length(room_code) <= DESIGN_CODE_HOUSE_MAX && !(room_code in seen), "ready room [what] fits a design code and is no repeat")
					seen += room_code
					// The door is in the wall it was asked for.
					var/list/box = room.extent()
					var/doors = 0
					for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
						for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
							if (room.piece_key(1, x, y) != "D")
								continue
							doors++
							house_assert((side == "S" && y == box[4]) || (side == "N" && y == box[2]) || (side == "E" && x == box[3]) || (side == "W" && x == box[1]), "ready room [what] has its door in the [side] wall, not at [x],[y]")
					house_assert(doors == 1, "ready room [what] has one door")
					rooms_read++
					qdel(room)
		house_assert(rooms_read == 416, "every ready room was read, not [rooms_read]")
		var/datum/house_plan/stone_room = room_plan("kitchen", "small", 0, "S", TRUE, TRUE)
		var/stone_code = stone_room.to_code()
		house_assert(findtextEx(stone_code, "sSw") && !findtextEx(stone_code, "T") && !findtextEx(stone_code, "w-wh") && findtextEx(stone_code, "s-wh") && !findtextEx(stone_code, "s-wv"), "stone walls and a campfire: [stone_code]")
		qdel(stone_room)
		house_assert(!room_plan("throne", "small") && !room_plan("kitchen", "huge") && !room_plan("kitchen", "small", -1) && !room_plan("kitchen", "small", 0.5) && !room_plan("kitchen", "small", 0, "up") && !room_plan(null, null), "no room for a choice that is not offered")

		house_probe_clear()
		waterworks_probe()

		text2file(json_encode(dump), "designer.json")
		world.log << "HOUSE CHECKS: [house_probe_checks]"
		text2file("PASS: house plans", "result.txt")
	catch (var/exception/E)
		world.log << "HOUSE exception: [E] at [E.file]:[E.line]"
		text2file("FAIL: [E.name]", "result.txt")
	shutdown()

#include "waterworks_probe.dm"
