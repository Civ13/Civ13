// Low-priority scheduler draining Tier-0 and Tier-1 NPC LOD deadline queues.

/datum/process_list/var/process/npc_lod/npc_lod = null

/process/npc_lod/setup()
	name = "npc lod"
	schedule_interval = NPC_LOD_BIO_TICK
	start_delay = 10 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.npc_lod = src

/process/npc_lod/fire()
	if (length(npc_lod_actors) || (npc_lod_tier1_queue && npc_lod_tier1_queue.count))
		npc_lod_process_queues(NPC_LOD_MAX_QUEUE_BATCH)
	npc_society_tick()
	PROCESS_TICK_CHECK
