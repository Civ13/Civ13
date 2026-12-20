// Faction doors on persistent worlds (Val 2026-12-20; skill
// civ13-real-life-parity). On a round map a faction door still opens for its
// side. On a persistent world nothing tells a door who belongs to a faction:
// a faction door there is an ordinary iron door with a warded lock, opened by
// its key, worked from inside by its thumb-turn, and picked, forced or taken
// off like any other fitted lock. A new one comes with two keys for whoever
// built it. A door built before this change gets its lock fitted, locked, the
// first time it loads; anyone who was already a member of its faction then
// finds their own key to it the first time they try it from outside.

/// Returns TRUE on worlds where gameplay keeps to real life: no list of names,
/// factions or accounts stands in for a lock, a key or what a character knows.
/proc/real_life_parity_world()
	return map && map.persistence

/obj/structure/simple_door/key_door/faction_door
	// When its lock went in on a persistent world (world.realtime); -1 when it
	// was built with the lock and its keys, 0 before.
	var/parity_lock_fitted_at = 0
	// Real names of the members already handed their old key to it.
	var/list/parity_keyed = null

/// Returns TRUE when this door opens by faction membership rather than by a lock.
/obj/structure/simple_door/proc/membership_door()
	return FALSE

/obj/structure/simple_door/key_door/faction_door/membership_door()
	return !real_life_parity_world()

/obj/structure/simple_door/key_door/faction_door/New(_loc, _material = null)
	..()
	// A second on, the map is set and any saved lock has been restored.
	addtimer(CALLBACK(src, PROC_REF(parity_fit_lock), null, TRUE), 10)

/obj/structure/simple_door/key_door/faction_door/after_load()
	..()
	parity_fit_lock(null, TRUE)

// Fits the door's warded lock on a persistent world. With a builder it is
// keyed on their side and left open; an older door is keyed from outside (both
// sides when the inside can't be told) and locked, as it was before.
/// Fits a warded lock to the faction door on a persistent world and returns it, or null.
/obj/structure/simple_door/key_door/faction_door/proc/parity_fit_lock(mob/builder, lock_it)
	if (!real_life_parity_world() || QDELETED(src))
		return null
	locked = FALSE
	if (keyslot)
		keyslot.locked = FALSE
	if (door_lock || (parity_lock_fitted_at && !builder))
		return door_lock
	var/obj/item/fitted_lock/warded/F = new
	var/datum/lock/L = F.make_lock(builder)
	qdel(F)
	if (builder)
		L.side = door_side_of(builder)
		if (!L.side)
			L.side = door_passage_axis()
	else
		var/inner = door_inner_side()
		L.side = inner ? door_opposite_side(inner) : 0
	L.locked = lock_it ? TRUE : FALSE
	host_set_lock(src, L)
	parity_lock_fitted_at = builder ? -1 : world.realtime
	return L

/// Puts a new key cut to this door's lock into H's hands and returns it.
/obj/structure/simple_door/key_door/faction_door/proc/parity_hand_key(mob/living/human/H)
	if (!istype(H) || !door_lock || !door_lock.keyed())
		return null
	var/obj/item/weapon/key/warded/K = new(get_turf(H))
	K.code = door_lock.code
	K.name = "[initial(K.name)] ([name])"
	H.put_in_hands(K)
	return K

// A member from before the lock went in already has its key: they find it the
// first time they try the locked door from outside. Membership is read from
// the faction's roster as it stood then, so nobody who joins later gets one.
/// Hands H their old key when they were a member of the door's faction before its lock went in. Returns TRUE when it did.
/obj/structure/simple_door/key_door/faction_door/proc/parity_old_member_key(mob/living/human/H)
	if (!istype(H) || !H.real_name || parity_lock_fitted_at <= 0 || !faction || H.civilization != faction)
		return FALSE
	if (!door_lock || !door_lock.locked || !door_lock.keyed() || host_lock_side(src, door_lock, H) != "key")
		return FALSE
	if (islist(parity_keyed) && (H.real_name in parity_keyed))
		return FALSE
	var/list/roster = map.faction_roster(faction)
	var/list/row = roster[faction_house_key(H)]
	if (!islist(row) || row.len < 1 || !isnum(row[1]) || row[1] > parity_lock_fitted_at)
		return FALSE
	if (!islist(parity_keyed))
		parity_keyed = list()
	parity_keyed += H.real_name
	if (parity_hand_key(H))
		to_chat(H, SPAN_NOTICE("You still have your key to \the [src]."))
	return TRUE
