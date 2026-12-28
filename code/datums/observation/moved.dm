//	Observer Pattern Implementation: Moved
//		Registration type: /atom/movable
//
//		Raised when: An /atom/movable instance has moved using Move() or forceMove().
//
//		Arguments that the called proc should expect:
//			/atom/movable/moving_instance: The instance that moved
//			/atom/old_loc: The loc before the move.
//			/atom/new_loc: The loc after the move.

GLOBAL_DATUM_INIT(moved_event, /decl/observ/moved, new)

/decl/observ/moved
	name = "Moved"
	expected_type = /atom/movable

/decl/observ/moved/register(var/atom/movable/mover, var/datum/listener, var/proc_call)
	. = ..()

	// Listen to the parent if possible.
	if(. && istype(mover.loc, expected_type))
		register(mover.loc, mover, /atom/movable/proc/recursive_move)

/********************
* Movement Handling *
********************/

/atom/Entered(var/atom/movable/am, var/atom/old_loc)
	. = ..()
	// Only a world tile can lose a blocker. A container (a mob's inventory, a
	// backpack, a closet) never occluded anything, and invalidating it as
	// "changed" withdrew every tree its owner sees when an item left a pocket.
	if(old_loc && isturf(old_loc) && am.opacity)
		los_invalidate(old_loc, am.opacity)
	los_invalidate(am)
	GLOB.moved_event.raise_event(am, old_loc, am.loc)

/atom/movable/Entered(var/atom/movable/am, atom/old_loc)
	. = ..()
	if(GLOB.moved_event.has_listeners(am))
		GLOB.moved_event.register(src, am, /atom/movable/proc/recursive_move)

/atom/movable/Exited(var/atom/movable/am, atom/old_loc)
	. = ..()
	GLOB.moved_event.unregister(src, am, /atom/movable/proc/recursive_move)

/// Entered() typically lifts the moved event, but in the case of null-space we'll have to handle it.
/atom/movable/Move()
	if (craft_glide_was)
		craft_glide_drop()
	var/old_loc = loc
	if (free_view_moved && !free_view_moved[src])
		free_view_moved[src] = free_view_place(src) // free_view/straight.dm
	. = ..()
	if(. && !loc)
		GLOB.moved_event.raise_event(src, old_loc, null)
	// Views of the level below through open air (open_air_view.dm).
	if(open_air_view_any && (old_loc != loc || open_air_proxy))
		open_air_view_moved(src, old_loc)

/atom/movable/forceMove(atom/destination)
	if (craft_glide_was)
		craft_glide_drop()
	var/old_loc = loc
	if (free_view_moved && !free_view_moved[src])
		free_view_moved[src] = free_view_place(src) // free_view/straight.dm
	. = ..()
	if (free_view_moved && !isturf(old_loc) && isturf(loc) && isitem(src))
		free_view_put_down(src) // free_view/passing.dm
	if(. && !loc)
		GLOB.moved_event.raise_event(src, old_loc, null)
	// Views of the level below through open air (open_air_view.dm).
	if(open_air_view_any && (old_loc != loc || open_air_proxy))
		open_air_view_moved(src, old_loc)
