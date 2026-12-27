// Budgeted scheduler for offline faction away workers (faction_away_work.dm).
// Lives under code/processes/ so PROCESS_LIST_CHECK and PROCESS_TICK_CHECK
// remain defined before use in both listed and Dream Maker sorted include order.

/datum/process_list/var/process/away_work/away_work = null

/process/away_work
	var/next_scan = 0
	var/list/looked = list() // faction and level -> goods to haul, emptied often so it holds no item back
	var/looked_until = 0
	var/pass_working = 0
	var/pass_scan = FALSE
	var/pass_starts = 0

/process/away_work/setup()
	name = "faction away work"
	schedule_interval = 10
	start_delay = 1 MINUTES
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.away_work = src

/process/away_work/fire()
	if (!map || !persistence_bed_return_enabled() || map.ID == MAP_VOYAGE || region_gateway_here() || persistence_admission_blocked() || persistence_join_held())
		current_list = list()
		return
	if (world.time >= looked_until)
		looked_until = world.time + away_work_goods_time()
		looked.Cut()
	for (current in current_list)
		var/mob/living/human/H = current
		if (istype(H) && !QDELETED(H))
			if (H.away_worker)
				if (npc_lod_away_worker_tick_allowed(H))
					H.away_worker.think()
			else if (pass_scan && pass_starts > 0 && !H.client && H.persistence_owner_ckey && away_work_start(H))
				pass_starts--
		PROCESS_LIST_CHECK
		PROCESS_TICK_CHECK

/process/away_work/reset_current_list()
	if (!map || !persistence_bed_return_enabled() || map.ID == MAP_VOYAGE || region_gateway_here() || persistence_admission_blocked() || persistence_join_held())
		current_list = list()
		pass_working = 0
		pass_scan = FALSE
		pass_starts = 0
		return
	pass_scan = world.time >= next_scan
	if (pass_scan)
		next_scan = world.time + away_work_scan_delay()
	pass_working = 0
	var/list/queue = list()
	var/can_start = pass_scan && !map_storage.character_recovery_unready()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H))
			continue
		if (H.away_worker)
			pass_working++
			queue += H
		else if (can_start && !H.client && H.persistence_owner_ckey)
			queue += H
	pass_starts = can_start ? away_work_starts_cap(pass_working) : 0
	current_list = queue
