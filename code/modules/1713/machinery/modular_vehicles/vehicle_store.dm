// ============================================================
// The vehicle store (Space Engineers-style vehicle plan, shared onboard cargo)
// ------------------------------------------------------------
// Everything stowed aboard a frame vehicle counts as one store: every crate,
// locker, cargo hold and barrel standing on its frames, and what lies loose on
// its deck. The STORES page of the crew displays (vehicle_mfd.dm) shows the
// manifest with weights, and the feeds that draw on it (ammo, fuel, crafting,
// repairs) find things through vehicle_store_find().
//
// The store is a list of holders, built when someone asks for it and kept for
// VEHICLE_STORE_RECHECK ticks, so nothing walks the frames on every step.
// What stands on another storey of a frame's tile (a building's loft over the
// road) is not aboard. A shut store whose fitted lock holds shows only its
// weight, and nothing in it is reachable without the lock's own key or
// number (fitted_locks.dm lock_hand_access()). Nothing here is saved.
// ============================================================

#define VEHICLE_STORE_RECHECK 10
#define VEHICLE_STORE_LINES 12 // Kinds of thing listed per holder; the rest are summed as "other things".

/obj/structure/vehicleparts/axis
	var/tmp/list/store_holders = null
	var/tmp/store_checked_at = -1000

// ---- what counts as a holder ----

/// Returns the kind of store this object is aboard a vehicle ("crate", "locker", "hold", "barrel", "tank"), or null when it holds nothing for the store.
/obj/proc/vehicle_store_kind()
	return null

/obj/structure/closet/vehicle_store_kind()
	return istype(src, /obj/structure/closet/crate) ? "crate" : "locker"

/obj/structure/cargo_hold/vehicle_store_kind()
	return "hold"

/obj/item/weapon/reagent_containers/glass/barrel/vehicle_store_kind()
	return "barrel"

/obj/structure/reagent_dispensers/vehicle_store_kind()
	return "tank"

/// Returns the things this store holds.
/obj/proc/vehicle_store_items()
	. = list()
	for (var/obj/item/I in src)
		. += I

/obj/structure/cargo_hold/vehicle_store_items()
	. = list()
	if (storage)
		for (var/obj/item/I in storage)
			. += I

/obj/item/weapon/reagent_containers/glass/barrel/vehicle_store_items()
	return list()

/obj/structure/reagent_dispensers/vehicle_store_items()
	return list()

/// Returns the fitted lock that keeps this store shut now, or null.
/obj/proc/vehicle_store_lock()
	var/datum/lock/L = host_lock(src)
	if (!L || !L.blocks())
		return null
	if (istype(src, /obj/structure/closet))
		var/obj/structure/closet/C = src
		if (C.opened)
			return null
	return L

/// Returns TRUE when user may take things out of store O: it is not locked shut, or user holds the way past its lock. A null user is a feed with no hand on it, stopped by any lock.
/proc/vehicle_store_open_to(obj/O, mob/living/human/user)
	if (!O.vehicle_store_lock())
		return TRUE
	return istype(user) && lock_hand_access(O, user, TRUE)

// ---- the store ----

/// Returns TRUE when O stands aboard this vehicle on frame F's tile.
/obj/structure/vehicleparts/axis/proc/store_aboard(obj/O, obj/structure/vehicleparts/frame/F)
	return O && !QDELETED(O) && O.loc == F.loc && !vehicle_ground_leaves(O, F.loc, src)

/// Returns the stores aboard this vehicle, rebuilt when older than VEHICLE_STORE_RECHECK ticks or when fresh is set.
/obj/structure/vehicleparts/axis/proc/vehicle_store(fresh = FALSE)
	if (!fresh && islist(store_holders) && world.time - store_checked_at < VEHICLE_STORE_RECHECK)
		for (var/obj/O in store_holders)
			if (QDELETED(O))
				fresh = TRUE
				break
		if (!fresh)
			return store_holders
	store_checked_at = world.time
	store_holders = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F) || !F.loc)
			continue
		for (var/obj/O in F.loc) // any storey: store_aboard() checks the storey
			// Her engine's own tank reads on DRIVE; a reserve tank is a store.
			if (engine && O == engine.fueltank)
				continue
			if (O.vehicle_store_kind() && store_aboard(O, F))
				store_holders |= O
	return store_holders

/// Returns the loose things lying on this vehicle's deck.
/obj/structure/vehicleparts/axis/proc/store_loose()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F) || !F.loc)
			continue
		for (var/obj/item/I in F.loc) // any storey: store_aboard() checks the storey
			if (!I.anchored && store_aboard(I, F) && !I.vehicle_store_kind())
				. += I

/// Returns the first thing aboard of type path, or with tool quality tool, that user (or a feed, with no user) can take: loose on the deck first, then the stores. Null when there is none.
/obj/structure/vehicleparts/axis/proc/vehicle_store_find(path, tool = 0, mob/living/human/user = null)
	for (var/obj/item/I in store_loose())
		if ((path && istype(I, path)) || (tool && is_tool(I, tool)))
			return I
	for (var/obj/O in vehicle_store())
		if (!vehicle_store_open_to(O, user))
			continue
		for (var/obj/item/I in O.vehicle_store_items())
			if (QDELETED(I))
				continue
			if ((path && istype(I, path)) || (tool && is_tool(I, tool)))
				return I
	return null

/// Returns how many things of type path user (or a feed) can take from aboard, counting stacks by their amount.
/obj/structure/vehicleparts/axis/proc/vehicle_store_count(path, mob/living/human/user = null)
	. = 0
	var/list/pool = store_loose()
	for (var/obj/O in vehicle_store())
		if (vehicle_store_open_to(O, user))
			pool += O.vehicle_store_items()
	for (var/obj/item/I in pool)
		if (!istype(I, path) || QDELETED(I))
			continue
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			. += S.amount
		else
			.++

// ---- the manifest ----

/// Returns the things in items as a list of list(name, count), most first, at most VEHICLE_STORE_LINES lines with the rest as "other things".
/proc/vehicle_store_lines(list/items)
	var/list/counts = list()
	for (var/obj/item/I in items)
		if (QDELETED(I))
			continue
		var/label = "[I.name]"
		var/n = 1
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			n = S.amount
		counts[label] = (counts[label] || 0) + n
	var/list/names = list()
	for (var/label in counts)
		names += label
	// Most first, then by name.
	for (var/i in 1 to names.len)
		for (var/j in i + 1 to names.len)
			var/a = names[i]
			var/b = names[j]
			if (counts[b] > counts[a] || (counts[b] == counts[a] && sorttext(b, a) == 1))
				names[i] = b
				names[j] = a
	. = list()
	var/other = 0
	for (var/i in 1 to names.len)
		if (i <= VEHICLE_STORE_LINES)
			. += list(list("name" = names[i], "count" = counts[names[i]]))
		else
			other += counts[names[i]]
	if (other)
		. += list(list("name" = "other things", "count" = other))

/// Returns the liquid store O holds as list(name, volume, capacity), or null when it holds none.
/proc/vehicle_store_liquid(obj/O)
	if (!O.reagents)
		return null
	var/datum/reagents/R = O.reagents
	var/datum/reagent/main = R.get_master_reagent()
	return list("name" = main ? "[main.name]" : "empty", "volume" = round(R.total_volume), "capacity" = round(R.maximum_volume))

/// Returns the STORES page reading: every store aboard with its kind, weight and what it holds, and what lies loose on the deck.
/obj/structure/vehicleparts/axis/proc/mfd_stores()
	var/list/out = list()
	var/total = 0
	for (var/obj/O in vehicle_store())
		var/weight = O.vehicle_carried_weight()
		total += weight
		var/locked = !!O.vehicle_store_lock()
		var/list/entry = list(
			"name" = "[O.name]",
			"kind" = O.vehicle_store_kind(),
			"weight" = round(weight, 0.1),
			"locked" = locked,
			"items" = locked ? list() : vehicle_store_lines(O.vehicle_store_items()))
		var/list/liquid = locked ? null : vehicle_store_liquid(O)
		if (liquid)
			entry["liquid"] = liquid
		out += list(entry)
	var/list/loose = store_loose()
	var/loose_weight = 0
	for (var/obj/item/I in loose)
		loose_weight += I.vehicle_carried_weight()
	total += loose_weight
	return list(
		"stores" = out,
		"loose" = vehicle_store_lines(loose),
		"loose_weight" = round(loose_weight, 0.1),
		"weight" = round(total, 0.1),
		"vehicle_weight" = round(get_weight(), 0.1))

#undef VEHICLE_STORE_RECHECK
#undef VEHICLE_STORE_LINES

// ---- crafting from the stores aboard ----
// Someone standing on a vehicle crafts from every crate, locker and cargo hold
// aboard, shut or open, unless a lock keeps it shut against them. Nothing moves
// by itself: fetching from a store out of arm's reach costs the walk there and
// back, added to the craft's time (stack.dm produce_recipe()).

#define VEHICLE_FETCH_TILE 5 // ticks per tile walked, each way

/// Returns the holders aboard the vehicle H stands on whose contents H may craft from.
/proc/craft_storage_aboard_holders(mob/living/human/H)
	. = list()
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(get_turf(H))
	if (!A)
		return
	for (var/obj/O in A.vehicle_store())
		if (storey_out_of_reach(O, H) || !vehicle_store_open_to(O, H))
			continue
		if (istype(O, /obj/structure/closet))
			var/obj/structure/closet/C = O
			if (!C.welded && !C.locked)
				. |= C
		else if (istype(O, /obj/structure/cargo_hold))
			var/obj/structure/cargo_hold/hold = O
			if (hold.storage && hold.storage.loc == hold)
				. |= hold.storage

/// Returns the ticks H spends walking to fetch items out of reach, one trip per store.
/proc/craft_storage_fetch_time(mob/living/human/H, list/items)
	. = 0
	if (!H || !length(items))
		return
	var/list/reach = craft_storage_reach_turfs(H)
	var/list/stores = list()
	for (var/obj/item/I in items)
		if (QDELETED(I) || I.loc == H || isturf(I.loc))
			continue
		var/atom/S = I.loc
		var/atom/owner = istype(S?.loc, /obj/structure) ? S.loc : S
		var/turf/T = get_turf(owner)
		if (!T || (T in reach) || (owner in stores))
			continue
		stores += owner
		. += get_dist(get_turf(H), T) * 2 * VEHICLE_FETCH_TILE

/// Returns the ticks H spends fetching the tools and materials of recipe R from stores out of reach.
/proc/craft_need_fetch_time(mob/living/human/H, datum/stack_recipe/R, quantity = 1, obj/item/stack/paying = null)
	var/list/items = list()
	for (var/list/line in craft_need_lines(H, R, quantity, paying))
		if (islist(line["item"]))
			items += line["item"]
		else if (istype(line["item"], /obj/item))
			items += line["item"]
	return craft_storage_fetch_time(H, items)

#undef VEHICLE_FETCH_TILE
