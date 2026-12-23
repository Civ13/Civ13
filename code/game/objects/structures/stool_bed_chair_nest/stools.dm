// Stools can be picked up, and sat on where they stand: drag yourself onto one.
// They have no front, so a sitter keeps the way they face and can turn.
//Todo: add leather and cloth for arbitrary coloured stools.

/// How far a bar stool lifts its sitter, in pixels.
#define BARSTOOL_HEIGHT 5

/// Returns TRUE for a stool or a bar stool. Bear traps are items that hold people too.
/proc/is_stool(obj/thing)
	return istype(thing, /obj/item/weapon/stool) || istype(thing, /obj/item/weapon/barstool)

/// Who sits on this stool, or null. A link left by a saved game or by a body that has gone is dropped, or nobody could ever pick the stool up.
/obj/item/proc/stool_sitter()
	var/mob/living/M = buckled_mob
	if (!M)
		return null
	if (!QDELETED(M) && M.buckled == src)
		if (M.loc == loc)
			return M
		unbuckle_mob()
	SET_LAZY(buckled_mob, null)
	return null

var/global/list/stool_cache = list() //haha stool

/obj/item/weapon/stool
	name = "stool"
	desc = "Apply butt."
	icon = 'icons/obj/bed_chair.dmi'
	icon_state = "stool_preview" //set for the map
	force = 10
	throwforce = 10
	w_class = ITEM_SIZE_HUGE
	can_buckle = TRUE
	buckle_lying = FALSE
	buckle_movable = TRUE // whoever sits on it can turn any way
	var/base_icon = "stool_base"
	var/material/material
	var/material/padding_material

/obj/item/weapon/stool/prison
	force = 0

/obj/item/weapon/stool/prison/New(var/newloc, var/new_material, var/new_padding_material)
	..(newloc, new_material, new_padding_material)
	force = initial(force)

/obj/item/weapon/stool/wood
	material = "wood"
	icon_state = "stool_wood"
/obj/item/weapon/stool/padded
	icon_state = "stool_padded_preview" //set for the map

/obj/item/weapon/barstool
	name = "bar stool"
	desc = "A fancy stool made for catering."
	icon = 'icons/obj/bed_chair.dmi'
	icon_state = "barstool_red"
	force = 10
	throwforce = 10
	w_class = ITEM_SIZE_HUGE
	can_buckle = TRUE
	buckle_lying = FALSE
	buckle_movable = TRUE

// Nobody is dragged about on the stool they sit on.
/obj/item/weapon/barstool/Move()
	return stool_sitter() ? FALSE : ..()

/obj/item/weapon/stool/Move()
	return stool_sitter() ? FALSE : ..()

/obj/item/weapon/barstool/post_buckle_mob(mob/living/M)
	if (M == buckled_mob)
		M.pixel_y = BARSTOOL_HEIGHT
	return ..()
/obj/item/weapon/barstool/green
	icon_state = "barstool_green"
/obj/item/weapon/barstool/blue
	icon_state = "barstool_blue"
/obj/item/weapon/barstool/yellow
	icon_state = "barstool_yellow"
/obj/item/weapon/barstool/black
	icon_state = "barstool_black"
/obj/item/weapon/barstool/white
	icon_state = "barstool_white"
/obj/item/weapon/barstool/brown
	icon_state = "barstool_brown"
/obj/item/weapon/barstool/grey
	icon_state = "barstool_grey"

/obj/item/weapon/stool/New(var/newloc, var/new_material, var/new_padding_material)
	..(newloc)
	if (!new_material)
		if (!material)
			new_material = DEFAULT_WALL_MATERIAL
		else
			new_material = material
	material = get_material_by_name(new_material)
	if (new_padding_material)
		padding_material = get_material_by_name(new_padding_material)
	if (!istype(material))
		qdel(src)
		return
	force = round(material.get_blunt_damage()*0.4)
	update_icon()

/obj/item/weapon/stool/padded/New(var/newloc, var/new_material)
	..(newloc, "steel", "carpet")

/obj/item/weapon/stool/update_icon()
	// Prep icon.
	icon_state = ""
	overlays.Cut()
	// Base icon.
	var/cache_key = "stool-[material.name]"
	if (isnull(stool_cache[cache_key]))
		var/image/I = image(icon, base_icon)
		I.color = material.icon_colour
		stool_cache[cache_key] = I
	overlays |= stool_cache[cache_key]
	// Padding overlay.
	if (padding_material)
		var/padding_cache_key = "stool-padding-[padding_material.name]-[padding_shade()]"
		if (isnull(stool_cache[padding_cache_key]))
			var/image/I =  image(icon, "stool_padding")
			I.color = padding_shade()
			stool_cache[padding_cache_key] = I
		overlays |= stool_cache[padding_cache_key]
	// Strings.
	if (padding_material)
		name = "[padding_label()] [initial(name)]" //this is not perfect but it will do for now.
		desc = "A padded stool. Apply butt. It's made of [material.use_name] and covered with [padding_label(TRUE)]."
	else
		name = "[material.display_name] [initial(name)]"
		desc = "A stool. Apply butt with care. It's made of [material.use_name]."
	if (material == get_material_by_name("wood"))
		icon_state = "stool_wood"
/// Adds padding of the material named padding_type to the stool.
/obj/item/weapon/stool/proc/add_padding(var/padding_type)
	padding_material = get_material_by_name(padding_type)
	update_icon()

/// Removes the stool's padding and drops it. Returns TRUE on success.
/obj/item/weapon/stool/proc/remove_padding()
	if (!padding_material || !furniture_padding_sheet(padding_material, get_turf(src)))
		return FALSE
	padding_material = null
	padding_color = null
	update_icon()
	return TRUE

/obj/item/weapon/stool/attack(mob/M as mob, mob/user as mob)
	if (prob(5) && istype(M,/mob/living))
		user.visible_message("<span class='danger'>[user] breaks [src] over [M]'s back!</span>")
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.do_attack_animation(M)

		user.remove_from_mob(src)
		dismantle()
		qdel(src)
		var/mob/living/T = M
		T.Weaken(10)
		T.apply_damage(20)
		return
	..()

/obj/item/weapon/stool/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(50))
				qdel(src)
				return
		if (3.0)
			if (prob(5))
				qdel(src)
				return

/// Takes the stool apart, dropping its material and padding.
/obj/item/weapon/stool/proc/dismantle()
	if (material)
		material.place_sheet(get_turf(src))
	if (padding_material)
		furniture_padding_sheet(padding_material, get_turf(src))
	qdel(src)

/obj/item/weapon/stool/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/hammer))
		if (padding_material && !remove_padding())
			to_chat(user, "The padding cannot be recovered intact.")
			return
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		dismantle()
		qdel(src)
	else if (istype(W,/obj/item/stack))
		var/padding_type = prepare_furniture_padding(src, W, user, padding_material)
		if (padding_type)
			add_padding(padding_type)
		return
	else if (istype(W, /obj/item/weapon/wirecutters))
		if (!padding_material)
			to_chat(user, "\The [src] has no padding to remove.")
			return
		if (!remove_padding())
			to_chat(user, "The padding cannot be recovered intact.")
			return
		to_chat(user, "You remove the padding from \the [src].")
		playsound(src, 'sound/items/Wirecutter.ogg', 100, TRUE)
	else
		..()

#undef BARSTOOL_HEIGHT
