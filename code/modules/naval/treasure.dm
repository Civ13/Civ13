// ============================================================
// Treasure at sea (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 4.
//
// - A treasure map marks a spot on one islet or sea mark of the ocean it
//   was found in (ocean_sites.dm). It tells where the site lies from the
//   middle of the ocean and how far the X lies from the site's middle.
// - Maps come from wreck salvage (a wreck site's crates when it is raised),
//   corked bottles among flotsam hauled in, and now and then from a cache.
//   An ocean gives out at most SEA_TREASURE_DAILY maps a day, so treasure
//   stays as scarce as ore in the ground.
// - Nothing waits in the world: the cache is made only when someone stands
//   within SEA_TREASURE_NEAR tiles of the X on dry ground with the map, a
//   shovel in the other hand, and digs. A map is dug once.
// - What is in it is fixed by the epoch the map was found in: coin metal,
//   sometimes rough gems, sometimes another map. No coin of any realm: no
//   money comes out of the ground.
// ============================================================

#define SEA_TREASURE_DAILY 4
#define SEA_TREASURE_NEAR 2
#define SEA_TREASURE_DIG_TIME 100
#define SEA_TREASURE_WRECK_CHANCE 25
#define SEA_TREASURE_BOTTLE_CHANCE 4
#define SEA_TREASURE_AGAIN_CHANCE 15

// Maps this ocean gave out today (never saved: a restart is a new count).
/obj/map_metadata/var/tmp/sea_treasure_day = 0
/obj/map_metadata/var/tmp/sea_treasure_issued = 0
// Treasure race maps still out (naval/sea_events.dm): the first dig spends them all.
/obj/map_metadata/var/tmp/list/sea_treasure_race_maps = null

/obj/item/sea_treasure_map
	name = "treasure map"
	desc = "A stained chart with an X on it. Use it in hand to read it; stand at the X with a shovel in your other hand to dig."
	icon = 'icons/obj/decals.dmi'
	icon_state = "portable_areamap"
	item_state = "map"
	w_class = ITEM_SIZE_TINY
	throwforce = WEAPON_FORCE_HARMLESS
	force = WEAPON_FORCE_HARMLESS
	var/ocean = ""
	var/site_id = ""
	var/site_name = ""
	var/mark_dx = 0
	var/mark_dy = 0
	var/epoch = 0
	var/dug = FALSE
	var/race = "" // a treasure race the map was handed out for (naval/sea_events.dm)

// The site the map marks, while its ocean is this world, or null.
/obj/item/sea_treasure_map/proc/site()
	if (!ocean || ocean != ocean_id())
		return null
	for (var/datum/ocean_site/S in ocean_sites)
		if (S.id == site_id)
			return S
	return null

// Where the X is, or null away from its ocean.
/obj/item/sea_treasure_map/proc/spot()
	var/datum/ocean_site/S = site()
	return S ? locate(S.x + mark_dx, S.y + mark_dy, ocean_site_level()) : null

// What the map says to user, wherever they stand.
/obj/item/sea_treasure_map/proc/read_text(mob/user)
	if (dug)
		return "The X on this map has been dug out."
	var/datum/ocean_site/S = site()
	if (!S)
		return "A chart of other waters: none of its marks are to be seen here."
	var/turf/middle = locate(round(world.maxx / 2), round(world.maxy / 2), ocean_site_level())
	var/turf/at = locate(S.x, S.y, ocean_site_level())
	var/off = max(abs(mark_dx), abs(mark_dy))
	var/where = off ? "[off] pace\s [dir2text(get_dir(at, locate(S.x + mark_dx, S.y + mark_dy, at.z)))] of its middle" : "at its very middle"
	return "An X on [site_name], which lies some [round(get_dist(middle, at), 10)] tiles [submarine_bearing(middle, at)] of the landing rock in the middle of this ocean. The X is [where]."

/obj/item/sea_treasure_map/examine(mob/user, distance = -1)
	. = ..()
	if (within_reach(user, src))
		to_chat(user, SPAN_NOTICE(read_text(user)))

/obj/item/sea_treasure_map/attack_self(mob/living/human/H)
	if (!istype(H))
		return
	to_chat(H, SPAN_NOTICE(read_text(H)))
	var/obj/item/shovel = H.get_inactive_hand()
	if (!dug && shovel && is_tool(shovel, TOOL_SHOVEL))
		dig(H)

// Digs at the X (a land's ruin map digs a stair instead: ruin_maps.dm).
/obj/item/sea_treasure_map/proc/dig(mob/living/human/H)
	return sea_treasure_dig(src, H)

// Why the cache cannot be dug where H stands, or null.
/proc/sea_treasure_dig_refusal(obj/item/sea_treasure_map/M, mob/living/human/H)
	if (M.dug)
		return "it has been dug out already"
	var/turf/X = M.spot()
	var/turf/T = get_turf(H)
	if (!X || !T || T.z != X.z || storey_of(H) || get_dist(T, X) > SEA_TREASURE_NEAR)
		return "this is not the place the X marks"
	if (istype(T, /turf/floor/beach/water) || locate(/obj/covers) in T)
		return "you need dry ground under you to dig"
	return null

/proc/sea_treasure_dig(obj/item/sea_treasure_map/M, mob/living/human/H)
	var/why = sea_treasure_dig_refusal(M, H)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot dig here: [why]."))
		return null
	H.visible_message(SPAN_NOTICE("[H] starts digging where the map says."), SPAN_NOTICE("You start digging where the X is..."))
	if (!do_after(H, SEA_TREASURE_DIG_TIME, get_turf(H)) || QDELETED(M) || sea_treasure_dig_refusal(M, H))
		return null
	var/obj/structure/closet/crate/chest/C = sea_treasure_cache(get_turf(H), M.epoch)
	M.dug = TRUE
	M.name = "old treasure map"
	sea_treasure_race_won(M, H)
	log_game("[key_name(H)] dug up the treasure of a map ([M.site_id]) at [C.x],[C.y],[C.z].")
	H.visible_message(SPAN_NOTICE("[H]'s shovel strikes wood: a chest comes up out of the ground!"))
	return C

// A chest of what the epoch gives.
/proc/sea_treasure_cache(turf/T, epoch)
	var/obj/structure/closet/crate/chest/C = new(T)
	C.name = "buried chest"
	for (var/list/lot in sea_treasure_loot(epoch))
		var/path = lot[1]
		if (ispath(path, /obj/item/stack))
			new path(C, lot[2])
		else
			new path(C)
	if (prob(SEA_TREASURE_AGAIN_CHANCE))
		sea_treasure_issue(C)
	return C

// What a cache of this epoch holds: a list of list(path, amount).
/proc/sea_treasure_loot(epoch)
	. = list()
	if (epoch <= 1)
		. += list(list(/obj/item/stack/material/copper, rand(4, 8)), list(/obj/item/stack/material/silver, rand(1, 3)))
	else if (epoch <= 4)
		. += list(list(/obj/item/stack/material/silver, rand(3, 6)), list(/obj/item/stack/material/gold, rand(1, 3)))
	else
		. += list(list(/obj/item/stack/material/gold, rand(2, 5)))
	if (prob(40))
		var/list/gems = subtypesof(/obj/item/stack/ore/gem)
		if (gems.len)
			. += list(list(pick(gems), rand(1, 3)))

// A new map of this ocean at loc, or null when there is none to give today.
// An admin's treasure race passes its site and skips the daily count.
/proc/sea_treasure_issue(atom/loc, datum/ocean_site/S = null, counted = TRUE)
	if (!map || !ocean_id() || !loc)
		return null
	var/day = round(world.realtime / (24 * 36000))
	if (map.sea_treasure_day != day)
		map.sea_treasure_day = day
		map.sea_treasure_issued = 0
	if (counted && map.sea_treasure_issued >= SEA_TREASURE_DAILY)
		return null
	if (!S)
		S = sea_treasure_site()
	if (!S)
		return null
	var/obj/item/sea_treasure_map/M = new(loc)
	M.ocean = ocean_id()
	M.site_id = S.id
	M.site_name = S.kind == "mark" ? S.name : "an islet"
	var/reach = S.kind == "mark" ? 1 : 6
	M.mark_dx = rand(-reach, reach)
	M.mark_dy = rand(-reach, reach)
	M.epoch = map.ordinal_age
	if (counted)
		map.sea_treasure_issued++
	return M

// An islet or sea mark of this ocean to bury treasure on, or null.
/proc/sea_treasure_site()
	var/list/spots = list()
	for (var/datum/ocean_site/S in ocean_sites)
		if (S.kind == "islet" || S.kind == "mark")
			spots += S
	return spots.len ? pick(spots) : null

// A wreck raised with her salvage may hold a map.
/proc/sea_treasure_wreck(obj/structure/closet/crate/C)
	return prob(SEA_TREASURE_WRECK_CHANCE) ? sea_treasure_issue(C) : null

// Hauled-in flotsam may hold a corked bottle with a map in it.
/proc/sea_treasure_bottle(turf/T)
	if (!prob(SEA_TREASURE_BOTTLE_CHANCE))
		return null
	var/obj/item/sea_treasure_map/M = sea_treasure_issue(T)
	if (M)
		T.visible_message(SPAN_NOTICE("A corked bottle comes in with the wreckage. There is a map rolled up inside."))
	return M

#undef SEA_TREASURE_DAILY
#undef SEA_TREASURE_NEAR
#undef SEA_TREASURE_DIG_TIME
#undef SEA_TREASURE_WRECK_CHANCE
#undef SEA_TREASURE_BOTTLE_CHANCE
#undef SEA_TREASURE_AGAIN_CHANCE
