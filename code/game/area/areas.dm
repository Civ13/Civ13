// Areas.dm

/*

### This file contains a list of all the areas in the map. Format is as follows:

/area/CATEGORY/OR/DESCRIPTOR/NAME 	(you can make as many subdivisions as you want)
	name = "NICE NAME" 				(not required but makes things really nice)
	icon = "ICON FILENAME" 			(defaults to areas.dmi)
	icon_state = "NAME OF ICON" 	(defaults to "unknown" (blank))

*/


/// A named group of tiles that share properties such as being indoors or outdoors, weather exposure, ambient sound and lighting.
/area
	level = null
	name = "Unknown"
	icon = 'icons/turf/areas.dmi'
	icon_state = "unknown"
	layer = 10
	mouse_opacity = FALSE
	plane = LIGHTING_PLANE

	var/has_gravity = TRUE
	var/env_ambient_id = null
	var/env_gravity = null
//	var/obj/machinery/power/apc/apc = null
	var/no_air = null
	var/list/ambience = list()
	var/turf/base_turf //The base turf type of the area, which can be used to override the z-level's base turf
	var/sound_env = FOREST

	var/location = AREA_OUTSIDE

	var/weather = WEATHER_NONE
	var/weather_intensity = 1.0

	var/is_void_area = FALSE

	var/capturable = TRUE

	var/climate = "temperate" //temperate, desert, jungle, tundra

	var/nukesafe = FALSE
	var/artillery_integrity = 100

/area/New()
	if (persistence_saved_atom_construction)
		restoring = TRUE
	icon = 'icons/effects/weather.dmi'
	icon_state = ""
	layer = 10
	weather_roof_mask()

	..()

	persistence_register_area(src)

/area/Destroy()
	persistence_unregister_area(src)
	return ..()

/// Moves T into the live area of type, as new type(T) does, and returns it.
/// new type(T) puts T in the first area of that type in the world, even one a
/// save restore has retired (restore_zone_spawns, zone_topology.dm): after the
/// retired level cut, every area made from Gaia's map file is retired at load
/// and replaced by a restored copy, and a roof falling then put its cell in a
/// retired area, which the next save refuses to write.
/proc/area_take_turf(area_type, turf/T)
	if (!T)
		return null
	var/list/candidates = area_list
	var/datum/persistence_world_operation/P = persistence_active_operation
	if (P && P.zone_restore && !P.zone_restore.committed)
		candidates = area_list | P.zone_restore.pending
	for (var/area/A in candidates)
		if (A.type == area_type && !QDELETED(A) && !A.gcDestroyed)
			if (T.loc != A)
				A.contents += T
				streamed_ground?.light_new_area(T, A)
			return A
	var/area/fresh = new area_type()
	fresh.contents += T
	streamed_ground?.light_new_area(T, fresh)
	return fresh

/// Returns a list of all turfs in this area.
/area/proc/get_turfs()
	. = list()
	for (var/turf/T in contents)
		. += T
	return .

/area/Entered(A)
	if (!istype(A,/mob/living))	return

	var/mob/living/L = A
	if (!L.ckey)	return

	if (!L.lastarea)
		L.lastarea = get_area(L.loc)

	var/area/newarea = get_area(L.loc)
	var/area/oldarea = L.lastarea
	if ((oldarea.has_gravity == FALSE) && (newarea.has_gravity == TRUE) && (L.m_intent == "run")) // Being ready when you change areas gives you a chance to avoid falling all together.
		thunk(L)
		L.update_floating( L.Check_Dense_Object() )
	if ((oldarea.has_gravity == TRUE) && (newarea.has_gravity == FALSE))
		L.update_floating( L.Check_Dense_Object() )
	if ((oldarea.no_air == FALSE) && (newarea.no_air == TRUE))
		no_air(L)
	var/override_ambience = FALSE

	for (var/typecheck in list(/area/caribbean/british, /area/caribbean/pirates, /area/caribbean/no_mans_land, /area/caribbean/forest, /area/caribbean/void))
		if (istype(oldarea, typecheck))
			if (!istype(newarea, typecheck))
				override_ambience = TRUE

	if (oldarea.is_void_area != newarea.is_void_area)
		override_ambience = TRUE

	if (oldarea.location != newarea.location)
		override_ambience = TRUE

	L.lastarea = newarea
#ifdef CORE_HAS_ASSETS
	if (L.client)
		civ13_assets_on_zone_change(L.client, newarea)
#endif
	play_ambience(L, override_ambience)

/// Plays this area's ambience to L, restarting it if override is set.
/area/proc/play_ambience(var/mob/living/L, var/override = FALSE)

	// Ambience goes down here -- make sure to list each area separately for ease of adding things in later, thanks! Note: areas adjacent to each other should have the same sounds to prevent cutoff when possible.- LastyScratch
//	if (!(L && L.is_preference_enabled(/datum/client_preference/play_ambiance)))	return
	if (!L || !istype(L) || !L.loc)
		return

	var/client/CL = L.client

	if (!CL)
		var/datum/agent_character/discord/play = discord_play_session(L)
		play?.hear_area(src)
		return

	var/lastsound = CL.ambience_playing
	// A scoped map must clear an already playing loop on exit, even if
	// the new area would otherwise contribute its own ambient track.
	if (map?.ambience_area_types && !is_type_in_list(src, map.ambience_area_types))
		if (lastsound)
			stop_ambience(L)
		return

	var/sound = src.ambience && src.ambience.len ? pick(src.ambience) : (map && map.ambience.len) ? pick(map.ambience) : null // Checks for the ambience var of the area first, if it doesn't exist, it goes for the map's ambience variable, if it doesn't exist, it plays nothing
	var/override_volume = 0

	if (sound && (!CL.ambience_playing || override || sound != lastsound))
		CL.ambience_playing = sound

		var/ideal_x = round(world.maxx/2)
		var/ideal_y = round(world.maxy/2)
		var/area/L_area = get_area(L)

		// war volume will vary from 2% to 22%, depending on where you are (on a 150x150 map)
		// the max() check makes this code forestmap compatible too
		var/warvolume = 21

		warvolume -= ceil(abs(L.x - ideal_x)/15)
		warvolume -= ceil(abs(L.y - ideal_y)/15)

		if (L_area)
			if (L_area.location == AREA_INSIDE)
				warvolume -= 4
			if (L_area.is_void_area)
				warvolume -= 5

		warvolume = max(warvolume, 2)

		L << sound(null, channel = SOUND_CHANNEL_AMBIENCE)
		if (istext(sound))
			sound = civ13_sound_file(sound)
		var/sound/S = sound(sound, repeat = TRUE, wait = FALSE, volume = override_volume ? override_volume : warvolume, channel = SOUND_CHANNEL_AMBIENCE)
		S.environment = 22
		L << S

/// Stops the ambient sound for a mob or client.
/proc/stop_ambience(var/mob_or_client)
	var/client/C = isclient(mob_or_client) ? mob_or_client : mob_or_client:client
	if (C)
		C.ambience_playing = null
	mob_or_client << sound(null, channel = SOUND_CHANNEL_AMBIENCE)

/// Called when mob falls in an area without gravity. Stuns and hurts unprotected humans.
/area/proc/thunk(mob)
	if (istype(mob,/mob/living/human/))
		var/mob/living/human/H = mob
		if (istype(H.shoes, /obj/item/clothing/shoes/magboots) && (H.shoes.item_flags & NOSLIP))
			return

		if (H.m_intent == "run")
			H.AdjustStunned(2)
			H.AdjustWeakened(2)
		else
			H.AdjustStunned(1)
			H.AdjustWeakened(1)
		to_chat(mob, "<span class='notice'>The sudden appearance of gravity makes you fall to the floor!</span>")

/// Returns whether this area has gravity.
/area/proc/has_gravity()
	return has_gravity

/// Called when mob is in an area with no air. Stuns and burns humans without protective gear.
/area/proc/no_air(mob)
	if (istype(mob,/mob/living/human/))
		var/mob/living/human/H = mob

		if (istype(H.head, /obj/item/clothing/head/astronaut) && istype(H.wear_suit, /obj/item/clothing/suit/astronaut))
			return
		else
			H.AdjustStunned(10)
			H.AdjustWeakened(10)
			H.burn_skin(25)
			H.adjustBurnLoss(25)
			H.drop_item()
			H.adjustOxyLoss(80)
			H.adjustBodyTemp(-100)
			H.emote("gasp")
			H.emote("cry")
			H.emote("choke")
			to_chat(mob, "<span class='notice'>You gasp and shudder as the void boils you alive!!</span>")
			spawn(100)
				H.burn_skin(25)
				H.adjustBurnLoss(30)
				H.emote("gasp")
				H.emote("choke")
				H.adjustBodyTemp(-200)
				to_chat(mob, "<span class='notice'>You gasp and shudder as the void boils you alive!!</span>")
				spawn(100)
					H.burn_skin(25)
					H.adjustBurnLoss(20)
					H.emote("gasp")
					H.emote("choke")
					to_chat(mob, "<span class='notice'>You gasp and shudder as the void boils you alive!!</span>")

/// Applies artillery damage loss to this area's artillery integrity. Returns TRUE when it has run out.
/area/proc/arty_act(loss)
	if (prob(25))
		artillery_integrity -= loss * 1.33
	else if (prob(50))
		artillery_integrity -= loss
	else
		artillery_integrity -= loss * 0.75
	if (artillery_integrity > 0)
		return FALSE
	return TRUE

/// Returns whether atom AT on turf T has gravity. Defaults to TRUE when env_sim is disabled.
/proc/has_gravity(atom/AT, turf/T)
	var/turf/target = isturf(T) ? T : (istype(AT) ? get_turf(AT) : null)
	var/z_level = target ? target.z : 0
	if (core_hooks().env_sim_enabled(z_level))
		return env_gravity_at(AT, target) > ENV_GRAVITY_ZERO_THRESHOLD
	return TRUE

/turf/var/tmp/list/area_change_owner

/// Changes the area of T to A. Do not do this manually.
/// Area is expected to be a non-null instance.
/proc/ChangeArea(var/turf/T, var/area/A)
	if(!istype(A))
		CRASH("Area change attempt failed: invalid area supplied.")
	var/area/old_area = get_area(T)
	if(old_area == A)
		return
	// Notifications can yield or start a newer transition, including away/back.
	// Turf replacement resets this field instead of inheriting the old request.
	var/list/request = list()
	T.area_change_owner = request
	A.contents.Add(T)
	if(old_area)
		old_area.Exited(T, A)
		for(var/atom/movable/AM in T) // any storey: an area holds the whole tile
			old_area.Exited(AM, A)  // Note: this _will_ raise exited events.
	A.Entered(T, old_area)
	for(var/atom/movable/AM in T) // any storey: an area holds the whole tile
		A.Entered(AM, old_area) // Note: this will _not_ raise moved or entered events. If you change this, you must also change everything which uses them.
	if(!T || T.area_change_owner != request)
		return
	T.area_change_owner = null
	if(get_area(T) == A)
		T.change_area(old_area, A)
