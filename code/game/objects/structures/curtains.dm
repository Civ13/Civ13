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
	if (!storey_fitting)
		toggle()
	else if (icon_state == "open")
		icon_state = "closed"
	else
		icon_state = "open"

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
