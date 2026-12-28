/obj/item/wood_ash //This new item exists due to the cleanable/ash can only exist in one per tile
	name = "ashes"
	desc = "Ashes to ashes, dust to dust."
	gender = PLURAL
	icon = 'icons/obj/objects.dmi'
	icon_state = "ash"
	anchored = TRUE
	var/ash_units = 1
	var/decay_timer = 16000
	New()
		..()
		pixel_x = rand(-8, 8)
		pixel_y = rand(-8, 8)
		spawn(decay_timer)
			qdel(src)

/obj/item/wood_ash/examine(mob/user)
	. = ..()
	if (ash_units > 1)
		to_chat(user, SPAN_NOTICE("There are [ash_units] scoops of ash here."))

/obj/item/wood_ash/attackby(obj/item/weapon/reagent_containers/glass/C as obj, mob/user as  mob )
	if (!istype(C) || !C.reagents || !loc || C.reagents.maximum_volume - C.reagents.total_volume < 1)
		return TRUE
	if (!C.is_open_container())
		to_chat(user, "<span class='notice'>\The [C.name] is closed.</span>")
		return TRUE
	C.reagents.add_reagent("ash", 1)
	to_chat(user, "You collect ash into \the [C.name]")
	src.ash_units--
	if (src.ash_units <= 0)
		qdel(src)
	return

/obj/item/wood_ash/attack_hand(mob/user as mob)
	to_chat(user, SPAN_NOTICE("[src] sifts through your fingers."))
	var/turf/floor/F = get_turf(src)
	if (istype(F))
		F.dirt += 4
	src.ash_units--
	if (src.ash_units <= 0)
		qdel(src)
