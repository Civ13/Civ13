// Cloth out of old clothes. The key that rips clothes into rags elsewhere gives
// cloth in this mode, which bandages and curtains are made from. What one of the
// dead still wears once its pockets are empty is torn up on the body itself.
// A sewing kit (mending.dm) gets more out of a piece, and is what leather needs.

/// How long tearing up one piece of clothing takes.
#define TEAR_TIME (5 SECONDS)

/// Returns how much cloth a piece of clothing of type path gives when it is torn by hand: half of what is in it, and none for leather or armour.
/proc/outbreak_torn_cloth(path)
	var/obj/item/clothing/C = path
	if (!ispath(path, /obj/item/clothing) || !initial(C.ripable))
		return 0
	var/list/seams = outbreak_seams_for(path)
	return seams && seams[1] == /obj/item/stack/material/cloth ? max(1, round(seams[2] / 2)) : 0

/// Hook of the key that rips clothes: H tears up C, held in the active hand. Returns TRUE when it was something of this mode.
/proc/outbreak_tear_up(obj/item/clothing/C, mob/living/human/H)
	if (!istype(H) || !H.survivor)
		return FALSE
	var/cloth = outbreak_torn_cloth(C.type)
	if (!cloth)
		return FALSE
	to_chat(H, SPAN_NOTICE("You start tearing up [C]."))
	if (!do_after(H, TEAR_TIME, H) || QDELETED(C) || H.get_active_hand() != C)
		return TRUE
	playsound(H, 'sound/items/poster_ripped.ogg', 60, TRUE)
	to_chat(H, SPAN_NOTICE("You tear [C] into [cloth] cloth."))
	C.outbreak_empty(get_turf(H), storey_of(H))
	H.drop_from_inventory(C)
	qdel(C)
	H.outbreak_take_cloth(cloth)
	return TRUE

/// Lays what is in the pockets of this and fastened to it on T, before it is taken apart.
/obj/item/clothing/proc/outbreak_empty(turf/T, storey)
	var/list/things = accessories.Copy()
	for (var/obj/item/clothing/accessory/A in things)
		remove_accessory(null, A)
	for (var/obj/item/I in contents)
		if (istype(I, /obj/item/weapon/storage/internal))
			things |= I.contents
		else
			things |= I
	for (var/obj/item/I in things)
		I.forceMove(T)
		if (storey)
			storey_put_new(I, storey)

/// Gives them amount of cloth: onto the pile in their hands, into a free hand, or on the ground.
/mob/living/human/proc/outbreak_take_cloth(amount)
	var/obj/item/stack/material/cloth/S = new(get_turf(src), amount, FALSE)
	for (var/obj/item/stack/material/cloth/held in list(l_hand, r_hand))
		S.merge(held)
		if (QDELETED(S))
			return
	if (!put_in_active_hand(S) && !put_in_inactive_hand(S) && storey_of(src))
		storey_put_new(S, storey_of(src))

/// Returns the types of the clothes on this body that can be torn into cloth.
/obj/structure/outbreak_body/proc/cloth_left()
	. = list()
	for (var/type in splittext(outfit, ";"))
		if (outbreak_torn_cloth(text2path(type)))
			. += type

/// Lets H tear up the clothes on this body one after the other, until none is left or they stop.
/obj/structure/outbreak_body/proc/tear_clothes(mob/living/human/H)
	var/cloth = 0
	H.visible_message(SPAN_NOTICE("[H] starts tearing up the clothes on [src]."), SPAN_NOTICE("You start tearing up the clothes on [src]."))
	for (var/type in cloth_left())
		if (!do_after(H, TEAR_TIME, src) || QDELETED(src) || !(type in cloth_left()))
			break
		playsound(src, 'sound/items/poster_ripped.ogg', 60, TRUE)
		take_off(type)
		cloth += outbreak_torn_cloth(text2path(type))
	if (!cloth || QDELETED(H))
		return
	to_chat(H, SPAN_NOTICE("You get [cloth] cloth out of them."))
	H.outbreak_take_cloth(cloth)

/// Takes one piece of clothing, by its type, off this body.
/obj/structure/outbreak_body/proc/take_off(type)
	var/list/worn = splittext(outfit, ";")
	if (!("[type]" in worn))
		return
	worn -= "[type]"
	outfit = jointext(worn, ";")
	draw()

#undef TEAR_TIME
