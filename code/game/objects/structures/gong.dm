/obj/structure/gong
	name = "gong"
	icon = 'icons/obj/structures.dmi'
	icon_state = "gong"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/cooldown_gong = FALSE // The callback does not survive a world reload.

obj/structure/gong/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!istype(H))
		return
	if (H.a_intent == I_HELP)
		if (istype(I, /obj/item/weapon/wrench))
			var/was_anchored = anchored
			visible_message("<span class='warning'>[H] starts to [anchored ? "unsecure" : "secure"] \the [src] [anchored ? "from" : "to"] the ground.</span>")
			playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
			if (do_after(H,50,src) && anchored == was_anchored)
				visible_message("<span class='warning'>[H] [anchored ? "unsecures" : "secures"] \the [src] [anchored ? "from" : "to"] the ground.</span>")
				anchored = !anchored
				return
		if (istype(I, /obj/item/weapon/hammer))
			visible_message("<span class='warning'>[H] starts to deconstruct \the [src].</span>")
			playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
			if (do_after(H,50,src))
				visible_message("<span class='warning'>[H] deconstructs \the [src].</span>")
				qdel(src)
				return
		if (istype(I, /obj/item/weapon/gongmallet))
			if (cooldown_gong == FALSE)
				H.limb_music_strike("gong", I == H.l_hand)
				playsound(loc, 'sound/effects/gong.ogg', 200, FALSE, 5)
				visible_message("<span class='warning'>[H] hits the gong!</span>")
				cooldown_gong = TRUE
				spawn(75)
					cooldown_gong = FALSE
				return
