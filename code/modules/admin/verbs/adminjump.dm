/// Hook called before a mob is teleported by an admin. Does nothing by default.
/mob/proc/on_mob_jump()
	return

/mob/observer/ghost/on_mob_jump()
	stop_following()

/// Admin verb that teleports you to the chosen turf.
/client/proc/jumptoturf(var/turf/T in turfs)
	set name = "Jump to Turf"
	set category = "Admin"
	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return
	if (config.allow_admin_jump)
		log_admin("[key_name(usr)] jumped to [T.x],[T.y],[T.z] in [T.loc]")
		message_admins("[key_name_admin(usr)] jumped to [T.x],[T.y],[T.z] in [T.loc]", key_name_admin(usr))
		usr.on_mob_jump()
		storey_relocate(usr, T)

	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

/// Admin verb that teleports you next to the chosen mob.
/client/proc/jumptomob(var/mob/M in mob_list)
	set category = "Admin"
	set name = "Jump to Mob"

	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return

	if (config.allow_admin_jump)
		log_admin("[key_name(usr)] jumped to [key_name(M)]")
		message_admins("[key_name_admin(usr)] jumped to [key_name_admin(M)]", key_name_admin(usr))
		if (mob)
			var/mob/A = mob
			var/turf/T = get_turf(M)
			if (T && isturf(T))

				A.on_mob_jump()
				storey_relocate(A, T, storey_of(M)) // storey_relocation.dm: their storey, as their z
			else
				to_chat(A, "This mob is not located in the game world.")
	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

/// Admin verb that teleports you to the given coordinates.
/client/proc/jumptocoord(tx as num, ty as num, tz as num)
	set category = "Admin"
	set name = "Jump to Coordinate"

	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return

	if (config.allow_admin_jump)
		var/mob/A = mob
		var/turf/T = locate(tx, ty, tz)
		if (!A || !T)
			to_chat(src, "No turf at those coordinates.")
			return
		if (!persistence_movement_allowed(A, T))
			return
		A.on_mob_jump()
		if (A.loc != T && !A.forceMove(T))
			return
		if (A.loc != T)
			return

		message_admins("[key_name_admin(usr)] jumped to coordinates [tx], [ty], [tz]", key_name_admin(usr))

	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

/// Admin verb that teleports you to the mob of a chosen player.
/client/proc/jumptokey()
	set category = "Admin"
	set name = "Jump to Key"

	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return

	if (config.allow_admin_jump)
		var/list/keys = list()
		for (var/mob/M in player_list)
			keys += M.client
		var/selection = input("Please, select a player!", "Admin Jumping", null, null) as null|anything in sortKey(keys)
		if (!selection)
			to_chat(src, "No keys found.")
			return
		var/mob/M = selection:mob
		log_admin("[key_name(usr)] jumped to [key_name(M)]")
		message_admins("[key_name_admin(usr)] jumped to [key_name_admin(M)]", key_name_admin(usr))
		usr.on_mob_jump()
		if (isturf(M.loc))
			storey_relocate(usr, M.loc, storey_of(M))
		else
			usr.loc = M.loc

	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

/// Admin verb that teleports the chosen mob to you.
/client/proc/Getmob(var/mob/M in mob_list)
	set category = "Admin"
	set name = "Get Mob"
	set desc = "Mob to teleport"
	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return
	if (config.allow_admin_jump)
		log_admin("[key_name(usr)] teleported [key_name(M)]")
		message_admins("[key_name_admin(usr)] teleported [key_name_admin(M)]", key_name_admin(usr))
		M.on_mob_jump()
		storey_relocate(M, get_turf(usr), storey_of(usr))

	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

var/turf/default_adminzone_turf = null

/// Admin verb that teleports you to the admin zone.
/client/proc/goto_adminzone()
	set category = "Admin"
	set name = "Go To The Admin Zone"
#ifdef CIV13_ZONE_PERSISTENCE
	if(persistence_area_registry_blocked()) return FALSE
	var/datum/persistence_area_registry_epoch/registry_epoch = persistence_area_epoch
#endif

	if (!check_rights(R_MOD))
		return

	if (!mob)
		return

	if (!istype(mob, /mob/observer))
		if ((input(src, "Are you sure?") in list("Yes", "No")) == "No")
			return

#ifdef CIV13_ZONE_PERSISTENCE
	require_persistence_area_snapshot(registry_epoch)
#endif
	log_admin("[key_name(usr)] went to the admin zone")
	message_admins("[key_name_admin(usr)] went to the admin zone", key_name_admin(usr))

	if (!default_adminzone_turf)
		default_adminzone_turf = locate(90, 92, 3)

	if (default_adminzone_turf)
		var/area/A = get_area(default_adminzone_turf)
		if (A.type == /area/caribbean/admin)
			mob.loc = default_adminzone_turf
			return TRUE

	var/area/caribbean/admin/admin_zone = locate() in area_list
	if (!admin_zone)
		to_chat(src, "There is no admin zone in this map!")
		return FALSE
	for (var/turf/T in admin_zone.contents)
		if (!T.density && !storey_locate_at(/obj/structure, T, 0))
			mob.loc = T
			break

	return FALSE


/// Admin verb that teleports a chosen player's mob to you.
/client/proc/Getkey()
	set category = "Admin"
	set name = "Get Key"
	set desc = "Key to teleport"

	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return

	if (config.allow_admin_jump)
		var/list/keys = list()
		for (var/mob/M in player_list)
			keys += M.client
		var/selection = input("Please, select a player!", "Admin Jumping", null, null) as null|anything in sortKey(keys)
		if (!selection)
			return
		var/mob/M = selection:mob

		if (!M)
			return
		log_admin("[key_name(usr)] teleported [key_name(M)]")
		message_admins("[key_name_admin(usr)] teleported [key_name(M)]", key_name_admin(usr))
		if (M)
			M.on_mob_jump()
			storey_relocate(M, get_turf(usr), storey_of(usr))

	else
		WWalert(src, "Admin jumping is disabled", "Admin Jump")

/// Admin verb that teleports the chosen mob to a random turf of a chosen area.
/client/proc/sendmob(var/mob/M in sortmobs())
	set category = "Admin"
	set name = "Send Mob"
	if (!check_rights(R_ADMIN|R_MOD|R_DEBUG))
		return
	var/area/A = input(usr, "Pick an area.", "Pick an area") in return_sorted_areas()
	if (A)
		if (config.allow_admin_jump)
			// Only this area's own turfs: get_area_turfs() would also include subtypes such as Jungle under Forest.
			var/list/destinations = list()
			for (var/turf/T in A.contents)
				destinations += T
			if (!destinations.len)
				to_chat(usr, "<span class='warning'>[A] has no turfs to send [M] to.</span>")
				return
			M.on_mob_jump()
			storey_relocate(M, pick(destinations))
			log_admin("[key_name(usr)] teleported [key_name(M)] to [A]")
			message_admins("[key_name_admin(usr)] teleported [key_name_admin(M)] to [A]", key_name_admin(usr))
		else
			WWalert(src, "Admin jumping is disabled", "Admin Jump")
