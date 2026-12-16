// A stone block remembers the land it was found on, as that land's map id.
// Crushing it recovers that land's trace ores (stone_crushing.dm). Foraged,
// dug, quarried and mined stone from one land is one stack; stone from
// different lands never stacks. The land travels with the stone between
// regions (region_travel.dm).

// Set around the creation of a stone stack to give it a land other than this one.
var/global/stone_arriving_origin = null

/obj/item/stack/material/stone
	var/origin = null // map id of the land it was found on; null when unknown (crushes like Gaia stone)

/obj/item/stack/material/stone/New(loc, _amount = 0, merge = can_stack)
	origin = stone_arriving_origin || stone_origin_here()
	..(loc, _amount, merge)

/obj/item/stack/material/stone/stack_compatible(obj/item/stack/S)
	var/obj/item/stack/material/stone/other = S
	return istype(other) && other.origin == origin && ..()

/obj/item/stack/material/stone/split(_amount)
	stone_arriving_origin = origin
	. = ..()
	stone_arriving_origin = null

/// Returns the map id of the land stone found here comes from: for a mine, the land it hangs from.
/proc/stone_origin_here()
	return map ? map.continent_map_id() : null

/// Returns the name of the land a stone block came from, for players.
/proc/stone_origin_name(origin)
	var/title = origin && map_id_to_title[origin]
	return title || "an unknown land"

/// Returns TRUE when origin can be given to stone arriving from another region.
/proc/stone_origin_valid(origin)
	if (!istext(origin) || !length(origin))
		return FALSE
	var/static/list/known
	if (!known)
		known = list()
		for (var/path in typesof(/obj/map_metadata))
			var/obj/map_metadata/M = path
			if (initial(M.ID))
				known[initial(M.ID)] = TRUE
	return !!known[origin]

// Rollout: every region must read "stack:stone@" kinds before any region writes
// them, or an older region would refuse a whole traveller or shipment. This
// build reads them; a follow-up turns writing on once all regions run it.
/// Returns TRUE when travelling stone is written with its land.
/proc/stone_travel_writes_origin()
	return FALSE

/// Makes a stone stack of amount at loc that keeps the land origin.
/proc/stone_make(path, loc, amount, origin)
	stone_arriving_origin = stone_origin_valid(origin) ? origin : null
	var/obj/item/stack/material/stone/S = new path(loc, amount)
	stone_arriving_origin = null
	return S
