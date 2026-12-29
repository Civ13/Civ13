// ============================================================
// Marking out walls without a sheet (docs/build-markers.md "Marks without a sheet")
// ------------------------------------------------------------
// Mark Out Walls picks a piece (a wall, a door, a window), and the clicks that
// follow mark the ground for it: two tiles in a row make a wall, two opposite
// corners make a room, and a drag does either in one go. Doors and windows take
// one click each and replace the wall marked there.
//
// The marks are ordinary builders' pegs (build_markers.dm) in one set for each
// player, "marks-<owner>-<time>-<n>", so they save, share with a faction, guide
// away workers and go when their piece stands, as a house plan's pegs do. They
// build nothing: each piece is still raised by hand, in its own steps.
//
// Who is marking is kept by owner in wall_markings(), never on the character,
// so no save holds it. Clicks come from ClickOn() and drags from
// /atom/MouseDrop(), which the page inside Discord calls too.
// ============================================================

#define WALL_MARK_IDLE (60 SECONDS) // marking ends by itself this long after the last click
#define WALL_MARK_SIDE 20           // tiles a wall or a room may run
#define WALL_MARK_RUB "rub"

/// One player's marking: the piece picked, and the first corner once it is clicked.
/datum/wall_marking
	var/owner = ""
	var/datum/weakref/marker
	var/piece = "" // a key of house_plan_pieces(), or WALL_MARK_RUB
	var/turf/corner = null
	var/corner_storey = 0
	var/corner_laid = FALSE // the first click drove the corner's own peg

/// Who is marking now: owner = /datum/wall_marking.
/proc/wall_markings()
	var/static/list/markings
	if (!markings)
		markings = list()
	return markings

/// H's marking in progress, or null.
/proc/wall_marking_of(mob/living/human/H)
	if (!length(wall_markings()))
		return null
	var/datum/wall_marking/W = wall_markings()[build_marker_key(H)]
	return W && W.marker?.resolve() == H ? W : null

/// The pieces that can be marked, as keys of house_plan_pieces(). There are no concrete walls up on a loft.
/proc/wall_mark_pieces(storey = 0)
	return storey ? list("T", "S", "D", "N", "M") : list("T", "S", "C", "D", "N", "M")

/// The set an owner's marks belong to, a new one when none stand.
/proc/wall_marks_set(owner)
	for (var/obj/effect/build_marker/M in build_marker_registry())
		if (M.owner == owner && copytext(M.set_id, 1, 7) == "marks-" && !QDELETED(M))
			return M.set_id
	return "marks-[owner]-[world.realtime]-[rand(1000, 9999)]"

/// The tiles from A to B: a straight line, or the outline of the room they are corners of.
/proc/wall_mark_tiles(turf/A, turf/B)
	. = list()
	var/x1 = min(A.x, B.x)
	var/x2 = max(A.x, B.x)
	var/y1 = min(A.y, B.y)
	var/y2 = max(A.y, B.y)
	for (var/turf/T as anything in block(locate(x1, y1, A.z), locate(x2, y2, A.z)))
		if (T.x == x1 || T.x == x2 || T.y == y1 || T.y == y2)
			. += T

/// Why T can't be marked for a piece on H's storey, or null.
/proc/wall_mark_refusal(mob/living/human/H, turf/T, set_id, storey)
	if (!build_marker_ground(T) || (storey && !loft_at(T, storey)))
		return "There is no floor there to mark."
	var/atom/piece = tile_wall_piece(T, H)
	if (piece)
		var/obj/covers/C = piece
		if (!istype(C) || !C.incomplete)
			return "There is already \a [piece] there."
	var/owner = build_marker_key(H)
	for (var/obj/effect/build_marker/M in T) // any storey: the storey is checked below
		if (M.owner == owner && M.storey == storey && M.set_id != set_id && !QDELETED(M))
			return "Your plan \"[M.set_name]\" is already pegged out there."
	return null

/// Marks one tile for a piece. Returns the peg, or null when the tile can't take it.
/proc/wall_mark_tile(mob/living/human/H, turf/T, piece, set_id, storey)
	if (wall_mark_refusal(H, T, set_id, storey))
		return null
	var/list/row = house_plan_pieces()[piece]
	return build_marker_place(T, list("[row["kind"]]=[row["name"]]"), set_id, "marked walls", null, storey)

/// Verb: marks walls, doors and windows out on the ground.
/mob/living/human/verb/mark_out_walls()
	set name = "Mark Out Walls"
	set category = "IC"
	set desc = "Mark where walls, doors and windows will go, straight on the ground."
	if (usr != src || stat != CONSCIOUS)
		return
	var/owner = build_marker_key(src)
	var/storey = storey_of(src)
	if (!length(owner))
		return
	if (storey < 0)
		to_chat(src, SPAN_WARNING("Walls can only be marked out at ground level or above."))
		return
	var/list/rows = list()
	var/list/pieces = house_plan_pieces()
	for (var/key in wall_mark_pieces(storey))
		var/list/P = pieces[key]
		var/how = P["kind"] == "wall" ? "Click two tiles in a row for a wall, or two opposite corners for a room." : "Click each tile that should have one."
		rows += list(picker_option(capitalize(P["name"]), how, build_marker_picture(P), null, null, key))
	var/set_id = wall_marks_set(owner)
	var/standing = length(build_markers_of(set_id))
	var/shared = build_markers_shared_with(set_id)
	if (standing)
		rows += list(picker_option("Rub out marks", "Click a mark to take it away, or drag across several.", list('icons/obj/build_markers.dmi', "peg"), null, null, WALL_MARK_RUB))
		if (length(shared))
			rows += list(picker_option("Hide my marks from my faction", "Only you will see them.", list('icons/obj/build_markers.dmi', "note"), null, null, "hide"))
		else if (length(civilization) && civilization != "none")
			rows += list(picker_option("Show my marks to my faction", "Members can build to them, and so can those who work while away.", list('icons/obj/build_markers.dmi', "note"), null, null, "show"))
		rows += list(picker_option("Pull up all my marks", "Takes away all [standing] of them.", list('icons/obj/build_markers.dmi', "peg"), null, null, "pull"))
	if (wall_marking_of(src))
		rows += list(picker_option("Stop marking", "Clicking yourself does this too.", list('icons/obj/build_markers.dmi', "note"), null, null, "stop"))
	var/choice = pick_option(src, "What do you want to mark out?", "Mark out walls", rows)
	if (!choice || QDELETED(src) || stat != CONSCIOUS || build_marker_key(src) != owner)
		return
	switch (choice)
		if ("stop")
			wall_marking_stop(owner)
		if ("hide")
			build_markers_share(set_id, "")
			to_chat(src, SPAN_NOTICE("Only you can see your marks now."))
		if ("show")
			if (length(civilization) && civilization != "none")
				build_markers_share(set_id, civilization)
				to_chat(src, SPAN_NOTICE("[civilization] can see your marks now, and build to them."))
		if ("pull")
			wall_marking_stop(owner, TRUE)
			to_chat(src, SPAN_NOTICE("You pull up [build_markers_pull(set_id)] mark\s."))
		else
			wall_marking_start(src, choice)

/// Starts H marking a piece out.
/proc/wall_marking_start(mob/living/human/H, piece)
	var/owner = build_marker_key(H)
	if (!length(owner) || (piece != WALL_MARK_RUB && !(piece in wall_mark_pieces(storey_of(H)))))
		return
	wall_marking_stop(owner, TRUE)
	var/datum/wall_marking/W = new
	W.owner = owner
	W.marker = WEAKREF(H)
	W.piece = piece
	var/list/markings = wall_markings()
	markings[owner] = W
	W.keep_going()
	var/list/row = house_plan_pieces()[piece]
	var/how
	if (piece == WALL_MARK_RUB)
		how = "Click a mark to take it away, or drag across several."
	else if (row["kind"] == "wall")
		how = "Click two tiles in a row to mark a [row["name"]], or two opposite corners to mark a room. You can also drag from one to the other."
	else
		how = "Click each tile that should have a [row["name"]]."
	to_chat(H, SPAN_NOTICE("[how] Click yourself to stop."))

/// Ends an owner's marking. A corner with no second click is pulled up again.
/proc/wall_marking_stop(owner, quiet = FALSE)
	var/datum/wall_marking/W = wall_markings()[owner]
	if (!W)
		return
	W.drop_corner()
	var/list/markings = wall_markings()
	markings -= owner
	var/mob/living/human/H = W.marker?.resolve()
	if (H && !quiet)
		to_chat(H, SPAN_NOTICE("You stop marking."))

/// Puts off the end of the marking.
/datum/wall_marking/proc/keep_going()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(wall_marking_stop), owner), WALL_MARK_IDLE, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Forgets the first corner, and pulls its peg when the click drove it.
/datum/wall_marking/proc/drop_corner()
	if (corner && corner_laid)
		var/obj/effect/build_marker/M = build_marker_at(corner, wall_marks_set(owner), corner_storey)
		if (M)
			qdel(M)
	corner = null
	corner_laid = FALSE

/// The tile a click or a drag's end on A means, or null when it means something else: a control, a carried thing or somebody.
/proc/wall_mark_turf(mob/living/human/H, atom/A)
	if (ismob(A))
		return null
	var/turf/T = isturf(A) ? A : (A && isturf(A.loc) ? A.loc : null)
	return T && T.z == H.z && get_dist(T, H) <= WALL_MARK_SIDE ? T : null

/// A click by H on A while marking. Returns TRUE when the click was taken as a mark.
/proc/wall_marking_click(mob/living/human/H, atom/A)
	var/datum/wall_marking/W = wall_marking_of(H)
	if (!W || H.stat != CONSCIOUS)
		return FALSE
	if (A == H)
		wall_marking_stop(W.owner)
		return TRUE
	var/turf/T = wall_mark_turf(H, A)
	if (!T)
		return FALSE
	W.keep_going()
	W.click(H, T)
	return TRUE

/// A drag by user from one thing to another while marking. Returns TRUE when it was taken as a mark.
/proc/wall_marking_drag(mob/user, atom/from, atom/over)
	var/mob/living/human/H = user
	if (!istype(H) || !length(wall_markings()))
		return FALSE
	var/datum/wall_marking/W = wall_marking_of(H)
	if (!W || H.stat != CONSCIOUS)
		return FALSE
	var/turf/A = wall_mark_turf(H, from)
	var/turf/B = wall_mark_turf(H, over)
	if (!A || !B)
		return FALSE
	W.keep_going()
	W.drop_corner()
	if (W.piece == WALL_MARK_RUB)
		W.rub_out(H, block(locate(min(A.x, B.x), min(A.y, B.y), A.z), locate(max(A.x, B.x), max(A.y, B.y), A.z)))
	else
		W.mark(H, A, B)
	return TRUE

/// One click on T: a wall's first or second end, a door or window, or a mark to rub out.
/datum/wall_marking/proc/click(mob/living/human/H, turf/T)
	if (piece == WALL_MARK_RUB)
		rub_out(H, list(T))
		return
	var/list/row = house_plan_pieces()[piece]
	if (row["kind"] != "wall")
		mark(H, T, T)
		return
	var/storey = storey_of(H)
	if (corner && (corner.z != T.z || corner_storey != storey))
		drop_corner()
	if (corner)
		var/turf/from = corner
		corner = null // its peg is part of the wall now
		corner_laid = FALSE
		mark(H, from, T)
		return
	corner = T
	corner_storey = storey
	var/set_id = wall_marks_set(owner)
	corner_laid = !build_marker_at(T, set_id, storey) && !!wall_mark_tile(H, T, piece, set_id, storey)
	to_chat(H, SPAN_NOTICE("That is one end. Click the other end, or the opposite corner of the room."))

/// Takes H's own marks off the tiles.
/datum/wall_marking/proc/rub_out(mob/living/human/H, list/tiles)
	var/set_id = wall_marks_set(owner)
	var/storey = storey_of(H)
	var/n = 0
	for (var/turf/T as anything in tiles)
		var/obj/effect/build_marker/M = build_marker_at(T, set_id, storey)
		if (M)
			qdel(M)
			n++
	to_chat(H, n ? SPAN_NOTICE("You pull up [n] mark\s.") : SPAN_WARNING("None of your marks are there."))

/// Marks the piece from A to B. A wall run past a door or window already marked leaves it as it is.
/datum/wall_marking/proc/mark(mob/living/human/H, turf/A, turf/B)
	if (abs(A.x - B.x) >= WALL_MARK_SIDE || abs(A.y - B.y) >= WALL_MARK_SIDE)
		to_chat(H, SPAN_WARNING("That is too long to mark in one go. Keep it to [WALL_MARK_SIDE] tiles a side."))
		return
	var/storey = storey_of(H)
	if (!(piece in wall_mark_pieces(storey)))
		to_chat(H, SPAN_WARNING("You can't build that up here."))
		return
	var/set_id = wall_marks_set(owner)
	var/list/row = house_plan_pieces()[piece]
	var/list/tiles = wall_mark_tiles(A, B)
	var/marked = 0
	var/skipped = 0
	var/why = null
	for (var/turf/T as anything in tiles)
		var/obj/effect/build_marker/old = build_marker_at(T, set_id, storey)
		if (old && tiles.len > 1 && row["kind"] == "wall" && build_marker_want_kind(old.wants) != "wall")
			continue
		if (wall_mark_tile(H, T, piece, set_id, storey))
			marked++
			continue
		if (build_markers_full(owner))
			to_chat(H, SPAN_WARNING("You have too many pegs in the ground already. Pull some up first."))
			break
		skipped++
		why = why || wall_mark_refusal(H, T, set_id, storey)
	if (!marked)
		if (why)
			to_chat(H, SPAN_WARNING(why))
		return
	var/list/lines = list()
	var/room = A.x != B.x && A.y != B.y
	if (room)
		lines += "You mark out a room [abs(A.x - B.x) + 1] by [abs(A.y - B.y) + 1]: [marked] tile\s of [row["name"]]."
	else
		lines += "You mark out [marked] tile\s of [row["name"]]."
	if (skipped)
		lines += "[skipped] tile\s could not be marked."
	var/step = build_marker_next_step(H, "[row["kind"]]=[row["name"]]", null, storey)
	if (step)
		lines += "To build one, stand on its tile and [step]."
	to_chat(H, SPAN_NOTICE(jointext(lines, " ")))

#undef WALL_MARK_IDLE
#undef WALL_MARK_SIDE
#undef WALL_MARK_RUB
