// Away workers, after Pocket Stronghold's. A faction member whose player is
// away and who chose Work (character_away.dm) gets up by day, looks after
// their own needs, and does the faction's work: carries loose goods to its
// stockpiles (faction_stockpiles.dm), farms its fields, fells its woodlots
// (faction_away_jobs.dm), feeds its cats (faction_away_pets.dm) and builds what is
// pegged out for it (faction_away_building.dm), as its work details allow. At night, or when hungry, hurt or cold, they walk
// back to their own bed and sleep as they did before. No language model takes
// part: it is the needs planner of disconnect protection (disconnect_needs.dm)
// with work added.
//
// A worker is an ordinary body in the world. They run from animals and never
// strike back, they can be hurt and robbed, and they lose the protection of a
// sleeper (offline_sleep_protection.dm) while up. They take stairs and ladders
// to lofts and cellars as people do (storey_routes.dm), open only doors they
// could open themselves, shut them again, and stay within AWAY_LEASH tiles of
// their bed, on any storey. Goods near someone who is playing are left alone.
//
// Work ends the moment the player is back in the game, in any land's lobby or
// in the body itself.

#define AWAY_GRACE (2 MINUTES)
#define AWAY_SCAN_DELAY (1 MINUTES)
#define AWAY_MAX_WORKERS 40
#define AWAY_STARTS_PER_SCAN 3
// A town's length. A new building still goes up near its worker's bed (AWAY_SITE_REACH).
#define AWAY_LEASH 60
#define AWAY_SITE_REACH 28
// Stair routes are planned over at most 32 tiles (click_route.dm), so a longer walk goes in legs.
#define AWAY_NEAR 27
#define AWAY_LEG_END 20
// What going up or down a storey counts as when looking for the nearest thing.
#define AWAY_STOREY_STEPS 8
#define AWAY_ROUTE_MAX 60
#define AWAY_SIGHT 10
#define AWAY_NEAR_PLAYER 2
#define AWAY_TILE_ITEMS 5
#define AWAY_GOODS_TIME (15 SECONDS)
#define AWAY_IDLE_TIME (2 MINUTES)
#define AWAY_NEED_DELAY (1 SECOND)
#define AWAY_DOOR_WAIT (3 SECONDS)
// Shares of the full bar: get up above START, eat below MEAL up to FULL, go to bed below STOP.
#define AWAY_START_LEVEL 0.5
#define AWAY_MEAL_LEVEL 0.5
#define AWAY_FULL_LEVEL 0.85
#define AWAY_STOP_LEVEL 0.35
#define AWAY_HEALTHY 0.8
#define AWAY_COLD 295

/mob/living/human/var/tmp/datum/agent_character/disconnect/away/away_worker

/// They got up from their bed to work and are not back in it. Saved, so a body caught out by a restart goes back to bed.
/mob/living/human/var/away_up = FALSE

/// TRUE while this body works for its faction with its player away.
/mob/proc/away_worked()
	return FALSE

/mob/living/human/away_worked()
	return !!away_worker

/datum/agent_character/disconnect/away
	should_save = FALSE
	expires_at = INFINITY
	route_max = AWAY_ROUTE_MAX
	thirsty_at = AWAY_MEAL_LEVEL
	hungry_at = AWAY_MEAL_LEVEL
	var/obj/structure/bed/bed
	var/turf/home // the leash is measured from here
	var/obj/item/haul_load // the goods in hand or being fetched
	var/list/store // the stockpile row the load goes to
	var/obj/item/meal // food or drink taken from a stockpile
	var/carried = 0
	var/settle_at = 0
	var/idle_since = 0
	var/next_settings = 0
	var/allowed = TRUE
	var/thinking = FALSE
	var/old_intent
	var/obj/structure/simple_door/opened_door

// --- Who works, and when --------------------------------------------------------

/// TRUE by day: workers sleep through the night.
/proc/away_work_hours()
	return time_of_day != "Night" && time_of_day != "Dark Night"

/// TRUE when nobody and nothing else has a hold on this body.
/proc/away_body_free(mob/living/human/H, owner)
	if (QDELETED(H) || H.client || H.stat == DEAD || H.persistence_owner_ckey != owner || H.character_picker_waking || H.sleep_sailing)
		return FALSE
	var/account = owner_key_account(owner)
	if (directory[account] || persistence_player_claims[owner] || agent_character_for(H) || agent_control.disconnect_character(H) || agent_control.disconnect_bed_settling?[account] || agent_control.inactive_slot_job_for(H))
		return FALSE
	return !H.travel_held() && !H.region_arrival_pending && !H.event_return_spot_pending && !train_escrow_account_held(owner)

/// TRUE when H stands or lies on open ground or a floor of a building, not aboard or strapped to anything.
/proc/away_on_ground(mob/living/human/H)
	return isturf(H.loc) && !H.aloft_in && !H.riding && !H.riding_mob && !H.driver && !H.driver_vehicle && !craft_at(H.loc) && !(locate(/obj/structure/vehicleparts/frame) in H.loc)

/// TRUE when H is unhurt, well and has at least level of the healthy calorie threshold and water bar.
/proc/away_fit(mob/living/human/H, level)
	if (H.health < H.maxHealth * AWAY_HEALTHY || H.disease || H.on_fire || H.character_slot_body_refusal())
		return FALSE
	return H.calories >= CALORIE_HEALTHY * level && H.water >= H.max_water * level

/// TRUE when H's own choice and their faction's leader both allow work.
/proc/away_choice_allows(mob/living/human/H)
	var/account = character_away_account(H.persistence_owner_ckey)
	return account && character_away_works(account, owner_key_slot(H.persistence_owner_ckey)) && map.faction_away_works(H.civilization)

/// Gets H up for work if they should be working now. Returns the worker, or null.
/proc/away_work_start(mob/living/human/H)
	if (length(H.away_errand))
		return away_travel_resume(H) // faction_away_travel.dm
	var/owner = H.persistence_owner_ckey
	// Left out of bed by a restart: no work, only the way back.
	var/returning = H.away_up && !H.inducedSSD
	if (H.away_worker || !owner || !persistence_owner_valid(owner) || !away_body_free(H, owner) || !(away_on_ground(H) || away_moored_aboard(H)) || H.last_played_realtime > world.realtime - AWAY_GRACE)
		return null
	if (!returning && (!away_work_hours() || !H.civilization || H.civilization == "none" || !length(map.faction_stockpiles(H.civilization)) && !away_travel_allowed(H) || !away_fit(H, AWAY_START_LEVEL)))
		return null
	var/obj/structure/bed/B
	if (H.inducedSSD)
		B = H.character_lobby_assigned_bed(owner)
		if (!B)
			return null
	if (!returning && !away_choice_allows(H))
		return null
	if (!B)
		B = persistence_assigned_return_bed(owner)
		if (B && (B.z != H.z || get_dist(B, H) > AWAY_LEASH))
			B = null
	if (returning && !B)
		H.away_up = FALSE
		return null
	var/datum/agent_character/disconnect/away/W = new
	W.body = H
	W.owner = owner
	W.account = owner_key_account(owner)
	SET_WEAK_ON(W, bed, B)
	W.home = get_turf(B || H)
	W.controller = new
	W.controller.name = "away work"
	W.controller.scripted = TRUE
	if (!returning && !W.find_errand() && !W.choose_work())
		return null
	if (H.inducedSSD)
		if (!H.release_protected_sleep_buckle() || !H.finish_wake_up())
			return null
		H.away_up = TRUE
	H.away_worker = W
	W.old_intent = H.m_intent
	H.m_intent = "walk"
	// A body left awake passes out without its player; at work it does not (ssd_check()).
	H.sleeping = 0
	return W

/datum/agent_character/disconnect/away/still_registered()
	var/mob/living/human/H = body
	return istype(H) && H.away_worker == src

/datum/agent_character/disconnect/away/can_drive(datum/agent_identity/A)
	return A == controller && still_registered() && away_body_free(body, owner) && agent_disconnect_eligible(body, owner)

/datum/agent_character/disconnect/away/refresh_authority()
	return

/datum/agent_character/disconnect/away/discord_link_current(force = FALSE)
	return TRUE

/datum/agent_character/disconnect/away/permits_queue_step(list/step)
	return FALSE

/// Ends the work. The body stays where it is; awake with no player, it passes out as before.
/datum/agent_character/disconnect/away/proc/stop()
	var/mob/living/human/H = body
	if (istype(H) && H.away_worker == src)
		H.away_worker = null
		if (H.m_intent == "walk" && old_intent)
			H.m_intent = old_intent
	SET_WEAK(haul_load, null)
	store = null
	SET_WEAK(meal, null)
	SET_WEAK(tool, null)
	SET_WEAK(seeds, null)
	SET_WEAK(pet_food, null)
	SET_WEAK(stock, null)
	SET_WEAK(spare_stock, null)
	SET_WEAK(chore_item, null)
	SET_WEAK(work_spot, null)
	SET_WEAK(trip_key, null)

/// The player is in the body again: they take over at once and hear what was done. Returns what they hear.
/datum/agent_character/disconnect/away/proc/player_back(mob/living/human/H)
	var/trip = errand_text()
	var/done = done_text()
	var/obj/item/holding = haul_load && haul_load.loc == H ? haul_load : (borrowed && tool && tool.loc == H ? tool : (stock && stock.loc == H ? stock : (pet_food && pet_food.loc == H ? pet_food : (chore_item && chore_item.loc == H ? chore_item : null))))
	stop()
	H.away_up = FALSE
	var/employer = H.civilization && H.civilization != "none" ? H.civilization : "your faction"
	. = "You were up working for [employer] while you were away. [done][holding ? " You are holding \the [holding], which belongs in a stockpile." : ""][trip]"
	to_chat(H, SPAN_NOTICE(.))

// --- Doors on the way -------------------------------------------------------------

/datum/agent_character/disconnect/away/route_step_safe(turf/T, storey = 0)
	var/obj/structure/simple_door/D = T ? storey_locate_at(/obj/structure/simple_door, T, storey) : null
	if (!ship_step_safe(T))
		return FALSE
	if (!D || !D.density)
		return ..() || (!storey && (border_step_safe(T) || ship_deck_free(T)))
	// A locked door stays locked: they could not lock it again from outside.
	return T.z == body.z && (storey || !T.density) && !D.door_lock?.blocks() && D.door_route_passable(body) && !justice_exile_refusal(body, T)

/datum/agent_character/disconnect/away/route_move(turf/T)
	var/turf/from = get_turf(body)
	var/obj/structure/simple_door/D = T ? storey_locate(/obj/structure/simple_door, T, body) : null
	if (D && D.door_swinging_shut())
		// Someone is shutting it: let it finish.
		var/shut_by = world.time + AWAY_DOOR_WAIT
		while (!QDELETED(D) && D.door_swinging_shut() && world.time < shut_by)
			sleep(2)
		if (QDELETED(D) || !route_can_move())
			return FALSE
	if (D && D.density)
		// Walking into it opens it, as for a player. Off the ground a door is opened by hand.
		if (storey_of(body))
			if (!route_can_move() || !route_step_safe(T, storey_of(body)) || !D.Adjacent(body))
				return FALSE
			usr = body
			var/mob/living/human/H = body
			H.use_by_hand(D)
		else
			..()
		var/until = world.time + AWAY_DOOR_WAIT
		while (!QDELETED(D) && D.density && world.time < until)
			sleep(2)
		if (QDELETED(D) || D.density || !route_can_move())
			return FALSE
		SET_WEAK(opened_door, D)
	. = ..()
	// Through a door they opened: shut it behind them.
	if (. && opened_door && from == get_turf(opened_door))
		if (opened_door.state && !opened_door.door_wedge)
			body.last_bumped = 0
			opened_door.TryToSwitchState(body)
		SET_WEAK(opened_door, null)

// --- Goods and stockpiles -----------------------------------------------------------

/// The loose goods that belong in one of faction's stockpiles on level z, on any storey, looked up at most every AWAY_GOODS_TIME.
/obj/map_metadata/proc/faction_haul_goods(faction, z)
	var/list/looked = processes?.away_work?.looked
	var/key = "[faction]|[z]"
	if (looked?[key])
		return looked[key]
	var/list/goods = list()
	var/list/rows = faction_stockpiles(faction)
	for (var/list/row in rows)
		if (row["z"] != z)
			continue
		// What can be seen from the middle of the stockpile, so walls and shut doors hide goods.
		var/turf/middle = locate(round((row["x1"] + row["x2"]) / 2), round((row["y1"] + row["y2"]) / 2), z)
		for (var/obj/item/I in (row["storey"] ? away_storey_items(middle, row["storey"]) : view(AWAY_SIGHT, middle)))
			if (!(I in goods) && storey_of(I) == row["storey"] && away_goods_loose(I) && !faction_stockpile_stored_at(faction, I.loc, row["storey"]) && faction_stockpile_wanted(rows, I, null, z))
				goods += I
		// What was reaped or felled lies in the field or woodlot itself.
		if (!(row["kind"] in faction_work_area_kinds()))
			continue
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			for (var/obj/item/I in storey_contents_at(T, row["storey"]))
				if (!(I in goods) && away_goods_loose(I) && faction_stockpile_wanted(rows, I, null, z))
					goods += I
	if (looked)
		looked[key] = goods
	return goods

/// The items on storey within sight of middle, with nothing up there between them.
/proc/away_storey_items(turf/middle, storey)
	. = list()
	for (var/turf/T in range(AWAY_SIGHT, middle))
		var/seen
		for (var/obj/item/I in storey_contents_at(T, storey))
			if (isnull(seen))
				seen = away_storey_sight(middle, T, storey)
			if (!seen)
				break
			. += I

/// TRUE when storey is open floor all the way from from to T.
/proc/away_storey_sight(turf/from, turf/T, storey)
	var/turf/last = from
	for (var/turf/next in getline(from, T))
		if (next == from)
			continue
		var/obj/structure/loft/floor = loft_at(next, storey)
		if (!floor || loft_wall_on(next, storey) || storey_fitting_edge_blocks(last, next, storey))
			return FALSE
		var/obj/structure/simple_door/D = storey_locate_at(/obj/structure/simple_door, next, storey)
		if (D && D.density)
			return FALSE
		last = next
	return TRUE

/// How far the stairs from A to storey count as when looking for the nearest thing.
/proc/away_stairs_dist(atom/A, storey)
	return abs(storey_of(A) - storey) * AWAY_STOREY_STEPS

/// How far B is from A for choosing the nearest thing, with stairs in between counted.
/proc/away_dist(atom/A, atom/B)
	return get_dist(A, B) + away_stairs_dist(A, storey_of(B))

/// TRUE when I lies free on a floor: not set out on furniture, fixed in place or hidden.
/proc/away_goods_loose(obj/item/I)
	// Off the ground everything is drawn at its storey's own invisibility.
	if (QDELETED(I) || !isturf(I.loc) || I.anchored || I.throwing || (I.invisibility && !I.loft_item) || I.pulledby || I.aloft_in || craft_at(I.loc))
		return FALSE
	// A sealed bale is on its way to somebody.
	var/obj/item/freight_bale/bale = I
	if (istype(bale) && !bale.delivered)
		return FALSE
	for (var/obj/structure/S in storey_contents(I.loc, I))
		if (S.density || istype(S, /obj/structure/table) || istype(S, /obj/structure/bed) || istype(S, /obj/structure/closet) || istype(S, /obj/structure/shelf))
			return FALSE
	return TRUE

/// TRUE when someone who is playing stands close to T.
/proc/away_player_near(turf/T)
	for (var/mob/living/M in range(AWAY_NEAR_PLAYER, T))
		if (M.client || agent_character_for(M))
			return TRUE
	return FALSE

/// TRUE when another worker is after A: goods, a tool, seed, material, a plot, a tree or a peg.
/datum/agent_character/disconnect/away/proc/claimed(atom/A)
	for (var/mob/living/human/H in human_mob_list)
		var/datum/agent_character/disconnect/away/other = H.away_worker
		if (other && other != src && (A in list(other.haul_load, other.meal, other.tool, other.seeds, other.pet_food, other.stock, other.chore_item, other.work_spot)))
			return TRUE
	return FALSE

/// TRUE when A is no farther from home than a worker goes.
/datum/agent_character/disconnect/away/proc/within_leash(atom/A)
	return get_dist(A, home) <= AWAY_LEASH

/// How far from home a worker looks for a place to build.
/datum/agent_character/disconnect/away/proc/site_reach()
	return AWAY_SITE_REACH

/// TRUE when the worker stands on storey of T.
/datum/agent_character/disconnect/away/proc/stands_on(turf/T, storey = 0)
	return T && get_turf(body) == T && storey_of(body) == storey

/// A walk longer than one route can be planned over goes toward its goal first; the next think walks on from there.
/datum/agent_character/disconnect/away/run_short_route(goals, atom/target, obj/structure/bed/bed, storey = 0)
	var/turf/goal = islist(goals) ? (length(goals) ? goals[1] : null) : goals
	var/turf/from = get_turf(body)
	if (!goal || goal.z != from.z || get_dist(from, goal) <= AWAY_NEAR)
		return ..()
	if (storey_of(body))
		return ..(storey_exits(goal), goal, null, 0)
	var/got = run_leg(goal, AWAY_LEG_END) // faction_away_travel.dm
	return isnull(got) || got

/// Open ground near a worker who is up in a loft or down in a cellar, at stair landings toward goal first, to leave the building for.
/datum/agent_character/disconnect/away/proc/storey_exits(turf/goal)
	var/list/out = list()
	var/turf/here = get_turf(body)
	var/s = storey_of(body)
	for (var/obj/structure/loft_stairs/S in range(AWAY_NEAR, here))
		if (QDELETED(S))
			continue
		var/turf/landing = null
		if (s > 0 && !S.from_storey && S.storey <= s)
			landing = get_turf(S)
		else if (s < 0 && !S.storey && S.from_storey >= s)
			landing = S.top_turf()
		if (!landing)
			continue
		for (var/turf/N in list(landing) + cardinal_turfs(landing))
			if (!N || (N in out) || !route_step_safe(N))
				continue
			var/at = out.len + 1
			for (var/i in 1 to out.len)
				if (get_dist(out[i], goal) > get_dist(N, goal))
					at = i
					break
			out.Insert(at, N)
	var/way = get_dir(here, goal) || NORTH
	for (var/angle in list(0, 45, -45, 90, -90, 135, -135, 180))
		var/d = turn(way, angle)
		for (var/r in list(6, 10))
			var/turf/T = locate(here.x + r * (!!(d & EAST) - !!(d & WEST)), here.y + r * (!!(d & NORTH) - !!(d & SOUTH)), here.z)
			if (T && !(T in out) && route_step_safe(T))
				out += T
	if (out.len > 8)
		out.Cut(9)
	return out

/proc/cardinal_turfs(turf/T)
	. = list()
	if (!T)
		return
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (N)
			. += N

/// Tiles of the stockpile that can take I: beside its own kind of stack first, then the emptiest.
/datum/agent_character/disconnect/away/proc/store_tiles(list/row, obj/item/I)
	var/list/tiles = list()
	var/list/score = list()
	for (var/turf/T as anything in faction_stockpile_turfs(row))
		if (get_dist(T, home) > AWAY_LEASH || !route_step_safe(T, row["storey"]) || (!row["storey"] && route_wades(T)))
			continue
		var/count = 0
		var/same = FALSE
		for (var/obj/item/other in storey_contents_at(T, row["storey"]))
			count++
			if (istype(I, /obj/item/stack) && other.type == I.type)
				var/obj/item/stack/S = other
				if (S.amount < S.max_amount)
					same = TRUE
		if (count >= AWAY_TILE_ITEMS && !same)
			continue
		score[T] = same ? -1 : count
		var/at = tiles.len + 1
		for (var/i in 1 to tiles.len)
			if (score[tiles[i]] > score[T])
				at = i
				break
		tiles.Insert(at, T)
		if (same)
			break
	// Trying every tile would plan too many routes.
	if (tiles.len > 4)
		tiles.Cut(5)
	return tiles

/// The stockpile I goes to, or null.
/datum/agent_character/disconnect/away/proc/store_for(obj/item/I)
	var/mob/living/human/H = body
	var/turf/from = get_turf(I) // I may be in hand
	var/best = INFINITY
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] != from.z || !faction_stockpile_takes(row["kind"], I))
			continue
		// A stockpile for this kind of goods comes before one for anything.
		var/dist = get_dist(from, locate(row["x1"], row["y1"], row["z"])) + away_stairs_dist(I, row["storey"]) + (row["kind"] == faction_stockpile_kind_of(I) ? 0 : 1000)
		if (dist < best && length(store_tiles(row, I)))
			best = dist
			. = row

/// Finds the nearest load to carry. Returns TRUE when load and store are set.
/datum/agent_character/disconnect/away/proc/find_job()
	var/mob/living/human/H = body
	SET_WEAK(haul_load, null)
	store = null
	stashing = FALSE
	var/best = INFINITY
	var/obj/item/found
	for (var/obj/item/I in map.faction_haul_goods(H.civilization, H.z))
		var/dist = away_dist(I, H)
		if (dist >= best || !away_goods_loose(I) || get_dist(I, home) > AWAY_LEASH || has_failed(I) || claimed(I) || away_player_near(I.loc))
			continue
		var/list/row = store_for(I)
		if (!row)
			continue
		best = dist
		found = I
		store = row
	SET_WEAK(haul_load, found)
	return !!haul_load

/datum/agent_character/disconnect/away/proc/hand_free()
	var/mob/living/human/H = body
	return !H.get_active_hand() || !H.get_inactive_hand()

/// Walks to I and picks it up. Returns TRUE while it is in hand.
/datum/agent_character/disconnect/away/proc/fetch(obj/item/I)
	var/mob/living/human/H = body
	if (I.loc == H)
		return TRUE
	if (!stands_on(I.loc, storey_of(I)))
		walk_short_route(I.loc, I)
		return FALSE
	if (bring_to_hand(I))
		return TRUE
	note_failed(I)
	return FALSE

/// Carries the load to its stockpile and puts it down there.
/datum/agent_character/disconnect/away/proc/deliver()
	var/mob/living/human/H = body
	var/turf/here = get_turf(H)
	var/list/tiles = store_tiles(store, haul_load)
	if ((here in tiles) && storey_of(H) == store["storey"])
		var/obj/item/stack/S = haul_load
		if (H.unEquip(haul_load) && !QDELETED(S) && S.loc == here)
			if (!stashing)
				carried++
			if (istype(S))
				S.merge_landed_stack(here, S.landing_sequence)
		else
			note_failed(S)
		SET_WEAK(haul_load, null)
		store = null
		return
	if (!tiles.len || has_failed(tiles[1]))
		// Nowhere to put it now: set it down and leave it a while.
		note_failed(haul_load)
		H.unEquip(haul_load)
		SET_WEAK(haul_load, null)
		store = null
		return
	walk_short_route(tiles, tiles[1], null, store["storey"])

/// One piece of work. Returns FALSE when there is nothing to do.
/datum/agent_character/disconnect/away/proc/work()
	var/mob/living/human/H = body
	if (haul_load && haul_load.loc == H)
		deliver()
		return TRUE
	if (haul_load && (!away_goods_loose(haul_load) || has_failed(haul_load) || away_player_near(haul_load.loc)))
		SET_WEAK(haul_load, null)
	if (fetch_errand())
		return TRUE
	if (!choose_work())
		return put_away()
	if (haul_load && haul_load.loc == H) // set aside for what they do next (find_repair())
		return TRUE
	// Hauling comes before a tree, and needs a hand.
	if (work_spot && (task != "fell" || !haul_load))
		work_site()
	else if (hand_free())
		fetch(haul_load)
	else
		SET_WEAK(haul_load, null)
		return put_away()
	return TRUE

// --- Meals from the stockpiles --------------------------------------------------------

/// Takes something to eat or drink from the faction's stockpiles when a bar is low.
/datum/agent_character/disconnect/away/proc/tend_meal()
	var/mob/living/human/H = body
	if (meal && (QDELETED(meal) || has_failed(meal) || (meal.loc != H && !isturf(meal.loc))))
		SET_WEAK(meal, null)
	var/thirsty = H.water < H.max_water * thirsty_at
	var/hungry = H.calories < CALORIE_HEALTHY && H.nutrition < H.max_nutrition * hungry_at
	if (meal && meal.loc == H)
		if (istype(meal, /obj/item/weapon/reagent_containers/food/drinks) ? thirsty : hungry)
			return FALSE // tend_thirst() and tend_hunger() have it in hand
		// Done: what is left goes back to a stockpile.
		thirsty_at = AWAY_MEAL_LEVEL
		hungry_at = AWAY_MEAL_LEVEL
		if (!haul_load || haul_load.loc != H)
			SET_WEAK(haul_load, null)
			stash(meal)
		SET_WEAK(meal, null)
		return FALSE
	if ((!thirsty && !hungry) || !hand_free())
		return FALSE
	if (!meal)
		SET_WEAK(meal, stored_meal(thirsty ? /obj/item/weapon/reagent_containers/food/drinks : /obj/item/weapon/reagent_containers/food/snacks))
		if (!meal && thirsty && hungry)
			SET_WEAK(meal, stored_meal(/obj/item/weapon/reagent_containers/food/snacks))
	if (!meal)
		return FALSE
	if (fetch(meal))
		if (istype(meal, /obj/item/weapon/reagent_containers/food/drinks))
			thirsty_at = AWAY_FULL_LEVEL
		else
			hungry_at = AWAY_FULL_LEVEL
	return TRUE

/// The nearest thing of type that is safe to eat or drink and lies in one of the faction's stockpiles.
/datum/agent_character/disconnect/away/proc/stored_meal(type)
	var/mob/living/human/H = body
	var/best = INFINITY
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["z"] != H.z)
			continue
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			var/dist = get_dist(T, H) + away_stairs_dist(H, row["storey"])
			if (dist >= best || get_dist(T, home) > AWAY_LEASH)
				continue
			for (var/obj/item/I in storey_contents_at(T, row["storey"]))
				if (istype(I, type) && away_goods_loose(I) && consumable(I) && !claimed(I))
					best = dist
					. = I
					break

// --- Back to bed ------------------------------------------------------------------------

/datum/agent_character/disconnect/away/assigned_bed_here()
	return bed && stands_on(bed.loc, storey_of(bed)) && bed_usable() ? bed : null

/datum/agent_character/disconnect/away/visible_assigned_bed()
	return bed && bed_usable() ? bed : null

/// TRUE while the bed they got up from is still theirs and free.
/datum/agent_character/disconnect/away/proc/bed_usable()
	return !QDELETED(bed) && bed.persistence_bed_owner_ckey == owner && bed.valid_character_bed(body)

/// Arriving at the bed starts the ordinary wait before sleep.
/datum/agent_character/disconnect/away/start_bed_settling()
	var/mob/living/human/H = body
	if (!settle_at && assigned_bed_here())
		settle_at = world.time + H.saved_bed_sleep_delay()
	return !!settle_at

/// Goes to bed, or stops working where there is none.
/datum/agent_character/disconnect/away/tend_rest()
	var/mob/living/human/H = body
	if (!bed_usable())
		stop()
		return TRUE
	if (assigned_bed_here())
		if (!settle_at)
			start_bed_settling()
		else if (world.time >= settle_at && !persistence_sleep_transfer_blocked())
			var/obj/structure/bed/B = bed
			stop()
			H.away_up = FALSE
			H.apply_saved_bed_sleep(B, owner)
			H.character_rest_note(TRUE, account, owner_key_slot(owner)) // character_rest.dm
			H.offline_sleep_release_holds()
		return TRUE
	settle_at = 0
	if (!has_failed(bed))
		walk_short_route(get_turf(bed), bed, bed)
	return TRUE

/// TRUE when the working day is over for this body.
/datum/agent_character/disconnect/away/proc/day_over()
	var/mob/living/human/H = body
	if (world.time >= next_settings)
		next_settings = world.time + AWAY_SCAN_DELAY
		allowed = away_choice_allows(H)
	return !allowed || !H.civilization || H.civilization == "none" || !away_work_hours() || H.bodytemperature < AWAY_COLD || !away_fit(H, AWAY_STOP_LEVEL)

// --- The day ------------------------------------------------------------------------------

/// One decision: danger, needs, then work, then bed.
/datum/agent_character/disconnect/away/think()
	set waitfor = FALSE
	if (thinking || route_running || crossing())
		return
	if (busy)
		// Felling, building, drawing water or driving: only danger or the player's return ends it. At the wheel they drive on.
		var/mob/living/simple_animal/hunter = !body.buckled && still_registered() && can_drive(controller) ? away_threat() : null
		if (hunter)
			handle_away_threat(hunter)
		return
	thinking = TRUE
	try
		decide()
	catch (var/exception/E)
		thinking = FALSE
		stop()
		throw E
	thinking = FALSE

/datum/agent_character/disconnect/away/proc/decide()
	var/mob/living/human/H = body
	if (!still_registered())
		return
	if (!away_body_free(H, owner) || H.inducedSSD || !(away_on_ground(H) || on_trip_truck() || H.away_errand_sailing() || plane_aloft() || away_moored_aboard(H)))
		stop()
		return
	// Not up yet, knocked out, or the world is being saved.
	if (!can_drive(controller))
		settle_at = 0
		return
	var/obj/structure/vehicleparts/axis/aircraft/plane = plane_aloft()
	if (plane)
		plane_watch(plane) // faction_away_flying.dm
		return
	// Just over a border at the wheel, turned back at it, or just landed.
	if (H.buckled && on_trip_truck())
		leave_the_wheel(work_spot)
		return
	var/mob/living/simple_animal/threat = away_threat()
	if (threat)
		settle_at = 0
		handle_away_threat(threat)
		return
	if (world.time < next_need_at || !route_can_move())
		return
	next_need_at = world.time + AWAY_NEED_DELAY
	var/obj/structure/hull_tiller/ship = away_moored_aboard(H)
	if (ship)
		settle_at = 0
		work_aboard(ship) // faction_away_repairs.dm
		return
	if (tend_thirst() || tend_hunger() || tend_warmth() || tend_meal() || travel_errand())
		settle_at = 0
		return
	if (day_over())
		// Goods in hand are put away first, unless they need their bed at once.
		if (away_fit(H, AWAY_STOP_LEVEL) && ((haul_load && haul_load.loc == H) || put_away()))
			deliver()
			return
		tend_rest()
		return
	if (work())
		persistence_note_progress()
		idle_since = 0
		settle_at = 0
		return
	if (!idle_since)
		idle_since = world.time
	if (world.time - idle_since >= AWAY_IDLE_TIME)
		tend_rest()

// --- Process configuration (scheduler lives in code/processes/away_work.dm) ---

/proc/away_work_goods_time()
	return AWAY_GOODS_TIME

/proc/away_work_scan_delay()
	return AWAY_SCAN_DELAY

/proc/away_work_starts_cap(working)
	return max(0, min(AWAY_STARTS_PER_SCAN, AWAY_MAX_WORKERS - working))

#undef AWAY_GRACE
#undef AWAY_SCAN_DELAY
#undef AWAY_MAX_WORKERS
#undef AWAY_STARTS_PER_SCAN
#undef AWAY_LEASH
#undef AWAY_SITE_REACH
#undef AWAY_NEAR
#undef AWAY_LEG_END
#undef AWAY_STOREY_STEPS
#undef AWAY_ROUTE_MAX
#undef AWAY_SIGHT
#undef AWAY_NEAR_PLAYER
#undef AWAY_TILE_ITEMS
#undef AWAY_GOODS_TIME
#undef AWAY_IDLE_TIME
#undef AWAY_NEED_DELAY
#undef AWAY_DOOR_WAIT
#undef AWAY_START_LEVEL
#undef AWAY_MEAL_LEVEL
#undef AWAY_FULL_LEVEL
#undef AWAY_STOP_LEVEL
#undef AWAY_HEALTHY
#undef AWAY_COLD
