// Spring gun: a gun rest that holds one loaded gun, bow or crossbow pointed
// down a fixed line. A cord pull from a lever, pull cord, pressure plate,
// tripwire, clock, relay or circuit port (mechanisms.dm) fires it once; on a
// vehicle, a lever board, cam board, relay panel or vehicle port works it as a
// part ("work"). It fires at anyone in its line, friend or foe, and never on
// a protected tile (unattended_fire.dm). Reloading is by hand.
//
// A turret aboard a vehicle can be put in a part group as well ("fire"): it
// fires its selected gun once along its current bearing with nobody in the
// gunner's seat.

/obj/structure/spring_gun
	name = "gun rest"
	desc = "A low timber rest that holds a gun, bow or crossbow pointed one way, with its trigger tied to a cord. Tie a cord to it from a lever, pull cord, pressure plate or tripwire and any pull fires it down its line, at whoever is there. Put a loaded weapon on it, take it off with an empty hand, and turn it with a wrench."
	icon = 'icons/obj/guns/mgs.dmi'
	icon_state = "tripod"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flammable = TRUE
	layer = 3.1
	var/obj/item/weapon/gun/projectile/held_gun = null // carried
	var/setter = null // ckey of whoever set the weapon, for the shot log

/obj/structure/spring_gun/New()
	..()
	update_icon()

/obj/structure/spring_gun/after_load()
	..()
	held_gun = locate(/obj/item/weapon/gun/projectile) in contents
	update_icon()

/obj/structure/spring_gun/Destroy()
	if (held_gun)
		held_gun.forceMove(get_turf(src))
		held_gun = null
	return ..()

/obj/structure/spring_gun/update_icon()
	overlays.Cut()
	if (!held_gun)
		return
	var/image/I = image(held_gun.icon, held_gun.icon_state)
	I.transform = turn(matrix(), dir2angle(dir) - 90)
	overlays += I

/obj/structure/spring_gun/examine(mob/user, distance)
	..(user, distance)
	if (held_gun)
		to_chat(user, "It holds \a [held_gun], pointed [dir2text(dir)].")
	else
		to_chat(user, "It is empty and points [dir2text(dir)].")
	if (ammo_feed)
		to_chat(user, "A belt feed is fitted to it.")

/obj/structure/spring_gun/attackby(obj/item/I, mob/living/human/user)
	// A belt feed goes on or comes off (ammo_feed.dm).
	if (ammo_feed_fit(src, I, user))
		return
	if (is_tool(I, TOOL_WRENCH) && istype(user))
		dir = turn(dir, -90)
		playsound(get_turf(src), 'sound/items/Ratchet.ogg', 40, TRUE)
		to_chat(user, SPAN_NOTICE("You turn \the [src] to point [dir2text(dir)]."))
		update_icon()
		return
	if (istype(I, /obj/item/weapon/gun/projectile) && istype(user))
		if (held_gun)
			to_chat(user, SPAN_WARNING("\The [src] already holds \a [held_gun]."))
			return
		if (I.w_class > ITEM_SIZE_HUGE || !user.unEquip(I))
			return
		I.forceMove(src)
		held_gun = I
		setter = user.ckey
		user.visible_message(SPAN_NOTICE("[user] sets \a [I] on \the [src] and ties off its trigger."))
		update_icon()
		return
	return ..()

/obj/structure/spring_gun/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user) || !held_gun)
		return ..()
	var/obj/item/weapon/gun/projectile/G = held_gun
	held_gun = null
	G.forceMove(get_turf(src))
	user.put_in_hands(G)
	user.visible_message(SPAN_NOTICE("[user] unties \the [G] from \the [src]."))
	update_icon()

/// Fires the held weapon once down the rest's line. Returns TRUE when it fired.
/obj/structure/spring_gun/proc/spring()
	if (!held_gun)
		return FALSE
	var/turf/from = get_turf(src)
	var/turf/aim = unattended_fire_line_end(from, dir)
	if (!aim || aim == from)
		return FALSE
	held_gun.dir = dir
	return held_gun.fire_unattended(aim, src, setter || "nobody")

// ---- turrets in a part group ------------------------------------------------------------

/obj/structure/turret/vehicle_group_functions()
	. = list()
	if (weapons.len >= selected_weapon && istype(weapons[selected_weapon], /obj/item/weapon/gun/projectile))
		.["fire"] = "[name] gun"

/obj/structure/turret/vehicle_group_apply(function, on)
	if (function != "fire" || on == FALSE)
		return FALSE
	return fire_unmanned()

/// Fires the selected gun once along the current bearing with nobody seated. Returns TRUE when it fired.
/obj/structure/turret/proc/fire_unmanned()
	if (broken || weapons.len < selected_weapon || !istype(weapons[selected_weapon], /obj/item/weapon/gun/projectile))
		return FALSE
	var/obj/item/weapon/gun/projectile/G = weapons[selected_weapon]
	var/actual_azimuth = azimuth - 90
	var/turf/aim = locate(x + trunc(distance * cos(-actual_azimuth)), y + trunc(distance * sin(-actual_azimuth)), z)
	if (!aim)
		return FALSE
	G.dir = dir
	var/setter_name = "nobody"
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(src))
	var/datum/craft/C = A ? A.craft : null
	if (C && !QDELETED(C) && C.register && C.register.party)
		setter_name = "the [C.name] of [party_train_party_name(C.register.party)]"
	return G.fire_unattended(aim, src, setter_name)
