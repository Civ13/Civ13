// ============================================================
// Seabed works on the water storeys (oceans 2b, slice 4a)
// ------------------------------------------------------------
// On lands with no sea layer the seabed is the bottom water storey of a
// tile (sea_seabed_storey, storey_sea_columns.dm). The lines that the sea
// layer keeps one level down lie there instead:
//
// - What lies in the water storeys under a ship stays where it is as she
//   sails over it: divers, the water itself, things on the bottom and cable
//   laid there. Only what stands on her own decks rides along.
// - Bare cable in the water shorts out, as it does on the sea layer's seabed.
//   A diver lays cable only on the bottom, not in open water. Cables on the
//   bottom of neighbouring tiles meet even where the bottom drops a storey
//   between them.
// - A subsea cable laid on the surface of deep water feeds the one on the
//   bottom of the same tile, the way the sea layer's riser does.
// - The cable drum pays out onto the bottom storey under her, and a dropped
//   anchor or a dragged trawl snags cable lying there.
// - A marker buoy's line runs down to the bottom of its own tile: a diver in
//   a sealed suit beside it climbs down to the bottom storey there, or, with
//   a base built there, into the water at the base's storey beside it.
// - Cargo washed overboard, and anything else that sinks in deep water,
//   comes to rest on the bottom storey of its tile instead of being lost.
//   What already lies down the storeys (cable on the bottom, a dropped tool)
//   stays there.
// ============================================================

/// Returns TRUE when M lies in the open water storeys of its tile (on the water, not on a deck), so a craft sailing over it leaves it where it is.
/proc/storey_in_open_water(atom/movable/M)
	if (!isobj(M) && !ismob(M))
		return FALSE
	var/storey = storey_of_own(M)
	if (!isnum(storey) || storey >= 0)
		return FALSE
	var/turf/T = M.loc
	if (!isturf(T) || !sea_storey_is_water(T, storey))
		return FALSE
	var/obj/structure/loft/L = loft_at(T, storey)
	return !L || istype(L, /obj/structure/loft/sea_water)

/// Returns T when it is deep water with a bottom storey under it and nothing frozen over it, or null.
/proc/sea_storey_seabed_cell(turf/T)
	if (!T || !sea_column_water(T) || sea_storey_iced_over(T))
		return null
	return sea_seabed_storey(T) < 0 ? T : null

/// Returns TRUE when storey on A and other_storey on B are each the bottom of the water on their own tile, so cables lying there meet across the step between them.
/proc/seabed_storeys_meet(turf/A, storey, turf/B, other_storey)
	if (!isnum(storey) || !isnum(other_storey) || storey >= 0 || other_storey >= 0)
		return FALSE
	if (!isturf(A) || !isturf(B) || !sea_storey_diving_on())
		return FALSE
	return storey == sea_seabed_storey(A) && other_storey == sea_seabed_storey(B)

/// Returns why cable can't be laid on storey of T from under the water, or null.
/proc/sea_storey_cable_refusal(turf/T, storey)
	if (!sea_storey_is_water(T, storey))
		return "The water does not reach there."
	if (storey != sea_seabed_storey(T))
		return "Cable laid in open water only drifts. Lay it on the bottom."
	return null

/// Returns TRUE when subsea cables A and B on the same tile are its surface and bottom pieces, which feed each other.
/proc/sea_storey_feed_pair(obj/structure/cable/A, obj/structure/cable/B)
	var/turf/T = get_turf(A)
	var/seabed = sea_seabed_storey(T)
	if (!seabed || get_turf(B) != T)
		return FALSE
	var/a = storey_of(A)
	var/b = storey_of(B)
	return (a == 0 && b == seabed) || (b == 0 && a == seabed)

/// Returns TRUE when O, sinking in deep water at T, comes to rest down the water storeys instead of being lost: already down there (on the bottom, a deck or in the water), or laid on the bottom now.
/proc/sea_storey_sinks_to_bottom(obj/O, turf/T)
	if (!sea_storey_diving_on() || QDELETED(O))
		return FALSE
	if (storey_of_own(O) < 0)
		return TRUE
	return sea_storey_lay_on_bottom(O, T)

/// Lays A on the bottom storey of T, where it sank. Returns FALSE when it can't lie there (the caller loses it).
/proc/sea_storey_lay_on_bottom(atom/movable/A, turf/T)
	var/seabed = sea_seabed_storey(T)
	if (!seabed || QDELETED(A) || get_turf(A) != T)
		return FALSE
	if (istype(A, /obj/item))
		var/obj/item/I = A
		I.loft_item_put_up(seabed)
		return TRUE
	if (istype(A, /obj/structure) || istype(A, /obj/machinery))
		var/obj/O = A
		O.storey_fitting_put(seabed)
		return TRUE
	return FALSE

//////// The marker buoy's line ////////

/// Returns what a marker buoy's line reaches down the water storeys.
/obj/structure/buoy/marker/proc/line_storeys_text()
	var/seabed = sea_seabed_storey(get_turf(src))
	return "It marks [sea_zone_name(sea_zone_for_storey(seabed))] below; its line runs [-seabed] storey\s down to the bottom."

// Most tiles from the foot of the line a diver lands, as seabed_works.dm's line reach.
#define SEA_STOREY_LINE_REACH 4

/// Returns where the buoy's line lands a diver: list(tile, storey), on the bottom under it or, past a base built there, in the water at the base's storey nearby. Null when the water there is blocked.
/obj/structure/buoy/marker/proc/line_landing()
	var/turf/T = get_turf(src)
	var/seabed = sea_seabed_storey(T)
	if (!T || !seabed)
		return null
	// Beside a base first, at its storey; else the bottom.
	var/list/storeys = list()
	for (var/obj/structure/habitat_core/C in range(SEA_STOREY_LINE_REACH + 4, T))
		if (!QDELETED(C) && C.storey_fitting < 0)
			storeys |= C.storey_fitting
	storeys |= seabed
	for (var/storey in storeys)
		for (var/r = 0 to SEA_STOREY_LINE_REACH)
			for (var/turf/S in block(locate(max(1, T.x - r), max(1, T.y - r), T.z), locate(min(world.maxx, T.x + r), min(world.maxy, T.y + r), T.z)))
				// get_dist() reads -1 for a tile and itself, so measure the ring by hand.
				if (max(abs(S.x - T.x), abs(S.y - T.y)) == r && sea_storey_piece(S, storey))
					return list(S, storey)
	return null

/// Returns why user can't climb down the buoy's line, or null.
/obj/structure/buoy/marker/proc/line_down_refusal(mob/living/human/user)
	var/turf/T = get_turf(src)
	if (!T || !istype(user) || !in_range(src, user))
		return "You can't reach the line."
	if (user.loft_floor)
		return "Take hold of the line from the surface."
	if (!user.can_walk_seabed())
		return "You need a sealed diving suit with air to go down the line."
	var/list/landing = line_landing()
	if (!landing)
		return "The water at the foot of the line is blocked."
	return user.sea_storey_dive_refusal(landing[1], landing[2])

/// Climbs user down the buoy's line, taking time, to the bottom of its tile. Returns TRUE once there.
/obj/structure/buoy/marker/proc/line_down_storeys(mob/living/human/user, time)
	var/why = line_down_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] takes hold of the buoy's line and starts down."))
	if (!do_after(user, time, src))
		return FALSE
	return line_down_finish(user)

/// Puts user on the bottom of the buoy's tile, at the foot of its line. Returns TRUE once there.
/obj/structure/buoy/marker/proc/line_down_finish(mob/living/human/user)
	if (line_down_refusal(user))
		return FALSE
	var/list/landing = line_landing()
	var/turf/T = landing[1]
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, landing[2])
	if (!W)
		return FALSE
	user.forceMove(T)
	user.loft_board(W)
	user.free_diving = FALSE
	user.sea_storey_depth_news()
	return TRUE

//////// The diving bell down the water storeys (1713/diving_bell.dm) ////////

/// Returns why bell B can't be lowered from where it floats down the water storeys, or null.
/proc/sea_storey_bell_lower_refusal(obj/structure/diving_bell/B)
	var/turf/T = get_turf(B)
	var/seabed = sea_seabed_storey(T)
	if (!seabed || B.storey_fitting || !istype(T, /turf/floor/beach/water/deep) || T.iscovered())
		return "it must float on the open sea, over deep water"
	if (sea_zone_for_storey(seabed) > SEA_ZONE_OPEN)
		return "the seabed here is too deep for a bell's line"
	if (!sea_storey_piece(T, seabed))
		return "something lies on the seabed under it"
	return null

/// Lowers bell B to the bottom storey of its tile, with the swimmers beside it. Returns TRUE once down.
/proc/sea_storey_bell_lower(obj/structure/diving_bell/B)
	var/turf/T = get_turf(B)
	var/seabed = sea_seabed_storey(T)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, seabed)
	if (!W)
		return FALSE
	B.storey_fitting_put(seabed)
	for (var/mob/living/human/H in T)
		if (H.stat || H.buckled || H.loft_floor || H.aloft_in || H.seabed_diving_rating())
			continue
		H.loft_board(W)
		H.free_diving = TRUE
		H.swim_breath = H.swim_breath_max()
		to_chat(H, SPAN_NOTICE("You ride the bell down to the seabed. Breathe in it; work near it."))
	return TRUE

/// Returns why bell B can't be hauled up from the bottom storey of its tile, or null.
/proc/sea_storey_bell_raise_refusal(obj/structure/diving_bell/B)
	var/turf/T = get_turf(B)
	if (!istype(T, /turf/floor/beach/water/deep) || T.iscovered() || vessel_at(T) || craft_holding(T))
		return "something floats on the water above it"
	return null

//////// Divers in wrecks (naval/hull_sea_storeys.dm) ////////

// A hull lying on the bottom (foundered, or a submarine settled there) is
// open to divers at her main deck's storey: a sealed diver in the water
// beside her climbs aboard over any edge of her deck that nothing dense
// stands on, an open door or a smashed bulkhead, and anyone aboard swims
// out the same way.

/// Returns TRUE when nothing aboard craft C stands dense on her deck tile D, so a diver passes between it and the water.
/proc/sea_wreck_way_open(datum/craft/C, turf/D)
	for (var/atom/movable/O in D)
		if (O.loc == D && O.density && !ismob(O) && O.aloft_in == C)
			return FALSE
	return TRUE

/// Returns the ledger of a hull lying on the bottom whose main deck holds T, at storey; else null.
/proc/sea_wreck_ledger_at(turf/T, storey)
	var/datum/hull_ledger/L = sea_dived_ledger_at(T)
	if (!L || L.dived || L.dive_storey != storey)
		return null
	return L

/// Steps this human from the water onto the deck of a hull lying on the bottom at their storey, or off it back into the water. Returns TRUE once across.
/mob/living/human/proc/sea_wreck_cross(turf/here, turf/dest)
	if (!here || !dest || !sea_storey_diving_on())
		return FALSE
	// From the water onto her deck: sealed divers only.
	if (istype(loft_floor, /obj/structure/loft/sea_water) && !aloft_in)
		var/datum/hull_ledger/L = sea_wreck_ledger_at(dest, loft_floor.storey)
		if (!L || !can_walk_seabed() || !sea_wreck_way_open(L.craft, dest))
			return FALSE
		loft_leave(null, "moved")
		forceMove(dest)
		aloft_mark(src, L.craft)
		free_diving = FALSE
		to_chat(src, SPAN_NOTICE("You pull yourself aboard the [L.craft.name] where she lies on the bottom."))
		return TRUE
	// Off her deck into the water.
	var/datum/craft/K = aloft_in
	if (loft_floor || !istype(K) || !K.ledger || !K.sea_dived() || !K.body.contains(here) || K.body.contains(dest))
		return FALSE
	if (!sea_wreck_ledger_at(here, K.ledger.dive_storey) || !sea_wreck_way_open(K, here))
		return FALSE
	var/obj/structure/loft/sea_water/W = sea_storey_piece(dest, K.ledger.dive_storey)
	if (!W)
		return FALSE
	aloft_unmark(src)
	forceMove(dest)
	loft_board(W)
	free_diving = !seabed_diving_rating()
	to_chat(src, SPAN_NOTICE("You swim out of the [K.name] into the water."))
	return TRUE

#undef SEA_STOREY_LINE_REACH
