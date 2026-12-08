/obj/item/glass_jar
	name = "glass jar"
	desc = "A small empty jar."
	icon = 'icons/obj/items.dmi'
	icon_state = "jar"
	w_class = ITEM_SIZE_SMALL
	flags = NOBLUDGEON
	var/list/accept_mobs = list(/mob/living/simple_animal/lizard, /mob/living/simple_animal/mouse)
	var/contains = FALSE // FALSE = nothing, TRUE = money, 2 = animal, 3 = spiderling

/obj/item/glass_jar/New()
	..()
	update_icon()

/obj/item/glass_jar/after_load()
	..()
	// Reconcile the saved appearance and occupancy with the restored animal.
	if (contains == 2 || (!contains && ((locate(/mob/living/simple_animal) in src) || findtext(name, "glass jar with ") == 1)))
		update_icon()

/obj/item/glass_jar/Exited(atom/movable/AM, atom/new_loc)
	. = ..()
	if (contains == 2 && ismob(AM))
		captive_removed(AM)

/obj/item/glass_jar/proc/captive_removed(atom/movable/animal)
	GLOB.destroyed_event?.unregister(animal, src, /obj/item/glass_jar/proc/captive_removed)
	if (!QDELETED(src) && contains == 2)
		update_icon()

/obj/item/glass_jar/afterattack(var/atom/A, var/mob/user, var/proximity)
	if (!proximity || contains)
		return
	if (istype(A, /mob))
		var/accept = FALSE
		for (var/D in accept_mobs)
			if (istype(A, D))
				accept = TRUE
		if (!accept)
			to_chat(user, "[A] doesn't fit into \the [src].")
			return
		var/mob/L = A
		if (L.buckled || L.pinned.len)
			to_chat(user, SPAN_WARNING("You need to free [L] before putting it in the jar."))
			return
		if (!L.forceMove(src))
			return
		user.visible_message("<span class='notice'>[user] scoops [L] into \the [src].</span>", "<span class='notice'>You scoop [L] into \the [src].</span>")
		contains = 2
		update_icon()
		return

/obj/item/glass_jar/attack_self(var/mob/user)
	switch(contains)
		if (1)
			for (var/obj/O in src)
				O.loc = user.loc
			to_chat(user, SPAN_NOTICE("You take money out of \the [src]."))
			contains = FALSE
			update_icon()
			return
		if (2)
			for (var/mob/M in src)
				M.loc = user.loc
				GLOB.destroyed_event?.unregister(M, src, /obj/item/glass_jar/proc/captive_removed)
				user.visible_message("<span class='notice'>[user] releases [M] from \the [src].</span>", "<span class='notice'>You release [M] from \the [src].</span>")
			contains = FALSE
			update_icon()
			return

/obj/item/glass_jar/attackby(var/obj/item/W, var/mob/user)
	return

/obj/item/glass_jar/update_icon() // Also updates name and desc
	underlays.Cut()
	overlays.Cut()
	switch(contains)
		if (1)
			name = "tip jar"
			desc = "A small jar with money inside."
		if (3)
			return
		else
			for (var/mob/living/simple_animal/M in src)
				if (QDELETED(M))
					continue
				var/image/victim = image(M.icon, M.icon_state)
				victim.pixel_y = 6
				underlays += victim
				name = "glass jar with [M]"
				desc = "A small jar with [M] inside."
				contains = 2
				GLOB.destroyed_event?.register(M, src, /obj/item/glass_jar/proc/captive_removed)
				return
			contains = FALSE
			name = initial(name)
			desc = initial(desc)
	return
