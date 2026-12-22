// Fences that join their neighbours, the way walls and tables do.
//
// A joining fence draws a post in the middle of its tile (<style>[dmg]_post)
// and an arm of fence from it out to each side where the next tile holds a
// fence, or a fence gate hung along that line (<style>[dmg]_n/_s/_e/_w in
// icons/obj/fence.dmi, drawn by tests/sprites/create_fence_joins.py). So a run
// is continuous, corners turn, tees and crosses meet at one post.
//
// - A fence with no neighbours runs along the way its builder faced.
// - An east-west end runs across its whole tile; a north-south end stops at
//   its post, so the post shows as the end of the run.
// - Damaged fences use the damaged pictures of the same pieces.
// The whole-tile <style> pictures stay as the map editor's icons.

/obj/structure/grille
	// Icon state prefix of the joining pieces, or null when this grille does not join.
	var/fence_join_style = null
	// Dirs that mean an east-west run when the fence stands alone.
	var/fence_join_ew_dirs = EAST|WEST
	// Whether the style has <style>2 and <style>3 damaged pieces.
	var/fence_join_damage_states = TRUE

/// Returns TRUE when this grille draws joining fence pieces now.
/obj/structure/grille/proc/fence_joins()
	return fence_join_style && !destroyed && icon == initial(icon) && !QDELETED(src)

/// Returns the damage suffix ("", "2" or "3") for the fence's health.
/obj/structure/grille/proc/fence_join_damage_suffix()
	if (!fence_join_damage_states || health >= initial(health))
		return ""
	if (health >= initial(health) * 0.6)
		return "2"
	return "3"

/// Returns TRUE when the tile in direction holds a fence or a fence gate this fence joins.
/obj/structure/grille/proc/fence_join_partner(direction)
	var/turf/T = get_step(src, direction)
	if (!T)
		return FALSE
	for (var/obj/structure/grille/G in storey_contents(T, src))
		if (G != src && G.fence_joins())
			return TRUE
	for (var/obj/structure/simple_door/fence/D in storey_contents(T, src))
		if (QDELETED(D))
			continue
		// A gate joins along the line it is hung on.
		if ((D.dir & (NORTH|SOUTH)) ? (direction & (NORTH|SOUTH)) : (direction & (EAST|WEST)))
			return TRUE
	return FALSE

/// Returns the bit field of cardinal sides this fence draws arms toward.
/obj/structure/grille/proc/fence_join_arms()
	var/mask = 0
	for (var/direction in cardinal)
		if (fence_join_partner(direction))
			mask |= direction
	if (!mask)
		return (dir & fence_join_ew_dirs) ? (EAST|WEST) : (NORTH|SOUTH)
	if (mask == EAST || mask == WEST)
		return EAST|WEST
	return mask

/// Draws the post and the arms for the fence's neighbours.
/obj/structure/grille/proc/fence_join_draw()
	overlays.Cut()
	var/base = "[fence_join_style][fence_join_damage_suffix()]"
	icon_state = "[base]_post"
	var/arms = fence_join_arms()
	if (arms & NORTH)
		overlays += image(icon, "[base]_n")
	if (arms & SOUTH)
		overlays += image(icon, "[base]_s")
	if (arms & EAST)
		overlays += image(icon, "[base]_e")
	if (arms & WEST)
		overlays += image(icon, "[base]_w")

/// Redraws the joining fences beside T (and on it).
/proc/fence_join_update_around(turf/T)
	if (!T)
		return
	var/list/tiles = list(T)
	for (var/direction in cardinal)
		var/turf/N = get_step(T, direction)
		if (N)
			tiles += N
	for (var/turf/N in tiles)
		for (var/obj/structure/grille/G in N) // any storey: each fence redraws itself
			if (G.fence_join_style && !QDELETED(G))
				G.update_icon()

/obj/structure/grille/set_dir(new_dir)
	. = ..()
	if (. && fence_join_style)
		update_icon()

// Gates are joined by fences along the line they hang on.
/obj/structure/simple_door/fence/set_dir(new_dir)
	. = ..()
	if (.)
		fence_join_update_around(get_turf(src))

/obj/structure/simple_door/fence/Destroy()
	var/turf/T = get_turf(src)
	. = ..()
	fence_join_update_around(T)
