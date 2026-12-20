// ============================================================
// Water between her storeys (phase 3 of the multi-storey submarine plan)
// ------------------------------------------------------------
// Under her main deck the water is her compartments' (hull_compartments.dm).
// Above it, each room keeps its own water on each storey it spans: the rooms
// her pressure scan finds (sub_storeys.dm), parted by storey. Each step:
//
// - A room above her deck open to the sea (free-flooding) fills while she is
//   dived, and sheds its water over the side once she is up.
// - Water runs down every open ladder or hatch to the storey below, filling
//   the room there; what reaches her main deck goes into her bilge, where her
//   pumps can take it. A hatch dogged shut keeps it where it is.
// - When the storey below is full and open to the sea (her deck awash under
//   water, or a flooded room above it), the sea rises up the hatch into the
//   room above it, and on up while each fills.
// - A sealed room with water in it while she is dived (a lock-out trunk with
//   its outer door shut again) is blown dry by her air bank, which then fills
//   it with air again (hull_diving.dm).
//
// A sealed room filled to its deckhead has no air to breathe left in it.
// Her storeys are any number: the step works storey by storey, lowest first
// for rising water, highest first for water running down.
// ============================================================

// Share of a room's height a free-flooding room fills per second dived.
#define SUB_STOREY_WATER_FILL 0.1
// Share a room open to the air sheds per second on the surface.
#define SUB_STOREY_WATER_DRAIN 0.05
// Tiles' worth of water (one storey high) through one open hatch per second.
#define SUB_STOREY_WATER_POUR 0.5
// Share of a sealed room's water her air bank blows out to sea per second while she is dived.
#define SUB_STOREY_WATER_BLOW 0.1
// Air bank spent to blow one tile's worth of water out.
#define SUB_STOREY_WATER_BLOW_AIR 10
// The main deck already announces ankle-depth bilge water at one tenth full.
#define SUB_STOREY_DRIP_BILGE_MAX 0.1

/datum/hull_ledger
	// Water on her storeys above her main deck: room key "storey,x,y" -> share 0 to 1. Saved in to_list().
	var/tmp/list/storey_water = null
	// From her last pressure scan: each room's floor on one storey above her
	// deck, as list(keys, storey, sealed), and the segment of each key.
	var/tmp/list/storey_segs = null
	var/tmp/list/storey_seg_of = null
	// Keys joined by open ladders and hatches, the spot of each key, and her
	// deck keys flooded to the deckhead under the sea.
	var/tmp/list/storey_links = null
	var/tmp/list/storey_nodes = null
	var/tmp/list/storey_wet = null

/datum/hull_ledger/var/tmp/list/storey_drip_patches

/// Cosmetic attachment kept off the map and out of the floor's copied appearance.
/obj/effect/storey_drip_patch
	name = "wet patch"
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "puddle"
	alpha = 145
	mouse_opacity = 0
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
	should_save = FALSE
	simulated = FALSE

/// Returns the receiving floor object, so its patch follows the hull and stays on that floor.
/datum/hull_ledger/proc/storey_drip_floor(turf/T, storey)
	if (!T)
		return null
	if (storey > 0)
		var/obj/structure/loft/F = loft_at(T, storey)
		return F && !F.blocks ? F : null
	for (var/obj/covers/C in T)
		if (hull_floor_plank(C, T))
			return C
	return null

/// Returns the receiving room's flood share without changing it.
/datum/hull_ledger/proc/storey_drip_water(turf/T, storey)
	if (storey > 0)
		return storey_water_at(T, storey)
	var/b = bay_at(T)
	return water_at(T) / max(1, b && bay_water.len > 1 ? bay_capacity(b) : capacity())

/// Clears early leak marks when the receiving floor dries, floods, or is removed.
/datum/hull_ledger/proc/storey_drip_clear(destroying = FALSE)
	if (!storey_drip_patches)
		return
	for (var/obj/F in storey_drip_patches)
		var/list/entry = storey_drip_patches[F]
		var/storey = entry[1]
		var/obj/effect/storey_drip_patch/patch = entry[2]
		var/turf/T = get_turf(F)
		if (!QDELETED(F) && !destroying && T && deck_holds(T) && storey_drip_floor(T, storey) == F)
			var/share = storey_drip_water(T, storey)
			if (share > 0 && share < (storey ? STOREY_WATER_WET : SUB_STOREY_DRIP_BILGE_MAX))
				patch.invisibility = F.invisibility
				continue
		if (!QDELETED(F))
			F.vis_contents -= patch
		qdel(patch)
		storey_drip_patches -= F
	if (!length(storey_drip_patches))
		storey_drip_patches = null

/// Marks a newly wet receiving floor and plays a single local drip per wet episode.
/datum/hull_ledger/proc/storey_drip_show(turf/T, storey)
	if (!T)
		return FALSE
	var/share = storey_drip_water(T, storey)
	if (share <= 0 || share >= (storey ? STOREY_WATER_WET : SUB_STOREY_DRIP_BILGE_MAX))
		return FALSE
	var/obj/F = storey_drip_floor(T, storey)
	// Storey 0 is a valid marker; membership, not value, is the deduplication key.
	if (!F || (storey_drip_patches && (F in storey_drip_patches)))
		return FALSE
	LAZYINITLIST(storey_drip_patches)
	var/obj/effect/storey_drip_patch/patch = new(null)
	patch.invisibility = F.invisibility
	storey_drip_patches[F] = list(storey, patch)
	F.vis_contents |= patch
	var/datum/craft_body/B = craft ? craft.body : null
	if (!B)
		return TRUE
	for (var/mob/living/M in B.aboard())
		if (M.client && storey_drip_listener(T, storey, M))
			M.playsound_local(T, 'sound/machines/submarine/water_drip.ogg', 26, TRUE)
	return TRUE

/// Only nearby listeners in the receiving room and on its physical/deck level hear a drip.
/datum/hull_ledger/proc/storey_drip_listener(turf/T, storey, mob/living/M)
	var/turf/there = get_turf(M)
	if (!T || !there || there.z != T.z || storey_of_own(M) != storey || get_dist(T, there) > 4)
		return FALSE
	if (storey == 0)
		return bay_at(T) == bay_at(there)
	var/room = storey_seg_of?[pressure_key(T, storey)]
	return room && room == storey_seg_of[pressure_key(there, storey)]

/// Returns the share (0 to 1) of water in the room at T on storey above her main deck.
/datum/hull_ledger/proc/storey_water_at(turf/T, storey)
	if (storey <= 0 || !storey_water)
		return 0
	var/key = pressure_key(T, storey)
	return key && isnum(storey_water[key]) ? storey_water[key] : 0

/// Returns TRUE when she has a storey piece above her main deck.
/datum/hull_ledger/proc/storey_has_upper()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return FALSE
	for (var/turf/T in B.cells())
		for (var/obj/structure/loft/F in T)
			if (F.storey > 0 && !QDELETED(F))
				return TRUE
	return FALSE

/// Moves the water on her storeys above her main deck by seconds: fills, sheds, runs down and rises.
/datum/hull_ledger/proc/step_storey_water(seconds)
	if (seconds <= 0)
		return
	if (!length(storey_water) && !storey_has_upper())
		storey_drip_clear()
		return
	pressure_scan()
	if (!pressure_open || !length(storey_segs))
		storey_water = null
		storey_drip_clear()
		return
	var/sea = depth_disabled && dived
	if (!sea && !length(storey_water))
		storey_drip_clear()
		return
	var/n = storey_segs.len
	var/list/share = new /list(n)
	var/list/fed = new /list(n)
	// Lowest storey first; a room's water is shared over its floor.
	var/list/order = list()
	for (var/i = 1, i <= n, i++)
		var/list/seg = storey_segs[i]
		var/list/keys = seg[1]
		var/total = 0
		for (var/key in keys)
			if (storey_water && isnum(storey_water[key]))
				total += storey_water[key]
		share[i] = clamp(total / max(1, keys.len), 0, 1)
		var/at = order.len + 1
		for (var/j = 1, j <= order.len, j++)
			var/list/other = storey_segs[order[j]]
			if (other[2] > seg[2])
				at = j
				break
		order.Insert(at, i)
	// Rooms an open breach lets the sea into are not blown dry (hull_storey_breaches.dm).
	var/list/holed = storey_breached_keys()
	// The sea in and out, then rising up the hatches.
	for (var/i in order)
		var/list/seg = storey_segs[i]
		var/list/keys = seg[1]
		var/s = seg[2]
		if (!seg[3])
			if (sea)
				share[i] = min(1, share[i] + SUB_STOREY_WATER_FILL * seconds)
				fed[i] = TRUE
			else
				share[i] = max(0, share[i] - SUB_STOREY_WATER_DRAIN * seconds)
		else if (sea && share[i] > 0 && air_bank > 0 && !(holed && length(keys & holed)))
			// A sealed room dived (a lock-out trunk shut again) is blown dry by her air bank.
			var/blow = min(share[i], SUB_STOREY_WATER_BLOW * seconds)
			var/cost = -round(-blow * keys.len * SUB_STOREY_WATER_BLOW_AIR)
			if (cost > air_bank)
				blow *= air_bank / cost
				cost = air_bank
			share[i] = max(0, share[i] - blow)
			air_bank -= cost
		var/rising = FALSE
		for (var/key in keys)
			var/list/near = storey_links ? storey_links[key] : null
			for (var/nkey in near)
				var/list/node = storey_nodes[nkey]
				if (!node || node[2] != s - 1)
					continue
				var/k = storey_seg_of[nkey]
				if (node[2] == 0 ? storey_wet[nkey] : (k && fed[k] && share[k] >= STOREY_WATER_FULL))
					share[i] = min(1, share[i] + SUB_STOREY_WATER_POUR * seconds / max(1, keys.len))
					rising = TRUE
		if (rising && share[i] >= STOREY_WATER_FULL)
			fed[i] = TRUE
	// Down the open hatches, highest storey first.
	var/list/drip_sites
	var/per_tile = capacity() / max(1, tiles)
	for (var/j = order.len, j >= 1, j--)
		var/i = order[j]
		var/list/seg = storey_segs[i]
		var/list/keys = seg[1]
		var/s = seg[2]
		for (var/key in keys)
			if (share[i] <= 0)
				break
			var/list/near = storey_links ? storey_links[key] : null
			for (var/nkey in near)
				var/list/node = storey_nodes[nkey]
				if (!node || node[2] != s - 1 || share[i] <= 0)
					continue
				var/flow = SUB_STOREY_WATER_POUR * seconds
				if (!fed[i])
					flow = min(flow, share[i] * keys.len)
				var/moved = 0
				if (node[2] == 0)
					if (storey_wet[nkey])
						continue
					var/before = water
					add_water(flow * per_tile, capacity(), node[1])
					moved = flow
					if (water > before)
						LAZYINITLIST(drip_sites)
						drip_sites[nkey] = node
				else
					var/k = storey_seg_of[nkey]
					if (!k)
						continue
					var/list/low = storey_segs[k]
					var/list/low_keys = low[1]
					moved = min(flow, (1 - share[k]) * low_keys.len)
					share[k] += moved / max(1, low_keys.len)
					if (moved > 0)
						LAZYINITLIST(drip_sites)
						drip_sites[nkey] = node
				if (!fed[i])
					share[i] = max(0, share[i] - moved / max(1, keys.len))
	storey_water = null
	for (var/i = 1, i <= n, i++)
		if (share[i] < 0.001)
			continue
		var/list/seg = storey_segs[i]
		for (var/key in seg[1])
			LAZYINITLIST(storey_water)
			storey_water[key] = round(share[i], 0.001)
	storey_drip_clear()
	for (var/key in drip_sites)
		var/list/node = drip_sites[key]
		storey_drip_show(node[1], node[2])

/// Restores the water on her storeys from a saved record, dropping keys off her tiles or not above her deck.
/datum/hull_ledger/proc/storey_water_from_list(list/record)
	storey_drip_clear(TRUE)
	storey_water = null
	if (!islist(record))
		return
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed() || B.offsets.len > SHIP_DRAUGHT_MAX_TILES)
		return
	var/list/tiles_of = list()
	for (var/list/O in B.offsets)
		tiles_of["[O[1]],[O[2]]"] = TRUE
	for (var/key in record)
		if (!istext(key) || !isnum(record[key]) || record[key] <= 0)
			continue
		var/list/parts = splittext(key, ",")
		if (parts.len != 3 || !tiles_of["[parts[2]],[parts[3]]"])
			continue
		var/storey = text2num(parts[1])
		if (!isnum(storey) || storey < 1 || storey != round(storey))
			continue
		LAZYINITLIST(storey_water)
		storey_water[key] = clamp(record[key], 0, 1)

#undef SUB_STOREY_WATER_FILL
#undef SUB_STOREY_WATER_DRAIN
#undef SUB_STOREY_WATER_POUR
#undef SUB_STOREY_WATER_BLOW
#undef SUB_STOREY_WATER_BLOW_AIR

#undef SUB_STOREY_DRIP_BILGE_MAX
