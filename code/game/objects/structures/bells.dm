obj/structure/bell_stand
	name = "bell stand"
	desc = "Fire! Fire!"
	icon = 'icons/obj/structures.dmi'
	icon_state = "bell_stand"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/cooldown_bell_stand = FALSE

/obj/structure/bell_stand/after_load()
	..()
	cooldown_bell_stand = FALSE
	// The timer and sound belong to the previous process, not this bell.
	if (icon_state == "bell_stand_ringing")
		icon_state = initial(icon_state)

/obj/structure/bell_stand/attack_hand(var/mob/living/human/H)
	if (cooldown_bell_stand == FALSE)
		icon_state = "bell_stand_ringing"
		H.limb_music_strike("rope")
		playsound(loc, 'sound/effects/bell_stand.ogg', 200, FALSE, 5)
		visible_message("<span class='warning'>[H] rings the bell!</span>")
		cooldown_bell_stand = TRUE
		spawn(10 SECONDS)
			cooldown_bell_stand = FALSE
			icon_state = "bell_stand"
	else
		to_chat(H, "You have to wait at least 10 seconds.")
	return

/obj/structure/bell_stand/church
	name = "church bell"
	desc = "A church bell. It looks like it could be <b>extremely</b> loud."

/obj/structure/bell_stand/church/attack_hand(var/mob/living/human/H)
	if (cooldown_bell_stand == FALSE)
		cooldown_bell_stand = TRUE
		icon_state = "bell_stand_ringing"
		world << sound(civ13_sound_file("sound/effects/church_bells.ogg"), repeat = TRUE, wait = TRUE, channel = 777)
		for (var/mob/M in agent_characters)
			discord_play_session(M)?.hear_loop(777, "sound/effects/church_bells.ogg", 100)
		H.limb_music_strike("rope")
		visible_message("<span class='warning'>[H] rings the church bell!</span>")
		to_chat(world, "<font size = 5>\icon[src] <span class='warning'>The church bell is ringing.</span></font>")
		spawn(16 SECONDS)
			world << sound(null, channel = 777)
			for (var/mob/M in agent_characters)
				discord_play_session(M)?.hear_loop(777, null, 0)
			icon_state = "bell_stand"
			cooldown_bell_stand = FALSE
	else
		to_chat(H, "You have to wait at least 16 seconds.")
	return

/obj/structure/bell_stand/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!istype(H))
		return
	if (H.a_intent == I_HELP)
		if (is_tool(I, TOOL_WRENCH))
			if (timed_toggle_anchor(H))
				return
		if (is_tool(I, TOOL_HAMMER))
			visible_message("<span class='warning'>[H] starts to deconstruct \the [src].</span>")
			playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
			if (do_after(H,50,src))
				visible_message("<span class='warning'>[H] deconstructs \the [src].</span>")
				qdel(src)
				return

/obj/item/weapon/handbell
	name = "handbell"
	desc = "Good for signalling something melodiously."
	icon = 'icons/obj/items.dmi'
	icon_state = "handbell"
	item_state = "handbell"
	flags = CONDUCT
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	w_class = ITEM_SIZE_SMALL

	attack_verb = list("attacked", "whacked")
	var/tmp/cooldown_handbell = FALSE

/obj/item/weapon/handbell/attack_self(mob/user as mob)
	if (cooldown_handbell == FALSE)
		playsound(loc, 'sound/effects/handbell.ogg', 100, FALSE, 5)
		user.visible_message("<span class='warning'>[user] rings the [name]!</span>")
		if (ishuman(user))
			var/mob/living/human/H = user
			H.limb_music_strike("handbell", H.l_hand == src)
		cooldown_handbell = TRUE
		spawn(5 SECONDS)
			cooldown_handbell = FALSE
		return
