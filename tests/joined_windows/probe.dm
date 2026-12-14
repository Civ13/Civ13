// Full-source probe: joined full-tile windows join their wall family, keep
// the joins through glazing, breaking and wall removal, refuse corners, and
// carry a sill that holds items.
/world
	hub = ""
	visibility = 0
	maxx = 20
	maxy = 20
	maxz = 1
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

/obj/map_metadata/joined_window_probe/New()
	map = src

var/joined_window_probe_checks = 0
var/list/joined_window_probe_notes = list()

/proc/joined_window_probe_assert(ok, label)
	joined_window_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/joined_window_probe_at(x, y, path)
	for (var/atom/A in locate(x, y, 1))
		if (istype(A, path) && !QDELETED(A))
			return A
	return null

/proc/joined_window_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	populate_material_list()
	map = new /obj/map_metadata/joined_window_probe
	map.ordinal_age = 8
	// East-west run: wall, frame, frame, wall.
	new /obj/covers/brick_wall(locate(5, 10, 1))
	var/obj/structure/window_frame/joined/brick/F1 = new(locate(6, 10, 1))
	var/obj/structure/window_frame/joined/brick/F2 = new(locate(7, 10, 1))
	new /obj/covers/brick_wall(locate(8, 10, 1))
	var/obj/covers/W1 = joined_window_probe_at(5, 10, /obj/covers/brick_wall)
	var/obj/covers/W2 = joined_window_probe_at(8, 10, /obj/covers/brick_wall)
	joined_window_probe_notes["run"] = "[W1.icon_state] [F1.icon_state] [F2.icon_state] [W2.icon_state]"
	joined_window_probe_assert(W1.icon_state == "new_brick4", "west wall joins the window")
	joined_window_probe_assert(F1.icon_state == "new_brick_winframe12", "frame joins wall and frame")
	joined_window_probe_assert(F2.icon_state == "new_brick_winframe12", "second frame joins")
	joined_window_probe_assert(W2.icon_state == "new_brick8", "east wall joins the window")
	joined_window_probe_assert(!joined_window_runs_north_south(F1), "east-west run")

	// Other families never join.
	var/obj/covers/wood = new /obj/covers/wood_wall/adjustable(locate(6, 11, 1))
	joined_window_probe_assert(F1.icon_state == "new_brick_winframe12", "plank wall above does not join a brick window")
	joined_window_probe_assert(wood.icon_state == "woodwall0", "brick window does not join a plank wall")
	qdel(wood)

	// Sill on the south face, then glazing keeps it.
	var/mob/living/human/H = new(locate(6, 9, 1))
	joined_window_probe_assert(joined_window_face_towards(F1, H) == SOUTH, "south face from the south")
	F1.set_sill(SOUTH)
	joined_window_probe_assert(F1.overlays.len == 1, "sill drawn")
	var/obj/structure/window/classic/joined/brick/G1 = F1.glaze()
	qdel(F1)
	joined_window_probe_assert(G1.icon_state == "new_brick_window12", "glazed window joins")
	joined_window_probe_assert(G1.sill_dir == SOUTH, "glazing keeps the sill")
	joined_window_probe_assert(W1.icon_state == "new_brick4", "wall still joined after glazing")

	// Breaking the glass leaves the family frame with the sill.
	G1.shatter(FALSE)
	var/obj/structure/window_frame/joined/brick/F1b = joined_window_probe_at(6, 10, /obj/structure/window_frame/joined/brick)
	joined_window_probe_assert(F1b, "broken window leaves a brick frame")
	joined_window_probe_assert(!joined_window_probe_at(6, 10, /obj/structure/window_frame/brick) || istype(joined_window_probe_at(6, 10, /obj/structure/window_frame/brick), /obj/structure/window_frame/joined), "no old-style frame")
	joined_window_probe_assert(F1b.sill_dir == SOUTH, "frame keeps the sill")
	joined_window_probe_assert(F1b.icon_state == "new_brick_winframe12", "new frame joins")

	// Removing a wall updates the window beside it.
	qdel(W2)
	joined_window_probe_assert(F2.icon_state == "new_brick_winframe8", "frame drops the join to a removed wall")

	// Glass used on a frame glazes it into the same family and height.
	var/obj/item/stack/material/glass/sheets = new(H, 5, FALSE)
	H.r_hand = sheets
	H.hand = FALSE
	H.a_intent = I_HELP
	F2.attackby(sheets, H)
	var/obj/structure/window/classic/joined/brick/G2b = joined_window_probe_at(7, 10, /obj/structure/window/classic/joined/brick)
	joined_window_probe_assert(G2b && G2b.icon_state == "new_brick_window8", "glass glazes a joined frame")
	joined_window_probe_assert(!joined_window_probe_at(7, 10, /obj/structure/window_frame), "the frame goes when glazed")
	joined_window_probe_assert(sheets.amount == 2, "glazing takes 3 sheets")
	H.r_hand = null

	// North-south run of stone brick; faces are east and west.
	new /obj/covers/stone_wall/brick(locate(12, 5, 1))
	var/obj/structure/window_frame/joined/stonebrick/S1 = new(locate(12, 6, 1))
	new /obj/covers/stone_wall/brick(locate(12, 7, 1))
	joined_window_probe_assert(S1.icon_state == "new_stonebrick_winframe3", "north-south frame")
	joined_window_probe_assert(joined_window_runs_north_south(S1), "north-south run")
	var/mob/living/human/H2 = new(locate(13, 6, 1))
	joined_window_probe_assert(joined_window_face_towards(S1, H2) == EAST, "east face from the east")

	// Corners take no window.
	new /obj/covers/stone_wall/brick(locate(13, 5, 1))
	var/obj/covers/corner = joined_window_probe_at(12, 5, /obj/covers/stone_wall/brick)
	joined_window_probe_assert(joined_window_at_corner(corner), "corner detected")
	joined_window_probe_assert(!joined_window_at_corner(joined_window_probe_at(12, 7, /obj/covers/stone_wall/brick)), "run end is no corner")

	// A sill holds an item put on it from its own side.
	var/obj/structure/window/classic/joined/stonebrick/G2 = S1.glaze()
	qdel(S1)
	G2.set_sill(EAST)
	var/obj/item/weapon/paper/P = new(H2)
	H2.put_in_active_hand(P)
	H2.a_intent = I_HELP
	G2.attackby(P, H2)
	joined_window_probe_notes["sill_item"] = "[P.loc] [P.pixel_x] [P.layer]"
	joined_window_probe_assert(P.loc == get_turf(G2), "item put on the sill")
	joined_window_probe_assert(P.pixel_x == 10 && P.layer > G2.layer, "item drawn on the east sill")

	// Heights: a high frame stops everyone, a low one lets only the lying through.
	new /obj/covers/brick_wall(locate(3, 15, 1))
	var/obj/structure/window_frame/joined/brick/HF = new(locate(4, 15, 1), "high")
	var/obj/structure/window_frame/joined/brick/LF = new(locate(5, 15, 1), "low")
	new /obj/covers/brick_wall(locate(6, 15, 1))
	joined_window_probe_notes["heights"] = "[HF.icon_state] [LF.icon_state] [HF.name]"
	joined_window_probe_assert(HF.icon_state == "new_brick_winframe_high12", "high frame state")
	joined_window_probe_assert(LF.icon_state == "new_brick_winframe_low12", "low frame state")
	joined_window_probe_assert(HF.name == "high brick window frame", "high frame name")
	var/mob/living/human/walker = new(locate(4, 14, 1))
	joined_window_probe_assert(!HF.CanPass(walker, get_turf(HF)), "nobody climbs a high frame")
	joined_window_probe_assert(!LF.CanPass(walker, get_turf(LF)), "standing people don't fit a low frame")
	walker.lying = TRUE
	joined_window_probe_assert(LF.CanPass(walker, get_turf(LF)), "lying people crawl through a low frame")
	joined_window_probe_assert(!HF.CanPass(walker, get_turf(HF)), "a high frame stays out of reach lying down")
	var/obj/covers/east_wall = joined_window_probe_at(6, 15, /obj/covers/brick_wall)
	joined_window_probe_assert(east_wall.icon_state == "new_brick8", "wall joins a low frame")
	qdel(LF)
	joined_window_probe_assert(east_wall.icon_state == "new_brick0", "wall drops the join to a removed frame")
	var/obj/structure/window/classic/joined/brick/HG = HF.glaze()
	qdel(HF)
	joined_window_probe_assert(HG.icon_state == "new_brick_window_high8" && HG.window_height == "high", "glazing keeps the height")
	HG.shatter(FALSE)
	var/obj/structure/window_frame/joined/brick/HF2 = joined_window_probe_at(4, 15, /obj/structure/window_frame/joined/brick)
	joined_window_probe_assert(HF2 && HF2.window_height == "high" && HF2.icon_state == "new_brick_winframe_high8", "breaking keeps the height")

	// Wall family helpers.
	joined_window_probe_assert(joined_window_frame_for("woodwall") == /obj/structure/window_frame/joined, "plank family")
	joined_window_probe_assert(joined_window_frame_for("new_brick") == /obj/structure/window_frame/joined/brick, "brick family")
	joined_window_probe_assert(isnull(joined_window_frame_for("roman")), "no joined window for other walls")

	// Casements and shutters take the joined art; recipe subtypes keep their height.
	new /obj/covers/brick_wall(locate(3, 18, 1))
	var/obj/structure/window_frame/joined/brick/CF = new(locate(4, 18, 1))
	var/obj/structure/window_frame/joined/brick/CH = new(locate(5, 18, 1), "high")
	new /obj/covers/brick_wall(locate(6, 18, 1))
	joined_window_probe_assert(isnull(window_door_build_refusal(get_turf(CF), /obj/structure/simple_door/key_door/anyone/casement)), "a casement fits a joined frame")
	var/obj/structure/simple_door/key_door/anyone/casement/C1 = new(get_turf(CF))
	joined_window_probe_notes["casement"] = "[C1.icon] [C1.basic_icon] [C1.icon_state] [C1.dir]"
	joined_window_probe_assert(C1.basic_icon == "casement12" && C1.icon == 'icons/obj/doors/window_fittings_joined.dmi', "casement takes the joined art")
	joined_window_probe_assert(C1.dir == SOUTH, "casement faces south until its inside is chosen")
	C1.inner_dir = NORTH
	C1.window_door_restyle()
	joined_window_probe_assert(C1.dir == NORTH, "casement turns to its inside")
	var/obj/structure/simple_door/key_door/anyone/window_shutters/SH1 = new(get_turf(CH))
	joined_window_probe_assert(SH1.basic_icon == "shutters_wood_high12", "shutters take the high art")
	var/obj/structure/simple_door/key_door/anyone/casement/C2 = new(get_turf(CH))
	var/mob/living/human/climber = new(locate(5, 17, 1))
	joined_window_probe_assert(joined_window_climb_refusal(C2, climber), "nobody climbs through a high casement")
	joined_window_probe_assert(isnull(joined_window_climb_refusal(C1, climber)), "a middle casement can be climbed")
	qdel(CF)
	joined_window_probe_assert(C1.icon == initial(C1.icon) && C1.basic_icon == "casement", "casement falls back without a joined window")
	var/obj/structure/window_frame/joined/stonebrick/low/RL = new(locate(10, 18, 1))
	joined_window_probe_assert(RL.window_height == "low" && RL.icon_state == "new_stonebrick_winframe_low0", "recipe low frame")
	var/obj/structure/window_frame/joined/high/RH = new(locate(12, 18, 1))
	joined_window_probe_assert(RH.window_height == "high" && RH.icon_state == "woodwall_winframe_high0", "recipe high frame")

/world/New()
	OpenPort("none")
	var/error = null
	try
		joined_window_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = joined_window_probe_checks, "error" = error, "notes" = joined_window_probe_notes, "byond_build" = byond_build)), "receipt.json")
	del(world)
