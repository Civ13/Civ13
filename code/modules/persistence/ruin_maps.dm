// Treasure maps to Buried Ruins (docs/treasure-maps/README.md).
//
// The land's own kind of treasure map, beside the sea's (naval/treasure.dm):
// the same stained chart and the same dig, but its X marks a spot on open
// ground of the land it was found on, and what lies under it is a ruin, a
// small world of its own (ruin_world.dm) rather than a chest.
//
// - Maps turn up now and then in rock mined out of the land, in dug or ploughed
//   earth and on a fishing line, and in some buried sites, at most
//   RUIN_MAP_DAILY a day per land (those in sites uncounted), so they stay scarce.
// - A map is fixed when it is found: its land, its X, its tier (Survey,
//   Expedition or Deep Reliquary) and the epoch its loot comes from. Copying,
//   drawing on or carrying it elsewhere changes none of that.
// - Reading it from afar gives a rough bearing from the middle of the land;
//   within RUIN_MAP_CLOSE tiles of the X it gives the paces.
// - Standing on the X with a shovel in the other hand, a timed dig opens a
//   stair down and uses the map up. The stair is a mine head (mine_heads.dm):
//   the first one down asks the coordinator for the ruin, which forms in a
//   mine slot; the trip down and up, the entrance store and the collapse are
//   a mine's. Once explored the ruin never opens again, and the stair falls
//   in once its entrance store is empty.
//
// - A map found in play now leads to a buried site instead (buried_sites.dm):
//   a place cut into the rock right under the X, with no world of its own,
//   taken away again after the visit. The stair and its ruin world are only
//   reached by a map made with a tier.
//
// Nothing here runs unless the host turned on the group options mines and ruins.

#define RUIN_MAP_DAILY 3
#define RUIN_MAP_ROCK_CHANCE 0.5 // percent of plain stone hand-mined on a land
#define RUIN_MAP_EARTH_CHANCE 0.1 // percent of piles of earth shovelled, and of tiles ploughed
#define RUIN_MAP_FISHING_CHANCE 0.3 // percent of catches landed
#define RUIN_MAP_CLOSE 20
#define RUIN_MAP_NEAR 1 // how close to the X a dig must be
#define RUIN_MAP_DIG_TIME 300
#define RUIN_MAP_EDGE 15 // an X is never this close to the edge of the land
#define RUIN_MAP_TRIES 200

// Maps this land gave out today (never saved: a restart is a new count).
/obj/map_metadata/var/tmp/ruin_map_day = 0
/obj/map_metadata/var/tmp/ruin_map_issued = 0

/proc/ruins_enabled()
	return mines_enabled() && shard_group.ruins

/obj/item/sea_treasure_map/ruin
	name = "old treasure map"
	desc = "A brittle chart of this land with an X inked on it, and a few words about what lies under it. Use it in hand to read it; stand at the X with a shovel in your other hand to dig."
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;land;mark_x;mark_y;mark_z;tier;epoch;dug;buried"
	var/land = "" // the region whose ground holds the X
	var/mark_x = 0
	var/mark_y = 0
	var/mark_z = 0
	var/tier = "ruin_survey"
	// The plan of the buried site under the X (buried_sites.dm), or null for a ruin of its own world.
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
	var/what = P ? P.map_note : "[ruin_map_promise(tier)]"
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

/proc/ruin_map_promise(tier)
	switch(tier)
		if("ruin_survey") return "The note beside it speaks of a small cellar: a short survey."
		if("ruin_expedition") return "The note beside it speaks of buried halls: a real expedition."
		if("ruin_deep") return "The note beside it speaks of a deep reliquary, many rooms down, and of those who guard it."
	return ""

/obj/item/sea_treasure_map/ruin/dig(mob/living/human/H)
	return ruin_map_dig(src, H)

// Why a stair cannot be dug where H stands, or null.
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

// Why the X cannot take a stair now, or null: open ground with nothing on it.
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
	if(M.buried)
		return ruin_map_open_site(M, H)
	return ruin_map_open_stair(M, H)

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

// The dig is done: the stair stands at the X and the map is used up.
/proc/ruin_map_open_stair(obj/item/sea_treasure_map/ruin/M, mob/living/human/H)
	var/turf/X = M.spot()
	var/obj/structure/region_gate/mine_head/ruin_stair/S = new(X)
	S.set_ruin(M.tier, M.epoch)
	M.dug = TRUE
	M.name = "spent treasure map"
	log_game("[key_name(H)] dug the stair of a [M.tier] ruin (epoch [M.epoch]) at [X.x],[X.y],[X.z].")
	H.visible_message(SPAN_NOTICE("[H]'s shovel strikes stone: old steps lead down into the dark!"), SPAN_NOTICE("Your shovel strikes stone: old steps lead down into the dark. Take a light; the ruin is its own place, and it will not stay open for long."))
	qdel(M)
	return S

// A new map of this land at loc, or null when there is none to give today.
// tier: a ruin of its own world, for admins and tests; otherwise a buried site, never the one called not_plan.
/proc/ruin_map_issue(atom/loc, tier = null, counted = TRUE, not_plan = null)
	if(!loc || !map || !ruins_enabled() || shard_group.kind == "EXPEDITION" || istype(map, /obj/map_metadata/nomads/mine))
		return null
	var/day = round(world.realtime / (24 * 36000))
	if(map.ruin_map_day != day)
		map.ruin_map_day = day
		map.ruin_map_issued = 0
	if(counted && map.ruin_map_issued >= RUIN_MAP_DAILY)
		return null
	// A tier asks for a ruin of its own world; a map found in play leads to a buried site.
	var/buried = tier ? null : buried_plan_choose(not_plan)
	if(!tier && !buried)
		return null
	var/turf/X = buried ? buried_site_pick(buried_plan(buried)) : ruin_map_pick_site()
	if(!X)
		return null
	var/obj/item/sea_treasure_map/ruin/M = new(loc)
	M.land = shard_group.region
	M.mark_x = X.x
	M.mark_y = X.y
	M.mark_z = X.z
	M.epoch = map.ordinal_age
	M.buried = buried
	if(tier)
		M.tier = tier
	if(counted)
		map.ruin_map_issued++
	log_game("A [buried || tier] ruin map was found on [M.land], its X at [X.x],[X.y],[X.z].")
	return M

// Open ground on this land's surface, out of buildings and away from its edges, or null.
/proc/ruin_map_pick_site()
	var/z = underground_surface_z()
	if(world.maxx <= RUIN_MAP_EDGE * 2 || world.maxy <= RUIN_MAP_EDGE * 2)
		return null
	for(var/i = 1 to RUIN_MAP_TRIES)
		var/turf/T = locate(rand(RUIN_MAP_EDGE, world.maxx - RUIN_MAP_EDGE), rand(RUIN_MAP_EDGE, world.maxy - RUIN_MAP_EDGE), z)
		if(!T || ruin_map_site_problem(T))
			continue
		var/area/A = get_area(T)
		if(!A || A.location != AREA_OUTSIDE || istype(A, /area/caribbean/no_mans_land))
			continue
		return T
	return null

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

// -- the stair ----------------------------------------------------------------

/obj/structure/region_gate/mine_head/ruin_stair
	name = "ruined stair"
	desc = "Old stone steps leading down into the dark, under where a treasure map's X was."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderdown_wood"
	flavor = "ruin_survey"
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination;flavor;mine_id;store_json;epoch"
	var/epoch = 0

/obj/structure/region_gate/mine_head/ruin_stair/proc/set_ruin(new_tier, new_epoch)
	set_flavor(new_tier)
	epoch = clamp(round(new_epoch), 0, 9)

/obj/structure/region_gate/mine_head/ruin_stair/set_flavor(new_flavor)
	flavor = ruin_flavor_tier(new_flavor) ? new_flavor : "ruin_survey"
	name = "ruined stair ([ruin_tier_name(flavor)])"

/obj/structure/region_gate/mine_head/ruin_stair/destination_name()
	return "the buried ruin"

/obj/structure/region_gate/mine_head/ruin_stair/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("[ruin_map_promise(flavor)] A party has [ruin_tier_minutes(flavor)] minutes down there before it falls in."))

/obj/structure/region_gate/mine_head/ruin_stair/dig_request(mob/living/human/user, turf/T)
	return list("op" = "dig", "actor" = user.ckey, "flavor" = flavor, "head" = list("x" = T.x, "y" = T.y, "depth" = 0),
		"top_depth" = 1, "origin_map" = map.ID, "epoch" = epoch)

/obj/structure/region_gate/mine_head/ruin_stair/open_prompt()
	return "Go down into the ruin? It is its own small place: a [ruin_tier_name(flavor)], with [ruin_tier_minutes(flavor)] minutes from the first arrival before it falls in and everyone still inside is hurried out. It can be explored only once; whatever is left behind comes up to the stair."

/obj/structure/region_gate/mine_head/ruin_stair/store_prompt(count)
	return "The stair's entrance store holds [count] thing\s left in the ruin when it fell in. Take them out; once it is empty, the explored ruin's stair crumbles."

/obj/structure/region_gate/mine_head/ruin_stair/spent_reason()
	var/list/entry = mine_entry()
	if(!islist(entry) || !entry["spent"])
		return null
	return "The ruin has been explored, and the way down has fallen in for good."

// An explored ruin's stair falls in once its entrance store is empty.
/obj/structure/region_gate/mine_head/ruin_stair/attack_hand(mob/living/human/user)
	if(mines_enabled() && mine_id && spent_reason() && !store_count())
		refresh_store()
		var/list/entry = mine_entry()
		if(!store_count() && islist(entry) && isnull(entry["store"]))
			user.visible_message(SPAN_NOTICE("The old steps crumble and the hole fills in."), SPAN_NOTICE("The ruin has been explored; its old steps crumble and the hole fills in."))
			log_game("Ruin [mine_id]: its stair at [x],[y],[z] fell in, explored and emptied.")
			qdel(src)
			return
	return ..()

#undef RUIN_MAP_DAILY
#undef RUIN_MAP_ROCK_CHANCE
#undef RUIN_MAP_EARTH_CHANCE
#undef RUIN_MAP_FISHING_CHANCE
#undef RUIN_MAP_CLOSE
#undef RUIN_MAP_NEAR
#undef RUIN_MAP_DIG_TIME
#undef RUIN_MAP_EDGE
#undef RUIN_MAP_TRIES
