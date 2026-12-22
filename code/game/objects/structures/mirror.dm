//wip wip wup
/obj/structure/mirror
	name = "mirror"
	desc = "A simple reflective surface of silvered glass."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "mirror"
	density = FALSE
	anchored = TRUE
	var/shattered = FALSE
	var/tmp/list/ui_users = list()
	var/item_type = /obj/item/mirror // what a hammer takes down
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/mirror/obsidian
	name = "mirror"
	desc = "A single piece of obsidian skillfully cut and polished into a reflective surface."
	icon_state = "obsidian_mirror"
	item_type = /obj/item/mirror/obsidian

/obj/structure/mirror/attack_hand(mob/user as mob)

	if (shattered)	return

	if (ishuman(user))
		var/datum/nano_module/appearance_changer/AC = ui_users[user]
		if (!AC)
			AC = new(src, user)
			AC.name = "SalonPro Nano-Mirror&trade;"
			ui_users[user] = AC
		AC.ui_interact(user)

/// Shatters the mirror unless it is already broken.
/obj/structure/mirror/proc/shatter()
	if (shattered)	return
	shattered = TRUE
	icon_state = "[icon_state]_broke"
	playsound(src, "shatter", 70, TRUE)
	desc = "Oh no, seven years of bad luck!"


/obj/structure/mirror/bullet_act(var/obj/item/projectile/Proj)

	if (prob(Proj.get_structure_damage() * 2))
		if (!shattered)
			shatter()
		else
			playsound(src, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
	..()

/obj/structure/mirror/attackby(obj/item/I as obj, mob/user as mob)
	if ((is_tool(I, TOOL_HAMMER)) && (!shattered))
		var/obj/item/mirror/S = new item_type(loc)
		release_unfastened_parts(S)
		to_chat(user, "You unfasten \the [S] with your [I].")
		qdel(src)
		return
	else if ((is_tool(I, TOOL_HAMMER)) && (shattered))
		visible_message("<span class='warning'>[user] starts to deconstruct \the [src].</span>")
		playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
		if (do_after(user,50,src))
			visible_message("<span class='warning'>[user] deconstructs \the [src].</span>")
			qdel(src)
			return
	else if ((!is_tool(I, TOOL_HAMMER)) && (shattered))
		playsound(loc, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
		return

	if (prob(I.force * 2))
		visible_message("<span class='warning'>[user] smashes [src] with [I]!</span>")
		shatter()
	else
		visible_message("<span class='warning'>[user] hits [src] with [I]!</span>")
		playsound(loc, 'sound/effects/Glasshit.ogg', 70, TRUE)

	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

// Subtypes can recover materials that are not part of the portable mirror.
/obj/structure/mirror/proc/release_unfastened_parts(obj/item/mirror/removed)
	return

/obj/structure/mirror/attack_generic(var/mob/user, var/damage)
	attack_animation(user)
	if (shattered)
		playsound(loc, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
		return FALSE

	if (damage)
		user.visible_message("<span class='danger'>[user] smashes [src]!</span>")
		shatter()
	else
		user.visible_message("<span class='danger'>[user] hits [src] and bounces off!</span>")

	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	return TRUE

/obj/structure/mirror/Destroy()
	for (var/user in ui_users)
		var/datum/nano_module/appearance_changer/AC = ui_users[user]
		qdel(AC)
	ui_users.Cut()
	..()

/obj/item/mirror
	name = "mirror"
	desc = "A simple glass mirror."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "mirror"
	w_class = ITEM_SIZE_NORMAL		//big
	value = 0
	var/structure_type = /obj/structure/mirror // what a hammer fastens up

/obj/item/mirror/attackby(obj/item/H as obj, mob/user as mob)
	if (is_tool(H, TOOL_HAMMER) && isturf(user.loc))
		var/direction = WWinput(user, "Fasten it to which direction?", "Select a direction.", "North", WWinput_list_or_null(list("North", "East", "South", "West")))
		if (direction)
			if (!can_fasten(user, H))
				return
			var/obj/structure/mirror/S = new structure_type(user.loc)
			switch(direction)
				if ("North")
					S.pixel_y = 32
				if ("East")
					S.pixel_x = 32
				if ("South")
					S.pixel_y = -32
				if ("West")
					S.pixel_x = -32
				else return
			to_chat(user, "You fasten \the [S] with your [H].")
			qdel(src)
	else ..()

/// Returns TRUE when user can fasten the mirror using item H.
/obj/item/mirror/proc/can_fasten(mob/user, obj/item/H)
	if (QDELETED(src) || QDELETED(user) || QDELETED(H) || user.stat || user.incapacitated())
		return FALSE
	if (!isturf(user.loc) || !Adjacent(user) || H.loc != user || user.get_active_hand() != H)
		return FALSE
	return TRUE
