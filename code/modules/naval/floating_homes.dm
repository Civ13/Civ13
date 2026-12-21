// ============================================================
// Floating homes: moorings, houseboats and platforms (docs/hull-ledger.md)
// ------------------------------------------------------------
// Life-at-sea phase 5.
//
// - Mooring tackle is laid on open deep water from a deck, a pier or the
//   shore, like a longline: a yellow buoy marks it, and it belongs to whoever
//   laid it. Only they can take it up again.
// - A boat or ship with her anchor called down within MOORING_REACH of a
//   mooring buoy is made fast to it, as to a mooring post (hull_anchors.dm):
//   it holds her whatever her size. Nothing is stored; it is worked out
//   when asked.
// - A houseboat: a bed aboard a built hull is a start bed (a new character
//   starts beside it) only while she lies at a mooring of the bed's owner.
//   Under way, at anchor elsewhere or at someone else's mooring, the next
//   character starts as if there were no bed. A sleeper's return to their own
//   bed is unchanged.
// - A floating platform: a boat or ship with no drives fitted at all (no
//   sail, oar or engine) lying at a mooring. Her tiller calls her one, and her
//   seams let nothing in: she is a home, not a vessel.
// - Power and data are left to the existing cable rules (subsea_cable.dm):
//   nothing here changes them.
// ============================================================

#define MOORING_LAY_TIME 50
#define MOORING_TAKE_UP_TIME 50
#define MOORING_SCAN 24
#define MOORING_REACH 2 // as for a mooring post (hull_anchors.dm)

// ---- The tackle ----

/obj/item/weapon/mooring
	name = "mooring tackle"
	desc = "A heavy stone sinker, a long rope and a yellow buoy. Use it on open deep water from a deck, a pier or the shore to lay a mooring of your own. A boat or ship lying against the buoy with her anchor down is moored there, and a bed aboard her is a home."
	icon = 'icons/mob/fish.dmi'
	icon_state = "buoy_y0"
	w_class = ITEM_SIZE_LARGE
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK

/obj/structure/buoy/mooring
	name = "mooring buoy"
	desc = "A yellow buoy over a sunken stone: a private mooring. Lie alongside it with your anchor down to moor."
	icon_state = "buoy_y0"
	base_icon_state = "buoy_y"
	var/owner_ckey = null
	var/owner_name = null
	// Persistent worlds (skill civ13-real-life-parity): its line is chained to
	// the sinker with a padlock. Whoever holds the key hauls it up; anyone else
	// has to cut the padlock with wirecutters first.
	var/mooring_key_code = 0
	var/mooring_key_given = FALSE
	var/tmp/taking_up = FALSE

/// Gives the mooring's layer its padlock key the first time, on a persistent world.
/obj/structure/buoy/mooring/proc/mooring_hand_key(mob/living/human/H)
	if (!real_life_parity_world() || mooring_key_given || !istype(H) || !H.client || !owner_ckey || H.client.owner_key() != owner_ckey)
		return
	if (!mooring_key_code)
		mooring_key_code = rand(100000, 999999)
	mooring_key_given = TRUE
	var/obj/item/weapon/key/warded/K = new(get_turf(H))
	K.code = mooring_key_code
	K.name = "[initial(K.name)] ([name])"
	H.put_in_hands(K)
	to_chat(H, SPAN_NOTICE("You keep the key to the padlock on \the [src]'s chain."))

/// Returns TRUE when H holds the key to the mooring's padlock, or it has none yet.
/obj/structure/buoy/mooring/proc/mooring_key_held(mob/living/human/H)
	if (!mooring_key_code)
		return TRUE
	var/datum/keyslot/K = new
	K.code = mooring_key_code
	return K.check_user(H)

/obj/structure/buoy/mooring/persistence_runtime_var(key)
	return key == "taking_up" || ..()

/obj/structure/buoy/mooring/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE(owner_name ? "It is [owner_name]'s mooring." : "Nobody claims it."))
	if (real_life_parity_world())
		if (mooring_key_code)
			to_chat(user, SPAN_NOTICE("Its chain is padlocked to the sinker: its key, or wirecutters, let it be hauled up."))
	else if (user && user.client && owner_ckey == user.client.owner_key())
		to_chat(user, SPAN_NOTICE("It is yours: click it from beside it to take it up."))

/obj/structure/buoy/mooring/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	mooring_take_up(src, H)

// Null when H may lay a mooring on T, otherwise why not.
/// Returns the reason H cannot lay a mooring at T, or null when it is allowed.
/proc/mooring_refusal(mob/living/human/H, turf/T)
	if (!istype(T, /turf/floor/beach/water/deep))
		return "a mooring needs open deep water"
	if (T.iscovered() || craft_at(T))
		return "that water is covered"
	if (storey_locate_at(/obj/structure/buoy, T, 0))
		return "a buoy is already there"
	if (!isturf(H.loc) || !within_reach(H, T))
		return "stand beside the water"
	var/turf/stand = H.loc
	if (istype(stand, /turf/floor/beach/water/deep) && !stand.iscovered())
		return "you need a deck, a pier or the shore under you"
	if (H.incapacitated())
		return "you are in no state to lay it"
	if (!H.client || IsGuestKey(H.client.key))
		return "you cannot own a mooring"
	return null

/// Has H lay mooring W at T over time. Returns TRUE when the buoy is laid.
/proc/mooring_lay(obj/item/weapon/mooring/W, mob/living/human/H, turf/T)
	var/why = mooring_refusal(H, T)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot lay the mooring: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] heaves a sinker over the side and pays out its line."), SPAN_NOTICE("You start laying the mooring."))
	if (!hull_wait(H, MOORING_LAY_TIME, T) || QDELETED(W) || W.loc != H || mooring_refusal(H, T))
		return FALSE
	var/obj/structure/buoy/mooring/B = new(T)
	B.owner_ckey = H.client.owner_key()
	B.owner_name = H.real_name
	B.update_icon()
	H.drop_from_inventory(W)
	qdel(W)
	to_chat(H, SPAN_NOTICE("Your mooring is laid. Bring a boat or ship alongside the buoy and drop her anchor to moor her."))
	B.mooring_hand_key(H)
	return B

/// Has H haul up mooring B, which only its owner may do. Returns TRUE when it was taken up.
/proc/mooring_take_up(obj/structure/buoy/mooring/B, mob/living/human/H)
	if (B.taking_up || !isturf(H.loc) || !within_reach(H, B) || H.incapacitated())
		return FALSE
	var/time = MOORING_TAKE_UP_TIME
	if (real_life_parity_world())
		B.mooring_hand_key(H)
		if (!B.mooring_key_held(H))
			if (!is_tool(H.get_active_hand(), TOOL_WIRECUTTER))
				to_chat(H, SPAN_WARNING("Its chain is padlocked to the sinker. You need its key, or wirecutters to cut the padlock."))
				return FALSE
			H.visible_message(SPAN_WARNING("[H] starts cutting the padlock off \the [B]'s chain."), SPAN_NOTICE("You start cutting the padlock..."))
			time += 80 // as long as cutting a padlock off a door (fitted_locks.dm)
	else if (B.owner_ckey && (!H.client || H.client.owner_key() != B.owner_ckey))
		to_chat(H, SPAN_WARNING("This mooring is [B.owner_name ? "[B.owner_name]'s" : "someone else's"]."))
		return FALSE
	B.taking_up = TRUE
	H.visible_message(SPAN_NOTICE("[H] starts hauling up \the [B]."), SPAN_NOTICE("You start hauling up the mooring..."))
	if (!hull_wait(H, time, B) || QDELETED(B) || !within_reach(H, B))
		if (!QDELETED(B))
			B.taking_up = FALSE
		return FALSE
	new /obj/item/weapon/mooring(get_turf(H))
	qdel(B)
	to_chat(H, SPAN_NOTICE("You haul up the sinker and coil the line."))
	return TRUE

// ---- Moored hulls ----

// The mooring buoy she lies to with her anchor down, or null: one within
// MOORING_REACH of her hull.
/// Returns the mooring buoy this anchored hull lies at, or null.
/datum/hull_ledger/proc/mooring_buoy()
	if (!craft || !craft.body || !craft.anchored || !craft.body.placed())
		return null
	var/turf/at = craft.body.origin()
	if (!at)
		return null
	for (var/obj/structure/buoy/mooring/B in range(MOORING_SCAN, at))
		if (QDELETED(B) || !isturf(B.loc))
			continue
		for (var/turf/T in orange(MOORING_REACH, B))
			if (craft.body.contains(T))
				return B
	return null

// TRUE when she has no drives of any kind fitted.
/// Returns TRUE when the hull has no fitted drives.
/datum/hull_ledger/proc/driveless()
	if (!craft)
		return FALSE
	for (var/datum/craft_drive/fitted/D in craft.drives)
		return FALSE
	return TRUE

// A boat or ship with no drives lying at a mooring: a floating platform.
/// Returns the mooring buoy when the hull is a moored, driveless, non-small platform, otherwise null or FALSE.
/datum/hull_ledger/proc/platform()
	return hull_class() != HULL_CLASS_SMALL && driveless() && mooring_buoy()

/// Returns text describing the mooring the hull lies at, or an empty string.
/datum/hull_ledger/proc/mooring_text()
	var/obj/structure/buoy/mooring/B = mooring_buoy()
	if (!B)
		return ""
	return " She is moored at [B.owner_name ? "[B.owner_name]'s" : "a"] mooring[platform() ? ": a floating platform, her seams let nothing in" : ""]."

// ---- Houseboats: start beds aboard ----

// TRUE when this bed may be where a new character starts: always ashore;
// aboard a built hull only while she lies at a mooring of the bed's owner.
/// Returns TRUE when a bed aboard a craft may be used as a start bed by its owner.
/obj/structure/bed/proc/afloat_start_ok()
	var/datum/craft/C = craft_at(loc)
	if (!C || !C.ledger)
		return TRUE
	var/obj/structure/buoy/mooring/B = C.ledger.mooring_buoy()
	return B && B.owner_ckey && B.owner_ckey == persistence_bed_owner_ckey

/// Returns TRUE when H may use this bed as a start bed, including the afloat check.
/obj/structure/bed/proc/valid_start_bed(mob/living/human/H)
	return valid_character_bed(H) && afloat_start_ok()

#undef MOORING_LAY_TIME
#undef MOORING_TAKE_UP_TIME
#undef MOORING_SCAN
#undef MOORING_REACH
