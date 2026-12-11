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
		for (var/obj/effect/area_teleporter/BT in AREA_TELEPORTERS)
			if (BT.id == id_target)
				move_area_members(BT.z, 0, FALSE)
				break

/// Moves everything in this area up one level after a short delay, unless the area is already at its top.
/obj/effect/area_teleporter/proc/Simple_Up()
	if (movement_location == "UP")
		return
	else
		spawn(20)
			if (move_area_members(null, 1, TRUE))
				movement_location = "UP"
		return

/// Moves everything in this area down one level after a short delay, unless the area is already at its bottom.
/obj/effect/area_teleporter/proc/Simple_Down()
	if (movement_location == "DOWN")
		return
	else
		spawn(20)
			if (move_area_members(null, -1, TRUE))
				movement_location = "DOWN"
		return

/// Moves this area's members to level target_z, or by dz levels when target_z is null.
/// keep_teleporters moves the area's teleporters along too, as the ship shuttle's up/down does.
/// Every destination is checked first, so a missing level or a save in progress moves nobody.
/// A member refused part-way (a save started by a move's callbacks) is retried shortly after,
/// so the area never stays split. Returns TRUE when the batch started, FALSE when refused.
/obj/effect/area_teleporter/proc/move_area_members(target_z, dz, keep_teleporters)
	for (var/obj/O in get_area(src))
		if (keep_teleporters || !O.is_teleporter)
			if (!area_member_can_move(O, target_z, dz))
				return FALSE
	for (var/mob/M in get_area(src))
		if (!area_member_can_move(M, target_z, dz))
			return FALSE
	var/list/left = list()
	var/failed = 0
	for (var/obj/O in get_area(src))
		if (keep_teleporters || !O.is_teleporter)
			if (area_member_move(O, target_z, dz))
				if (O.is_cover == TRUE)
					O.updateturf()
			else
				left += list(O)
				failed++
	for (var/mob/M in get_area(src))
		if (!area_member_move(M, target_z, dz))
			left += list(M)
			failed++
	if (failed)
		addtimer(CALLBACK(src, PROC_REF(retry_area_members), left, target_z, dz, 1), 50) // 5 seconds
	return TRUE

/// Returns the turf member would land on for target_z or dz, or null when that level has none.
/obj/effect/area_teleporter/proc/area_member_destination(atom/movable/member, target_z, dz)
	var/turf/T = get_turf(member)
	if (!T)
		return null
	var/new_z = target_z
	if (isnull(new_z))
		new_z = T.z + dz
	return locate(T.x, T.y, new_z)

/// Returns TRUE when member has a destination and the save guard lets it move there now.
/obj/effect/area_teleporter/proc/area_member_can_move(atom/movable/member, target_z, dz)
	var/turf/D = area_member_destination(member, target_z, dz)
	if (!D)
		return FALSE
	return persistence_movement_allowed(member, D)

/// Moves member to its destination. Returns TRUE when it moved.
/obj/effect/area_teleporter/proc/area_member_move(atom/movable/member, target_z, dz)
	var/turf/D = area_member_destination(member, target_z, dz)
	if (!D)
		return FALSE
	return member.persistence_set_loc(D)

/// Finishes a batch whose members were refused part-way, retrying every few seconds for about a minute.
/obj/effect/area_teleporter/proc/retry_area_members(list/left, target_z, dz, attempt)
	var/list/still_left = list()
	for (var/atom/movable/member in left)
		if (QDELETED(member))
			continue
		if (area_member_move(member, target_z, dz))
			if (isobj(member))
				var/obj/O = member
				if (O.is_cover == TRUE)
					O.updateturf()
		else
			still_left += member
	if (!still_left.len)
		return
	if (attempt >= 12)
		log_debug("Area teleporter [id] left [still_left.len] member(s) behind after [attempt] retries.")
		return
	addtimer(CALLBACK(src, PROC_REF(retry_area_members), still_left, target_z, dz, attempt + 1), 5 SECONDS)
