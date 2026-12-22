// Plane pools (docs/craft-core.md): where charts get the map they load sites
// onto. BYOND cannot grow the world safely on a 32-bit server, so a region
// that loads things on demand compiles a fixed pool of levels and hands them
// out. A pool claims and releases planes, counts what each owner holds and
// can be paused by an admin when memory is tight.
//
// A plane can be emptied before reuse (clear()), refused while a character
// or a claimed bunk is on it. A plane can also be shared: a pool with a
// slot_size hands out squares of a plane (a transit plane for craft in
// flight, patches of open space where craft meet). Owners named "site:..."
// are loaded sites and share a cap, so stations keep their share of the pool.
//
// The orbit pool wraps the plane registry orbit regions already have
// (space/orbit_world.dm).

/datum/plane_pool
	var/name = "plane pool"
	var/paused = FALSE            // No new claims while TRUE.
	// The most planes that owners named "site:..." (loaded sites) may hold
	// together, so stations keep their share. 0 means no limit.
	var/site_cap = 0
	// The side of a slot in tiles. A plane with slots is shared: each slot
	// is a square of it handed to one owner. 0 means planes have no slots.
	var/slot_size = 0
	var/list/slot_owners = list() // "z:n" = owner

// Every level this pool hands out.
/// Returns every plane (z level) in this pool. Overridden by subtypes.
/datum/plane_pool/proc/all_planes()
	return list()

// Levels nobody holds.
/// Returns the planes in this pool that are free. Overridden by subtypes.
/datum/plane_pool/proc/free_planes()
	return list()

/// Returns the planes held by owner. Overridden by subtypes.
/datum/plane_pool/proc/planes_of(owner)
	return list()

/// Returns the owner of plane z, or null. Overridden by subtypes.
/datum/plane_pool/proc/owner_of(z)
	return null

// The most planes one owner may hold, or 0 for no limit.
/// Returns how many planes owner may hold. Overridden by subtypes.
/datum/plane_pool/proc/quota(owner)
	return 0

/// Returns TRUE when loading new planes is paused.
/datum/plane_pool/proc/is_paused()
	return paused

/// Pauses or resumes claiming planes.
/datum/plane_pool/proc/set_paused(state)
	paused = state ? TRUE : FALSE

// The planes loaded sites hold.
/// Returns the planes in this pool that belong to a site.
/datum/plane_pool/proc/site_planes()
	. = list()
	for (var/z in all_planes())
		var/owner = owner_of(z)
		if (istext(owner) && findtext(owner, "site:") == 1)
			. += z

// Why owner cannot have a plane now, or null.
/// Returns the reason owner cannot claim a plane now, or null when they may.
/datum/plane_pool/proc/claim_refusal(owner)
	if (is_paused())
		return "loading is paused"
	if (!istext(owner) || !length(owner))
		return "nobody is asking"
	var/limit = quota(owner)
	if (limit && length(planes_of(owner)) >= limit)
		return "that owner already holds [limit] planes"
	if (site_cap && findtext(owner, "site:") == 1 && length(site_planes()) >= site_cap)
		return "every encounter plane is in use"
	if (!length(free_planes()))
		return "every plane is taken"
	return null

// A plane for owner, or 0.
/// Claims a plane for owner and returns it, or 0 on failure. Overridden by subtypes.
/datum/plane_pool/proc/claim(owner)
	return 0

// Gives a plane back. With clear it is emptied first, and kept when it
// cannot be (clear_refusal()).
/// Releases plane z, clearing it when asked. Returns TRUE on success. Overridden by subtypes.
/datum/plane_pool/proc/release(z, clear = FALSE)
	return FALSE

// ---- Geometry ----

// The tiles of plane z: list(x1, y1, x2, y2, level). A plane is a whole
// level unless a pool cuts levels into lots (the orbit pool).
/// Returns the box of tiles plane z covers as list(x1, y1, x2, y2, level).
/datum/plane_pool/proc/plane_box(z)
	return list(1, 1, world.maxx, world.maxy, z)

/// Returns every turf of plane z.
/datum/plane_pool/proc/plane_turfs(z)
	var/list/B = plane_box(z)
	return block(locate(B[1], B[2], B[5]), locate(B[3], B[4], B[5]))

// ---- Clearing ----

// What an emptied plane is made of, or null to leave its turfs alone.
/// Returns the base turf used when clearing plane z. Overridden by subtypes.
/datum/plane_pool/proc/base_turf(z)
	return null

// The area an emptied plane belongs to, or null to leave areas alone.
/// Returns the base area used when clearing plane z. Overridden by subtypes.
/datum/plane_pool/proc/base_area(z)
	return null

// Why plane z cannot be emptied, or null: a character aboard, awake, asleep
// or logged out, or a bunk somebody keeps as home.
/// Returns the reason plane z cannot be cleared now, or null when it can.
/datum/plane_pool/proc/clear_refusal(z)
	if (!(z in all_planes()))
		return "that is not one of this pool's planes"
	for (var/turf/T in plane_turfs(z))
		for (var/atom/movable/A in T) // any storey: the whole plane is cleared
			var/mob/living/human/H = A
			if (istype(H) && (H.stat != DEAD || H.client))
				return "[H.real_name || H.name] is there"
			var/obj/structure/bed/B = A
			if (istype(B) && B.persistence_bed_owner_ckey)
				return "someone keeps a bunk there as home"
	return null

// Empties plane z: everything on it is deleted and its turfs go back to the
// base turf. FALSE with nothing changed when it cannot be (clear_refusal()).
/// Clears everything off plane z back to its base turf and area. Returns FALSE when it is refused.
/datum/plane_pool/proc/clear(z)
	if (clear_refusal(z))
		return FALSE
	var/base = base_turf(z)
	var/area/home = base_area(z)
	for (var/turf/T in plane_turfs(z))
		for (var/atom/movable/A in T) // any storey: the whole plane is cleared
			if (isobserver(A) || istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))
				continue
			qdel(A)
		if (base && T.type != base)
			T = T.ChangeTurf(base) || T
		if (home && T.loc != home)
			home.contents += T
	forget_slots(z)
	return TRUE

// ---- Slots ----

// Where slot ownership is kept: "z:n" = owner. A pool whose slots must
// outlive a restart keeps the table somewhere saved.
/// Returns the table mapping plane and slot keys to owners.
/datum/plane_pool/proc/slot_table()
	return slot_owners

/// Returns the width and height of one plane in tiles, as list(width, height).
/datum/plane_pool/proc/plane_size()
	return list(world.maxx, world.maxy)

/// Returns how many slots one plane holds.
/datum/plane_pool/proc/slot_count()
	if (slot_size <= 0)
		return 0
	var/list/size = plane_size()
	return round(size[1] / slot_size) * round(size[2] / slot_size)

// The tiles of slot n of plane z: list(x1, y1, x2, y2, level), or null.
/// Returns the box of tiles covered by slot n of plane z as list(x1, y1, x2, y2, level), or null for an invalid slot.
/datum/plane_pool/proc/slot_box(z, n)
	if (!isnum(n) || n < 1 || n > slot_count())
		return null
	var/list/B = plane_box(z)
	var/list/size = plane_size()
	var/across = round(size[1] / slot_size)
	var/column = (n - 1) % across
	var/row = round((n - 1) / across)
	return list(B[1] + column * slot_size, B[2] + row * slot_size, B[1] + (column + 1) * slot_size - 1, B[2] + (row + 1) * slot_size - 1, B[5])

/// Returns the owner of slot n on plane z, or null when it is free.
/datum/plane_pool/proc/slot_owner(z, n)
	var/owner = slot_table()["[z]:[n]"]
	return (istext(owner) && length(owner)) ? owner : null

// The slot an owner holds: list(z, n), or null.
/// Returns the slot that owner holds, or null when they hold none.
/datum/plane_pool/proc/slot_of(owner)
	if (!istext(owner) || !length(owner))
		return null
	var/list/table = slot_table()
	for (var/key in table)
		if (table[key] == owner)
			var/list/parts = splittext(key, ":")
			return list(text2num(parts[1]), text2num(parts[2]))
	return null

// The lowest free slot of plane z for owner: its number, or 0. An owner
// holds one slot at a time.
/// Gives owner the first free slot on plane z and returns its number, or 0 on failure.
/datum/plane_pool/proc/claim_slot(owner, z)
	if (!istext(owner) || !length(owner) || !(z in all_planes()) || slot_of(owner))
		return 0
	for (var/n = 1, n <= slot_count(), n++)
		if (!slot_owner(z, n))
			slot_table()["[z]:[n]"] = owner
			return n
	return 0

// Slot n of plane z for owner when nobody holds it. TRUE when claimed.
// Unlike claim_slot() an owner may hold several this way (a ship's decks).
/// Gives owner slot n on plane z. Returns TRUE when it was free and is now claimed.
/datum/plane_pool/proc/claim_slot_at(owner, z, n)
	if (!istext(owner) || !length(owner) || !(z in all_planes()) || !isnum(n) || n < 1 || n > slot_count() || slot_owner(z, n))
		return FALSE
	slot_table()["[z]:[n]"] = owner
	return TRUE

// Drops every slot claim on plane z.
/// Forgets all slot claims on plane z.
/datum/plane_pool/proc/forget_slots(z)
	var/list/table = slot_table()
	for (var/key in table.Copy())
		if (findtext(key, "[z]:") == 1)
			table -= key

/// Frees slot n on plane z. Returns TRUE when it was held.
/datum/plane_pool/proc/release_slot(z, n)
	var/list/table = slot_table()
	if (isnull(table["[z]:[n]"]))
		return FALSE
	table -= "[z]:[n]"
	return TRUE

// The pool of an orbit world: its "planes" are the lots of the lot registry
// (space/orbit_world.dm), which also keeps the slot table and the pause
// switch across restarts. A lot holds four 32 x 32 slots (the transit lanes).
/datum/plane_pool/orbit
	name = "orbit lot pool"
	site_cap = 4
	slot_size = 32

/datum/plane_pool/orbit/all_planes()
	. = list()
	if (!orbit_get_registry())
		return
	var/arrival = orbit_arrival_lot()
	for (var/lot = 1, lot <= orbit_lot_count(), lot++)
		if (lot != arrival)
			. += lot

/datum/plane_pool/orbit/free_planes()
	return orbit_free_lots()

/datum/plane_pool/orbit/planes_of(owner)
	return orbit_owned_lots(owner)

/datum/plane_pool/orbit/owner_of(z)
	return orbit_lot_owner(z)

/datum/plane_pool/orbit/quota(owner)
	// A loaded site holds one lot; the cap on sites is site_cap.
	if (istext(owner) && findtext(owner, "site:") == 1)
		return 1
	if (istext(owner) && findtext(owner, "station:") == 1)
		return orbit_station_lot_quota()
	return 0

/datum/plane_pool/orbit/plane_box(z)
	var/list/B = orbit_lot_box(z)
	return B ? (B + 1) : list(1, 1, 1, 1, 1)

/datum/plane_pool/orbit/plane_turfs(z)
	return orbit_lot_turfs(z)

/datum/plane_pool/orbit/plane_size()
	return list(orbit_lot_size(), orbit_lot_size())

/datum/plane_pool/orbit/is_paused()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	return R ? (R.pool_paused ? TRUE : FALSE) : paused

/datum/plane_pool/orbit/set_paused(state)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (R)
		R.pool_paused = state ? 1 : 0
	paused = state ? TRUE : FALSE

/datum/plane_pool/orbit/slot_table()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R)
		return slot_owners
	if (!islist(R.slot_owners))
		R.slot_owners = list()
	return R.slot_owners

/datum/plane_pool/orbit/base_turf(z)
	return /turf/floor/space/orbit

/datum/plane_pool/orbit/base_area(z)
	return locate(/area/caribbean/nomads/orbit)

/datum/plane_pool/orbit/claim(owner, near = 0)
	if (claim_refusal(owner))
		return 0
	return orbit_claim_lot(owner, near)

/datum/plane_pool/orbit/release(z, clear = FALSE)
	if (clear && !src.clear(z))
		return FALSE
	. = orbit_release_lot(z)
	if (.)
		forget_slots(z)

var/global/datum/plane_pool/orbit/orbit_pool_made = null

// The pool of this orbit world, or null off an orbit world.
/// Returns the orbit lot pool, creating it on first use, or null when there is no orbit world.
/proc/orbit_pool()
	if (!orbit_world())
		return null
	if (!orbit_pool_made)
		orbit_pool_made = new /datum/plane_pool/orbit
	return orbit_pool_made
