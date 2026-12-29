// Wall-mounted furniture (Val 2026-12-06): some benches and furniture can be
// fixed flat against a wall beside them, so people walk past them instead of
// the piece blocking the whole tile. A hammer in hand fixes it to a wall or
// takes it down again ("Fix to Wall" in the right-click menu). Fixed, the
// piece stops blocking movement, draws pushed back against the wall and stays
// usable from its own tile or any tile beside it; a wrench cannot unfasten it
// until it is taken off the wall.
//
// State is two numbers on /obj/structure (wall_mountable, wall_mount_dir), so
// the map object saver keeps it along with density and the pixel offset.
//
// How far a piece moves is measured from its own picture: furniture moves up
// to 10 pixels but never past the clear margin on the wall's side, so a full
// width desk or bench never draws over the wall (Val 2026-12-13).
//
// Plumbing fixtures (Val 2026-12-13): sinks, kitchen sinks, toilets, urinals
// and showers turn their back to the wall and draw flush against it, by the
// whole gap their own picture leaves on that side.
// Built beside a wall they go on it at once, the wall the builder faced first;
// placed in a map or spawned with their back already to a wall and no offset
// of their own, they settle against it. The hammer action takes them down too.

/// How far, in pixels, a fixed piece is pushed back toward its wall.
#define WALL_MOUNT_OFFSET 10
/// Deciseconds to fix a piece to a wall or take it down, before tool speed.
#define WALL_MOUNT_TIME 40

/obj/structure
	/// TRUE where this piece can be fixed flat against a wall beside it.
	var/wall_mountable = FALSE
	/// Direction of the wall it is fixed to, or 0 while it stands free.
	var/wall_mount_dir = 0
	/// TRUE for a fixture that backs onto a wall by itself when built or placed beside one.
	var/wall_fixture = FALSE

/obj/structure/component_workbench
	wall_mountable = TRUE
/obj/structure/bookcase
	wall_mountable = TRUE
/obj/structure/filingcabinet
	wall_mountable = TRUE
/obj/structure/repair
	wall_mountable = TRUE
/obj/structure/research_bench
	wall_mountable = TRUE
/obj/structure/writing_desk
	wall_mountable = TRUE
/obj/structure/storage_container/parts_cabinet
	wall_mountable = TRUE

// Plumbing fixtures. Wells, puddles, fountains, latrines and tubs stand free.
/obj/structure/sink
	wall_mountable = TRUE
	wall_fixture = TRUE
/obj/structure/sink/puddle
	wall_mountable = FALSE
/obj/structure/sink/well
	wall_mountable = FALSE
/obj/structure/sink/aqueduct_fountain
	wall_mountable = FALSE
/obj/structure/toilet
	wall_mountable = TRUE
	wall_fixture = TRUE
/obj/structure/toilet/pit_latrine
	wall_mountable = FALSE
/obj/structure/toilet/outhouse
	wall_mountable = FALSE
/obj/structure/urinal
	wall_mountable = TRUE
	wall_fixture = TRUE
/obj/structure/shower
	wall_mountable = TRUE
	wall_fixture = TRUE
/obj/structure/shower/bathtub
	wall_mountable = FALSE

// The right-click entry, on the furniture that can be fixed to a wall only.
#define WALL_MOUNT_VERB(T) \
T/verb/fix_to_wall() { \
	set name = "Fix to Wall"; \
	set category = null; \
	set src in view(1); \
	wall_mount_toggle(usr); \
}

WALL_MOUNT_VERB(/obj/structure/component_workbench)
WALL_MOUNT_VERB(/obj/structure/bookcase)
WALL_MOUNT_VERB(/obj/structure/filingcabinet)
WALL_MOUNT_VERB(/obj/structure/repair)
WALL_MOUNT_VERB(/obj/structure/research_bench)
WALL_MOUNT_VERB(/obj/structure/writing_desk)
WALL_MOUNT_VERB(/obj/structure/storage_container/parts_cabinet)
WALL_MOUNT_VERB(/obj/structure/sink)
WALL_MOUNT_VERB(/obj/structure/toilet)
WALL_MOUNT_VERB(/obj/structure/urinal)
WALL_MOUNT_VERB(/obj/structure/shower)

/// Drops the inherited "Fix to Wall" entry from a well, puddle, latrine or tub. Their New() calls it.
/obj/structure/proc/wall_mount_verb_check()
	if (!wall_mountable)
		verbs -= list(/obj/structure/sink/verb/fix_to_wall, /obj/structure/toilet/verb/fix_to_wall, /obj/structure/shower/verb/fix_to_wall)

/// Returns how far, in pixels, src is pushed toward its wall on `side` when fixed to it: furniture up to
/// WALL_MOUNT_OFFSET but never past the clear margin its picture leaves on that side, so it never draws over the
/// wall; a fixture all the way to its back. Wall-borne boxes (power_protection.dm) override it to hang over the wall.
/obj/structure/proc/wall_mount_pixels(side)
	var/gap = wall_mount_picture_gap(icon, wall_mount_picture_state(), dir, side)
	return wall_fixture ? gap : min(WALL_MOUNT_OFFSET, gap)

/// The icon state measured for the offset: the one that reaches furthest, where a piece changes its picture.
/obj/structure/proc/wall_mount_picture_state()
	return icon_state

// A toilet's raised lid reaches the top of its picture: measure that one so the lid never covers the wall.
/obj/structure/toilet/wall_mount_picture_state()
	return "toilet10"

/// TRUE when src can back onto a wall on `side` (a picture exists facing away from it).
/obj/structure/proc/wall_mount_faces(side)
	return TRUE

/// Turns src for a wall on `side`. Furniture keeps its facing; fixtures turn their back to the wall.
/obj/structure/proc/wall_mount_turn(side)
	if (wall_fixture)
		set_dir(turn(side, 180))

// The urinal has no picture facing north, so it cannot hang on a south wall.
/obj/structure/urinal/wall_mount_faces(side)
	return side != SOUTH

/// Clear pixel rows or columns between a picture's drawn part and the tile edge on `side`; the full size for a blank picture.
/// Only asked when a piece goes on a wall, and the scan stops at the first drawn line, so nothing is cached.
/proc/wall_mount_picture_gap(icon_file, state, dir, side)
	var/icon/picture = icon(icon_file, state, dir, 1)
	var/width = picture.Width()
	var/height = picture.Height()
	var/across = (side & (EAST|WEST)) ? width : height
	var/along = (side & (EAST|WEST)) ? height : width
	var/gap = across
	for (var/step in 0 to across - 1)
		var/line = (side & (EAST|NORTH)) ? across - step : step + 1
		var/drawn = FALSE
		for (var/i in 1 to along)
			if ((side & (EAST|WEST)) ? picture.GetPixel(line, i) : picture.GetPixel(i, line))
				drawn = TRUE
				break
		if (drawn)
			gap = step
			break
	return gap

/// TRUE when turf T is a wall a piece can be fixed to: solid rock or wall turf, or a finished built wall; off the ground, a wall of storey.
/proc/wall_mount_is_wall(turf/T, storey = 0)
	if (!istype(T))
		return FALSE
	if (storey)
		return storey_solid_wall_at(T, storey) // multiz/storey_walls.dm
	if (T.density || istype(T, /turf/floor/dirt/underground))
		return TRUE
	for (var/obj/covers/C in T)
		if (C.wall && !C.incomplete && C.health > 0)
			return TRUE
	return FALSE

/// The side of src's tile a wall stands on, preferring `preferred`; 0 when none does.
/obj/structure/proc/wall_mount_find_side(preferred = 0)
	var/turf/here = get_turf(src)
	if (!here)
		return 0
	var/list/sides = list(NORTH, SOUTH, EAST, WEST)
	if (preferred in sides)
		sides -= preferred
		sides.Insert(1, preferred)
	for (var/side in sides)
		if (wall_mount_faces(side) && wall_mount_is_wall(get_step(here, side), storey_of(src)))
			return side
	return 0

/// Why src cannot be fixed to the wall on `side`, or null when it can.
/obj/structure/proc/wall_mount_refusal(side)
	if (!wall_mountable)
		return "\The [src] cannot be fixed to a wall."
	if (!isturf(loc))
		return "\The [src] has to stand on the ground first."
	if (!side)
		return "There is no wall beside \the [src] to fix it to."
	if (!wall_mount_is_wall(get_step(loc, side), storey_of(src)))
		return "There is no wall on that side to fix \the [src] to."
	if (!wall_mount_faces(side))
		return "\The [src] cannot back onto that wall."
	for (var/obj/structure/S in storey_contents(loc, src))
		if (S != src && S.wall_mount_dir == side)
			return "\The [S] is already fixed to that wall."
	return null

/// Fixes src flat against the wall on `side`: it stops blocking the tile and draws pushed back against the wall.
/obj/structure/proc/wall_mount_apply(side)
	wall_mount_dir = side
	density = FALSE
	wall_mount_turn(side)
	var/shift = wall_mount_pixels(side)
	pixel_x = initial(pixel_x) + ((side & EAST) ? shift : ((side & WEST) ? -shift : 0))
	pixel_y = initial(pixel_y) + ((side & NORTH) ? shift : ((side & SOUTH) ? -shift : 0))
	if (!anchored)
		anchored = TRUE
		anchor_toggled()

/// Takes src off its wall: it stands on the floor again, fastened down, and blocks the tile as before.
/obj/structure/proc/wall_mount_release()
	wall_mount_dir = 0
	density = initial(density)
	pixel_x = initial(pixel_x)
	pixel_y = initial(pixel_y)

/// The "Fix to Wall" action: with a hammer in hand, fixes src to a wall beside it, or takes it down if it already is.
/obj/structure/proc/wall_mount_toggle(mob/living/user)
	if (!istype(user) || !wall_mountable || user.incapacitated() || !user.Adjacent(src))
		return FALSE
	var/obj/item/tool = user.get_active_hand()
	if (!is_tool(tool, TOOL_HAMMER))
		to_chat(user, SPAN_WARNING("You need a hammer in your hand to fix \the [src] to a wall or take it down."))
		return FALSE
	var/was_side = wall_mount_dir
	var/side = was_side
	if (!was_side)
		// Facing the piece from the room, the wall is the one behind it.
		var/preferred = get_turf(user) == get_turf(src) ? user.dir : get_dir(user, src)
		side = wall_mount_find_side(preferred)
		var/refusal = wall_mount_refusal(side)
		if (refusal)
			to_chat(user, SPAN_WARNING(refusal))
			return FALSE
	playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
	user.visible_message(SPAN_NOTICE("[user] starts [was_side ? "taking \the [src] down off" : "fixing \the [src] to"] the wall."), \
		SPAN_NOTICE("You start [was_side ? "taking \the [src] down off" : "fixing \the [src] to"] the wall."))
	if (!do_after(user, tool_work_time(tool, WALL_MOUNT_TIME), src) || QDELETED(src) || wall_mount_dir != was_side)
		return FALSE
	if (was_side)
		wall_mount_release()
		user.visible_message(SPAN_NOTICE("[user] takes \the [src] down off the wall."), SPAN_NOTICE("You take \the [src] down off the wall. It stands on the floor again."))
		return TRUE
	var/refusal = wall_mount_refusal(side)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return FALSE
	wall_mount_apply(side)
	user.visible_message(SPAN_NOTICE("[user] fixes \the [src] to the wall."), SPAN_NOTICE("You fix \the [src] to the wall. People can walk past it now."))
	return TRUE

/// Built from a stack beside a wall: a fixture goes on it at once, the wall the builder faced first; a wall outlet turns to it.
/proc/wall_fixture_after_build(obj/O, mob/user)
	if (istype(O, /obj/structure/power_point/outlet))
		var/obj/structure/power_point/outlet/outlet = O
		outlet.face_wall(user ? user.dir : 0)
		return FALSE
	var/obj/structure/S = O
	if (!istype(S) || !S.wall_fixture || !S.wall_mountable || S.wall_mount_dir || !isturf(S.loc))
		return FALSE
	var/side = S.wall_mount_find_side(user ? user.dir : turn(S.dir, 180))
	if (!side || S.wall_mount_refusal(side))
		return FALSE
	S.wall_mount_apply(side)
	return TRUE

/// Placed in a map or spawned with its back to a wall and no offset of its own: a fixture settles against that wall once its neighbours exist.
/obj/structure/proc/wall_fixture_spawn_settle()
	if (!wall_fixture || !wall_mountable || wall_mount_dir || pixel_x != initial(pixel_x) || pixel_y != initial(pixel_y))
		return
	addtimer(CALLBACK(src, PROC_REF(wall_fixture_settle_behind)), 1)

/// Fixes src to the wall behind it (opposite its facing), if there is one and nothing else holds that side.
/obj/structure/proc/wall_fixture_settle_behind()
	if (QDELETED(src) || !isturf(loc) || wall_mount_dir || pixel_x != initial(pixel_x) || pixel_y != initial(pixel_y))
		return FALSE
	var/side = turn(dir, 180)
	if (wall_mount_refusal(side))
		return FALSE
	wall_mount_apply(side)
	return TRUE

/// TRUE (with a message) when a wrench must not unfasten src because it is fixed to a wall.
/obj/proc/wall_mount_holds(mob/user)
	return FALSE

/obj/structure/wall_mount_holds(mob/user)
	if (!wall_mount_dir || !anchored)
		return FALSE
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] is fixed to the wall. Take it down with a hammer first (Fix to Wall)."))
	return TRUE

#undef WALL_MOUNT_VERB
#undef WALL_MOUNT_TIME
#undef WALL_MOUNT_OFFSET
