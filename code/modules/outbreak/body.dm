// What is left of one of the dead: a body on the ground with its clothes and
// whatever was in its pockets. It is written down with the ground.

/obj/structure/outbreak_body
	name = "body"
	desc = "A dead body. Its pockets may hold something."
	icon = 'icons/mob/zombie1.dmi'
	icon_state = ""
	density = FALSE
	anchored = FALSE
	layer = MOB_LAYER - 0.2
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = TRUE
	health = 60
	/// Which of the three builds it has, its missing parts and its clothes, as text: a record keeps them.
	var/build = 1
	var/limbs_left = ""
	var/outfit = ""
	/// ground_minute() it fell.
	var/fell = 0
	var/searched = FALSE

/// Takes over the looks and belongings of Z, which has just died.
/obj/structure/outbreak_body/proc/take_from(mob/living/simple_animal/hostile/human/zombie/walker/Z)
	name = Z.once ? "body of [Z.name]" : "body"
	build = Z.icon == 'icons/mob/zombie2.dmi' ? 2 : (Z.icon == 'icons/mob/zombie3.dmi' ? 3 : 1)
	limbs_left = jointext(Z.bodyparts, ";")
	outfit = jointext(Z.outfit, ";")
	fell = ground_minute()
	for (var/obj/item/I in Z)
		I.forceMove(src)
	if (Z.once)
		searched = TRUE // it holds what they carried and nothing else
	dir = Z.dir
	draw()

/obj/structure/outbreak_body/after_load()
	. = ..()
	draw()

/// Draws the body from what it keeps of its looks.
/obj/structure/outbreak_body/proc/draw()
	icon = build == 2 ? 'icons/mob/zombie2.dmi' : (build == 3 ? 'icons/mob/zombie3.dmi' : 'icons/mob/zombie1.dmi')
	overlays.Cut()
	for (var/part in splittext(limbs_left, ";"))
		overlays += image(icon, part)
	overlays += outbreak_worn(splittext(outfit, ";"))
	transform = turn(matrix(), 90)

/obj/structure/outbreak_body/attack_hand(mob/living/human/user)
	if (!istype(user) || user.a_intent == I_GRAB)
		return ..()
	if (!Adjacent(user))
		return
	user.visible_message(SPAN_NOTICE("[user] goes through the pockets of [src]."), SPAN_NOTICE("You go through the pockets of [src]."))
	if (!do_after(user, 25, src) || QDELETED(src))
		return
	if (!searched)
		searched = TRUE
		fill_pockets()
	var/found = 0
	for (var/obj/item/I in src)
		I.forceMove(loc)
		if (storey_of(src))
			storey_put_new(I, storey_of(src))
		found++
	if (!found)
		to_chat(user, SPAN_NOTICE("There is nothing left on it."))

/// Decides what it had on it, the first time somebody looks.
/obj/structure/outbreak_body/proc/fill_pockets()
	var/list/worn = splittext(outfit, ";")
	for (var/type in worn)
		var/path = text2path(type)
		// Most of what they wear is past use.
		if (path && prob(ispath(path, /obj/item/weapon/storage) ? 100 : 25))
			new path(src)
	if (prob(35))
		var/table = ("[/obj/item/clothing/under/police]" in worn) ? "police" : "residential"
		for (var/obj/item/I in zombie_city_roll_loot(src, table, 1))
			I.should_save = initial(I.should_save)
