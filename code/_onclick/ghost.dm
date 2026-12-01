/client/var/inquisitive_ghost = TRUE
/// Ghost verb that toggles whether clicking examines everything by default.
/mob/observer/ghost/verb/toggle_inquisition() // warning: unexpected inquisition
	set name = "Toggle Inquisitiveness"
	set desc = "Sets whether your ghost examines everything on click by default"
	set category = "Ghost"
	if (!client) return
	client.inquisitive_ghost = !client.inquisitive_ghost
	if (client.inquisitive_ghost)
		to_chat(src, "<span class='notice'>You will now examine everything you click on.</span>")
	else
		to_chat(src, "<span class='notice'>You will no longer examine things you click on.</span>")

/mob/observer/ghost/DblClickOn(var/atom/A, var/params)
	if (can_reenter_corpse && mind && mind.current)
		if (A == mind.current || (mind.current in A)) // double click your corpse or whatever holds it
			reenter_corpse()						// (cloning scanner, body bag, closet, mech, etc)
			return

	// Spirits haunt living players and drift no other way (spirit_observe.dm).
	if (is_spirit())
		var/list/T = observer_targets()
		for (var/label in T)
			if (T[label] == A)
				ManualFollow(A)
				return
		return

	// Things you might plausibly want to follow
	if (istype(A,/atom/movable))
		ManualFollow(A)
	// Otherwise jump
	else
		stop_following()
		forceMove(get_turf(A))

		if (istype(A, /turf/floor/broken_floor))
			movedown()

/mob/observer/ghost/ClickOn(var/atom/A, var/params)
	if (!canClick()) return
	setClickCooldown(4)
	// You are responsible for checking config.ghost_interaction when you override this function
	// Not all of them require checking, see below
	A.attack_ghost(src)

/// Oh by the way this didn't work with old click code which is why clicking shit didn't spam you
/atom/proc/attack_ghost(mob/observer/ghost/user as mob)
	if (user.client && user.client.inquisitive_ghost)
		user.examinate(src)
	return
