// Saw mills on a deck (code/modules/1713/sawmill_facing.dm): when a frame ship
// or a built hull comes round, every mill turns by the same quarter: its front
// faces the same side of her deck, a two-tile mill still covers the same two
// planks, its picture shows the side it turned to and swings round about its
// own middle from where it was drawn. Four quarters bring it back, and a save
// keeps the way it faces.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// Nobody has a client here: a player is always near.
/datum/vehicle_offset/axis/watched()
	return TRUE
/datum/vehicle_offset/hull/watched()
	return TRUE
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/vehicleparts/axis/ship/probe
/mob/living/human/naval_probe/agent

// A 3 by 4 ship of frames facing north, her south-west corner at x,y on the sea.
/proc/mill_ship(x, y)
	for (var/dx = 0, dx < 3, dx++)
		for (var/dy = 0, dy < 4, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 2))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 2))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x + 1, y + 3, 2))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 2))
	var/why = A.assemble(NORTH)
	naval_check(isnull(why), "ship assembled ([why])")
	return A

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hull_planks(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		if (C.loc == T)
			.++

/proc/course_hull(x0, y0, heading)
	for (var/x = x0, x <= x0 + 2, x++)
		hull_lay(x, y0)
		hull_lay(x, y0 + 1)
	var/obj/structure/hull_tiller/T = new(locate(x0, y0, 2))
	var/problem = T.commission("Course", heading)
	naval_check(isnull(problem) && T.craft, "a three by two hull is commissioned bow [dir2text(heading)] ([problem])")
	return T

// The middle of M's picture as drawn now, in pixels on the map.
/proc/mill_middle(atom/movable/M)
	var/list/middle = M.deck_picture_middle() || list(0, 0)
	return list(M.x * 32 + M.step_x + M.pixel_x + 16 + middle[1], M.y * 32 + M.step_y + M.pixel_y + 16 + middle[2])

// The two decks (frames or planks) under a mill: the one it stands on and the one its other end covers.
/proc/mill_decks(obj/structure/sawmill/M, kind)
	. = list()
	for (var/turf/T in M.locs)
		for (var/obj/O in T)
			if (istype(O, kind) && O.loc == T)
				. += O

/proc/same_things(list/A, list/B)
	return A.len == B.len && !length(A ^ B)

/proc/mill_look(obj/structure/sawmill/M)
	return "[M.icon] [M.icon_state] [M.bound_x],[M.bound_y] [M.bound_width]x[M.bound_height] drawn [M.pixel_x],[M.pixel_y]"

/proc/naval_checks()
	naval_fixture()
	map.winddirection = "South"
	map.windspeedvar = 3
	var/obj/structure/vehicleparts/axis/ship/S = mill_ship(40, 20)
	var/obj/structure/sawmill/large/big = new(locate(40, 21, 2))
	var/obj/structure/sawmill/powered/power = new(locate(41, 22, 2))
	var/obj/structure/sawmill/small = new(locate(42, 21, 2))
	var/kind = /obj/structure/vehicleparts/frame
	var/list/decks = mill_decks(big, kind)
	var/list/power_decks = mill_decks(power, kind)
	naval_check(decks.len == 2 && power_decks.len == 2 && big.mill_facing == SOUTH, "a wide mill stands on two of her frames, its front south ([decks.len])")
	// ---- Quarter turns to starboard, all the way round ----
	S.anchor = TRUE
	var/list/faces = list(WEST, NORTH, EAST, SOUTH)
	var/list/tall = list(TRUE, FALSE, TRUE, FALSE)
	var/list/ends = list("_w", "_n", "_e", "")
	for (var/i = 1 to 4)
		var/list/was = mill_middle(big)
		var/list/was_small = mill_middle(small)
		turn_swing_starts = list()
		var/turned = S.do_matrix(S.dir, TURN_RIGHT(S.dir), "right", null)
		var/list/start = turn_swing_starts[big]
		var/list/small_start = turn_swing_starts[small]
		turn_swing_starts = null
		naval_check(turned && big.mill_facing == faces[i] && small.mill_facing == faces[i], "turn [i]: the mills turn with her, their fronts [dir2text(big.mill_facing)] as she faces [dir2text(S.dir)]")
		naval_check(same_things(mill_decks(big, kind), decks) && same_things(mill_decks(power, kind), power_decks), "turn [i]: the wide mills still cover the same two frames ([big.x],[big.y] [mill_look(big)])")
		naval_check(big.icon_state == "sawmill[ends[i]]" && power.icon_state == "sawmill_power[ends[i]]" && small.icon_state == "primitive_sawmill[ends[i]]" && ("[big.icon]" == (tall[i] ? "icons/obj/plankage_tall.dmi" : "icons/obj/plankage_64.dmi")), "turn [i]: they are drawn from the side they turned to ([mill_look(big)])")
		naval_check((big.icon_state in icon_states(big.icon)) && (power.icon_state in icon_states(power.icon)) && (small.icon_state in icon_states(small.icon)), "turn [i]: those pictures exist")
		naval_check(big.pixel_x == big.bound_x && big.pixel_y == big.bound_y, "turn [i]: the picture lies over the tiles it covers")
		var/list/middle = big.deck_picture_middle()
		naval_check(start && abs(start[1] + 16 + middle[1] - was[1]) <= 1 && abs(start[2] + 16 + middle[2] - was[2]) <= 1 && abs(start[3]) == 90, "turn [i]: the wide mill swings round from where it was drawn ([start ? json_encode(start) : "no swing"], was [json_encode(was)])")
		naval_check(small_start && abs(small_start[1] + 16 - was_small[1]) <= 1 && abs(small_start[2] + 16 - was_small[2]) <= 1, "turn [i]: so does the small one")
		sleep(12)
	naval_check(big.bound_width == 64 && big.bound_height == 32 && !big.bound_x && !big.bound_y && !big.pixel_x && !big.pixel_y, "four quarters bring it back as it was built ([mill_look(big)])")
	naval_check(S.do_matrix(S.dir, TURN_LEFT(S.dir), "left", null) && big.mill_facing == EAST && same_things(mill_decks(big, kind), decks), "and to port it turns the other way")
	// ---- Working, it keeps its side ----
	big.mill_drawn(TRUE)
	naval_check(big.icon_state == "sawmill1_e" && (big.icon_state in icon_states(big.icon)), "sawing, it is drawn running from that side ([big.icon_state])")
	power.mill_drawn(TRUE)
	naval_check(power.icon_state in icon_states(power.icon), "the powered mill too ([power.icon_state])")
	small.primitive_busy = TRUE
	small.mill_drawn()
	naval_check(small.icon_state == "primitive_sawmill1_e" && (small.icon_state in icon_states(small.icon)), "and the small one ([small.icon_state])")
	small.cancel_primitive_work()
	naval_check(small.icon_state == "primitive_sawmill_e", "stopped, its blade rests ([small.icon_state])")
	big.mill_drawn()
	// ---- Leaning with her deck ----
	var/list/square = mill_middle(big)
	var/list/centre = S.steer_body_middle()
	S.steer_draw_body(15, TRUE)
	var/list/lean = mill_middle(big)
	var/dx = square[1] - centre[1] * 32 - 16
	var/dy = square[2] - centre[2] * 32 - 16
	naval_check(abs(lean[1] - square[1] - (dx * cos(15) + dy * sin(15) - dx)) <= 1 && abs(lean[2] - square[2] - (dy * cos(15) - dx * sin(15) - dy)) <= 1, "drawn leaning, the wide mill turns about her middle by its own middle ([json_encode(square)] to [json_encode(lean)], about [json_encode(centre)])")
	S.steer_draw_body(0)
	naval_check(json_encode(mill_middle(big)) == json_encode(square), "and stands where it did once she is square again")
	// ---- A save keeps the way it faces ----
	naval_check(big.bound_width == 32 && big.bound_height == 64, "facing east it stands north and south")
	big.bound_width = 64
	big.bound_height = 32
	big.pixel_x = 0
	big.after_load()
	naval_check(same_things(mill_decks(big, kind), decks) && big.icon_state == "sawmill_e", "loaded facing east, it is laid over the same tiles again ([mill_look(big)])")
	big.mill_facing = null
	big.after_load()
	naval_check(big.mill_facing == SOUTH, "one saved before mills turned faces south")

	// ---- A built hull ----
	var/obj/structure/hull_tiller/skiff = course_hull(25, 40, NORTH)
	var/datum/craft/P = skiff.craft
	var/obj/structure/sawmill/large/aboard = new(locate(26, 40, 2))
	var/list/planks = mill_decks(aboard, /obj/covers/repairedfloor/ship)
	P.set_anchor(FALSE)
	naval_check(planks.len == 2, "a wide mill stands on two planks of a built hull")
	var/list/was = mill_middle(aboard)
	turn_swing_starts = list()
	naval_check(P.order_turn(EAST), "she comes about ([P.last_refusal])")
	P.finish_turn()
	var/list/start = turn_swing_starts[aboard]
	turn_swing_starts = null
	var/list/middle = aboard.deck_picture_middle()
	naval_check(aboard.mill_facing == WEST && same_things(mill_decks(aboard, /obj/covers/repairedfloor/ship), planks), "her mill turned with her and covers the same planks ([mill_look(aboard)], [aboard.x],[aboard.y])")
	naval_check(start && abs(start[1] + 16 + middle[1] - was[1]) <= 1 && abs(start[2] + 16 + middle[2] - was[2]) <= 1, "and swings round from where it was drawn ([start ? json_encode(start) : "no swing"], was [json_encode(was)])")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
