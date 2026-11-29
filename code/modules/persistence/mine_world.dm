// A mine world (docs/multi-depth-mining.md): a small world an expedition slot
// holds while somebody is in it (scripts/shard-group/expedition_slots.py, state
// MINE). Its compiled level is its first floor (tools/procedural_maps/mine.py):
// unformed rock inside a bedrock rim, around the landing chamber. Its other
// floors are added under it as they are dug, down to the flavor's last one.
// The host writes what the world is to config/mine.json
// (scripts/shard-group/mine_records.py world_summary).
//
// - Rock: each generation forms from its own seed (underground_seed), so a
//   mine that collapsed and formed again has new veins.
// - Ore: by the floor's true depth below the surface (underground_true_depth,
//   depths up to 8 in underground_ores.dm), at the origin land's continent
//   rates (continent_map_id) and in its era (region_peer_epoch).
// - Empty: once no living character, online or asleep, has been in it for
//   MINE_EMPTY_WAIT, it gathers everything left lying in it into its spill and
//   says so in its status (mine_empty). The host then stops it and moves the
//   spill into the mine's entrance store before it deletes anything.

#define MINE_WORLD_FILE "config/mine.json"
#define MINE_SPILL_FILE "data/mine-spill.json"
#define MINE_SPILL_SCHEMA "civ13-mine-spill/1"
#define MINE_SPILL_MAX 20000
#define MINE_EMPTY_WAIT (10 MINUTES)
#define MINE_WATCH_EVERY (30 SECONDS)

var/global/list/mine_world_info = null
var/global/mine_world_empty_since = 0
var/global/mine_world_spilled = FALSE

/obj/map_metadata/nomads/mine
	title = "A Mine"
	description = "A small mine under a land, dug into rock nobody has worked before."
	battle_name = "mine"
	mission_start_message = "<big>Rock on every side. The way up is in the landing chamber.</big>"
	dig_down_underground = TRUE
	// The compiled level is the first floor; deeper floors are added as they are dug.
	underground_compiled_z = 1
	underground_depth = 1

/obj/map_metadata/nomads/mine/New()
	..()
	var/list/info = mine_world()
	if(info)
		underground_depth = info["floors"]
		title = "A Mine ([mine_world_text(info)])"

// Each generation forms its rock from its own seed.
/obj/map_metadata/nomads/mine/underground_seed()
	var/list/info = mine_world()
	return info ? "[ID]:[info["mine"]]:[info["seed"]]" : ..()

// The first floor lies at the mine's top depth.
/obj/map_metadata/nomads/mine/underground_true_depth(depth)
	var/list/info = mine_world()
	return info && depth ? info["top_depth"] + depth - 1 : depth

// The origin land's continent rates apply, at their settled values: a new
// generation is a new world, and must not mine richer while they phase in.
/obj/map_metadata/nomads/mine/continent_map_id()
	var/list/info = mine_world()
	return info ? info["origin_map"] : ..()

/obj/map_metadata/nomads/mine/continent_resources_from()
	return 1

// The mine keeps the era of the land it hangs from, whichever way it moves.
/obj/map_metadata/nomads/mine/region_peer_epoch(id, ordinal)
	var/list/info = mine_world()
	if(!info || id != info["origin"] || !isnum(ordinal) || ordinal != round(ordinal) || ordinal == ordinal_age)
		return FALSE
	if(!set_epoch(ordinal))
		return FALSE
	log_game("Mine [info["mine"]]: keeps the era of [info["origin"]], [age].")
	return TRUE

// TRUE once a mine world has gathered its spill and nobody is inside, for the
// host's status (nomads_lifecycle.dm); null for every other world.
/obj/map_metadata/proc/mine_empty_report()
	return null

/obj/map_metadata/nomads/mine/mine_empty_report()
	return mine_world_spilled && mine_world() ? TRUE : FALSE

// What the host says this mine is, or null when the file is missing or wrong.
/proc/mine_world()
	if(!isnull(mine_world_info))
		return length(mine_world_info) ? mine_world_info : null
	mine_world_info = list()
	if(!fexists(MINE_WORLD_FILE))
		return null
	var/list/info = null
	try
		info = json_decode(file2text(MINE_WORLD_FILE))
	catch
		info = null
	if(!mine_world_valid(info))
		log_game("Mine world: [MINE_WORLD_FILE] is not a mine description.")
		return null
	mine_world_info = info
	return info

/proc/mine_world_valid(list/info)
	if(!islist(info) || info["schema"] != "civ13-mine/1")
		return FALSE
	for(var/key in list("mine", "flavor", "origin", "origin_map", "seed"))
		if(!istext(info[key]) || !length(info[key]) || length(info[key]) > 64)
			return FALSE
	for(var/key in list("top_depth", "floors", "generation"))
		if(!isnum(info[key]) || info[key] != round(info[key]))
			return FALSE
	return info["top_depth"] >= 1 && info["floors"] >= 1 && info["top_depth"] + info["floors"] - 1 <= 8 && info["generation"] >= 1

// "deep shaft, depths 5-8"
/proc/mine_world_text(list/info)
	var/flavor = info["flavor"] == "deep" ? "deep shaft" : "[info["flavor"]] mine"
	var/last = info["top_depth"] + info["floors"] - 1
	return last == info["top_depth"] ? "[flavor], depth [last]" : "[flavor], depths [info["top_depth"]]-[last]"

// The way up, in the landing chamber, where everyone arrives. It leads to the
// mine head on the land the mine hangs from (a drift's, to the mine it was dug
// from while that mine is open, else to that land). It can never be dug out or
// built over, and anyone may climb it hurt: it is the way out.
/obj/structure/region_gate/mine_way_up
	name = "way up"
	desc = "A ladder up a timbered shaft to the mine head above."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderup"
	crushable = FALSE

/obj/structure/region_gate/mine_way_up/ex_act(severity)
	return

/obj/structure/region_gate/mine_way_up/expedition_trip()
	return TRUE

/obj/structure/region_gate/mine_way_up/travel_needs_health()
	return FALSE

/obj/structure/region_gate/mine_way_up/travel_extra(mob/living/human/H)
	var/list/info = mine_world()
	if(!info)
		return null
	// A drift's travellers who come out on the land come out at the head of the mine it was dug from.
	return list("mine" = info["parent"] ? list(info["mine"], "up", info["parent"]) : list(info["mine"], "up"))

/obj/structure/region_gate/mine_way_up/closed_reason()
	var/list/info = mine_world()
	if(!info)
		return "The shaft leads up to the mine head. Nobody can climb it yet."
	destination = info["origin"]
	if(info["parent"])
		var/list/mines = mine_heads_mines()
		var/list/above = mines[info["parent"]]
		var/list/trip = islist(above) ? above["trip"] : null
		if(islist(trip) && trip["state"] == "READY" && istext(trip["region"]))
			destination = trip["region"]
	return ..()

// The land a mine hangs from, where the home of somebody who dies in it goes; null elsewhere.
/proc/mine_world_death_origin()
	if(!istype(map, /obj/map_metadata/nomads/mine))
		return null
	var/list/info = mine_world()
	return info ? info["origin"] : null

// TRUE while a living character, online or asleep, is anywhere in the mine.
/proc/mine_world_occupied()
	for(var/mob/living/human/H in human_mob_list)
		if(H.stat != DEAD && (H.client || H.ckey))
			return TRUE
	return FALSE

/hook/roundstart/proc/mine_world_begin()
	if(istype(map, /obj/map_metadata/nomads/mine) && mine_world())
		mine_world_watch()
	return TRUE

/proc/mine_world_watch()
	set waitfor = FALSE
	mine_world_resume()
	while(TRUE)
		sleep(MINE_WATCH_EVERY)
		try
			mine_world_check()
		catch(var/exception/e)
			log_game("Mine world: the empty check failed: [e.name] ([e.file]:[e.line]).")

// A world reloaded after it spilled says so again; a spill of another
// generation is a stale file and goes.
/proc/mine_world_resume()
	if(!fexists(MINE_SPILL_FILE))
		return
	var/list/spill = null
	try
		spill = json_decode(file2text(MINE_SPILL_FILE))
	catch
		spill = null
	var/list/info = mine_world()
	if(islist(spill) && spill["mine"] == info["mine"] && spill["generation"] == info["generation"] && !mine_world_occupied())
		mine_world_spilled = TRUE
		return
	fdel(MINE_SPILL_FILE)

/proc/mine_world_check()
	if(!ticker || ticker.current_state != GAME_STATE_PLAYING || persistence_save_in_progress)
		return
	if(mine_world_occupied())
		mine_world_empty_since = 0
		if(mine_world_spilled)
			// Somebody is back (an admin sent them): the spill no longer holds.
			mine_world_spilled = FALSE
			fdel(MINE_SPILL_FILE)
			log_game("Mine world: somebody is inside again; it is not empty.")
		return
	if(mine_world_spilled)
		return
	if(!mine_world_empty_since)
		mine_world_empty_since = world.time
		return
	if(world.time - mine_world_empty_since < MINE_EMPTY_WAIT)
		return
	mine_world_spilled = mine_world_spill()

// Gathers every item left lying in the mine into MINE_SPILL_FILE: on the
// floors, in crates, carts and other things built here, and worn or carried
// by the dead. Each is recorded as a trip records it (region_travel_worn_entry),
// so the entrance store rebuilds it as it was. Returns TRUE once written.
/proc/mine_world_spill()
	var/list/info = mine_world()
	var/list/items = list()
	var/list/unrecorded = list()
	for(var/z = 1 to world.maxz)
		for(var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for(var/atom/movable/M in T)
				mine_world_spill_add(M, items, unrecorded)
			CHECK_TICK
	if(items.len > MINE_SPILL_MAX)
		log_game("Mine world: [items.len] items are more than one spill holds ([MINE_SPILL_MAX]); it stays open.")
		message_admins("Mine [info["mine"]] holds [items.len] loose items, more than its entrance store takes. It stays open; clear some by hand.")
		return FALSE
	if(unrecorded.len)
		log_game("Mine world: [unrecorded.len] item(s) no trip could carry are buried with the mine: [english_list(unrecorded)].")
	var/list/spill = list("schema" = MINE_SPILL_SCHEMA, "mine" = info["mine"], "generation" = info["generation"], "items" = items)
	fdel(MINE_SPILL_FILE)
	text2file(json_encode(spill), MINE_SPILL_FILE)
	log_game("Mine world: nobody inside; [items.len] item(s) gathered for the entrance store.")
	return TRUE

/proc/mine_world_spill_add(atom/movable/M, list/items, list/unrecorded, depth = 0)
	if(region_travel_ignorable(M) || depth > 3)
		return
	if(istype(M, /obj/item))
		if(istype(M, /obj/item/organ) || istype(M, /obj/item/weapon/grab))
			return
		var/list/entry = region_travel_worn_entry(M)
		if(entry)
			items += list(list("kind" = entry[1], "amount" = entry[2]))
		else
			unrecorded += M.name
		return
	// The dead keep nothing; crates, carts and the like give up what they hold.
	if(istype(M, /mob/living))
		var/mob/living/L = M
		if(L.stat != DEAD)
			return
	else if(!istype(M, /obj/structure) && !istype(M, /obj/machinery))
		return
	for(var/atom/movable/inside in M)
		mine_world_spill_add(inside, items, unrecorded, depth + 1)

#undef MINE_WORLD_FILE
#undef MINE_SPILL_FILE
#undef MINE_SPILL_SCHEMA
#undef MINE_SPILL_MAX
#undef MINE_EMPTY_WAIT
#undef MINE_WATCH_EVERY
