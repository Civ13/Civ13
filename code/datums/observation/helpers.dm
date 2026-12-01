/// Raises the moved event for this object when something holding it moves.
/atom/movable/proc/recursive_move(var/atom/movable/am, var/old_loc, var/new_loc)
	GLOB.moved_event.raise_event(src, old_loc, new_loc)

/// Moves this object to the turf of new_loc when it is not already there.
/atom/movable/proc/move_to_turf(var/atom/movable/am, var/old_loc, var/new_loc)
	var/turf/T = get_turf(new_loc)
	if(T && T != loc)
		forceMove(T)

/// Similar to above but we also follow into nullspace
/atom/movable/proc/move_to_turf_or_null(var/atom/movable/am, var/old_loc, var/new_loc)
	var/turf/T = get_turf(new_loc)
	if(T != loc)
		forceMove(T)

/// Sets this atom's direction to new_dir, following another atom turning.
/atom/proc/recursive_dir_set(var/atom/a, var/old_dir, var/new_dir)
	set_dir(new_dir)

/// Sometimes you just want to end yourself
/datum/proc/qdel_self()
	qdel(src)
