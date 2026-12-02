/obj/item/stack/rods
	name = "metal rod"
	desc = "Some metal rods. Can be used for building."
	icon = 'icons/obj/materials.dmi'
	singular_name = "metal rod"
	icon_state = "rods"
	w_class = ITEM_SIZE_NORMAL
	force = WEAPON_FORCE_PAINFUL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = 3
	throw_range = 3
	max_amount = 50
	attack_verb = list("hit", "bludgeoned", "whacked")
	flags = CONDUCT

/obj/item/stack/rods/attack_self(mob/user as mob)
	add_fingerprint(user)

	if (!istype(user.loc,/turf)) return FALSE

	if (locate(/obj/structure/grille, usr.loc))
		for (var/obj/structure/grille/G in usr.loc)
			if (G.destroyed)
				if (!use(1))
					return TRUE
				G.set_broken_opacity(FALSE)
				G.health = initial(G.health)
				G.density = TRUE
				G.destroyed = FALSE
				if (istype(G, /obj/structure/grille/broken))
					G.icon_state = "grille"
				else
					G.icon_state = initial(G.icon_state)
			else
				return TRUE

	else if (!in_use)
		if (amount < 2)
			to_chat(user, "<span class='warning'>You need at least two rods to do this.</span>")
			return
		to_chat(usr, "<span class='notice'>Assembling grille...</span>")
		in_use = TRUE
		if (!do_after(usr, 10))
			in_use = FALSE
			return
		if (locate(/obj/structure/grille) in usr.loc)
			to_chat(usr, "<span class='warning'>There is already a grille here.</span>")
			in_use = FALSE
			return
		var/obj/structure/grille/F = new /obj/structure/grille/ ( usr.loc )
		to_chat(usr, "<span class='notice'>You assemble a grille</span>")
		in_use = FALSE
		F.add_fingerprint(usr)
		use(2)
	return
