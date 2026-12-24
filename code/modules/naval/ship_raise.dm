// ============================================================
// Raise Ship to Surface (Admin tab)
// ------------------------------------------------------------
// A ship that came in on the wrong level (before #8696 Gaia put ships sailing
// in from the Atlantic in the sea layer under its surface) cannot sail up by
// herself. An admin picks her and she is moved, whole, to open water on the
// surface level as near as possible to the same place: she is packed as for
// a crossing (ship_crossing.dm), built again from that record on the surface,
// her crew are put on her new deck where they stood on the old one, and the
// old hull is stripped. Nothing leaves this world.
// ============================================================

// How far from the place straight above her she may be put, in tiles.
#define SHIP_RAISE_SEARCH 80

/// Admin verb that moves a ship lying below the surface level up to open water on the surface.
/datum/admins/proc/raise_ship_to_surface()
	set category = "Admin"
	set name = "Raise Ship to Surface"
	set desc = "Move a ship that lies below the surface (on a lower level) up to open water on the surface, with her crew and cargo."
	if(!check_rights(R_ADMIN)) return
	var/mob/requester = usr
	if(!requester || !requester.client) return
	var/surface = ship_raise_surface_z()
	var/list/choices = list()
	for (var/datum/craft/C in crafts)
		var/datum/craft_body/built/B = C.body
		if (!istype(B) || !B.placed() || B.z == surface)
			continue
		// Her pivot is the tile her tiller stands on.
		var/obj/structure/hull_tiller/T = locate(/obj/structure/hull_tiller) in locate(B.px, B.py, B.z) // any storey: the helm is found by its craft
		if (!T || QDELETED(T) || T.craft != C)
			continue
		choices["[C.name] at [T.x],[T.y],[T.z]"] = T
	if (!choices.len)
		to_chat(requester, SPAN_NOTICE("No commissioned ship lies off the surface level ([surface])."))
		return
	var/pick = WWinput(requester, "Which ship goes up to the surface level ([surface])?", "Raise Ship to Surface", "Cancel", choices + "Cancel")
	if (!pick || pick == "Cancel")
		return
	var/obj/structure/hull_tiller/tiller = choices[pick]
	if (QDELETED(tiller))
		to_chat(requester, SPAN_WARNING("That ship is gone."))
		return
	var/result = tiller.raise_to_surface(surface)
	if (istext(result))
		to_chat(requester, SPAN_WARNING("[pick] stays: [result]"))
		return
	var/turf/P = result
	log_admin("[key_name(requester)] raised the ship [pick] to [P.x],[P.y],[P.z].")
	message_admins("[key_name_admin(requester)] raised the ship [html_encode(pick)] to [P.x],[P.y],[P.z].")

// The level ships belong on: where new characters start on a land with levels
// below its surface, else the level its map edges cross on.
/// Returns the surface level that ships should lie on.
/proc/ship_raise_surface_z()
	return region_admin_send_surface_z()

// Open water on level z for a hull with these offsets, as near (x, y) as can
// be found: a pivot turf, or null.
/// Returns the nearest surface pivot turf where the hull fits, or null.
/proc/ship_raise_anchorage(list/offsets, x, y, z, list/hold = null, list/upper = null)
	for (var/r = 0, r <= SHIP_RAISE_SEARCH, r++)
		for (var/dx = -r, dx <= r, dx++)
			for (var/dy = -r, dy <= r, dy++)
				if (max(abs(dx), abs(dy)) != r)
					continue
				var/turf/P = locate(x + dx, y + dy, z)
				if (P && sea_crossing_water(P) && sea_crossing_fits(offsets, P.x, P.y, z, hold, upper))
					return P
	return null

// Moves her to the surface. The pivot she now lies at, or why she cannot go.
/// Moves the ship to surface level z with her crew and cargo. Returns the new pivot turf or a refusal text.
/obj/structure/hull_tiller/proc/raise_to_surface(z)
	var/datum/craft_body/built/B = body()
	if (!istype(B) || !B.placed())
		return "she is not commissioned"
	if (!z || B.z == z)
		return "she is already on the surface level"
	if (voyage)
		return "she is on a voyage"
	if (crossing_hold_current())
		return "she is holding her course for a crossing"
	var/list/packed = sea_crossing_pack(src)
	if (istext(packed))
		return packed
	var/list/R = packed["record"]
	var/fault = sea_crossing_record_fault(R)
	if (fault)
		return "her record does not pass its own check: [fault]"
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/list/hold = sea_crossing_hold_offsets(R)
	var/list/upper = sea_crossing_upper_offsets(R)
	var/turf/P = null
	if (hold.len || upper.len)
		P = ship_raise_anchorage(offsets, B.px, B.py, z, hold, upper)
	if (!P)
		P = ship_raise_anchorage(offsets, B.px, B.py, z)
	if (!P)
		return "there is no open water for her within [SHIP_RAISE_SEARCH] tiles on level [z]"
	var/old_x = B.px
	var/old_y = B.py
	var/old_z = B.z
	var/obj/structure/hull_tiller/raised = sea_crossing_build(R, P)
	if (!raised)
		return "she could not be built again at [P.x],[P.y],[P.z]"
	// Her crew stand where they stood, on her new deck.
	for (var/mob/living/human/H in packed["crew"])
		if (QDELETED(H))
			continue
		if (H.buckled)
			H.buckled.unbuckle_mob()
		H.stop_pulling()
		var/turf/dest = locate(P.x + H.x - old_x, P.y + H.y - old_y, P.z)
		H.forceMove(dest || P)
	sea_crossing_strip(src, TRUE)
	log_game("Ship raise: the [R["name"]] moved from [old_x],[old_y],[old_z] to [P.x],[P.y],[P.z].")
	if (raised.craft)
		raised.craft.crew_message(SPAN_NOTICE("The [raised.craft.name] rises to the surface."))
	qdel(src)
	return P

#undef SHIP_RAISE_SEARCH
