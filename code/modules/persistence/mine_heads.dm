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
#define MINE_STORE_LISTED 40 // things one look into the store lists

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
		// A buried ruin is no mine: no drift leaves it (ruin_world.dm).
		if(istype(map, /obj/map_metadata/nomads/mine/ruin) || !mine_world() || !underground_depth_of(T.z))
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
	if(ruin_flavor_tier(flavor))
		return "buried ruin"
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
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination;flavor;mine_id;store_json"
	var/flavor = "pit"
	// The mine this head leads into, once its first descent asked for it.
	var/mine_id = null
	// Its entrance store: what the collapses of its mine (and of drifts dug from
	// it) left lying in them, as JSON: mine id = {"generation", "items"}, each
	// item the game's own record. Players only take things out.
	var/store_json = null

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
	var/spent = spent_reason()
	if(spent)
		return spent
	var/list/store = entry["store"]
	if(islist(store) && flavor == "drift")
		return "The drift has fallen in. What it left lies in the entrance store at the mine head up on the surface; once that is emptied the drift can be opened again."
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
	// Whatever its store holds is offered first; while it holds anything of the
	// last collapse, the mine cannot be opened.
	// A drift's store sits at the head of the mine it was dug from, on the surface.
	if(mines_enabled() && flavor != "drift")
		refresh_store()
	if(store_count() && store_menu(user))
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

// -- the entrance store (docs/multi-depth-mining.md) -------------------------

/obj/structure/region_gate/mine_head/proc/held_stores()
	if(!istext(store_json))
		return list()
	var/list/held
	try
		held = json_decode(store_json)
	catch
		held = null
	return islist(held) ? held : list()

/obj/structure/region_gate/mine_head/proc/keep_stores(list/held)
	store_json = length(held) ? json_encode(held) : null

/obj/structure/region_gate/mine_head/proc/store_count()
	. = 0
	var/list/held = held_stores()
	for(var/id in held)
		var/list/store = held[id]
		var/list/items = islist(store) ? store["items"] : null
		. += length(items)

// TRUE when the mine id is this head's mine or a drift dug from it, at any remove.
/obj/structure/region_gate/mine_head/proc/store_belongs(id, list/mines)
	for(var/step = 1 to 8)
		if(!istext(id))
			return FALSE
		if(id == mine_id)
			return TRUE
		var/list/entry = mines[id]
		id = islist(entry) ? entry["parent"] : null
	return FALSE

// Takes in what the coordinator says the collapses left, once each
// generation: the coordinator keeps its copy until this head says it is empty,
// so a world that never saved the store takes it in again after a reload.
// Leftovers of an earlier generation stay with the new one.
/obj/structure/region_gate/mine_head/proc/refresh_store()
	if(!mine_id)
		return
	var/list/mines = mine_heads_mines()
	var/list/held = held_stores()
	var/changed = FALSE
	for(var/id in mines)
		var/list/entry = mines[id]
		var/list/store = islist(entry) ? entry["store"] : null
		if(!islist(store) || !store_belongs(id, mines))
			continue
		var/list/mine = held[id]
		if(islist(mine) && mine["generation"] == store["generation"])
			continue
		var/list/answer = transfer_bridge.request("/mine/store", list("mine" = id))
		var/list/result = answer && answer["ok"] && islist(answer["result"]) ? answer["result"]["store"] : null
		if(!islist(result) || result["generation"] != store["generation"] || !islist(result["items"]))
			continue
		var/list/items = islist(mine) && islist(mine["items"]) ? mine["items"] : list()
		held[id] = list("generation" = result["generation"], "items" = items + result["items"])
		changed = TRUE
		log_game("Mine heads: the store of [id] at [x],[y],[z] took in [length(result["items"])] thing\s from generation [result["generation"]].")
	if(changed)
		keep_stores(held)

/proc/mine_store_entry_name(list/item)
	var/kind = islist(item) ? item["kind"] : null
	var/amount = islist(item) ? item["amount"] : null
	if(!istext(kind))
		return "something"
	var/path
	var/list/R
	if(copytext(kind, 1, 6) == "gear:")
		R = region_travel_gear_record(kind)
	else if(copytext(kind, 1, 5) == "bag:")
		R = region_travel_bag_record(kind)
	else if(copytext(kind, 1, 6) == "item:")
		R = region_travel_generic_record(kind)
	else if(copytext(kind, 1, 7) == "round:")
		path = region_travel_round_path(kind)
	else
		path = region_travel_item_path(kind, amount)
	if(islist(R))
		path = text2path(R["t"])
	if(!ispath(path, /atom))
		return "something"
	var/atom/A = path
	return isnum(amount) && amount > 1 ? "[initial(A.name)] ([amount])" : "[initial(A.name)]"

// Builds one stored thing at T. Returns it, or null when it cannot be made.
/proc/mine_store_make(list/item, turf/T)
	if(!islist(item) || !region_travel_worn_valid(item["kind"], item["amount"]))
		return null
	return region_travel_make_worn(item["kind"], item["amount"], T)

// The store's menu. TRUE when the user dealt with it (took something or left),
// FALSE to go on to the shaft.
/obj/structure/region_gate/mine_head/proc/store_menu(mob/living/human/user)
	var/count = store_count()
	var/list/options = list("Take something", "Take everything", "Leave it")
	if(!mines_enabled() || mine_entry()?["store"] == null)
		options.Insert(3, "Climb down")
	var/choice = WWinput(user, store_prompt(count), "Entrance store", "Take something", options)
	if(choice == "Climb down")
		return FALSE
	if(!Adjacent(user) || user.stat != CONSCIOUS || QDELETED(src))
		return TRUE
	if(choice == "Take everything")
		take_everything(user)
	else if(choice == "Take something")
		take_one(user)
	return TRUE

/obj/structure/region_gate/mine_head/proc/take_one(mob/living/human/user)
	var/list/held = held_stores()
	var/list/labels = list()
	var/list/where = list()
	for(var/id in held)
		var/list/store = held[id]
		var/list/items = islist(store) ? store["items"] : null
		for(var/i = 1 to length(items))
			if(labels.len >= MINE_STORE_LISTED)
				break
			var/label = "[labels.len + 1]. [mine_store_entry_name(items[i])]"
			labels += label
			where[label] = list(id, i, items[i])
	if(!labels.len)
		return
	labels += "Cancel"
	var/choice = WWinput(user, "What do you take out?", "Entrance store", "Cancel", labels)
	var/list/pick = where[choice]
	if(!pick || !Adjacent(user) || user.stat != CONSCIOUS || QDELETED(src))
		return
	// The menu slept: it is taken only if it is still there.
	held = held_stores()
	var/list/store = held[pick[1]]
	var/list/items = islist(store) ? store["items"] : null
	if(length(items) < pick[2] || json_encode(items[pick[2]]) != json_encode(pick[3]))
		to_chat(user, SPAN_WARNING("Somebody else took that."))
		return
	items.Cut(pick[2], pick[2] + 1)
	var/obj/item/I = mine_store_make(pick[3], get_turf(user))
	keep_stores(held)
	if(I)
		user.put_in_hands(I)
		to_chat(user, SPAN_NOTICE("You take [I] out of the entrance store."))
	else
		log_game("Mine heads: [key_name(user)] found a stored thing of [pick[1]] that cannot be made here: [json_encode(pick[3])].")
		to_chat(user, SPAN_WARNING("It has rotted away to nothing."))
	empty_stores(user)

/obj/structure/region_gate/mine_head/proc/take_everything(mob/living/human/user)
	var/list/held = held_stores()
	var/turf/T = get_turf(src)
	var/made = 0
	keep_stores(list())
	for(var/id in held)
		var/list/store = held[id]
		var/list/items = islist(store) ? store["items"] : null
		held[id] = list("generation" = store["generation"], "items" = list())
		for(var/list/item in items)
			if(mine_store_make(item, T))
				made++
			else
				log_game("Mine heads: a stored thing of [id] cannot be made here: [json_encode(item)].")
			CHECK_TICK
	keep_stores(held)
	user.visible_message(SPAN_NOTICE("[user] empties the entrance store of [src]."), SPAN_NOTICE("You take everything out of the entrance store: [made] thing\s."))
	log_game("Mine heads: [key_name(user)] emptied the store at [x],[y],[z] ([made] things).")
	empty_stores(user)

// A store taken out to the last thing tells the coordinator, so its mine may form again.
/obj/structure/region_gate/mine_head/proc/empty_stores(mob/living/human/user)
	var/list/held = held_stores()
	for(var/id in held.Copy())
		var/list/store = held[id]
		if(!islist(store) || length(store["items"]))
			continue
		var/list/outcome = mine_heads_ask(list("op" = "emptied", "actor" = user.ckey, "mine" = id, "generation" = store["generation"]))
		if(!islist(outcome))
			continue // no word yet: the next look tries again
		held = held_stores()
		held -= id
		keep_stores(held)
		if(outcome[2])
			log_game("Mine heads: the coordinator answered the empty store of [id]: [outcome[2]]")
	mine_heads_read()

/obj/structure/region_gate/mine_head/proc/store_prompt(count)
	return "The entrance store holds [count] thing\s the mine left when it fell in. Take them out; the mine forms again once it is empty."

// Why this head can never be climbed down again (an explored ruin: ruin_maps.dm), or null.
/obj/structure/region_gate/mine_head/proc/spent_reason()
	return null

// What the first descent asks the coordinator for (op dig), standing at T.
/obj/structure/region_gate/mine_head/proc/dig_request(mob/living/human/user, turf/T)
	var/depth = mine_head_depth(T)
	. = list("op" = "dig", "actor" = user.ckey, "flavor" = flavor, "head" = list("x" = T.x, "y" = T.y, "depth" = depth),
		"top_depth" = flavor == "deep" ? depth + 1 : max(depth, 1))
	if(flavor == "drift")
		var/list/info = mine_world()
		.["parent"] = info ? info["mine"] : null
	else
		.["origin_map"] = map.ID

// What the first descent is asked to confirm.
/obj/structure/region_gate/mine_head/proc/open_prompt()
	return "Open a new [mine_head_flavor_name(flavor)] here? It is its own small world: it forms now, falls in once nobody is left inside, and forms afresh with new rock the next time it is opened. Each account opens one new mine every three hours."

// TRUE when climbing down must first ask for the mine: its first descent, or
// a mine with no world (fallen in with an empty store, or one that could not form).
/obj/structure/region_gate/mine_head/proc/needs_opening()
	if(!mine_id)
		return TRUE
	var/list/entry = mine_entry()
	if(!entry || islist(entry["store"]) || spent_reason())
		return FALSE
	var/list/trip = entry["trip"]
	return !islist(trip) || trip["state"] == "REFUSED"

// Asks the coordinator to dig this head's mine (its first descent) or to open
// it again. Returns why it cannot be, or null once the mine is open or opening.
/obj/structure/region_gate/mine_head/proc/open_mine(mob/living/human/user)
	var/turf/T = get_turf(src)
	var/list/body
	if(!mine_id)
		if(player_alert(user, open_prompt(), name, list("Open it", "Not now")) != "Open it")
			return "You leave the shaft for now."
		body = dig_request(user, T)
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
#undef MINE_STORE_LISTED
