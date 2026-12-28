// A curtain hangs in the open, over a window or an empty window frame, or on the panes of a door (pane_kind()).
// One on a door goes with it: while the door stands open it hides nothing, and it goes when the door does.
/obj/structure/curtain
	name = "curtain"
	icon = 'icons/obj/curtain.dmi'
	icon_state = "closed"
	layer = MOB_LAYER + 0.03 // above new windows
	anchored = TRUE
	opacity = TRUE
	density = FALSE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	New()
		..()
		spawn(1)
			hang_right()
			refresh_nearby_roofs(!opacity)
/obj/structure/curtain/open
	icon_state = "open"
	opacity = FALSE

/obj/structure/curtain/open/black
	color = "#222222"

/obj/structure/curtain/bullet_act(obj/item/projectile/P, def_zone)
	if (!P.nodamage)
		visible_message("<span class='warning'>[P] tears [src] down!</span>")
		qdel(src)
	else
		..(P, def_zone)

/obj/structure/curtain/attack_hand(mob/user)
	playsound(get_turf(loc), "rustle", 50, TRUE, -5)
	draw_curtain()
	..()

// Upstairs a curtain is never opaque, shut or not: it would blind the ground
// under it (storey_fittings.dm). Its picture tells whether it is drawn there.
/// Opens the curtain if it is shut and shuts it if it is open, on any storey.
/obj/structure/curtain/proc/draw_curtain()
	hang_right(!is_drawn())

/// Returns TRUE when it is drawn across, on any storey, and also on a door that stands open.
/obj/structure/curtain/proc/is_drawn()
	return !findtext(icon_state, "open")

/// Returns the door whose panes it hangs on, or null.
/obj/structure/curtain/proc/on_door()
	var/obj/structure/simple_door/door = curtain_opening(loc, storey_fitting)
	return istype(door) && !door.is_window_door() ? door : null

/// Returns TRUE when it hides what is behind it, on any storey: drawn, and not on a door that stands open.
/obj/structure/curtain/proc/hides()
	var/obj/structure/simple_door/door = on_door()
	return is_drawn() && !(door && door.state)

/// Drawn or open, gives it the picture for what it hangs on, and lets it block sight where it does.
/obj/structure/curtain/proc/hang_right(drawn = is_drawn())
	var/obj/structure/simple_door/door = on_door()
	var/hides = drawn && !storey_fitting && !(door && door.state)
	if (hides && !opacity || !hides && opacity)
		toggle()
	icon_state = drawn ? "closed" : "open"
	if (door)
		icon_state = "[door.state || door.isSwitchingStates ? "away" : door.pane_kind()]_[icon_state]"

/// Hangs it on the side of T that user is on, and tells them over what.
/obj/structure/curtain/proc/hung_by(mob/user)
	var/obj/structure/over = curtain_opening(loc, storey_fitting)
	if (over && user && loc != user.loc)
		set_dir(get_dir(src, user))
		to_chat(user, SPAN_NOTICE("You hang the [name] over \the [over]."))
	hang_right()

/// Returns the kind of panes a curtain can cover here, as its pictures name them (tests/sprites/create_curtains.py), or null.
/obj/structure/proc/pane_kind()
	return null

/obj/structure/window/pane_kind()
	return "window"

/obj/structure/window/barrier/pane_kind()
	return null

/obj/structure/window_frame/pane_kind()
	return "broken"

/obj/structure/simple_door/pane_kind()
	switch (basic_icon)
		if ("housedoor")
			return "house"
		if ("wood2")
			return "wood2"
		if ("storedoor")
			return "store"

/obj/structure/simple_door/key_door/anyone/casement/pane_kind()
	return "casement"

/// Returns the window, the empty frame or the door with panes on T that a curtain would cover on storey, or null.
/proc/curtain_opening(turf/T, storey)
	if (!isturf(T))
		return null
	for (var/obj/structure/S in T) // any storey: the storey is checked here
		if (S.storey_fitting != storey || QDELETED(S))
			continue
		var/kind = S.pane_kind()
		if (kind)
			. = S
			if (kind != "broken") // a frame can have its glass or its shutters on the same tile
				return

/// Returns the tile in front of user whose window or door panes a curtain they make would cover, or null.
/proc/curtain_spot(mob/user)
	var/turf/T = user.dir & (user.dir - 1) ? null : get_step(user, user.dir)
	return curtain_opening(T, storey_of(user)) ? T : null

/// Lets the curtain on this door's panes come with it, as it opens, shuts or goes.
/obj/structure/simple_door/proc/curtain_follows(gone = FALSE)
	if (!isturf(loc) || is_window_door() || !pane_kind())
		return
	for (var/obj/structure/curtain/C in loc) // any storey: the storey is checked below
		if (C.storey_fitting != storey_fitting)
			continue
		if (gone)
			qdel(C)
		else
			C.hang_right()

/// Opens or closes the curtain, changing whether it blocks sight, and refreshes lighting.
/obj/structure/curtain/proc/toggle()
	los_invalidate(src, TRUE)
	opacity = !opacity
	if (isturf(loc))
		var/turf/T = loc
		T.recalc_atom_opacity()
		T.reconsider_lights()
	if (opacity)
		icon_state = "closed"
	else
		icon_state = "open"
	refresh_nearby_roofs(TRUE, recheck_openings = TRUE)
	refresh_nearby_lighting_overlays()

/// Refreshes the lighting overlays near the curtain.
/obj/structure/curtain/proc/refresh_nearby_lighting_overlays()
	if (!loc)
		return
	for (var/atom/movable/lighting_overlay/L in view(7*3, src))
		L.update_overlay()

/// Updates nearby roofs, optionally checking for all visible openings.
/obj/structure/curtain/proc/refresh_nearby_roofs(transparent, recheck_openings = FALSE)
	for(var/obj/roof/R in range(1,src))
		R.update_transparency(transparent, recheck_openings)


/obj/structure/curtain/Destroy()
	var/turf/former_turf = get_turf(src)
	refresh_nearby_lighting_overlays()
	..()
	if (former_turf)
		for (var/obj/roof/R in range(1, former_turf))
			R.update_transparency(TRUE, recheck_openings = TRUE)

/obj/structure/curtain/black
	name = "black curtain"
	color = "#222222"

/obj/structure/curtain/closed/red
	color = "#7F0000"

/obj/structure/curtain/closed/green
	color = "#007F00"

/obj/structure/curtain/closed/blue
	color = "#00007F"

/obj/structure/curtain/closed/yellow
	color = "#FFD700"

/obj/structure/curtain/medical
	name = "plastic curtain"
	color = "#B8F5E3"
	alpha = 200

/obj/structure/curtain/open/bed
	name = "bed curtain"
	color = "#854636"

/obj/structure/curtain/open/privacy
	name = "privacy curtain"
	color = "#B8F5E3"

/obj/structure/curtain/open/shower
	name = "shower curtain"
	color = "#ACD1E9"
	alpha = 200

/obj/structure/curtain/leather
	name = "leather curtain"
	color = "#624a2e"

/obj/structure/curtain/open/red
	color = "#7F0000"
/obj/structure/curtain/open/green
	color = "#007F00"
/obj/structure/curtain/open/blue
	color = "#00007F"
/obj/structure/curtain/open/yellow
	color = "#FFD700"
/obj/structure/curtain/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (user.a_intent == I_HELP)
		if ((is_tool(W, TOOL_KNIFE)))
			visible_message("<span class='warning'>[user] starts to cut down \the [src].</span>")
			playsound(src, 'sound/items/poster_ripped.ogg', 100, TRUE)
			if (do_after(user,50,src))
				visible_message("<span class='warning'>[user] cuts down \the [src].</span>")
				qdel(src)
				return

/obj/structure/curtain/leather/open
	icon_state = "open"
	opacity = FALSE

/obj/structure/curtain/open/shower/engineering
	color = "#FFA500"

/obj/structure/curtain/open/shower/security
	color = "#AA0000"
