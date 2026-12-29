/*
 * Trays - Agouri
 */
/obj/item/weapon/tray
	name = "tray"
	icon = 'icons/obj/food/food.dmi'
	icon_state = "tray"
	desc = "A metal tray to lay food on."
	force = WEAPON_FORCE_NORMAL
	throwforce = WEAPON_FORCE_NORMAL
	throw_speed = TRUE
	throw_range = 5
	w_class = ITEM_SIZE_NORMAL
	flags = CONDUCT
	var/list/carrying = list() // List of things on the tray. - Doohl
	var/max_carry = 10

/obj/item/weapon/tray/attack(mob/living/human/M as mob, mob/living/human/user as mob)

	// Drop all the things. All of them.
	overlays.Cut()
	for (var/obj/item/I in carrying)
		I.loc = M.loc
		carrying.Remove(I)
		if (isturf(I.loc))
			scatter_spilled_item(I)


	var/mob/living/human/H = M	  ///////////////////////////////////// /Let's have this ready for later.


	if (user.targeted_organ != "eyes" && user.targeted_organ != "head")
		if (prob(33))
			add_blood(H)
			var/turf/location = H.loc
			if (istype(location, /turf))
				location.add_blood(H)	 ///Plik plik, the sound of blood

		M.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been attacked with [name] by [user.name] ([user.ckey])</font>"))
		user.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Used the [name] to attack [M.name] ([M.ckey])</font>"))
		msg_admin_attack("[user.name] ([user.ckey]) used the [name] to attack [M.name] ([M.ckey]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[user.x];Y=[user.y];Z=[user.z]'>JMP</a>)", user.ckey, M.ckey)

		if (prob(15))
			M.Weaken(3)
			M.take_organ_damage(3)
		else
			M.take_organ_damage(5)
		play_hit_feedback(M, user)
		return


	var/protected = FALSE
	for (var/slot in list(slot_head, slot_wear_mask))
		var/obj/item/protection = M.get_equipped_item(slot)
		if (istype(protection) && (protection.body_parts_covered & FACE))
			protected = TRUE
			break

	if (protected)
		to_chat(M, "<span class='warning'>You get slammed in the face with the tray, against your mask!</span>")
		if (prob(33))
			add_blood(H)
			if (H.wear_mask)
				H.wear_mask.add_blood(H)
			if (H.head)
				H.head.add_blood(H)
			var/turf/location = H.loc
			if (istype(location, /turf))	 //Addin' blood! At least on the floor and item :v
				location.add_blood(H)

		play_hit_feedback(M, user)
		if (prob(10))
			M.Stun(rand(1,3))
			M.take_organ_damage(3)
			return
		else
			M.take_organ_damage(5)
			return

	else //No eye or head protection, tough luck!
		to_chat(M, "<span class='warning'>You get slammed in the face with the tray!</span>")
		if (prob(33))
			add_blood(M)
			var/turf/location = H.loc
			if (istype(location, /turf))
				location.add_blood(H)

		play_hit_feedback(M, user, TRUE)
		if (prob(30))
			M.Stun(rand(2,4))
			M.take_organ_damage(4)
			return
		else
			M.take_organ_damage(8)
			if (prob(30))
				M.Weaken(2)
				return
			return

/// Plays tray hit sounds and shows hit messages for target struck by user.
/obj/item/weapon/tray/proc/play_hit_feedback(mob/living/human/target, mob/living/human/user, face_hit = FALSE)
	if (prob(50))
		playsound(target, 'sound/items/trayhit1.ogg', 50, TRUE)
	else
		playsound(target, 'sound/items/trayhit2.ogg', 50, TRUE)
	for (var/mob/O in viewers(target, null))
		if (face_hit)
			O.show_message(text("<span class='danger'>[] slams [] in the face with the tray!</span>", user, target), TRUE)
		else
			O.show_message(text("<span class='danger'>[] slams [] with the tray!</span>", user, target), TRUE)

/obj/item/weapon/tray/var/cooldown = FALSE	//shield bash cooldown. based on world.time

/obj/item/weapon/tray/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/material/kitchen/rollingpin))
		if (cooldown < world.time - 25)
			cooldown = world.time
			beat_shield(user, 'sound/effects/shieldbash.ogg', 50, "[user] bashes [src] with [W]!") // shields.dm
	else
		..()

/*
===============~~~~~================================~~~~~====================
=																			=
=  Code for trays carrying things. By Doohl for Doohl erryday Doohl Doohl~  =
=																			=
===============~~~~~================================~~~~~====================
*/
/// Returns the carrying weight of item I based on its size.
/obj/item/weapon/tray/proc/carry_weight(obj/item/I)
	if (I.w_class == 1.0)
		return 1
	else if (I.w_class == 2.0)
		return 3
	return 5

/// Returns the total weight of items the tray is carrying.
/obj/item/weapon/tray/proc/calc_carry()
	// calculate the weight of the items on the tray
	var/val = FALSE // value to return

	for (var/obj/item/I in carrying)
		val += carry_weight(I)

	return val

/obj/item/weapon/tray/pickup(mob/user)

	if (!isturf(loc))
		return

	for (var/obj/item/I in storey_contents(loc, src))
		if ( I != src && !I.anchored && !istype(I, /obj/item/clothing/under) && !istype(I, /obj/item/clothing/suit) && !istype(I, /obj/item/projectile) )
			var/add = carry_weight(I)
			if (calc_carry() + add >= max_carry)
				break

			if (!I.persistence_set_loc(src)) // tells the tile, whose other identical items may be hidden under it (item_piles.dm)
				continue
			carrying.Add(I)
			overlays += image("icon" = I.icon, "icon_state" = I.icon_state, "layer" = 30 + I.layer)

/obj/item/weapon/tray/dropped(mob/user)

	if (ismob(loc)) //to handle hand switching
		return

	var/foundtable = FALSE
	for (var/obj/structure/table/T in storey_contents(loc, src))
		foundtable = TRUE
		break

	overlays.Cut()

	for (var/obj/item/I in carrying)
		if (!I.persistence_set_loc(loc))
			continue
		carrying.Remove(I)
		if (!foundtable && isturf(loc))
			scatter_spilled_item(I)

/// Scatters spilled item I across nearby turfs.
/obj/item/weapon/tray/proc/scatter_spilled_item(obj/item/I)
	spawn()
		for (var/i = TRUE, i <= rand(1,2), i++)
			if (I)
				step(I, pick(NORTH,SOUTH,EAST,WEST))
				sleep(rand(2,4))
