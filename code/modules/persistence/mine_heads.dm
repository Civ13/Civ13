// Mine heads (docs/multi-depth-mining.md, phase 3): where a land's players go
// down into a small mine, a world of its own in an expedition slot.
//
// A head is dug with a shovel (Dig > Tunnel) where its flavor allows:
//
// - pit mine head: on the open surface; its floors are depths 1 and 2.
// - deep shaft head: on the land's lowest underground level; the next four depths.
// - drift mouth: in a mine world, beside its bedrock rim; that floor's depth.
//
// The first descent asks the coordinator for the mine (tools/transfer_storage/
// mine_service.py, op dig); every descent after asks it to open the mine when
// it has no world (op open). The coordinator gives the mine a slot and says
// when its world is up; the trip down is then an ordinary region trip, and
// the way up (mine_world.dm) brings travellers back to this head.
//
// Nothing here runs unless the host turned mines on (group option mines).

#define MINE_HEAD_TIMBER 10 // wood planks a head takes
#define MINE_HEAD_DIG_TIME 600
#define MINE_HEAD_SPACING_PIT 15
#define MINE_HEAD_SPACING 30
#define MINE_ASK_WAIT 40 // the coordinator's answer is waited for this many seconds
#define MINE_READ_EVERY 50 // a world rereads its mines at most this often (deciseconds)

var/global/list/mine_heads_known = null // the agent's /mines result, decoded
var/global/mine_heads_read_at = 0

/proc/mines_enabled()
	return shard_group && shard_group.enabled && shard_group.mines && transfer_bridge && transfer_bridge.enabled()

// This land's mines as the coordinator last sent them: mine id = its entry
// (flavor, head, generation, store, trip). Read again when older than
// MINE_READ_EVERY, or when fresh is TRUE.
/proc/mine_heads_mines(fresh = FALSE)
	if(fresh || isnull(mine_heads_known) || world.time - mine_heads_read_at > MINE_READ_EVERY)
		mine_heads_read()
	return islist(mine_heads_known) && islist(mine_heads_known["mines"]) ? mine_heads_known["mines"] : list()

/proc/mine_heads_read()
	if(!mines_enabled())
		return FALSE
	var/list/answer = transfer_bridge.request("/mines", list())
	if(!answer || !answer["ok"] || !islist(answer["result"]))
		return FALSE
	mine_heads_known = answer["result"]
	mine_heads_read_at = world.time
	return TRUE

// Asks the coordinator (through the agent) and waits for its outcome: a list
// of the mine and why it was refused (null when it was not), or text when no
// answer came.
/proc/mine_heads_ask(list/body)
	var/list/answer = transfer_bridge.request("/mine/request", body)
	if(!islist(answer))
		return "No word reaches the mine crews right now. Try again in a minute."
	if(!answer["ok"] || !islist(answer["result"]) || !isnum(answer["result"]["id"]))
		return "The mine crews did not understand that[istext(answer["error"]) ? ": [answer["error"]]" : ""]."
	var/id = answer["result"]["id"]
	var/deadline = world.time + MINE_ASK_WAIT * 10
	while(world.time < deadline)
		sleep(20)
		if(!mine_heads_read())
			continue
		for(var/list/result in mine_heads_known["results"])
			if(!islist(result) || result["id"] != id)
				continue
			transfer_bridge.request("/mine/seen", list("ids" = list(id)))
			return list(result["mine"], result["text"])
	return "The mine crews have not answered yet. Try again in a minute."

// The level a head stands on, counted the way the mine records count it: 0
// for the surface, 1 for the first level under it... In a mine world, its
// true depth below the land's surface.
/proc/mine_head_depth(turf/T)
	var/floor = underground_depth_of(T.z)
	return map ? map.underground_true_depth(floor) : floor

// The flavor of mine head that may be dug at T, or null.
/proc/mine_head_flavor_at(turf/T)
	if(!isturf(T) || !map || !shard_group.enabled)
		return null
	if(istype(map, /obj/map_metadata/nomads/mine))
		if(!mine_world() || !underground_depth_of(T.z))
			return null
		// Beside the bedrock rim of a mine floor.
		if(T.x == 2 || T.y == 2 || T.x == world.maxx - 1 || T.y == world.maxy - 1)
			return "drift"
		return null
	if(shard_group.kind == "EXPEDITION")
		return null
	var/depth = underground_depth_of(T.z)
	if(!depth)
		return T.z == underground_surface_z() ? "pit" : null
	return depth == underground_depth_limit() && depth + 4 <= 8 ? "deep" : null

/proc/mine_head_flavor_name(flavor)
	switch(flavor)
		if("pit") return "pit mine"
		if("deep") return "deep shaft"
		if("drift") return "drift"
	return "mine"

// Why a head cannot be dug at T, or null.
/proc/mine_head_site_problem(turf/T, flavor)
	if(!istype(T, /turf/floor) || !T.is_diggable || T.density)
		return "You cannot dig a mine head here."
	for(var/obj/O in T)
		if(O.density || istype(O, /obj/structure))
			return "There is something in the way here."
	if(istype(get_area(T), /area/caribbean/no_mans_land))
		return "You cannot dig a mine head here."
	var/spacing = flavor == "pit" ? MINE_HEAD_SPACING_PIT : MINE_HEAD_SPACING
	for(var/obj/structure/region_gate/mine_head/other in region_gates)
		if(QDELETED(other) || other.z != T.z)
			continue
		if(get_dist(other, T) < max(spacing, other.flavor == "pit" ? MINE_HEAD_SPACING_PIT : MINE_HEAD_SPACING))
			return "Another mine head stands too close. Dig at least [spacing] paces from it."
	return null

/proc/mine_head_timber(mob/living/human/user)
	for(var/obj/item/stack/material/wood/W in list(user.l_hand, user.r_hand))
		if(W.amount >= MINE_HEAD_TIMBER)
			return W
	return null

// Offered first when somebody digs a tunnel (dug_underground_tunnel) where a
// mine head may be dug. TRUE when it took the dig, FALSE to dig a tunnel.
/proc/mine_head_dig_offer(mob/living/human/user)
	if(!mines_enabled())
		return FALSE
	var/turf/here = get_turf(user)
	var/flavor = mine_head_flavor_at(here)
	if(!flavor)
		return FALSE
	var/kind = mine_head_flavor_name(flavor)
	var/choice = WWinput(user, "Dig a tunnel, or sink the head of a [kind]? A mine head takes [MINE_HEAD_TIMBER] wood planks for its timbering; the mine is its own small world, formed afresh each time it is opened.", "Digging", "Tunnel", list("Tunnel", "Mine head", "Cancel"))
	if(choice == "Tunnel")
		return FALSE
	if(choice != "Mine head" || get_turf(user) != here)
		return TRUE
	var/problem = mine_head_site_problem(here, flavor)
	if(!problem && !mine_head_timber(user))
		problem = "You need [MINE_HEAD_TIMBER] wood planks in hand to timber the shaft."
	if(problem)
		to_chat(user, SPAN_WARNING(problem))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts sinking a timbered shaft."), SPAN_NOTICE("You start sinking the head of a [kind]."))
	if(!do_after(user, dug_underground_dig_time(user, MINE_HEAD_DIG_TIME), here) || get_turf(user) != here)
		return TRUE
	var/obj/item/stack/material/wood/W = mine_head_timber(user)
	problem = mine_head_site_problem(here, flavor) || (W ? null : "You need [MINE_HEAD_TIMBER] wood planks in hand to timber the shaft.")
	if(problem)
		to_chat(user, SPAN_WARNING(problem))
		return TRUE
	W.use(MINE_HEAD_TIMBER)
	var/obj/structure/region_gate/mine_head/head = new(here)
	head.set_flavor(flavor)
	user.visible_message(SPAN_NOTICE("[user] finishes the head of a [kind]."), SPAN_NOTICE("You finish the head of a [kind]. Climb down to open the mine."))
	log_game("Mine heads: [key_name(user)] dug a [flavor] head at [here.x],[here.y],[here.z].")
	dug_underground_finish(user)
	return TRUE

/obj/structure/region_gate/mine_head
	name = "mine head"
	desc = "A timbered shaft leading down into a mine."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "ladderdown_wood"
	crushable = FALSE
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination;flavor;mine_id"
	var/flavor = "pit"
	// The mine this head leads into, once its first descent asked for it.
	var/mine_id = null

/obj/structure/region_gate/mine_head/proc/set_flavor(new_flavor)
	flavor = new_flavor
	switch(flavor)
		if("pit") name = "pit mine head"
		if("deep") name = "deep shaft head"
		if("drift") name = "drift mouth"

/obj/structure/region_gate/mine_head/ex_act(severity)
	return

// Travellers in general arrive at trails; only those coming up this shaft come out here.
/obj/structure/region_gate/mine_head/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/mine_head/expedition_trip()
	return TRUE

/obj/structure/region_gate/mine_head/travel_extra(mob/living/human/H)
	return list("mine" = list(mine_id, "down"))

// The mine's entry as the coordinator last sent it, or null.
/obj/structure/region_gate/mine_head/proc/mine_entry(fresh = FALSE)
	if(!mine_id)
		return null
	var/list/mines = mine_heads_mines(fresh)
	return islist(mines[mine_id]) ? mines[mine_id] : null

// What the head says about its mine: null when the way down is open now.
/obj/structure/region_gate/mine_head/closed_reason()
	if(!mines_enabled())
		return "The shaft is boarded over. Nobody works the mines yet."
	if(!mine_id)
		return "Nobody has gone down yet. The first to climb down opens the mine."
	var/list/entry = mine_entry()
	if(!entry)
		return "No word comes up the shaft. Try again in a minute."
	var/list/store = entry["store"]
	if(islist(store))
		return "The mine has fallen in. Its entrance store holds [store["items"]] thing\s left in it; once they are all taken out the mine can be opened again."
	var/list/trip = entry["trip"]
	if(!islist(trip))
		return "The mine has fallen in. Climb down to open it again: it forms afresh."
	switch(trip["state"])
		if("ASSIGNED")
			return "The mine crews are opening the mine. It takes a few minutes; try again soon."
		if("CLOSING")
			return "Nobody is left down there and the mine is falling in. Its entrance store opens once it has."
		if("REFUSED")
			return "The mine could not be opened[istext(trip["reason"]) ? ": [trip["reason"]]" : ""]. Climb down to try again."
	if(trip["state"] != "READY" || !istext(trip["region"]))
		return "No word comes up the shaft. Try again in a minute."
	destination = trip["region"]
	return ..()

/obj/structure/region_gate/mine_head/destination_name()
	return "the [mine_head_flavor_name(flavor)]"

/obj/structure/region_gate/mine_head/examine(mob/user)
	if(mine_id)
		to_chat(user, SPAN_NOTICE("It leads down into [mine_id]."))
	..()

/obj/structure/region_gate/mine_head/attack_hand(mob/living/human/user)
	if(!istype(user) || !user.client)
		return
	if(busy)
		to_chat(user, SPAN_NOTICE("Word is already on its way down the shaft. Wait a moment."))
		return
	if(mines_enabled() && needs_opening())
		var/refused = open_mine(user)
		if(refused)
			to_chat(user, SPAN_WARNING(refused))
			return
	var/reason = closed_reason()
	if(reason)
		to_chat(user, SPAN_NOTICE(reason))
		return
	travel(user)

// TRUE when climbing down must first ask for the mine: its first descent, or
// a mine with no world (fallen in with an empty store, or one that could not form).
/obj/structure/region_gate/mine_head/proc/needs_opening()
	if(!mine_id)
		return TRUE
	var/list/entry = mine_entry()
	if(!entry || islist(entry["store"]))
		return FALSE
	var/list/trip = entry["trip"]
	return !islist(trip) || trip["state"] == "REFUSED"

// Asks the coordinator to dig this head's mine (its first descent) or to open
// it again. Returns why it cannot be, or null once the mine is open or opening.
/obj/structure/region_gate/mine_head/proc/open_mine(mob/living/human/user)
	var/turf/T = get_turf(src)
	var/list/body
	if(!mine_id)
		if(player_alert(user, "Open a new [mine_head_flavor_name(flavor)] here? It is its own small world: it forms now, falls in once nobody is left inside, and forms afresh with new rock the next time it is opened. Each account opens one new mine every three hours.", "Mine head", list("Open it", "Not now")) != "Open it")
			return "You leave the shaft for now."
		var/depth = mine_head_depth(T)
		body = list("op" = "dig", "actor" = user.ckey, "flavor" = flavor, "head" = list("x" = T.x, "y" = T.y, "depth" = depth),
			"top_depth" = flavor == "deep" ? depth + 1 : max(depth, 1))
		if(flavor == "drift")
			var/list/info = mine_world()
			body["parent"] = info ? info["mine"] : null
		else
			body["origin_map"] = map.ID
	else
		body = list("op" = "open", "actor" = user.ckey, "mine" = mine_id)
	busy = TRUE
	to_chat(user, SPAN_NOTICE("You call down the shaft for the mine crews."))
	var/list/outcome = mine_heads_ask(body)
	busy = FALSE
	if(QDELETED(src))
		return "The shaft is gone."
	if(!islist(outcome))
		return outcome
	if(!mine_id && istext(outcome[1]))
		mine_id = outcome[1]
		log_game("Mine heads: [key_name(user)] opened [mine_id], a [flavor] mine, at [x],[y],[z].")
	mine_heads_read()
	return outcome[2]

// A traveller coming up from a mine comes out at its head, or the nearest
// safe floor within reach of where it stood. Null for every other trip.
/proc/mine_trip_arrival_turf(list/P, incoming)
	var/list/M = islist(P) ? P["mine"] : null
	if(!incoming || !islist(M) || !(M.len in list(2, 3)) || M[2] != "up")
		return null
	var/list/ids = list(M[1])
	if(M.len == 3)
		ids += M[3] // a drift's parent: its head stands on this land when the drift's does not
	for(var/id in ids)
		if(!istext(id))
			continue
		for(var/obj/structure/region_gate/mine_head/head in region_gates)
			if(head.mine_id == id && !QDELETED(head) && isturf(head.loc))
				return region_admin_send_near(head.loc)
		var/list/mines = mine_heads_mines()
		var/list/entry = mines[id]
		var/list/at = islist(entry) ? entry["head"] : null
		if(!islist(at) || !isnum(at["x"]) || !isnum(at["y"]))
			continue
		for(var/z = 1 to world.maxz)
			if(mine_head_depth(locate(1, 1, z)) == at["depth"] && (at["depth"] || z == underground_surface_z()))
				var/turf/near = region_admin_send_near(locate(at["x"], at["y"], z))
				if(near)
					return near
	return null

#undef MINE_HEAD_TIMBER
#undef MINE_HEAD_DIG_TIME
#undef MINE_HEAD_SPACING_PIT
#undef MINE_HEAD_SPACING
#undef MINE_ASK_WAIT
#undef MINE_READ_EVERY
