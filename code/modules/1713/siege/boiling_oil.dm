/obj/structure/boiling_oil
	name = "boiling oil pot"
	icon = 'icons/obj/kitchen.dmi'
	layer = MOB_LAYER + 1 //just above mobs
	density = TRUE
	icon_state = "oil_pot0"
	anchored = TRUE
	var/direction = SOUTH
	var/timer = 0
	not_movable = FALSE
	not_disassemblable = TRUE

/obj/structure/boiling_oil/attack_hand(var/mob/user as mob)
	if (timer == 2)
		visible_message("[user] empties the [name] over the wall!")
		splash()
		return
	..()

obj/structure/boiling_oil/New()
	..()
	dir = direction

// A reload drops the heating and pour spawns: resume heating, settle the pour.
obj/structure/boiling_oil/after_load()
	..()
	if (timer == 1)
		icon_state = "oil_pot1"
		boil()
	else if (timer == 2)
		icon_state = "oil_pot2"
	else
		icon_state = "oil_pot0"

obj/structure/boiling_oil/proc/boil()
	if (timer == 1)
		spawn(500)
			timer = 2
			icon_state = "oil_pot2"
			visible_message("The oil pot is now boiling!")
			return

obj/structure/boiling_oil/proc/splash()
	timer = 0
	icon_state = "oil_pot3"
	spawn(18)
		// A refill during the pour already shows the heating pot; keep it.
		if (timer == 0)
			icon_state = "oil_pot0"
	spawn(8)
		pour_out()

// The pour lands on three tiles along the pot's front, burning hardest, and
// splashes three more past them. From a wall walk or deck it falls to the
// floor under it there (castle_pour_storey), and only the people on that
// storey are hit.
/// Burns everyone where the pot's pour lands in front of it and leaves oil there.
obj/structure/boiling_oil/proc/pour_out()
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/from = storey_of(src)
	var/side = turn(direction, 90)
	var/turf/mid = T
	for (var/row in 1 to 2)
		mid = get_step(mid, direction)
		if (!mid)
			return
		for (var/turf/hit in list(get_step(mid, side), mid, get_step(mid, turn(side, 180))))
			var/landed = castle_pour_storey(hit, from)
			for (var/mob/living/L in hit) // any storey: castle_pour_reaches() checks the storey
				if (!castle_pour_reaches(L, landed))
					continue
				if (row == 1)
					L.adjustBurnLoss(35)
					L.fire_stacks += rand(2,3)
					L.IgniteMob()
				else
					L.adjustBurnLoss(18)
					L.fire_stacks += rand(1,2)
					if (prob(45))
						L.IgniteMob()
			var/obj/effect/oil/O = new(hit)
			if (landed > 0)
				O.invisibility = storey_hide_level(landed)

obj/structure/boiling_oil/attackby(var/obj/item/O, mob/user)
	if (!istype(O, /obj/item/weapon/reagent_containers))
		return ..()
	if (timer <> 0)
		to_chat(user, "<span class='warning'>The oil is already in the pot!</span>")
		return ..()
	var/obj/item/weapon/reagent_containers/W = O
	var/total_oil = W.reagents.get_reagent_amount("olive_oil") + W.reagents.get_reagent_amount("fat_oil")
	if (total_oil == 0)
		to_chat(user, "<span class='warning'>This barrel has no any oil inside!</span>")
		return TRUE
	if (total_oil < 50)
		to_chat(user, "<span class='warning'>There isn't enough oil in this barrel! Minimum is 50.</span>")
		return TRUE
	var/part = total_oil / 50
	W.reagents.remove_reagent("olive_oil", W.reagents.get_reagent_amount("olive_oil") / part)
	W.reagents.remove_reagent("fat_oil", W.reagents.get_reagent_amount("fat_oil") / part)
	timer = 1
	user.visible_message("<span class='warning'>[user] fills the pot with oil and starts heating it!</span>", 
		"<span class='notify'>You fill the pot with oil and start heating it.</span>")
	icon_state = "oil_pot1"
	boil()
	return TRUE

obj/structure/boiling_oil/west
	direction = WEST
obj/structure/boiling_oil/east
	direction = EAST
obj/structure/boiling_oil/north
	direction = NORTH
obj/structure/boiling_oil/south
	direction = SOUTH

/obj/effect/oil
	icon = 'icons/effects/effects.dmi'
	icon_state = "foam-disolve"
	layer = TURF_LAYER+2.2
	anchored = TRUE
	density = FALSE

/obj/effect/oil/New()
	..()
	icon = 'icons/effects/effects.dmi'
	icon_state = "foam-disolve"
	spawn(110)
		qdel(src)