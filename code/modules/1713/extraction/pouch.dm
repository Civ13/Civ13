// Secure pouch: a few small items kept in the account itself, so a death, a lost
// connection or a server crash in a raid never takes them. Each item is stored as
// its saved record under "pouch" in the profile and is only built when taken out.

#define EXTRACTION_POUCH_MOST 12

/// Returns how many items the pouch of profile P holds: two, and two more per level of its upgrade.
/proc/extraction_pouch_size(list/P)
	return 2 + 2 * extraction_room_level(P, "pouch")

/// Returns TRUE when profile P has no pouch contents or a well formed list of them.
/proc/extraction_pouch_valid(list/P)
	var/list/pouch = P["pouch"]
	if (isnull(pouch)) return TRUE
	if (!islist(pouch) || pouch.len > EXTRACTION_POUCH_MOST) return FALSE
	for (var/index in 1 to pouch.len)
		var/list/entry = pouch[index]
		if (!islist(entry) || !istext(entry["id"]) || !islist(entry["equipment"]) || entry["secure"]) return FALSE
	return TRUE

/// Clears the found in raid mark from everything in the pouch of profile P.
/proc/extraction_pouch_unmark(list/P)
	for (var/list/entry in P["pouch"])
		for (var/list/node in entry["equipment"]["nodes"]) node["found_in_raid"] = FALSE

/// Returns why item I can't go in a pouch, or null when it can.
/proc/extraction_pouch_refusal(obj/item/I)
	if (I.extraction_insurance_token) return "Insured items can't go in the pouch"
	if (istype(I, /obj/item/weapon/gun)) return "Guns don't fit in the pouch"
	if (istype(I, /obj/item/weapon/storage)) return "Bags and cases don't fit in the pouch"
	if (I.w_class > ITEM_SIZE_SMALL) return "[I] is too big for the pouch"
	return null

/// Moves entry into the pouch and saves. stash replaces the home stash when at home. Returns FALSE on failure.
/datum/extraction_session/proc/pouch_put(list/entry, list/stash)
	if (!active() || !valid_entries(list(entry), 1)) return FALSE
	var/list/candidate = copy_profile()
	if (candidate["state"] == "home")
		if (!valid_entries(stash, capacity())) return FALSE
		candidate["stash"] = stash
	var/list/pouch = islist(candidate["pouch"]) ? candidate["pouch"] : list()
	pouch += list(json_decode(json_encode(entry)))
	if (pouch.len > extraction_effective_pouch_slots(candidate) || !valid_entries(candidate["stash"] + pouch, 64 + EXTRACTION_POUCH_MOST)) return FALSE
	candidate["pouch"] = pouch
	return commit(candidate)

/// Takes the pouch item called id out of the account and saves. At home it goes into the stash. Returns its record, or null on failure.
/datum/extraction_session/proc/pouch_take(id, list/stash)
	if (!active()) return null
	var/list/candidate = copy_profile()
	var/list/taken
	var/list/kept = list()
	for (var/list/entry in candidate["pouch"])
		if (entry["id"] == id) taken = entry
		else kept += list(entry)
	if (!taken) return null
	candidate["pouch"] = kept
	if (candidate["state"] == "home")
		if (!islist(stash)) return null
		stash += list(taken)
		if (!valid_entries(stash, capacity())) return null
		candidate["stash"] = stash
	return commit(candidate) ? taken : null

/// Returns TRUE when H can reach into their pouch: in their own house, or on their feet in a raid.
/obj/map_metadata/extraction_survival/proc/pouch_access(mob/living/human/H)
	if (!owned(H) || H.stat != CONSCIOUS || H.restrained() || H.extraction_session.profile["scav_run"]) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (S.transitioning || !S.house) return FALSE
	return S.profile["state"] == "raid" ? extraction_mission_z(H.z) : (H.z == S.house.z && get_dist(H, S.house) <= 4)

/// Puts item I from H's hands into their pouch. Returns FALSE when it can't go in.
/obj/map_metadata/extraction_survival/proc/pouch_store(mob/living/human/H, obj/item/I)
	if (!pouch_access(H) || !I || !H.item_is_in_hands(I) || !H.canUnEquip(I)) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	if (length(S.profile["pouch"]) >= extraction_effective_pouch_slots(S.profile))
		to_chat(H, "Your secure pouch is full.")
		return FALSE
	var/refusal = extraction_pouch_refusal(I)
	if (refusal)
		to_chat(H, "[refusal].")
		return FALSE
	S.transitioning = TRUE
	codec.refusal = null
	var/list/entry = record_item(I)
	var/list/stash
	if (S.profile["state"] == "home")
		stash = records(home_roots(S) - I)
	if (!entry || !S.pouch_put(entry, stash))
		S.transitioning = FALSE
		to_chat(H, "[I] won't go in the pouch: [refusal_reason()].")
		return FALSE
	// The account holds the item now; retire the one in hand.
	H.unEquip(I, TRUE)
	raid_items -= I
	qdel(I)
	S.transitioning = FALSE
	to_chat(H, "Put away in your secure pouch.")
	return TRUE

/// Takes the pouch item called id into H's hands, or onto the floor when they are full. Returns the item, or null on failure.
/obj/map_metadata/extraction_survival/proc/pouch_retrieve(mob/living/human/H, id)
	if (!pouch_access(H)) return null
	var/datum/extraction_session/S = H.extraction_session
	var/obj/item/I
	for (var/list/entry in S.profile["pouch"])
		if (entry["id"] == id && codec.validate(entry["equipment"])) I = codec.decode(entry["equipment"], null)
	if (!I) return null
	I.extraction_item_id = id
	var/raid = S.profile["state"] == "raid"
	S.transitioning = TRUE
	var/list/stash = raid ? null : records(home_roots(S))
	if ((raid && !track_loot(I)) || !S.pouch_take(id, stash))
		S.transitioning = FALSE
		raid_items -= I
		qdel(I)
		to_chat(H, raid ? "You can't take that out right now." : "Make space in your stash first.")
		return null
	S.transitioning = FALSE
	I.forceMove(get_turf(H))
	H.put_in_hands(I)
	return I

/// Opens the pouch menu for H.
/obj/map_metadata/extraction_survival/proc/manage_pouch(mob/living/human/H)
	if (!pouch_access(H))
		to_chat(H, H.extraction_session?.profile["scav_run"] ? "Your secure pouch stays at home on a Scav run." : "You can't reach your secure pouch right now.")
		return
	var/datum/extraction_session/S = H.extraction_session
	var/list/options = list()
	var/obj/item/held = H.get_active_hand()
	if (held) options["Put away [held]"] = held
	var/number = 0
	for (var/list/entry in S.profile["pouch"])
		var/list/scalars = entry["equipment"]["nodes"][1]["scalars"]
		var/count = scalars["amount"] > 1 ? "[scalars["amount"]] x " : ""
		number++
		options["Take out [number]: [count][scalars["name"]]"] = entry["id"]
	var/choice = options[WWinput(H, "[number] of [extraction_effective_pouch_slots(S.profile)] spaces used. If you die in a raid, you keep what is in here. It holds small items only.", "Secure pouch", "Cancel", options + list("Cancel"))]
	if (!choice || !pouch_access(H)) return
	if (choice == held)
		// Leave a moment in which a fight can interrupt it.
		if (do_after(H, 1 SECOND, H, FALSE, can_move = TRUE)) pouch_store(H, held)
	else pouch_retrieve(H, choice)

/mob/living/human/proc/extraction_secure_pouch()
	set name = "Secure Pouch"
	set category = "IC"
	set desc = "Put a small item away where a death can't take it, or take one out."
	var/obj/map_metadata/extraction_survival/M = map
	if (istype(M)) M.manage_pouch(src)

#undef EXTRACTION_POUCH_MOST
