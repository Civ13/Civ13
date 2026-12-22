// Carrying out the wounded: a raider who leaves while dragging someone
// unconscious takes them home too, with everything they carry.

/// Returns the unconscious raider H is dragging, if they can be taken out of the raid, or null.
/obj/map_metadata/extraction_survival/proc/wounded_with(mob/living/human/H)
	var/mob/living/human/wounded = H.pulling
	if (!istype(wounded) || wounded == H || wounded.stat != UNCONSCIOUS || !owned(wounded) || !H.Adjacent(wounded)) return null
	var/datum/extraction_session/S = wounded.extraction_session
	return S.profile["state"] == "raid" && !S.transitioning && S.house ? wounded : null

/// Returns TRUE when H carries a backpack, on them or inside something they carry.
/obj/map_metadata/extraction_survival/proc/carries_backpack(mob/living/human/H)
	var/list/pending = player_roots(H)
	var/position = 1
	while (position <= pending.len)
		if (position > EXTRACTION_EQUIPMENT_NODES) return TRUE
		var/obj/item/I = pending[position++]
		if (istype(I, /obj/item/weapon/storage/backpack)) return TRUE
		for (var/obj/item/child in I.contents) pending += child
	return FALSE

/// Takes wounded home through exit E, which H has just used. Returns FALSE when they have to stay behind.
/obj/map_metadata/extraction_survival/proc/carry_out(mob/living/human/H, mob/living/human/wounded, obj/effect/extraction_exit/E)
	if (!wounded || !owned(wounded) || wounded.stat != UNCONSCIOUS) return FALSE
	var/datum/extraction_session/S = wounded.extraction_session
	if (S.transitioning || S.profile["state"] != "raid") return FALSE
	if (E.forbid_backpack && carries_backpack(wounded))
		to_chat(H, "[wounded] couldn't be brought through with a backpack on.")
		return FALSE
	if (!E.available())
		to_chat(H, "There was no room left for [wounded].")
		return FALSE
	S.transitioning = TRUE
	var/list/carried = player_roots(wounded)
	var/list/loot = records(carried)
	if (!loot || !S.extract(S.profile["raid_sequence"], loot))
		S.transitioning = FALSE
		to_chat(H, "[wounded] couldn't be brought out: [refusal_reason()].")
		return FALSE
	for (var/obj/item/I in carried) raid_items -= I
	if (wounded.buckled) wounded.buckled.unbuckle_mob()
	wounded.forceMove(get_turf(S.house))
	wounded.status_flags |= GODMODE
	wounded.rejuvenate()
	S.transitioning = FALSE
	E.used_by(wounded)
	to_chat(wounded, "[H] carried you out of the raid. Your wounds have been treated, and you still have everything you carried.")
	to_chat(H, "You brought [wounded] out alive.")
	end_raid(S, TRUE, "[H] carried you out")
	credit_rescue(H.extraction_session)
	return TRUE

/// Credits session S with carrying a wounded raider out.
/obj/map_metadata/extraction_survival/proc/credit_rescue(datum/extraction_session/S)
	if (!S?.active()) return FALSE
	var/before = extraction_standing(S.profile, "fence")
	var/list/candidate = S.copy_profile()
	var/list/moved = extraction_tasks_advance(candidate, "rescue")
	if (S.profile["raid_faction"] == "Scav") extraction_change_standing(candidate, "fence", 2)
	candidate["xp"] = min(1000000, (candidate["xp"] || 0) + 100)
	if (!S.commit(candidate)) return FALSE
	to_chat(S.body, "100 XP for bringing them out.")
	for (var/line in moved) to_chat(S.body, "[line].")
	tell_standing(S.body, before)
	return TRUE
