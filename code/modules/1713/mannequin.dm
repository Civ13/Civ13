// A shop's mannequin: it wears one thing in each place, and anyone may dress or
// undress it. Clothes shops of an Outbreak county have them standing about.

/obj/structure/mannequin
	name = "mannequin"
	desc = "A figure to show clothes on. Use clothes on it to dress it, and an empty hand to take them off."
	icon = 'icons/obj/mannequin.dmi'
	icon_state = "mannequin"
	anchored = FALSE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	flammable = TRUE
	/// Place -> the piece of clothing on it, from the skin out.
	var/tmp/list/worn = list()

/obj/structure/mannequin/New()
	..()
	update_icon()

/obj/structure/mannequin/after_load()
	..()
	dress_from_contents()

/// The clothes themselves are what is saved; the list of places is made from them.
/obj/structure/mannequin/persistence_runtime_var(key)
	return key == "worn" || ..(key)

/// Works out what it wears from the clothes in it.
/obj/structure/mannequin/proc/dress_from_contents()
	worn = list()
	for (var/obj/item/I in src)
		var/place = mannequin_place(I)
		if (place && !worn[place])
			worn[place] = I
	update_icon()

/obj/structure/mannequin/Destroy()
	for (var/place in worn)
		var/obj/item/I = worn[place]
		I?.forceMove(get_turf(src))
	worn = null
	return ..()

/// Returns where on it I belongs, or null when it cannot be shown.
/proc/mannequin_place(obj/item/I)
	if (istype(I, /obj/item/clothing/under))
		return "body"
	if (istype(I, /obj/item/clothing/shoes))
		return "feet"
	if (istype(I, /obj/item/clothing/suit))
		return "suit"
	if (istype(I, /obj/item/clothing/head))
		return "head"
	if (istype(I, /obj/item/clothing/gloves))
		return "hands"
	if (istype(I, /obj/item/clothing/mask))
		return "face"
	if (istype(I, /obj/item/weapon/storage/backpack))
		return "back"
	return null

/// Returns the picture of I as worn at place.
/obj/structure/mannequin/proc/picture(place, obj/item/I)
	var/static/list/sheets = list("body" = 'icons/mob/uniform.dmi', "feet" = 'icons/mob/feet.dmi', "suit" = 'icons/mob/suit.dmi', "head" = 'icons/mob/head.dmi', "hands" = 'icons/mob/hands.dmi', "face" = 'icons/mob/mask.dmi', "back" = 'icons/mob/back.dmi')
	var/image/shown = image(I.icon_override || sheets[place], I.icon_state)
	shown.color = I.color
	var/obj/item/clothing/C = I
	if (istype(C) && C.design_body)
		shown.overlays += C.worn_design_layers()
	return shown

/obj/structure/mannequin/update_icon()
	overlays.Cut()
	for (var/place in list("body", "feet", "hands", "suit", "back", "face", "head"))
		var/obj/item/I = worn[place]
		if (I)
			overlays += picture(place, I)

/obj/structure/mannequin/attackby(obj/item/W, mob/living/user)
	var/place = mannequin_place(W)
	if (!place || user.a_intent == I_HARM)
		return ..()
	if (worn[place])
		to_chat(user, SPAN_WARNING("\The [src] already wears \the [worn[place]]."))
		return TRUE
	user.drop_from_inventory(W, src)
	put_on(W)
	user.visible_message(SPAN_NOTICE("[user] puts \the [W] on \the [src]."))
	return TRUE

/// Dresses it in I. Returns TRUE when there was room.
/obj/structure/mannequin/proc/put_on(obj/item/I)
	var/place = mannequin_place(I)
	if (!place || worn[place])
		return FALSE
	I.forceMove(src)
	worn[place] = I
	update_icon()
	return TRUE

/obj/structure/mannequin/attack_hand(mob/living/user)
	if (!worn.len || !istype(user))
		return ..()
	var/list/options = list()
	for (var/place in worn)
		options += list(picker_option(capitalize("[worn[place]]"), "Take it off.", worn[place], null, null, place))
	var/place = options.len == 1 ? options[1]["value"] : pick_option(user, "What do you want to take off \the [src]?", "Mannequin", options)
	var/obj/item/I = place && worn ? worn[place] : null
	if (!I || user.incapacitated() || !user.Adjacent(src))
		return
	worn -= place
	I.forceMove(get_turf(src))
	user.put_in_hands(I)
	update_icon()
	user.visible_message(SPAN_NOTICE("[user] takes \the [I] off \the [src]."))

/obj/structure/mannequin/verb/rotate_it()
	set name = "Turn"
	set category = null
	set src in oview(1)
	if (!usr.incapacitated())
		set_dir(turn(dir, -90))

/obj/structure/mannequin/examine(mob/user)
	..()
	var/list/names = list()
	for (var/place in worn)
		names += "\a [worn[place]]"
	if (names.len)
		to_chat(user, "It wears [english_list(names)].")

/// One that somebody dressed for a shop window.
/obj/structure/mannequin/shop/on_runtime_spawn()
	..()
	if (worn.len)
		return
	var/list/table = outbreak_loot_table("wardrobe")
	for (var/n in 1 to 3)
		var/kind = pickweight(table)
		var/obj/item/I = new kind(src)
		if (!put_on(I))
			qdel(I)
