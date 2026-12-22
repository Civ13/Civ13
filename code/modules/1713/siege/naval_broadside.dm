// ============================================================
// Broadsides
// ------------------------------------------------------------
// A ship's captain blows the boatswain's call and every loaded black-powder
// gun on one side of the ship fires in a ripple, each where its crew aimed
// it. The guns are the ordinary cannons; this only adds the order. Crews
// standing at their guns then reload them (naval_gun_drill.dm).
// ============================================================

#define BROADSIDE_RANGE 20        // Guns this far from the captain can answer the call.
#define BROADSIDE_RIPPLE 3        // Ticks between one gun and the next.
#define BROADSIDE_COOLDOWN 100    // Ticks before the call can be blown again.

// The ship a turf belongs to: the sailing craft on it (code/modules/craft/),
// else the area path up to ".../ship", or null.
/// Returns the ship craft located at turf T, or null if there is none.
/proc/broadside_ship_of(turf/T)
	if (!istype(T))
		return null
	var/datum/craft/S = craft_at(T)
	if (S)
		return S
	var/area/A = get_area(T)
	if (!A)
		return null
	var/path = "[A.type]"
	var/at = findtext(path, "/ship")
	if (!at)
		return null
	return copytext(path, 1, at + 5)

// The ship a gun stands on. Guns set into the hull stand in the hull's area,
// so the deck behind the gun decides.
/// Returns the ship that cannon C belongs to, checking its turf and the turf behind it.
/proc/broadside_gun_ship(obj/structure/cannon/C)
	. = broadside_ship_of(get_turf(C))
	if (!.)
		. = broadside_ship_of(get_step(C, turn(C.dir, 180)))

// Black-powder guns and the turrets of a player-built ship
// (naval/ship_turret.dm): not tanks, rockets or the fixed naval guns.
/// Returns TRUE when cannon C is intact and loaded and can join a broadside.
/proc/broadside_gun_ok(obj/structure/cannon/C)
	if (!istype(C) || C.broken || !C.loaded.len)
		return FALSE
	if (istype(C, /obj/structure/cannon/modern/ship_turret))
		return TRUE
	return !istype(C, /obj/structure/cannon/modern) && !istype(C, /obj/structure/cannon/rocket)

// Loaded guns on the ship that holds turf T, grouped by the way they face:
// list("[dir]" = list(guns)).
/// Returns the list of guns on the ship at turf T that are ready to fire.
/proc/broadside_guns(turf/T)
	. = list()
	var/ship = broadside_ship_of(T)
	if (!ship)
		return
	for (var/obj/structure/cannon/C in range(BROADSIDE_RANGE, T))
		if (C.z != T.z || !broadside_gun_ok(C) || broadside_gun_ship(C) != ship)
			continue
		var/key = "[C.dir]"
		if (!.[key])
			.[key] = list()
		.[key] += C

// Fires the guns in order, one every BROADSIDE_RIPPLE ticks. Returns how many.
/// Fires every gun in the list guns in a staggered ripple.
/proc/broadside_fire(list/guns)
	var/n = 0
	for (var/obj/structure/cannon/C in guns)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(broadside_fire_gun), C), 1 + n * BROADSIDE_RIPPLE)
		n++
	return n

/// Fires one broadside gun C if it is still valid. Returns FALSE if it could not fire.
/proc/broadside_fire_gun(obj/structure/cannon/C)
	if (QDELETED(C) || !broadside_gun_ok(C))
		return FALSE
	// Guns never aimed still point the way the map set them.
	var/facing = dir2angle(C.dir)
	if (abs(C.azimuth - facing) > 45 && abs(C.azimuth - facing) < 315)
		C.azimuth = facing
	broadside_lay_gun(C)
	C.max_distance = C.maxrange
	C.get_target_coords()
	C.discharge(null)
	// The crew at the gun reload it (naval_gun_drill.dm).
	gun_drill_after_fire(C)
	return TRUE

// On a sailing ship the gun captains lay their guns on the enemy hull: a gun
// that points square along its facing and has another ship in its line
// within range is set to the range of her deck. Otherwise its own aim stands.
/// Lays cannon C square to its ship's side if it is facing a cardinal direction. Returns TRUE when it was adjusted.
/proc/broadside_lay_gun(obj/structure/cannon/C)
	var/datum/craft/own = craft_at(get_turf(C))
	if (!own || !(C.dir in cardinal) || C.azimuth != dir2angle(C.dir))
		return FALSE
	var/sx = (C.dir == EAST) - (C.dir == WEST)
	var/sy = (C.dir == NORTH) - (C.dir == SOUTH)
	for (var/d = max(C.minrange, 1), d <= C.maxrange, d++)
		var/turf/T = locate(C.x + sx * d, C.y + sy * d, C.z)
		if (!T)
			return FALSE
		var/datum/craft/other = craft_at(T)
		if (other && other != own)
			// Two tiles in from her rail, onto her deck.
			C.distance = min(d + 2, C.maxrange)
			return TRUE
	return FALSE

/obj/item/weapon/whistle/broadside
	name = "boatswain's call"
	desc = "A captain's whistle. Blow it on deck and every loaded gun on one side of the ship fires."
	var/tmp/next_call = 0

/obj/item/weapon/whistle/broadside/attack_self(mob/user as mob)
	if (world.time < next_call)
		to_chat(user, SPAN_WARNING("The crews are still sponging out. Wait a moment."))
		return
	if (map && !map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
		to_chat(user, SPAN_WARNING("You can't fire yet."))
		return
	var/turf/T = get_turf(user)
	if (!broadside_ship_of(T))
		to_chat(user, SPAN_WARNING("You need to be aboard your ship to order a broadside."))
		return
	var/list/sides = broadside_guns(T)
	if (!sides.len)
		to_chat(user, SPAN_WARNING("No gun on this ship is loaded."))
		return
	var/key = sides[1]
	if (sides.len > 1)
		var/list/choices = list()
		for (var/k in sides)
			choices["[dir2text(text2num(k))] side ([length(sides[k])] guns)"] = k
		var/picked = player_input(user, "Which side fires?", "Broadside", null, "list", choices, TRUE)
		if (!picked || !choices[picked] || QDELETED(src) || loc != user)
			return
		key = choices[picked]
		sides = broadside_guns(get_turf(user))
		if (!sides[key])
			return
	next_call = world.time + BROADSIDE_COOLDOWN
	playsound(get_turf(user), whistle_sound, 100, FALSE, 5)
	limb_music_tune(src, user, 12, 4)
	user.visible_message(SPAN_DANGER("[user] blows the boatswain's call: \"Fire!\""))
	broadside_fire(sides[key])

#undef BROADSIDE_RANGE
#undef BROADSIDE_RIPPLE
#undef BROADSIDE_COOLDOWN

// Ship captains on the Naval Battle and Broadside maps get the call.
/// Gives human H a broadside whistle on the naval maps. Returns FALSE on other maps.
/proc/broadside_give_call(mob/living/human/H)
	if (!istype(H) || !map || (map.ID != MAP_NAVAL && map.ID != MAP_BROADSIDE))
		return FALSE
	var/obj/item/weapon/whistle/broadside/B = new(H)
	if (!H.equip_to_slot_if_possible(B, slot_r_store, disable_warning = TRUE) && !H.put_in_hands(B))
		B.forceMove(get_turf(H))
	H.add_note("Broadside", "Use your <b>boatswain's call</b> on deck: every loaded gun on the side you pick fires, each where its crew aimed it.")
	return TRUE
