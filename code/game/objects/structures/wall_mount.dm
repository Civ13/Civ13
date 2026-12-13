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

/// How far, in pixels, a fixed piece is pushed back toward its wall.
#define WALL_MOUNT_OFFSET 10
/// Deciseconds to fix a piece to a wall or take it down, before tool speed.
#define WALL_MOUNT_TIME 40

/obj/structure
	/// TRUE where this piece can be fixed flat against a wall beside it.
	var/wall_mountable = FALSE
	/// Direction of the wall it is fixed to, or 0 while it stands free.
	var/wall_mount_dir = 0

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

/// TRUE when turf T is a wall a piece can be fixed to: solid rock or wall turf, or a finished built wall.
/proc/wall_mount_is_wall(turf/T)
	if (!istype(T))
		return FALSE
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
		if (wall_mount_is_wall(get_step(here, side)))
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
	if (!wall_mount_is_wall(get_step(loc, side)))
		return "There is no wall on that side to fix \the [src] to."
	for (var/obj/structure/S in loc)
		if (S != src && S.wall_mount_dir == side)
			return "\The [S] is already fixed to that wall."
	return null

/// Returns how far, in pixels, src is pushed toward its wall when fixed to it.
/obj/structure/proc/wall_mount_pixels()
	return WALL_MOUNT_OFFSET

/// Fixes src flat against the wall on `side`: it stops blocking the tile and draws pushed back against the wall.
/obj/structure/proc/wall_mount_apply(side)
	wall_mount_dir = side
	density = FALSE
	var/offset = wall_mount_pixels()
	pixel_x = initial(pixel_x) + ((side & EAST) ? offset : ((side & WEST) ? -offset : 0))
	pixel_y = initial(pixel_y) + ((side & NORTH) ? offset : ((side & SOUTH) ? -offset : 0))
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
