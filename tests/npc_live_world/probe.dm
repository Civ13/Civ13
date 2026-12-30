// Away workers in a whole world, included by tests/npc_live_world/run.py, never by
// the game DME. Unlike the other away probes nothing here calls think(): the game's
// own process finds the sleepers, wakes them and drives them on the real map.
#define LIVE_WORKERS 8
#define LIVE_GOODS 4

var/global/datum/npc_live_probe/npc_live_probe = new

/datum/npc_live_probe
	var/stage = "work"
	var/failures = 0
	var/list/checks = list()
	var/list/facts = list()
	var/list/errors = list()

/datum/npc_live_probe/New()
	// As in tests/natural_bootstrap: a probe build on Linux stops global_init early.
	if (!length(all_species))
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	spawn(10)
		drive()

/datum/npc_live_probe/proc/check(condition, label)
	if (!condition)
		failures++
	checks += "[condition ? "PASS" : "FAIL"]: [label]"
	world.log << checks[checks.len]

/datum/npc_live_probe/proc/need(condition, label)
	if (!condition)
		throw EXCEPTION(label)

/datum/npc_live_probe/proc/wait_until(datum/callback/done, time, label)
	var/until = world.time + time
	while (!done.Invoke())
		need(world.time < until, label)
		sleep(10)

/datum/npc_live_probe/proc/ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/npc_live_probe/proc/restored()
	return isnull(persistence_startup_recovery_status) && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required

/datum/npc_live_probe/proc/playing()
	return ticker.current_state == GAME_STATE_PLAYING

/datum/npc_live_probe/proc/drive()
	stage = world.params["stage"] || "work"
	try
		wait_until(CALLBACK(src, PROC_REF(ready)), 30 MINUTES, "the scheduler never came up")
		if (text2num(world.params["restored"]))
			sleep(100)
			wait_until(CALLBACK(src, PROC_REF(restored)), 60 MINUTES, "the save never finished restoring: [persistence_startup_recovery_status]")
		ticker.admin_started = TRUE
		ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
		wait_until(CALLBACK(src, PROC_REF(playing)), 10 MINUTES, "the round never started")
		if (stage == "work")
			run_work()
		else
			run_resume()
	catch (var/exception/E)
		check(FALSE, "[E.name] ([E.file]:[E.line])")
	facts["process_ran"] = processes?.away_work?.times_run()
	text2file(json_encode(list("stage" = stage, "failures" = failures, "checks" = checks, "facts" = facts)), "result-[stage].json")
	world.log << "live probe [stage]: [failures] failures"
	sleep(5)
	del(world)

/process/away_work/proc/times_run()
	return next_scan > 0

// ---------------------------------------------------------------- setting them to work

/// Why the sleeper H cannot be used, or null.
/datum/npc_live_probe/proc/sleeper_refusal(mob/living/human/H)
	var/owner = H.persistence_owner_ckey
	if (!owner || !persistence_owner_valid(owner) || !character_away_account(owner))
		return "no player"
	if (H.stat == DEAD)
		return "dead"
	if (!H.inducedSSD)
		return "not asleep in a bed"
	if (!H.character_lobby_assigned_bed(owner))
		return "no bed of their own"
	if (!isturf(H.loc))
		return "not on the ground"
	if (storey_of(H))
		return "on another storey"
	return null

/// What away_body_free() holds against H.
/datum/npc_live_probe/proc/hold_reason(mob/living/human/H)
	var/owner = H.persistence_owner_ckey
	if (persistence_player_claims[owner])
		return "claimed"
	if (H.region_arrival_pending)
		return "arrival pending"
	if (H.event_return_spot_pending)
		return "event return pending"
	if (H.travel_held())
		return "travel hold"
	if (train_escrow_account_held(owner))
		return "train escrow"
	if (agent_control.inactive_slot_job_for(H))
		return "inactive job"
	return "other"

/// A clear walkable patch near H's bed for a stockpile, or null.
/datum/npc_live_probe/proc/store_place(mob/living/human/H)
	var/turf/from = get_turf(H)
	for (var/r in 4 to 16)
		for (var/turf/T in range(r, from) - range(r - 1, from))
			var/good = TRUE
			for (var/turf/near in block(T, locate(min(world.maxx, T.x + 1), min(world.maxy, T.y + 1), T.z)))
				if (!clear_ground(near, H))
					good = FALSE
			if (good && way_between(H, from, T))
				return T
	return null

/datum/npc_live_probe/proc/clear_ground(turf/T, mob/living/human/H)
	if (!T || T.density || click_route_hazard_turf(T) || flood_band_at(T) || !persistence_character_turf_safe(T, H) || map.faction_stockpile_at(H.civilization, T))
		return FALSE
	for (var/atom/movable/A in T)
		if (A.density || isobj(A) && !istype(A, /obj/structure/wild))
			return FALSE
	return TRUE

/datum/npc_live_probe/proc/way_between(mob/living/human/H, turf/from, turf/goal)
	var/list/path = click_route_plan(H, from, goal)
	return islist(path) && path.len && path.len < 40 && path[path.len] == goal

/datum/npc_live_probe/proc/run_work()
	time_of_day = "Morning"
	var/list/refused = list()
	var/list/chosen = list()
	for (var/mob/living/human/H in human_mob_list)
		var/why = sleeper_refusal(H)
		if (why)
			refused[why]++
			continue
		if (chosen.len >= LIVE_WORKERS)
			refused["not needed"]++
			continue
		if (!away_body_free(H, H.persistence_owner_ckey))
			refused["held: [hold_reason(H)]"]++
			continue
		if (H.health < H.maxHealth * 0.8 || H.disease || H.character_slot_body_refusal())
			refused["hurt or ill"]++
			continue
		if (!H.civilization || H.civilization == "none")
			H.civilization = "Live Test Hands"
		var/turf/T = store_place(H)
		if (!T || !map.add_faction_stockpile(H.civilization, "Live test [chosen.len + 1]", "wood", T.x, T.y, T.z, 2, 2))
			refused["no room for a stockpile"]++
			continue
		H.nutrition = H.max_nutrition
		H.calories = max(H.calories, CALORIE_HEALTHY)
		H.water = H.max_water
		H.last_played_realtime = 0
		var/owner = H.persistence_owner_ckey
		character_away_choose(character_away_account(owner), owner_key_slot(owner), TRUE)
		var/list/goods = list()
		for (var/turf/G in shuffle(range(9, T)))
			if (goods.len >= LIVE_GOODS)
				break
			if (get_dist(G, T) < 4 || !clear_ground(G, H) || !(G in view(9, T)) || !way_between(H, T, G))
				continue
			var/obj/item/stack/material/wood/W = new(G)
			W.amount = 3
			goods += W
		chosen[H] = goods
	if (!chosen.len && !text2num(world.params["restored"]))
		make_hands(chosen)
	facts["sleepers_refused"] = refused
	facts["set_to_work"] = chosen.len
	need(chosen.len, "nobody could be set to work")
	var/list/up = list()
	var/list/spots = list() // worker -> tiles they stood on
	var/list/doing = list() // worker -> what they were at, and for how many looks
	var/until = world.time + 12 MINUTES
	while (world.time < until)
		sleep(10)
		var/left = 0
		for (var/mob/living/human/H in chosen)
			if (H.away_worker)
				up[H] = max(up[H], H.away_worker.carried)
				if (!spots[H])
					spots[H] = list()
					doing[H] = list()
				spots[H] |= get_turf(H)
				doing[H]["[H.away_worker.haul_load ? "hauling" : (H.away_worker.task || "no job")][H.away_worker.route_running ? ", walking" : ""]"]++
			for (var/obj/item/I in chosen[H])
				if (!QDELETED(I) && !map.faction_stockpile_at(H.civilization, get_turf(I)))
					left++
		if (!left)
			break
	var/list/rows = list()
	var/n = 0
	for (var/mob/living/human/H in chosen)
		n++
		var/away = 0
		for (var/obj/item/I in chosen[H])
			if (!QDELETED(I) && !map.faction_stockpile_at(H.civilization, get_turf(I)))
				away++
		rows += list(list("worker" = n, "got_up" = (H in up), "loads" = up[H], "goods" = length(chosen[H]), "left_lying" = away, "tiles" = length(spots[H]), "doing" = doing[H], "why" = H.away_worker ? "still up" : start_refusal(H)))
	facts["workers"] = rows
	check(up.len == chosen.len, "[up.len] of [chosen.len] sleepers got up by themselves")
	var/total = 0
	for (var/mob/living/human/H in up)
		total += up[H]
	check(total > 0, "they carried [total] loads to stockpiles")
	// Saved while they are up: more goods, so that they are.
	for (var/mob/living/human/H in chosen)
		H.nutrition = H.max_nutrition
		H.calories = max(H.calories, CALORIE_HEALTHY)
		H.water = H.max_water
	var/list/kept = list()
	for (var/mob/living/human/H in chosen)
		kept += H.persistence_owner_ckey
	fdel("chosen.json")
	text2file(json_encode(kept), "chosen.json")
	var/still = 0
	for (var/mob/living/human/H in chosen)
		if (H.away_up)
			still++
	facts["up_at_save"] = still
	check(ticker.savemap(), "the world is saved while they work [map_storage.last_error]")

/// The first rule that keeps H from getting up, for the report.
/datum/npc_live_probe/proc/start_refusal(mob/living/human/H)
	if (!away_body_free(H, H.persistence_owner_ckey))
		return "body not free"
	if (!away_on_ground(H))
		return "not on open ground"
	if (!away_fit(H, 0.5))
		return "not fit: health [round(H.health)]/[H.maxHealth], kcal [round(H.calories)]/[CALORIE_HEALTHY], water [round(100 * H.water / H.max_water)]%, [H.disease ? "ill" : "well"], [H.character_slot_body_refusal()]"
	if (!away_choice_allows(H))
		return "choice does not allow it"
	if (!away_work_hours())
		return "night"
	return "nothing to do, asleep [H.inducedSSD], up [H.away_up], warmth [round(H.bodytemperature)]"

/// On the bare map: members asleep in beds of their own on open ground.
/datum/npc_live_probe/proc/make_hands(list/chosen)
	var/turf/middle
	for (var/i in 1 to 2000)
		var/turf/T = locate(rand(40, world.maxx - 40), rand(40, world.maxy - 40), 1)
		if (istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt))
			middle = T
			var/mob/living/human/H = new(T)
			var/open = 0
			for (var/turf/N in range(10, T))
				if (clear_ground(N, H))
					open++
			H.take_persistence_ownership("livehand")
			H.civilization = "Live Test Hands"
			H.real_name = "Live Hand"
			H.nutrition = H.max_nutrition
			H.calories = max(H.calories, CALORIE_HEALTHY)
			H.water = H.max_water
			human_mob_list |= H
			var/turf/S = open > 200 ? store_place(H) : null
			if (!S || !map.add_faction_stockpile(H.civilization, "Live test", "wood", S.x, S.y, S.z, 2, 2))
				qdel(H)
				continue
			var/obj/structure/bed/B = new(T)
			B.anchored = TRUE
			B.persistence_bed_owner_ckey = H.persistence_owner_ckey
			H.apply_saved_bed_sleep(B, H.persistence_owner_ckey)
			character_away_choose("livehand", 1, TRUE)
			var/list/goods = list()
			for (var/turf/G in shuffle(range(9, S)))
				if (goods.len < LIVE_GOODS && get_dist(G, S) >= 4 && clear_ground(G, H) && (G in view(9, S)) && way_between(H, S, G))
					var/obj/item/stack/material/wood/W = new(G)
					W.amount = 3
					goods += W
			chosen[H] = goods
			return middle

// ---------------------------------------------------------------- after the restart

/datum/npc_live_probe/var/list/breaks = list() // why walks to bed broke off, newest last

/// The game's own step, with a note of what stopped one that failed.
/datum/agent_character/disconnect/away/route_move(turf/T)
	var/turf/from = get_turf(body)
	var/storey = storey_of(body)
	. = ..()
	if (. || npc_live_probe?.stage != "resume")
		return
	var/d = get_dir(from, T)
	var/corners = ""
	if (d in cornerdirs)
		for (var/turf/C in list(get_step(from, d & (NORTH|SOUTH)), get_step(from, d & (EAST|WEST))))
			corners += "[C.type] [route_step_safe(C, storey) ? "safe" : "not safe"]; "
	npc_live_probe.breaks += "step dir [d] onto [T.type]: moved [get_turf(body) == from ? "no" : "yes"], storey [storey], can move [route_can_move()], tile safe [route_step_safe(T, storey)], way open [route_way_open(from, T, storey)], refusal [agent_walk_refusal(body, d, T) || "none"], corners [corners || "none"]"

/datum/agent_character/disconnect/away/run_short_route(goals, atom/target, obj/structure/bed/bed, storey = 0)
	var/mob/living/human/H = body
	var/health = H.health
	. = ..()
	if (!. && npc_live_probe?.stage == "resume")
		npc_live_probe.breaks += "walk to [target?.type] ended [get_dist(H, target)] off: health [health] to [H.health], [length(click_route_hostiles_near(H))] hostile, plan [length(plan_short_route(get_turf(target), storey))]"

/// How H stands to their bed, for the report.
/datum/npc_live_probe/proc/bed_way(mob/living/human/H)
	var/obj/structure/bed/B = persistence_assigned_return_bed(H.persistence_owner_ckey)
	if (!B)
		return "no bed found"
	var/datum/agent_character/disconnect/away/W = H.away_worker
	. = "bed [get_dist(H, B)] tiles off, storey [storey_of(H)] to [storey_of(B)]"
	if (W)
		. += ", at [W.haul_load ? "hauling" : (W.task || "no job")][W.busy ? ", busy" : ""][W.route_running ? ", walking" : ""]"
		var/list/held = list()
		for (var/name in list("canmove", "confused", "lying", "prone", "buckled", "pulling", "pulledby", "riding", "driver"))
			if (name == "canmove" ? !H.canmove : H.vars[name])
				held += name == "canmove" ? "cannot move" : name
		if (H.restrained())
			held += "restrained"
		if (!W.can_drive(W.controller))
			held += "not theirs to drive"
		. += held.len ? ", held up by [jointext(held, ", ")]" : ", free to walk"
		. += ", [length(click_route_hostiles_near(H))] hostile near, threat [W.threat_animal() ? "yes" : "no"], next step in [W.next_action - world.time], next need in [W.next_need_at - world.time]"
		if (W.haul_load)
			var/list/tiles = W.store_tiles(W.store, W.haul_load)
			. += ", load [W.haul_load.type] [W.haul_load.loc == H ? "in hand" : "lying [get_dist(H, W.haul_load)] off"], [length(tiles)] store tiles"
			if (length(tiles))
				. += " [get_dist(H, tiles[1])] off, [length(W.plan_short_route(tiles[1], W.store["storey"])) || "no"] steps, [W.has_failed(tiles[1]) ? "failed" : "not failed"]"
	var/list/path = click_route_plan(H, get_turf(H), get_turf(B))
	. += islist(path) ? ", a way of [path.len] tiles[path.len && path[path.len] == get_turf(B) ? "" : " that stops short"]" : ", no way"
	if (W)
		. += ", bed [!W.bed ? "not known" : (W.bed_usable() ? "free" : "taken or blocked")][W.has_failed(B) ? ", given up on for now" : ""]"
		for (var/i in 1 to length(path))
			var/turf/T = path[i]
			if (W.route_step_safe(T))
				continue
			var/list/there = list()
			for (var/atom/movable/A in T)
				if (A.density || isliving(A))
					there += "[A.type]"
			. += "; step [i] is barred: [T.type] [jointext(there, " ")]"
	var/list/shut = list()
	for (var/obj/structure/simple_door/D in range(8, H))
		if (D.density && D.door_lock?.blocks())
			shut += "[get_dist(D, H)]"
	if (shut.len)
		. += ", locked doors [jointext(shut, ", ")] tiles off"

/datum/npc_live_probe/proc/run_resume()
	time_of_day = "Morning"
	var/list/kept = json_decode(file2text("chosen.json"))
	var/list/found = list()
	for (var/mob/living/human/H in human_mob_list)
		if (H.persistence_owner_ckey in kept)
			found += H
	check(found.len == kept.len, "[found.len] of [kept.len] workers came back from the save")
	var/rows = 0
	var/list/seen = list()
	for (var/mob/living/human/H in found)
		if (H.civilization in seen)
			continue
		seen += H.civilization
		for (var/list/row in map.faction_stockpiles(H.civilization))
			if (findtext(row["name"], "Live test") == 1)
				rows++
	check(rows > 0, "[rows] stockpiles came back")
	var/up = 0
	for (var/mob/living/human/H in found)
		if (H.away_up)
			up++
	facts["left_out_of_bed"] = up
	sleep(2 MINUTES)
	time_of_day = "Night"
	var/until = world.time + 8 MINUTES
	var/asleep = 0
	while (world.time < until)
		sleep(20)
		time_of_day = "Night"
		asleep = 0
		for (var/mob/living/human/H in found)
			if (H.inducedSSD && !H.away_worker && H.character_lobby_assigned_bed(H.persistence_owner_ckey))
				asleep++
		if (asleep == found.len)
			break
	var/list/states = list()
	for (var/mob/living/human/H in found)
		if (!H.inducedSSD)
			states += "[H.away_worker ? "up" : "stopped"], [start_refusal(H)]; [bed_way(H)]"
	facts["not_in_bed"] = states
	facts["walks_broken_off"] = breaks
	check(asleep == found.len, "[asleep] of [found.len] are asleep in their own beds at night")

#undef LIVE_WORKERS
#undef LIVE_GOODS
