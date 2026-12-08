var/list/obj/effect/area_teleporter/AREA_TELEPORTERS = list()

/obj/structure/teleporter_controller1
	name = "SHIP - Send to Island"
	desc = "Sends the ship back and forth to deliver supplies."
	icon = 'icons/obj/decals.dmi'
	icon_state = "n1"
	anchored = TRUE
	opacity = FALSE
	density = TRUE
	layer = 3.5
	w_class = ITEM_SIZE_NORMAL
	invisibility = 0
	var/tmp/do_once = FALSE // runtime-only: cleared by a spawn() that does not survive a load


/obj/structure/teleporter_controller1/attackby(obj/item/C, mob/user)
	if (do_once == FALSE)
		for (var/obj/effect/area_teleporter/AT)
			to_chat(world, "<big>A ship will arrive at the island in 1 minute!</big>")
			do_once = TRUE
			spawn(600) // 1 minute
				AT.Simple_Down()
				do_once = FALSE
	else
		return FALSE


/obj/structure/teleporter_controller2
	name = "SHIP - Depart from Island"
	desc = "Sends the ship back and forth to deliver supplies."
	icon = 'icons/obj/decals.dmi'
	icon_state = "n2"
	anchored = TRUE
	opacity = FALSE
	density = TRUE
	layer = 3.5
	w_class = ITEM_SIZE_NORMAL
	invisibility = 0
	var/tmp/do_once = FALSE // runtime-only: cleared by a spawn() that does not survive a load

/obj/structure/teleporter_controller2/attackby(obj/item/C, mob/user)
	if (do_once == FALSE)
		for (var/obj/effect/area_teleporter/AT)
			to_chat(world, "<big>A ship will arrive at the island in 1 minute!</big>")
			do_once = TRUE
			spawn(600) // 1 minute
				AT.Simple_Up()
				do_once = FALSE
	else
		return FALSE

/obj/effect/area_teleporter
	name = "area-teleporter"
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	var/id = null			//id of this bump_teleporter.
	var/id_target = null	//id of bump_teleporter which this moves you to.
	invisibility = 101 		//nope, can't see this
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/active = TRUE
	is_teleporter = TRUE
	var/timer = 0			//immediate by default
	var/movement_location = "UP" //so it can only move 1 time down and 1 time up. Default start is up.

/obj/effect/area_teleporter/New()
	..()
	AREA_TELEPORTERS += src
/obj/effect/area_teleporter/Destroy()
	AREA_TELEPORTERS -= src
	return ..()

/// Moves everything in this area to the linked teleporter's level after a short delay.
/obj/effect/area_teleporter/proc/Activated()
	if (!id_target)
		//user.loc = loc	//Stop at teleporter location, there is nowhere to teleport to.
		return
	spawn(20)
		for (var/obj/effect/area_teleporter/BT)
			if (BT.id == id_target)
				for(var/obj/O in get_area(src))
					if (!O.is_teleporter)
						if (O.persistence_set_z(BT.z) && O.is_cover == TRUE)
							O.updateturf()
				for(var/mob/M in get_area(src))
					M.persistence_set_z(BT.z)

/// Moves everything in this area up one level after a short delay, unless the area is already at its top.
/obj/effect/area_teleporter/proc/Simple_Up()
	if (movement_location == "UP")
		return
	else
		spawn(20)
			for(var/obj/O in get_area(src))
				if (O.persistence_set_z(O.z+1) && O.is_cover == TRUE)
					O.updateturf()
			for(var/mob/M in get_area(src))
				M.persistence_set_z(M.z+1)
		return

/// Moves everything in this area down one level after a short delay, unless the area is already at its bottom.
/obj/effect/area_teleporter/proc/Simple_Down()
	if (movement_location == "DOWN")
		return
	else
		spawn(20)
			for(var/obj/O in get_area(src))
				if (O.persistence_set_z(O.z-1) && O.is_cover == TRUE)
					O.updateturf()
			for(var/mob/M in get_area(src))
				M.persistence_set_z(M.z-1)
		return
