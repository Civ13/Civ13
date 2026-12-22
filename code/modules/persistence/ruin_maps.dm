// Treasure maps to buried sites (docs/buried-sites.md).
//
// The land's own kind of treasure map, beside the sea's (naval/treasure.dm):
// the same stained chart and the same dig, but its X marks a spot on open
// ground of the land it was found on, and what lies under it is a tomb, a mine
// or another lost place cut into the rock (buried_sites.dm) rather than a chest.
//
// - Maps turn up now and then in rock mined out of the land, in dug or ploughed
//   earth and on a fishing line, and in some buried sites, at most
//   RUIN_MAP_DAILY a day per land (those in sites uncounted), so they stay scarce.
// - A map is fixed when it is found: its land, its X and the site under it.
//   Copying, drawing on or carrying it elsewhere changes none of that.
// - Reading it from afar gives a rough bearing from the middle of the land;
//   within RUIN_MAP_CLOSE tiles of the X it gives the paces.
// - Standing on the X with a shovel in the other hand, a timed dig clears the
//   site's steps and uses the map up.
//
// Nothing here runs unless the host turned on the group option ruins.

#define RUIN_MAP_DAILY 3
#define RUIN_MAP_ROCK_CHANCE 0.5 // percent of plain stone hand-mined on a land
#define RUIN_MAP_EARTH_CHANCE 0.1 // percent of piles of earth shovelled, and of tiles ploughed
#define RUIN_MAP_FISHING_CHANCE 0.3 // percent of catches landed
#define RUIN_MAP_CLOSE 20
#define RUIN_MAP_NEAR 1 // how close to the X a dig must be
#define RUIN_MAP_DIG_TIME 300

// Maps this land gave out today (never saved: a restart is a new count).
/obj/map_metadata/var/tmp/ruin_map_day = 0
/obj/map_metadata/var/tmp/ruin_map_issued = 0

/proc/ruins_enabled()
	return shard_group && shard_group.enabled && shard_group.ruins

/obj/item/sea_treasure_map/ruin
	name = "old treasure map"
	desc = "A brittle chart of this land with an X inked on it, and a few words about what lies under it. Use it in hand to read it; stand at the X with a shovel in your other hand to dig."
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;land;mark_x;mark_y;mark_z;dug;buried"
	var/land = "" // the region whose ground holds the X
	var/mark_x = 0
	var/mark_y = 0
	var/mark_z = 0
	// The plan of the buried site under the X (buried_sites.dm).
	var/buried = null

/obj/item/sea_treasure_map/ruin/site()
	return null

// Where the X is, or null away from its land.
/obj/item/sea_treasure_map/ruin/spot()
	if(!land || !shard_group || land != shard_group.region)
		return null
	return locate(mark_x, mark_y, mark_z)

/obj/item/sea_treasure_map/ruin/read_text(mob/user)
	var/datum/buried_plan/P = buried ? buried_plan(buried) : null
	var/what = P ? P.map_note : ""
	if(dug)
		return "The X on this map has been dug out."
	var/turf/X = spot()
	if(!X)
		return "A chart of another land: none of its marks are to be seen here. [what]"
	var/turf/here = user ? get_turf(user) : null
	if(here && here.z == X.z && get_dist(here, X) <= RUIN_MAP_CLOSE)
		var/paces = get_dist(here, X)
		if(!paces)
			return "You stand on the X. [what]"
		return "The landmarks on the map are all around you: the X lies [paces] pace\s [dir2text(get_dir(here, X))] of here. [what]"
	var/turf/middle = locate(round(world.maxx / 2), round(world.maxy / 2), X.z)
	return "An X on this land, some [max(10, round(get_dist(middle, X), 10))] tiles [submarine_bearing(middle, X)] of its middle. Close by, the landmarks on the map will tell you the paces. [what]"

/obj/item/sea_treasure_map/ruin/dig(mob/living/human/H)
	return ruin_map_dig(src, H)

// Why nothing can be dug up where H stands, or null.
/proc/ruin_map_dig_refusal(obj/item/sea_treasure_map/ruin/M, mob/living/human/H)
	if(M.dug)
		return "it has been dug out already"
	if(!ruins_enabled())
		return "the ground here gives nothing up"
	var/turf/X = M.spot()
	var/turf/T = get_turf(H)
	if(!X || !T || T.z != X.z || storey_of(H) || get_dist(T, X) > RUIN_MAP_NEAR)
		return "this is not the place the X marks"
	return ruin_map_site_problem(X)

// Why the X cannot take the steps now, or null: open ground with nothing on it.
/proc/ruin_map_site_problem(turf/T)
	if(!istype(T, /turf/floor) || !T.is_diggable || T.density || istype(T, /turf/floor/beach/water))
		return "the ground at the X cannot be dug"
	for(var/obj/O in storey_contents_at(T, 0))
		if(!istype(O, /obj/item) && !istype(O, /obj/effect))
			return "something stands on the X"
	return null

/proc/ruin_map_dig(obj/item/sea_treasure_map/ruin/M, mob/living/human/H)
	var/why = ruin_map_dig_refusal(M, H)
	if(why)
		to_chat(H, SPAN_WARNING("You cannot dig here: [why]."))
		return null
	H.visible_message(SPAN_NOTICE("[H] starts digging where the map says."), SPAN_NOTICE("You start digging where the X is..."))
	if(!do_after(H, RUIN_MAP_DIG_TIME, get_turf(H)) || QDELETED(M) || ruin_map_dig_refusal(M, H))
		return null
	return ruin_map_open_site(M, H)

// The dig is done at the X of a buried site: its steps are cleared and the map is
// used up. When someone has built, dug or flooded the ground since the map was
// found, there is no room for it, and the map gets another X instead.
/proc/ruin_map_open_site(obj/item/sea_treasure_map/ruin/M, mob/living/human/H)
	var/turf/X = M.spot()
	var/obj/structure/loft_stairs/buried/S = buried_site_open(X, M.buried)
	if(!S)
		var/turf/other = buried_site_pick(buried_plan(M.buried))
		if(!other)
			to_chat(H, SPAN_WARNING("You dig down and find only disturbed earth. The ground here has been built on or dug since the map was drawn."))
			return null
		M.mark_x = other.x
		M.mark_y = other.y
		M.mark_z = other.z
		to_chat(H, SPAN_WARNING("You dig down and find only disturbed earth. Looking at the map again, its landmarks fit another place better."))
		return null
	M.dug = TRUE
	M.name = "spent treasure map"
	accolade_meet_mob(H, "treasure_hunter")
	log_game("[key_name(H)] opened a buried [M.buried] at [X.x],[X.y],[X.z] on storey [S.storey].")
	H.visible_message(SPAN_NOTICE("[H]'s shovel strikes stone: old steps lead down into the dark!"), SPAN_NOTICE("Your shovel strikes stone: old steps lead down into the dark. Take a light."))
	qdel(M)
	return S

// A new map of this land at loc, or null when there is none to give today.
// counted: whether it is one of the day's maps. Never leads to the site called not_plan.
/proc/ruin_map_issue(atom/loc, counted = TRUE, not_plan = null)
	if(!loc || !map || !ruins_enabled() || shard_group.kind == "EXPEDITION" || istype(map, /obj/map_metadata/nomads/mine))
		return null
	var/day = round(world.realtime / (24 * 36000))
	if(map.ruin_map_day != day)
		map.ruin_map_day = day
		map.ruin_map_issued = 0
	if(counted && map.ruin_map_issued >= RUIN_MAP_DAILY)
		return null
	var/buried = buried_plan_choose(not_plan)
	if(!buried)
		return null
	var/turf/X = buried_site_pick(buried_plan(buried))
	if(!X)
		return null
	var/obj/item/sea_treasure_map/ruin/M = new(loc)
	M.land = shard_group.region
	M.mark_x = X.x
	M.mark_y = X.y
	M.mark_z = X.z
	M.buried = buried
	if(counted)
		map.ruin_map_issued++
	log_game("A [buried] treasure map was found on [M.land], its X at [X.x],[X.y],[X.z].")
	return M

// Plain stone hand-mined out of a land now and then hides a map (floor_attackby.dm mining_proc).
/proc/ruin_map_found_in_rock(turf/T, mob/living/human/H)
	return ruin_map_found(T, H, RUIN_MAP_ROCK_CHANCE, "Wedged in the broken rock is an oiled leather tube with an old map rolled up inside!")

// So does earth, shovelled or ploughed (floor_attackby.dm).
/proc/ruin_map_found_in_earth(turf/T, mob/living/human/H)
	return ruin_map_found(T, H, RUIN_MAP_EARTH_CHANCE, "In the loose earth lies an oiled leather tube with an old map rolled up inside!")

// And a catch may come up with a bottle (fishing_grounds.dm).
/proc/ruin_map_found_fishing(mob/living/human/H)
	return ruin_map_found(get_turf(H), H, RUIN_MAP_FISHING_CHANCE, "A corked bottle comes up with the catch. There is an old map rolled up inside!")

/// Gives H, percent of the time, a new map at T, with text to say how it was found. Returns the map or null.
/proc/ruin_map_found(turf/T, mob/living/human/H, percent, text)
	if(!istype(H) || !T || !prob(percent))
		return null
	var/obj/item/sea_treasure_map/ruin/M = ruin_map_issue(T)
	if(!M)
		return null
	if(storey_of(H))
		M.loft_item_put_up(storey_of(H))
	to_chat(H, SPAN_GREEN_BOLD(text))
	return M

#undef RUIN_MAP_DAILY
#undef RUIN_MAP_ROCK_CHANCE
#undef RUIN_MAP_EARTH_CHANCE
#undef RUIN_MAP_FISHING_CHANCE
#undef RUIN_MAP_CLOSE
#undef RUIN_MAP_NEAR
#undef RUIN_MAP_DIG_TIME
