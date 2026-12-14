// ============================================================
// Station sectors (orbital stations, stage D)
// ------------------------------------------------------------
// From 2026 a station also grows outward. A sector is the lot beside one of
// the station's own lots (orbit_world.dm): once claimed, the station builds
// straight across into it, and cables, people and kits cross the line like
// any other tile. The station quota of ORBIT_STATION_LOT_QUOTA lots covers
// the first lot and every sector.
//
// - A sector beacon, used within ORBIT_SECTOR_REACH tiles of the edge of the
//   party's own lot, claims the free lot beyond that edge.
// - Modules and pods stand wholly in lots of one holder (or wholly in open
//   space nobody holds), so nothing of one station reaches into another's.
// ============================================================

#define ORBIT_SECTOR_AGE 9
#define ORBIT_SECTOR_REACH 4
#define ORBIT_SECTOR_DELAY 50

var/global/list/orbit_sector_sides = list("north", "east", "south", "west")

// TRUE when the square of radius r around centre lies in lots that all have
// the same holder (or none), and on the map with a tile to spare.
/// Returns TRUE when a module of radius r at centre stays within one holder's lots.
/proc/orbit_clear_of_seams(turf/centre, r)
	if (!centre)
		return FALSE
	if (centre.x - r <= 1 || centre.y - r <= 1 || centre.x + r >= world.maxx || centre.y + r >= world.maxy)
		return FALSE
	var/owner = orbit_lot_owner(orbit_lot_of(centre))
	for (var/turf/corner in list(locate(centre.x - r, centre.y - r, centre.z), locate(centre.x + r, centre.y - r, centre.z), locate(centre.x - r, centre.y + r, centre.z), locate(centre.x + r, centre.y + r, centre.z)))
		if (orbit_lot_owner(orbit_lot_of(corner)) != owner)
			return FALSE
	return TRUE

// The nearest edge of T's lot within reach ("north", ...), or null.
/// Returns the lot edge side (north, south, east or west) nearest turf T within reach, or null.
/proc/orbit_sector_side(turf/T)
	if (!T)
		return null
	var/size = orbit_lot_size()
	var/lx = orbit_lot_x(T)
	var/ly = orbit_lot_y(T)
	var/list/distances = list("north" = size - ly, "south" = ly - 1, "east" = size - lx, "west" = lx - 1)
	var/best = null
	for (var/side in orbit_sector_sides)
		if (distances[side] <= ORBIT_SECTOR_REACH && (!best || distances[side] < distances[best]))
			best = side
	return best

// ---------------------------------------------------------------- beacon

/obj/item/sector_beacon
	name = "sector beacon"
	desc = "A survey transmitter and a bundle of marker lines. In orbit, carry it near the edge of your station's space and switch it on to claim the space beyond for a new sector."
	icon = 'icons/obj/device.dmi'
	icon_state = "radio_transmitter"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE

// Null when a sector may be claimed from T on side, otherwise why not.
/// Returns text saying why a sector cannot be added at T on side by user, or null when it can.
/proc/orbit_sector_refusal(turf/T, side, mob/user)
	if (!orbit_world() || !T)
		return "Sectors are only claimed in orbit."
	if (!map || map.ordinal_age < ORBIT_SECTOR_AGE)
		return "Stations only grow outward from 2026."
	var/party = orbit_station_party(T)
	if (!party)
		return "Only a station's own space can grow new sectors."
	if (user && !party_train_may_board(user, party))
		return "This station belongs to [party_train_party_name(party)]."
	if (!side)
		return "Carry it to within [ORBIT_SECTOR_REACH] tiles of the edge of the station's space."
	var/list/beside = orbit_lot_neighbours(orbit_lot_of(T))
	var/other = beside[side]
	if (!other)
		return "Nothing lies [side] of here but the edge of orbit."
	var/holder = orbit_lot_owner(other)
	if (holder == orbit_station_owner(party))
		return "The station already holds the space [side] of here."
	if (holder)
		return "Someone else holds the space [side] of here."
	if (length(orbit_station_lots(party)) >= ORBIT_STATION_LOT_QUOTA)
		return "The station already has [ORBIT_STATION_LOT_QUOTA] sectors, the most one party may hold."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	return null

// Claims the lot on side of lot for its station. Returns the new lot, or 0.
/// Adds the lot on side of lot to its station. Returns the new lot, or 0.
/proc/orbit_add_sector(lot, side)
	var/party = orbit_station_party(lot)
	if (!party || !(side in orbit_sector_sides))
		return 0
	var/list/beside = orbit_lot_neighbours(lot)
	var/other = beside[side]
	if (!other || orbit_lot_owner(other))
		return 0
	var/claimed = orbit_claim_lot(orbit_station_owner(party), other)
	if (claimed != other)
		if (claimed)
			orbit_release_lot(claimed)
		return 0
	log_game("Orbit station: [party] added a sector [side] (lot [other]) from lot [lot].")
	return other

/obj/item/sector_beacon/attack_self(mob/living/human/user)
	if (!istype(user) || !isturf(user.loc))
		return
	var/turf/T = user.loc
	var/side = orbit_sector_side(T)
	var/reason = orbit_sector_refusal(T, side, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	if (WWinput(user, "Claim the space [side] of here for a new sector?", "Sector beacon", "Cancel", list("Claim", "Cancel")) != "Claim")
		return
	to_chat(user, SPAN_NOTICE("You switch on \the [src] and pay out the marker lines..."))
	if (!do_after(user, ORBIT_SECTOR_DELAY, T) || QDELETED(src) || loc != user || user.loc != T)
		return
	reason = orbit_sector_refusal(T, side, user)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	if (!orbit_add_sector(orbit_lot_of(T), side))
		to_chat(user, SPAN_WARNING("The beacon finds no free space to claim."))
		return
	user.visible_message(SPAN_NOTICE("[user] marks out a new sector [side] of the station."))
	qdel(src)

#undef ORBIT_SECTOR_AGE
#undef ORBIT_SECTOR_REACH
#undef ORBIT_SECTOR_DELAY
