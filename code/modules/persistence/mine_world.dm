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
// - Nobody is left behind (no action may remove a player from the game): a
//   character asleep in the mine for MINE_SLEEPER_WAIT is carried up the shaft
//   with everything it wears and carries, and so is a body that arrived and
//   was never taken. A mine open for MINE_OPEN_LIMIT falls in: everyone inside
//   is warned MINE_WARNINGS before, then carried up, and so is anyone who comes
//   down after. The last one up may let it fall in behind them at once.

#define MINE_WORLD_FILE "config/mine.json"
#define MINE_SPILL_FILE "data/mine-spill.json"
#define MINE_SPILL_SCHEMA "civ13-mine-spill/1"
#define MINE_SPILL_MAX 20000
#define MINE_EMPTY_WAIT (10 MINUTES)
#define MINE_WATCH_EVERY (30 SECONDS)
#define MINE_OPENED_FILE "data/mine-opened.json"
#define MINE_SLEEPER_WAIT (30 MINUTES)
#define MINE_OPEN_LIMIT (6 HOURS)
#define MINE_CALLED_HOLD (5 MINUTES)

var/global/list/mine_world_info = null
var/global/mine_world_empty_since = 0
var/global/mine_world_spilled = FALSE
// When this generation first started (world.realtime), kept in MINE_OPENED_FILE.
var/global/mine_world_opened_at
// TRUE once the mine is falling in: everyone inside is carried up.
var/global/mine_world_closing
// When the last one up let it fall in behind them (world.time), or 0.
var/global/mine_world_called_at
// Warnings already given, by minutes before the mine falls in.
var/global/list/mine_world_warned
// Each sleeping character's ref = world.time it was first seen asleep.
var/global/list/mine_world_asleep_since
// How many clients were admitted: a spill gathered while one came in is stale.
var/global/mine_world_admissions

/obj/map_metadata/nomads/mine
	title = "A Mine"
	description = "A small mine under a land, dug into rock nobody has worked before."
	battle_name = "mine"
	mission_start_message = "<big>Rock on every side. The way up is in the landing chamber.</big>"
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
	if(ruin_flavor_tier(info["flavor"]))
		return ruin_tier_name(info["flavor"])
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

// The last one inside may let the mine fall in behind them: it then goes
// without the usual wait once they are up.
/obj/structure/region_gate/mine_way_up/travel_confirmed(mob/living/human/H)
	var/last = !mine_world_closing && mine_world() && mine_world_others_inside(H) == 0
	var/question = ruin_world() ? "You are the last one in the ruin. Let it fall in behind you once you are up? Anything left lying down here goes to the store at the stair, and nobody can go down again." : "You are the last one in the mine. Let it fall in behind you once you are up? Anything left lying down here goes to the entrance store, and the mine forms afresh, with new rock, the next time it is opened."
	var/call_it = last && player_alert(H, question, "Way up", list("Leave it standing", "Let it fall in")) == "Let it fall in"
	var/who = key_name(H)
	. = ..()
	// Only once they are up: a trip refused leaves the mine standing.
	if(call_it && (QDELETED(H) || !H.loc))
		mine_world_called_at = world.time
		log_game("Mine world: [who] let the mine fall in behind them.")

// The hidden way up a character is carried by when they cannot climb it
// themselves (asleep, or when the mine falls in).
/obj/structure/region_gate/mine_way_up/carried
	name = "carried up"
	invisibility = 101
	icon = null
	mouse_opacity = 0
	should_save = FALSE

/obj/structure/region_gate/mine_way_up/carried/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/mine_way_up/carried/attack_hand(mob/living/human/user)
	return

/obj/structure/region_gate/mine_way_up/carried/attack_ghost(mob/user)
	return

// Carried where they lie: a refused carry moves and drops nothing. What no trip
// can carry is put on their tile, for the entrance store, only once the trip
// is recorded.
/obj/structure/region_gate/mine_way_up/carried/departure_in_place()
	return TRUE

/obj/structure/region_gate/mine_way_up/carried/departure_leave_behind(mob/living/human/H)
	if(istext(H.region_travel_items()))
		return region_admin_send_left_behind(H)
	return null

/obj/structure/region_gate/mine_way_up/carried/departure_before_finish(mob/living/human/H, list/leave_behind, turf/origin)
	if(length(leave_behind))
		log_game("Mine world: [H.real_name] left behind what could not travel, for the entrance store.")
	H.stop_pulling()
	if(H.buckled)
		H.buckled.unbuckle_mob()
	for(var/atom/movable/A in leave_behind)
		if(QDELETED(A))
			continue
		var/obj/item/weapon/storage/S = A.loc
		if(istype(S) && S.loc == H && istype(A, /obj/item))
			S.remove_from_storage(A, origin)
		else if(A.loc == H && istype(A, /obj/item))
			H.drop_from_inventory(A, origin)
		else
			continue
		if(!QDELETED(A) && A.loc != origin)
			A.forceMove(origin)

// The land a mine hangs from, where the home of somebody who dies in it goes; null elsewhere.
/proc/mine_world_death_origin()
	if(!istype(map, /obj/map_metadata/nomads/mine))
		return null
	var/list/info = mine_world()
	return info ? info["origin"] : null

// TRUE when H is a living player's character: online, asleep, or arrived and
// not yet taken.
// A guest's body is no character: it cannot travel, so its gear is spilled.
/proc/mine_world_character(mob/living/human/H)
	if(QDELETED(H) || H.stat == DEAD)
		return FALSE
	if(H.persistence_owner_ckey)
		return TRUE
	var/key = H.client ? H.client.key : H.key
	return istext(key) && length(key) && !IsGuestKey(key)

// TRUE while a living character, online or asleep, is anywhere in the mine.
/proc/mine_world_occupied()
	for(var/mob/living/human/H in human_mob_list)
		if(mine_world_character(H))
			return TRUE
	return FALSE

// How many characters other than H are in the mine.
/proc/mine_world_others_inside(mob/living/human/H)
	. = 0
	for(var/mob/living/human/other in human_mob_list)
		if(other != H && mine_world_character(other))
			.++

/hook/roundstart/proc/mine_world_begin()
	if(istype(map, /obj/map_metadata/nomads/mine) && mine_world())
		mine_world_watch()
	return TRUE

/proc/mine_world_watch()
	set waitfor = FALSE
	mine_world_resume()
	// A buried ruin's deadline runs from the first arrival (mine_world_check), not the start.
	mine_world_opened_at = mine_world_opened(!!ruin_world())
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

// When this generation of the mine first started (world.realtime): read from
// MINE_OPENED_FILE, or now, written there, for a new generation. With
// only_kept, null instead of a new stamp.
/proc/mine_world_opened(only_kept = FALSE)
	var/list/info = mine_world()
	var/list/opened = null
	if(fexists(MINE_OPENED_FILE))
		try
			opened = json_decode(file2text(MINE_OPENED_FILE))
		catch
			opened = null
	if(islist(opened) && opened["mine"] == info["mine"] && opened["generation"] == info["generation"] && isnum(opened["at"]))
		return opened["at"]
	if(only_kept)
		return null
	fdel(MINE_OPENED_FILE)
	text2file(json_encode(list("mine" = info["mine"], "generation" = info["generation"], "at" = world.realtime)), MINE_OPENED_FILE)
	return world.realtime

// How long the mine stands open before it falls in: a buried ruin's deadline by tier.
/proc/mine_world_open_limit()
	return ruin_world_deadline() || MINE_OPEN_LIMIT

// Minutes left before the mine falls in of its own accord.
/proc/mine_world_minutes_left()
	return max(0, round((mine_world_opened_at + mine_world_open_limit() - world.realtime) / (1 MINUTE), 1))

// Warns everyone inside as the mine's time runs out, then lets it fall in.
/proc/mine_world_timing()
	if(mine_world_closing || !mine_world_opened_at)
		return
	var/left = mine_world_minutes_left()
	var/ruin = !!ruin_world()
	if(left <= 0)
		mine_world_closing = TRUE
		log_game("Mine world: open [mine_world_open_limit() / (1 MINUTE)] minutes; it falls in and everyone inside is carried up.")
		if(ruin)
			mine_world_tell(SPAN_DANGER("The old vaults groan and the ceiling gives way: the ruin is falling in! You are hurried up the stair with everything you carry."))
		else
			mine_world_tell(SPAN_DANGER("The timbers groan and give way: the mine is falling in! You are hurried up the shaft with everything you carry."))
		return
	if(!mine_world_warned)
		mine_world_warned = list()
	for(var/minutes in ruin ? list(5, 1) : list(15, 5, 1))
		if(left > minutes || ("[minutes]" in mine_world_warned))
			continue
		mine_world_warned += "[minutes]"
		if(ruin)
			mine_world_tell(SPAN_WARNING("Dust trickles from the old vaults: the ruin will fall in within [minutes] minute\s. Anything left lying here goes to the store at the stair; everyone still inside is hurried up."))
		else
			mine_world_tell(SPAN_WARNING("The timbers creak and dust sifts down: the mine will fall in within [minutes] minute\s. Anything left lying here goes to the entrance store; everyone still inside is hurried up the shaft."))
		break

/proc/mine_world_tell(text)
	for(var/mob/living/human/H in human_mob_list)
		if(H.client)
			to_chat(H, text)

// Carries one character up the shaft to the head: what cannot travel stays
// on their tile here, for the entrance store. Returns "departed" or why not. Sleeps.
/proc/mine_world_carry_up(mob/living/human/H, why)
	if(!mine_world_character(H) || event_stash_holds(H))
		return "They cannot be carried."
	var/obj/structure/region_gate/mine_way_up/carried/gate = new(get_turf(H))
	. = gate.closed_reason()
	if(!. && shard_group.peers[gate.destination]["state"] != "UP")
		. = shard_group.wake_peer(gate.destination)
	// The trip names the account it carries. A body with none yet takes its
	// player's for the trip only: a refused carry changes no ownership here.
	var/recorded = H.persistence_owner_ckey
	if(!. && !recorded && H.client && !IsGuestKey(H.client.key))
		H.persistence_owner_ckey = H.client.owner_key()
	if(!. && !H.persistence_owner_ckey)
		. = "They have no account."
	if(!.)
		if(H.client)
			to_chat(H, SPAN_WARNING(mine_world_closing ? "The mine is falling in. You are hurried up the shaft with everything you carry." : "You are carried up the shaft."))
		// An arrival never taken is carried as it is, waiting for its player at the head.
		var/pending = H.region_arrival_pending
		H.region_arrival_pending = FALSE
		. = gate.depart(H)
		if(. != "departed" && !QDELETED(H))
			H.region_arrival_pending = pending
	if(. != "departed" && !QDELETED(H))
		H.persistence_owner_ckey = recorded
	if(!QDELETED(gate))
		qdel(gate)
	if(. == "departed")
		log_game("Mine world: [why]; [H.persistence_owner_ckey]'s [H.real_name] was carried up.")

// Who is carried up this check: everyone when the mine is falling in, else
// those asleep (or arrived and not taken) for MINE_SLEEPER_WAIT.
/proc/mine_world_carry_sleepers()
	if(!mine_world_asleep_since)
		mine_world_asleep_since = list()
	var/list/seen = list()
	var/list/carry = list()
	for(var/mob/living/human/H in human_mob_list)
		if(!mine_world_character(H))
			continue
		if(mine_world_closing)
			carry += H
			continue
		if(H.client)
			continue
		var/ref = "\ref[H]"
		seen[ref] = mine_world_asleep_since[ref] || world.time
		if(world.time - seen[ref] >= MINE_SLEEPER_WAIT)
			carry += H
	mine_world_asleep_since = seen
	for(var/mob/living/human/H in carry)
		var/result = mine_world_carry_up(H, mine_world_closing ? "the mine fell in" : "asleep in the mine")
		if(result != "departed")
			log_game("Mine world: [H.real_name] could not be carried up yet: [result]")
		CHECK_TICK

// TRUE in a mine world: client/New turns guests away (no account, so no
// character that can travel up the shaft).
/proc/mine_world_refuses_guests()
	return istype(map, /obj/map_metadata/nomads/mine)

// Called by client/New before a client joins the world: in a mine, it voids a
// gathered spill before the newcomer can change anything, so the mine stays
// open until it is gathered again.
/proc/mine_world_admit_client(client/C)
	if(!istype(map, /obj/map_metadata/nomads/mine))
		return
	mine_world_admissions++
	if(mine_world_spilled)
		mine_world_spilled = FALSE
		fdel(MINE_SPILL_FILE)
		log_game("Mine world: [C.key] came in after the spill; it is gathered again once nobody is left.")

// A buried ruin's time starts with the first one down (a mine's with its world).
/proc/mine_world_ruin_begins()
	mine_world_opened_at = mine_world_opened()
	var/list/info = ruin_world()
	if(info)
		log_game("Ruin [info["mine"]]: the first one is down; [ruin_tier_minutes(info["flavor"])] minutes before it falls in.")
		mine_world_tell(SPAN_NOTICE("<big>The air is old and still. You have [ruin_tier_minutes(info["flavor"])] minutes before this ruin falls in.</big>"))

/proc/mine_world_check()
	if(!ticker || ticker.current_state != GAME_STATE_PLAYING || persistence_save_in_progress)
		return
	mine_world_timing()
	mine_world_carry_sleepers()
	if(mine_world_occupied())
		if(!mine_world_opened_at)
			mine_world_ruin_begins()
		mine_world_empty_since = 0
		if(mine_world_spilled)
			// Somebody is back (an admin sent them): the spill no longer holds.
			mine_world_spilled = FALSE
			fdel(MINE_SPILL_FILE)
			log_game("Mine world: somebody is inside again; it is not empty.")
		return
	// Gathered only with nobody connected (the host waits for that too); a
	// newcomer voids a gathered spill on admission (mine_world_admit_client).
	if(clients.len)
		return
	if(mine_world_spilled)
		return
	if(!mine_world_empty_since)
		mine_world_empty_since = world.time
		return
	// Falling in, or let fall by the last one up: no wait.
	var/called = mine_world_called_at && world.time - mine_world_called_at < MINE_CALLED_HOLD
	if(!mine_world_closing && !called && world.time - mine_world_empty_since < MINE_EMPTY_WAIT)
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
	var/admissions = mine_world_admissions
	for(var/z = 1 to world.maxz)
		for(var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			for(var/atom/movable/M in T) // any storey: everything in the world is gathered
				mine_world_spill_add(M, items, unrecorded)
			CHECK_TICK
	// Somebody came in while it was gathered (it yields): it is gathered again later.
	if(admissions != mine_world_admissions || clients.len)
		log_game("Mine world: somebody came in while the spill was gathered; it waits.")
		return FALSE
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
		// A built thing's own holder (a torch mount's, a pouch's) is no thing to take: only what it holds.
		if(istype(M, /obj/item/weapon/storage/internal) && !istype(M.loc, /turf))
			for(var/atom/movable/inside in M)
				mine_world_spill_add(inside, items, unrecorded, depth + 1)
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
		if(L.stat != DEAD && (!ishuman(L) || mine_world_character(L)))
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
#undef MINE_OPENED_FILE
#undef MINE_SLEEPER_WAIT
#undef MINE_OPEN_LIMIT
#undef MINE_CALLED_HOLD
