// this now inherits from window as its an easy way to give it the same
// multidirectional collision behavior

var/global/list/env_snowwalls

/// Returns the live registry of snow barricades, snow block walls and snow piles, or null when empty.
/proc/env_snowwalls_registry()
	return env_snowwalls

/obj/structure/window/barrier/snowwall
	name = "snow barricade"
	icon_state = "snow_wall"
	desc = "That's a snow barricade."
	icon = 'icons/obj/structures.dmi'
	layer = MOB_LAYER + 0.01 //just above mobs
	anchored = TRUE
	climbable = TRUE
	flammable = FALSE
	var/progress = FALSE

/obj/structure/window/barrier/snowwall/New()
	. = ..()
	if (!QDELETED(src))
		LAZYADD(env_snowwalls, src)

/obj/structure/window/barrier/snowwall/Destroy()
	LAZYREMOVE(env_snowwalls, src)
	return ..()

/obj/structure/window/barrier/snowwall/attack_hand(var/mob/user as mob)
	if (within_reach(user, src)) // TODO: Somehow make the user face what they are dismantling.
		if (dismantlable && user.a_intent == I_HARM)
			visible_message("<span class='danger'>[user] starts dismantling the snow barricade.</span>", "<span class='danger'>You start dismantling the snow barricade.</span>")
			if (do_after(user, 200, src))
				visible_message("<span class='danger'>[user] finishes dismantling the snow barricade.</span>", "<span class='danger'>You finish dismantling the snow barricade.</span>")
				var/turf = get_turf(src)

				if (!istype(src, /obj/structure/window/barrier/snowwall/incomplete))
					for (var/v in TRUE to rand(4,6))
						new /obj/item/weapon/snowwall(turf)
				else
					var/obj/structure/window/barrier/snowwall/incomplete/I = src
					for (var/v in TRUE to (1 + pick(I.progress-1, I.progress)))
						new /obj/item/weapon/snowwall(turf)
				qdel(src)


//incomplete snowwall structures
/obj/structure/window/barrier/snowwall/incomplete
	name = "incomplete snow barricade"
	desc = "This snow barricade is unfinished. Add a few more snow."
	icon_state = "snow_wall_33%"
	flammable = FALSE
	incomplete = TRUE

/obj/structure/window/barrier/snowwall/incomplete/ex_act(severity)
	qdel(src)

/obj/structure/window/barrier/snowwall/incomplete/attackby(obj/O as obj, mob/user as mob)
	user.dir = get_dir(user, src)
	if (istype(O, /obj/item/weapon/snowwall))
		if (progress < 3)
			progress += 1
			if (progress == 2)
				icon_state = "snow_wall_66%"
			if (progress >= 3)
				icon_state = "snow_wall"
				new/obj/structure/window/barrier/snowwall(loc, user, dir)
				qdel(src)
			visible_message("<span class='danger'>[user] adds snow onto \the [src].</span>")
			qdel(O)
	else
		return

/obj/item/weapon/snowwall
	name = "snow pile"
	icon_state = "snow_pile"
	icon = 'icons/obj/items.dmi'
	w_class = ITEM_SIZE_TINY
	var/sand_amount = FALSE
	flammable = FALSE
	flags = FALSE

/obj/item/weapon/snowwall/New()
	. = ..()
	if (!QDELETED(src))
		LAZYADD(env_snowwalls, src)

/obj/item/weapon/snowwall/Destroy()
	LAZYREMOVE(env_snowwalls, src)
	return ..()

/obj/item/weapon/snowwall/attack_self(mob/user)
	if (!wall_foundation_tile_free(user, /obj/covers/snow_wall/blocks/incomplete))
		return
	to_chat(user, "You start building the snow blocks wall...")
	if (do_after(user, 25, src) && wall_foundation_tile_free(user, /obj/covers/snow_wall/blocks/incomplete) && wall_lay_foundation(src, user, /obj/covers/snow_wall/blocks/incomplete))
		to_chat(user, "You finish the placement of the snow blocks wall foundation.")
		return

/obj/item/weapon/snowwall/attack_hand(mob/user)
	if (user.a_intent == I_GRAB)
		to_chat(user, "You start moulding the snow into some snowballs...")
		if (do_after(user,40,user.loc))
			to_chat(user, "You finish the snowballs.")
			new/obj/item/weapon/snowball(user.loc)
			new/obj/item/weapon/snowball(user.loc)
			new/obj/item/weapon/snowball(user.loc)
			qdel(src)
	else
		..()

/obj/covers/snow_wall/New()
	. = ..()
	if (!QDELETED(src))
		LAZYADD(env_snowwalls, src)

/obj/covers/snow_wall/Destroy()
	LAZYREMOVE(env_snowwalls, src)
	return ..()

/obj/covers/snow_wall/blocks
	name = "snow blocks wall"
	desc = "A snow blocks wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "igloo_wall"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = TRUE
	amount = 0
	layer = 2.12
	health = 110
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	buildstack = /obj/item/weapon/snowwall

/obj/covers/snow_wall/blocks/incomplete
	name = "snow blocks wall"
	desc = "A snow blocks wall."
	icon = 'icons/turf/walls.dmi'
	icon_state = "igloo_wall_inc1"
	passable = TRUE
	not_movable = TRUE
	density = TRUE
	opacity = FALSE
	amount = 0
	layer = 2.12
	health = 30
	var/stage = 1
	wood = FALSE
	wall = TRUE
	flammable = FALSE
	incomplete = TRUE

/obj/covers/snow_wall/blocks/incomplete/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/snowwall))
		if (stage == 3)
			to_chat(user, "You start adding snow to the wall...")
			if (do_after(user, 20, src) && stage == 3 && wall_pay_course(W, user))
				to_chat(user, "You finish adding snow to the wall, completing it.")
				var/obj/covers/finished = new /obj/covers/snow_wall/blocks(loc)
				finished.wall_build_materials = wall_build_materials
				qdel(src)
				return
		else if (stage <= 2)
			to_chat(user, "You start adding snow to the wall...")
			if (do_after(user, 20, src) && stage <= 2 && wall_pay_course(W, user))
				to_chat(user, "You finish adding snow to the wall.")
				stage++
				icon_state = "igloo_wall_inc[stage]"
				health = (20*stage)
				return
	..()
