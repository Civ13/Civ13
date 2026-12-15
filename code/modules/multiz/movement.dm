/// Moves the ghost up one storey, or one level past the last storey.
/mob/observer/ghost/verb/moveup()
	set name = "Move Upwards"
	set category = "Ghost"
	ghost_updown(UP) // storey_sight_filter.dm: a storey first, then the level above


/// Moves the ghost down one storey, or one level past the last storey.
/mob/observer/ghost/verb/movedown()
	set name = "Move Downwards"
	set category = "Ghost"
	ghost_updown(DOWN) // storey_sight_filter.dm: a storey first, then the level below

/// Moves the ghost one level up (way 1) or down (way -1) when that level exists and lets it in. TRUE when it moved.
/mob/observer/ghost/proc/ghost_level_step(way)
	var/new_z = z + way
	if (new_z < 1 || new_z > world.maxz || !incorporeal_step_allowed(locate(x, y, new_z))) // spirit_observe.dm
		return FALSE
	persistence_set_z(new_z)
	return TRUE
