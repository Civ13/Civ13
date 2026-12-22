// ============================================================
// The arming key (Station Crew)
// ------------------------------------------------------------
// The key that arms and disarms a scuttling charge (scuttling_charge.dm).
// The Captain has one from the moment they join, and a spare lies in the safe
// in the Captain's Office from the start of the shift, so there is always one
// to take: with no Captain aboard, or after a Captain left with theirs, it is
// the one in the safe. The Captain is told the combination; anyone else needs
// to be told it, or 45 seconds at the safe with a stethoscope, and no blast
// opens it. Raiders who find neither can still wire round the charge's lock.
//
// A map hands them out when /obj/map_metadata/proc/arming_keys() says so.
// ============================================================

#define ARMING_KEY_OFFICE "Captain's Office"
#define ARMING_KEY_SAFE_LISTEN 450 // the crew's safe is no bank vault: quicker than any other to listen open

/// TRUE when this map's Captain holds an arming key.
/obj/map_metadata/proc/arming_keys()
	return FALSE

/obj/item/arming_key
	name = "arming key"
	desc = "A heavy red-handled key kept by the Captain. It arms and disarms scuttling charges, so raiders and traitors want it. Keep it on you or locked in a safe, and tell security at once if it is missing."
	icon = 'icons/obj/structures/scuttling_charge.dmi'
	icon_state = "arming_key"
	item_state = "key"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_POCKET
	dropsound = 'sound/effects/drop_knife.ogg'

/obj/item/arming_key/New()
	..()
	var/list/all = world_arming_keys()
	all |= src

/obj/item/arming_key/Destroy()
	var/list/all = world_arming_keys()
	all -= src
	return ..()

/// Every arming key in the world.
/proc/world_arming_keys()
	var/static/list/keys = null
	if (!keys)
		keys = list()
	return keys

/// Gives a joining Captain their arming key. Returns it, or null on a map without them.
/proc/arming_key_for_captain(mob/living/human/H)
	if (!istype(H) || !istype(map) || !map.arming_keys())
		return null
	var/obj/item/arming_key/K = new(get_turf(H))
	if (!H.equip_to_slot_if_possible(K, slot_l_store, FALSE, TRUE) && !H.equip_to_slot_if_possible(K, slot_r_store, FALSE, TRUE))
		H.put_in_hands(K)
	var/obj/structure/safe/S = arming_key_safe()
	var/spare = S ? " The spare is in the safe in your office: its combination is [S.combination()]." : ""
	to_chat(H, SPAN_NOTICE("You hold the station's arming key. Whoever has it can arm a scuttling charge, so keep it on you or locked up.[spare]"))
	H.add_note("Arming key", "You hold the station's arming key.[spare]")
	return K

/// Returns the safe in the Captain's Office, or null.
/proc/arming_key_safe()
	for (var/obj/structure/room_description/D in room_description_markers)
		if (!findtext(D.room_name, ARMING_KEY_OFFICE) || !isturf(D.loc)) // the map puts the deck before the name
			continue
		var/datum/compartment/office = compartment_at(D.loc, D.room_storey)
		for (var/obj/structure/safe/S in range(10, D))
			if (storey_of(S) == D.room_storey && compartment_at(get_turf(S), D.room_storey) == office)
				return S
	return null

/// Puts the spare arming key in the Captain's safe. Returns it, or null when the map has no such safe or keys.
/proc/arming_key_stow_spare()
	if (!istype(map) || !map.arming_keys())
		return null
	var/obj/structure/safe/S = arming_key_safe()
	if (!S)
		log_game("Station Crew: no safe in the [ARMING_KEY_OFFICE] for the spare arming key.")
		return null
	S.listen_time = ARMING_KEY_SAFE_LISTEN
	var/obj/item/arming_key/K = new(S)
	S.space += K.w_class
	S.spin_dial()
	return K

/// Returns in plain words where an arming key can be found, for raiders.
/proc/arming_key_whereabouts()
	var/datum/crew_roster/R = crew_roster()
	var/captain = null
	for (var/datum/crew_member/M in R?.members)
		if (M.head && M.department?.id == "command" && objective_mind_alive(M.mind))
			captain = M.mind.name
	var/list/places = list()
	if (captain)
		places += "Captain [captain] was given one"
	if (arming_key_safe())
		places += "[captain ? "a" : "the"] spare is in the safe in the [ARMING_KEY_OFFICE] on Deck 3"
	return places.len ? "[jointext(places, ", and ")].[arming_key_safe() ? " Listen at the safe with the stethoscope from the tool crate to open it." : ""]" : "Nobody aboard is known to have one."

#undef ARMING_KEY_OFFICE
#undef ARMING_KEY_SAFE_LISTEN
