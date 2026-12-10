// ============================================================
// Data cable on the storeys (oceans 2b, slice 4: data risers)
// ------------------------------------------------------------
// Data cable (1713/physical_data_lan.dm) laid up on a storey, below deck or
// in a seabed base is a fitting of that storey, like power cable: it joins
// only the data cable of its own storey, and terminals, computers, modems and
// routers plug into the cable of the storey they stand on.
//
// On lands with no sea layer the seabed is the bottom water storey of a tile
// (storey_sea_columns.dm). Sealed data cable goes under the water only on
// the bottom, where a diver lays it, and bottom pieces of neighbouring tiles
// meet even where the bottom drops a storey between them. The data riser
// joins the sealed cable on the surface of deep water to the sealed cable on
// the bottom of the same tile, once a screwdriver opens the feedthrough on
// both, the way the sea layer's riser joins the surface to the seabed below.
// ============================================================

/// Returns TRUE when storey of T is dry floor that takes data cable: the ground for storey 0, or a storey's own floor with room for fittings.
/proc/civ_data_lan_dry_at(turf/T, storey)
	if (!storey)
		return civ_data_lan_land(T)
	var/obj/structure/loft/L = loft_at(T, storey)
	return L && !L.blocks && L.room_for_fittings && !istype(L, /obj/structure/loft/sea_water)

/// Returns TRUE when data cable can lie on storey of T: dry floor, or for sealed cable the water on the ground or on the bottom.
/proc/civ_data_lan_site_at(turf/T, sealed, storey)
	if (!storey)
		return civ_data_lan_site(T, sealed)
	if (!T)
		return FALSE
	if (civ_data_lan_dry_at(T, storey))
		return TRUE
	return sealed && !sea_storey_cable_refusal(T, storey)

/// Returns the data cable lying on storey of T (any storey when null), or null.
/proc/civ_data_lan_at(turf/T, storey = null)
	if (!isturf(T))
		return null
	for (var/obj/structure/data_lan_cable/C in T)
		if (!QDELETED(C) && (isnull(storey) || C.storey_fitting == storey))
			return C
	return null

/// Returns the data cable beneath O, on the storey O stands on, or null.
/proc/civ_data_lan_under(obj/O)
	return O && isturf(O.loc) ? civ_data_lan_at(O.loc, storey_of_own(O)) : null

/// Returns the data cable on T that C's open port runs into: the one on C's storey, or, from the bottom of the water, the one on the bottom of T.
/proc/civ_data_lan_next(obj/structure/data_lan_cable/C, turf/T)
	var/storey = C.storey_fitting
	. = civ_data_lan_at(T, storey)
	if (. || storey >= 0)
		return
	var/seabed = sea_seabed_storey(T)
	if (seabed && seabed_storeys_meet(C.loc, storey, T, seabed))
		return civ_data_lan_at(T, seabed)

/// Returns the storey user lays data cable on at T: the bottom under the water they swim in, the storey floor they stand on, or the ground. Null, with a message, when the water won't take it there.
/proc/civ_data_lan_lay_storey(mob/living/human/H, turf/T)
	var/obj/structure/loft/sea_water/swim = sea_storey_under(H)
	if (swim)
		var/why = sea_storey_cable_refusal(T, swim.storey)
		if (why)
			to_chat(H, SPAN_WARNING(why))
			return null
		return swim.storey
	if (H.loft_floor && loft_at(T, H.loft_floor.storey))
		return H.loft_floor.storey
	return 0

//////// The data riser on the water storeys ////////

/// Returns TRUE when this sealed cable lies where a feedthrough can carry data up or down its tile.
/obj/structure/data_lan_cable/proc/data_riser_site()
	if (!isturf(loc))
		return FALSE
	if (!sea_storey_diving_on())
		return !!civ_data_lan_riser_tile(loc)
	return !isnull(data_storey_riser_other())

/// On the water storeys: returns the storey at the other end of this cable's riser (the bottom for a piece on the surface, the surface for one on the bottom), or null.
/obj/structure/data_lan_cable/proc/data_storey_riser_other()
	var/turf/T = loc
	if (!isturf(T) || !sea_storey_seabed_cell(T))
		return null
	var/seabed = sea_seabed_storey(T)
	if (!storey_fitting)
		return seabed
	return storey_fitting == seabed ? 0 : null

/// On the water storeys: returns the sealed cable at the other end of this one's riser, or null.
/obj/structure/data_lan_cable/proc/data_storey_riser_partner()
	var/other = data_storey_riser_other()
	if (isnull(other))
		return null
	var/obj/structure/data_lan_cable/N = civ_data_lan_at(loc, other)
	return istype(N, /obj/structure/data_lan_cable/sealed) ? N : null
