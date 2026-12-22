// Ambient presets (docs/ambient-presets.md): small sounds made by real things
// in a building, so a place feels kept even when nobody is at the counter.
// - Door chime: a door fitting (door_features.dm) that jingles when the door opens.
// - Service bell: a desk bell set on a counter. Anyone rings it with an empty
//   hand; whoever keeps the place hears it from the back room. The line names
//   the described room it stands in (room_descriptions.dm), if any.
// Both lines go to the Flavor chat tab with the other ambient text; the sounds
// themselves carry through walls as ordinary sounds do.

#define SERVICE_BELL_COOLDOWN 20 // ds between rings
#define SERVICE_BELL_RANGE 12 // tiles its ring carries

/// Returns TRUE when M cannot hear an ambient sound: deaf, or deafened for now.
/proc/ambient_cannot_hear(mob/M)
	return !istype(M) || (M.sdisabilities & DEAF) || M.ear_deaf || M.find_trait("Deaf")

/// Returns the name of the described room turf T is in, or null.
/proc/ambient_room_name(turf/T)
	var/list/markers = room_description_index ? room_description_index[T] : null
	for (var/obj/structure/room_description/D in markers)
		if (length(D.room_name))
			return D.room_name
	return null

/obj/item/weapon/service_bell
	name = "service bell"
	desc = "A domed brass desk bell with a plunger on top. Set it on a counter: anyone can ring it with an empty hand, and it carries to the back room. Pick it up on grab intent."
	icon = 'icons/obj/service_bell.dmi'
	icon_state = "service_bell"
	item_state = "handbell"
	flags = CONDUCT
	force = WEAPON_FORCE_HARMLESS
	throwforce = WEAPON_FORCE_HARMLESS
	w_class = ITEM_SIZE_SMALL
	attack_verb = list("bonked")
	var/tmp/next_ring = 0

// Set down, an empty hand rings it; grab intent picks it up as usual.
/obj/item/weapon/service_bell/attack_hand(mob/living/user)
	if (isturf(loc) && istype(user) && user.a_intent != I_GRAB && !user.get_active_hand())
		ring(user)
		return
	return ..()

/obj/item/weapon/service_bell/attack_self(mob/user)
	ring(user)

/// user rings the bell: a ding everyone near hears, and a Flavor line for those out of sight. Returns TRUE when it rang.
/obj/item/weapon/service_bell/proc/ring(mob/living/user)
	var/turf/T = get_turf(src)
	if (!T || !istype(user) || user.stat != CONSCIOUS || user.incapacitated() || !within_reach(user, T) || world.time < next_ring)
		return FALSE
	next_ring = world.time + SERVICE_BELL_COOLDOWN
	flick("service_bell_ring", src)
	playsound(T, 'sound/effects/deskbell.ogg', 60, TRUE, SERVICE_BELL_RANGE - world.view)
	user.visible_message(SPAN_NOTICE("[user] rings \the [src]."), SPAN_NOTICE("You ring \the [src]."))
	if (ishuman(user))
		var/mob/living/human/H = user
		H.limb_music_strike("tap")
	// Those who saw it already have the line above; the rest only hear it.
	var/list/saw = viewers(world.view, T)
	var/room = ambient_room_name(T)
	var/line = CHAT_TYPED(CHAT_FLAVOR, SPAN_NOTICE(room ? "A service bell rings in [html_encode(room)]." : "A service bell rings nearby."))
	for (var/mob/living/M in range(SERVICE_BELL_RANGE, T))
		if (M == user || (M in saw) || !M.client || M.stat != CONSCIOUS || ambient_cannot_hear(M))
			continue
		to_chat(M, line)
	return TRUE

#undef SERVICE_BELL_COOLDOWN
#undef SERVICE_BELL_RANGE
