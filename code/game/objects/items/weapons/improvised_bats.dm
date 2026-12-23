// A wooden bat with something nasty on it: nails driven through with a hammer,
// or barbed wire wound round the end.

/obj/item/weapon/melee/baseball_bat/attackby(obj/item/W, mob/living/human/user)
	if (type != /obj/item/weapon/melee/baseball_bat || !istype(user))
		return ..()
	var/made = null
	var/obj/item/stack/material/used = null
	if (istype(W, /obj/item/stack/material/barbwire))
		used = W
		made = /obj/item/weapon/melee/baseball_bat/barbed
	else if (is_tool(W, TOOL_HAMMER))
		used = user.get_inactive_hand()
		if (!istype(used, /obj/item/stack/material/iron))
			to_chat(user, SPAN_WARNING("Hold some iron in your other hand to make nails of."))
			return
		made = /obj/item/weapon/melee/baseball_bat/nailed
	else
		return ..()
	to_chat(user, SPAN_NOTICE(made == /obj/item/weapon/melee/baseball_bat/barbed ? "You start winding the wire round \the [src]." : "You start driving nails through \the [src]."))
	if (!do_after(user, 40, src) || QDELETED(src) || QDELETED(used) || !used.use(1))
		return
	var/obj/item/I = new made(get_turf(src))
	if (storey_of(src))
		storey_put_new(I, storey_of(src))
	user.drop_from_inventory(src)
	qdel(src)

/obj/item/weapon/melee/baseball_bat/nailed
	name = "nailed bat"
	desc = "A wooden bat with long nails driven through the end."
	force = WEAPON_FORCE_PAINFUL + 6
	sharp = TRUE
	attack_verb = list("clubbed", "spiked", "smashed")

/obj/item/weapon/melee/baseball_bat/barbed
	name = "barbed bat"
	desc = "A wooden bat with barbed wire wound round the end."
	force = WEAPON_FORCE_PAINFUL + 4
	sharp = TRUE
	edge = TRUE
	attack_verb = list("clubbed", "tore", "raked")
