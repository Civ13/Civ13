// What rocket ships look like (icons drawn by tests/sprites/create_rocket_ships.py).
//
// The lander, the rockets built whole, their capsules and the station's thruster each have one picture for the flat view
// and one from every side for the tilted view (free_view/models.dm). A modular rocket is stacked from its own sections, so
// it is drawn from theirs: one round piece over the other, the same from every side, with its boosters beside it.

/// Gives rocket ship O its own type's picture again after a load: one saved before it had any carries the nuclear missile's.
/proc/rocket_ship_look(obj/O)
	O.icon = initial(O.icon)
	O.icon_state = initial(O.icon_state)
	O.pixel_x = initial(O.pixel_x)
	O.pixel_y = initial(O.pixel_y)

/obj/structure/crewed_lander/after_load()
	..()
	rocket_ship_look(src)

/obj/structure/crewed_lander/modular_rocket/after_load()
	..()
	refresh()

/obj/structure/rocket_storey/after_load()
	..()
	rocket_ship_look(src)
	var/obj/structure/rocket_stand/S = stand()
	var/obj/structure/crewed_lander/modular_rocket/R = S && S.rocket()
	if (R)
		R.refresh()

/// Returns how many pixels of a stack's height each piece takes: PIECES in create_rocket_ships.py.
/proc/rocket_stack_heights()
	var/static/list/heights
	if (!heights)
		heights = list("E" = 16, "V" = 14, "N" = 20, "T" = 16, "D" = 8, "M" = 17, "C" = 24, "K" = 18, "Q" = 20, "X" = 3, "Y" = 5, "R" = 7, "L" = 6, "G" = 5)
	return heights

/// Returns where strap-on booster i stands beside the first stage, as list(pixel_x, pixel_y): a pair at its sides, one in front and one behind.
/proc/rocket_booster_place(i)
	var/side = i % 2 ? 1 : -1
	if (i <= 2)
		return list(18 * side, 0)
	return list(13 * side, i <= 4 ? -8 : 8)

/// Draws the rocket as the sections mounted on it, with a nose cap over a load that plan D ends in, and its upper storeys the same.
/obj/structure/crewed_lander/modular_rocket/proc/show_stack(datum/rocket_plan/D)
	var/list/before = list()
	var/list/after = list()
	for (var/i in 1 to length(boosters_mounted()))
		var/list/place = rocket_booster_place(i)
		var/image/B = image(icon, "stack_b")
		B.pixel_x = place[1]
		B.pixel_y = place[2]
		if (place[2] > 0)
			before += B // it stands behind the first stage
		else
			after += B
	var/list/have = sections()
	var/list/heights = rocket_stack_heights()
	var/up = 0
	var/obj/structure/rocket_section/below = null
	for (var/i in 1 to have.len)
		var/obj/structure/rocket_section/S = have[i]
		var/engine = S.piece == "E" || S.piece == "V" || S.piece == "N"
		if (engine && below && below.piece == S.piece)
			continue // beside the one below it, in the same picture
		below = S
		var/obj/structure/rocket_section/over = i < have.len ? have[i + 1] : null
		var/state = "stack_[lowertext(S.piece)]"
		if (S.piece == "T" || S.piece == "D")
			state += "_[S.frame]"
		else if (over && (engine ? over.piece == S.piece : S.piece == "R"))
			state += "2" // several engines side by side, or parachutes with something mounted over them
		var/image/P = image(icon, state)
		P.pixel_y = up
		before += P
		up += heights[S.piece]
	if (have.len && have.len >= D.stack.len && !(D.stack[D.stack.len] in list("C", "R", "Q")))
		var/image/N = image(icon, "stack_nose")
		N.pixel_y = up
		before += N
	icon_state = have.len ? "stack_none-0" : initial(icon_state)
	overlays = before + after
	for (var/obj/structure/rocket_storey/top in get_turf(src)) // any storey: they are all this rocket, and look like it from each
		top.icon_state = icon_state
		top.overlays = overlays
