// Carpets, tiles and other laid floors up on a storey.
//
// A storey has no ground tile of its own: the tile's one floor belongs to the
// room below. So a floor laid by someone up on a land storey is not a new
// floor: it is a finish on the boards they stand on. The boards take its look
// (the room below sees it too, faintly, through the loft's picture), it is
// saved with them, and a hammer prys it up again for its material.

/obj/structure/loft
	// The floor laid over these boards (a carpet or tiles), or null.
	var/finish_type = null
	// What the finish was laid from, given back when it is pried up.
	var/finish_stack = null
	var/finish_amount = 0

/// Returns the storey floor user would lay a finish on (a floor of path, when given), or null when they are not on a land storey's boards.
/proc/storey_floor_finish_target(mob/user, path = null)
	if (path && !storey_floor_finish_type(path))
		return null
	if (!ismob(user) || !user.loft_floor || !isturf(user.loc))
		return null
	var/obj/structure/loft/L = user.loft_floor
	// Boards up on a storey, or the earth of a cellar or the rock floor of a gallery.
	if (QDELETED(L) || L.blocks || L.loc != user.loc || !L.storey || (L.storey < 0 && !L.earth_bound) || !L.room_for_fittings)
		return null
	if (istype(L, /obj/structure/loft/below_deck) || below_deck_hull_at(L.loc))
		return null
	return L

/// Returns TRUE when path is a floor that can be laid as a finish on storey boards.
/proc/storey_floor_finish_type(path)
	return cover_type_is_floor(path) && path != /obj/covers/repairedfloor

/// Returns why user cannot lay a floor of path on the storey boards they stand on, or null.
/proc/storey_floor_finish_refusal(mob/user, path)
	if (!storey_floor_finish_type(path))
		return "You can't lay that up here."
	var/obj/structure/loft/L = storey_floor_finish_target(user)
	if (!L)
		return "Lay floors on a loft's boards or a cellar's floor: stand on the floor you want to cover."
	if (L.finish_type)
		return "There is already a floor laid here. Pry it up with a hammer first."
	return null

/// Lays a floor of path over loft boards L, paid for with amount of stack_type. Returns TRUE.
/obj/structure/loft/proc/storey_floor_finish_lay(path, stack_type, amount, mob/user)
	var/obj/covers/C = path
	finish_type = path
	finish_stack = stack_type
	finish_amount = max(0, amount)
	icon = initial(C.icon)
	icon_state = initial(C.icon_state)
	color = initial(C.color)
	name = initial(C.name)
	loft_ghost_show()
	if (user)
		to_chat(user, SPAN_NOTICE("You lay \the [name] over the [earth_bound ? "floor" : "boards"]."))
	return TRUE

/// Pries the finish off these boards for user, giving back what it was laid from. Returns TRUE when there was one.
/obj/structure/loft/proc/storey_floor_finish_strip(mob/user)
	if (!finish_type)
		return FALSE
	var/was = name
	if (ispath(finish_stack, /obj/item/stack) && finish_amount >= 1)
		var/obj/item/stack/back = new finish_stack(get_turf(src), max(1, round(finish_amount)))
		back.loft_item_put_up(storey)
	finish_type = null
	finish_stack = null
	finish_amount = 0
	icon = initial(icon)
	icon_state = initial(icon_state)
	color = initial(color)
	name = initial(name)
	loft_ghost_show()
	if (user)
		to_chat(user, SPAN_NOTICE("You pry up \the [was]."))
	return TRUE

/// Pries up the floor finish of these boards when user works them with a hammer from the same storey. Returns TRUE when handled.
/obj/structure/loft/proc/storey_floor_finish_attack(obj/item/W, mob/user)
	if (!finish_type || !is_tool(W, TOOL_HAMMER) || !ismob(user) || storey_of(user) != storey)
		return FALSE
	if (!do_after(user, 20, src) || QDELETED(src) || !finish_type)
		return TRUE
	storey_floor_finish_strip(user)
	return TRUE
