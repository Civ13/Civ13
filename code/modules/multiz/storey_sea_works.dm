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
//   a sealed suit beside it climbs down to the bottom storey there.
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

/// Returns why user can't climb down the buoy's line to the bottom of its tile, or null.
/obj/structure/buoy/marker/proc/line_down_refusal(mob/living/human/user)
	var/turf/T = get_turf(src)
	if (!T || !istype(user) || !in_range(src, user))
		return "You can't reach the line."
	if (user.loft_floor)
		return "Take hold of the line from the surface."
	if (!user.can_walk_seabed())
		return "You need a sealed diving suit with air to go down the line."
	return user.sea_storey_dive_refusal(T, sea_seabed_storey(T))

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
	var/turf/T = get_turf(src)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, sea_seabed_storey(T))
	if (!W)
		return FALSE
	user.forceMove(T)
	user.loft_board(W)
	user.free_diving = FALSE
	user.sea_storey_depth_news()
	return TRUE
