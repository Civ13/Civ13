//Interactions
/// Opens or closes this wall as a door for user, toggling its density and opacity.
/turf/wall/proc/toggle_open(var/mob/user)

	if (can_open == WALL_OPENING)
		return

	if (density)
		can_open = WALL_OPENING
		//flick("[material.icon_base]fwall_opening", src)
		sleep(15)
		density = FALSE
		opacity = FALSE
		los_invalidate(src, TRUE)
		update_icon()
		set_light(0)
	else
		can_open = WALL_OPENING
		//flick("[material.icon_base]fwall_closing", src)
		density = TRUE
		opacity = TRUE
		los_invalidate(src, TRUE)
		update_icon()
		sleep(15)
		set_light(1)

	can_open = WALL_CAN_OPEN
	update_icon()

/turf/wall/attack_hand(var/mob/user)
	add_fingerprint(user)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)


/turf/wall/attack_generic(var/mob/user, var/damage, var/attack_message, var/wallbreaker)
	if (!istype(user))
		return

	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)


/turf/wall/attackby(obj/item/weapon/W as obj, mob/user as mob)

	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

	if (istype(src, /turf/wall/indestructable))
		return

	//get the user's location
	if (!istype(user.loc, /turf))
		return	//can't do this stuff whilst inside objects and such

	if (W)
		if (is_hot(W))
			burn(is_hot(W))
/*
	if (istype(W,/obj/item/frame))
		var/obj/item/frame/F = W
		F.try_build(src)
		return*/
	if (istype(W, /obj/item/weapon/poster/religious))
		to_chat(user, "You start placing the [W] on the [src]...")
		if (do_after(user, 70, src))
			visible_message("[user] places the [W] on the [src].")
			var/obj/structure/poster/religious/RP = new/obj/structure/poster/religious(get_turf(src))
			var/obj/item/weapon/poster/religious/P = W
			RP.religion = P.religion
			RP.symbol = P.symbol
			RP.color1 = P.color1
			RP.color2 = P.color2
			user.drop_from_inventory(W)
			qdel(W)
			return
	if (istype(W, /obj/item/weapon/poster/faction))
		to_chat(user, "You start placing the [W] on the [src]...")
		if (do_after(user, 70, src))
			visible_message("[user] places the [W] on the [src].")
			var/obj/structure/poster/faction/RP = new/obj/structure/poster/faction(get_turf(src))
			var/obj/item/weapon/poster/faction/P = W
			RP.faction = P.faction
			RP.bstyle = P.bstyle
			RP.color1 = P.color1
			RP.color2 = P.color2
			user.drop_from_inventory(W)
			qdel(W)
			return
	if (!istype(W, /obj/item/weapon/reagent_containers))
		if (!W.force)
			return attack_hand(user)
		var/material/M = effective_material()
		if (!M) // rock walls carry no material datum; nothing here can be damaged
			return
		var/dam_threshhold = M.integrity
		var/dam_prob = min(100,M.hardness*1.5)
		if (dam_prob < 100 && W.force > (dam_threshhold/10))
			playsound(src, hitsound, 80, TRUE)
			if (!prob(dam_prob))
				visible_message("<span class='danger'>\The [user] attacks \the [src] with \the [W] and it [M.destruction_desc]!</span>")
				dismantle_wall(1)
			else
				visible_message("<span class='danger'>\The [user] attacks \the [src] with \the [W]!</span>")
		else
			visible_message("<span class='danger'>\The [user] attacks \the [src] with \the [W], but it bounces off!</span>")
		return
