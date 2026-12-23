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
		if (!H.civilization || H.civilization == "none")
			H.civilization = "Live Test Hands"
		var/turf/T = store_place(H)
		if (!T || !map.add_faction_stockpile(H.civilization, "Live test [chosen.len + 1]", "wood", T.x, T.y, T.z, 2, 2))
			refused["no room for a stockpile"]++
			continue
		H.nutrition = H.max_nutrition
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
	var/until = world.time + 12 MINUTES
	while (world.time < until)
		sleep(10)
		var/left = 0
		for (var/mob/living/human/H in chosen)
			if (H.away_worker)
				up[H] = max(up[H], H.away_worker.carried)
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
		rows += list(list("worker" = n, "got_up" = (H in up), "loads" = up[H], "goods" = length(chosen[H]), "left_lying" = away, "why" = H.away_worker ? "still up" : start_refusal(H)))
	facts["workers"] = rows
	check(up.len == chosen.len, "[up.len] of [chosen.len] sleepers got up by themselves")
	var/total = 0
	for (var/mob/living/human/H in up)
		total += up[H]
	check(total > 0, "they carried [total] loads to stockpiles")
	// Saved while they are up: more goods, so that they are.
	for (var/mob/living/human/H in chosen)
		H.nutrition = H.max_nutrition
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
		return "not fit: health [round(H.health)]/[H.maxHealth], food [round(100 * H.nutrition / H.max_nutrition)]%, water [round(100 * H.water / H.max_water)]%, [H.disease ? "ill" : "well"], [H.character_slot_body_refusal()]"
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
			states += "[H.away_worker ? "up" : "stopped"], [start_refusal(H)]"
	facts["not_in_bed"] = states
	check(asleep == found.len, "[asleep] of [found.len] are asleep in their own beds at night")

#undef LIVE_WORKERS
#undef LIVE_GOODS
