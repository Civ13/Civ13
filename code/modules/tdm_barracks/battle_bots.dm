// Configurable bot squad fillers for low-population TDM battles (battle.dm).
//
// While a TDM battle is in progress (GAME_STATE_PLAYING) and a combat side has
// fewer live human players than bot_min_per_team (default 4, clamped 0..12,
// overridable via TDM_BOT_MIN_PER_TEAM), era-matched bot soldiers deploy at
// that team's spawn landmarks and advance toward map waypoints. Whenever a
// human player deploys on a side, excess bots on that side stand down at once.

#define TDM_BOT_MIN_DEFAULT 4
#define TDM_BOT_MIN_CAP 12
#define TDM_BOT_SYNC_DELAY (5 SECONDS)

/datum/tdm_battle
	var/bot_min_per_team = TDM_BOT_MIN_DEFAULT
	var/bot_config_loaded = FALSE
	var/list/team_bots = null
	var/next_bot_sync = 0

/mob/living/simple_animal/hostile/human/tdm_bot
	name = "squad soldier"
	desc = "A frontline squad soldier filling out the ranks."
	use_generated_appearance = TRUE
	targeting = TRUE
	starves = FALSE
	speak_chance = 0
	maxHealth = 100
	health = 100
	melee_damage_lower = 15
	melee_damage_upper = 24
	attacktext = "strikes"
	should_save = FALSE
	var/tmp/team_flag = null

/mob/living/simple_animal/hostile/human/tdm_bot/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/tdm_bot/Destroy()
	if (tdm_battle && islist(tdm_battle.team_bots) && team_flag)
		var/list/bots = tdm_battle.team_bots["[team_flag]"]
		if (islist(bots))
			bots -= src
	team_flag = null
	return ..()

/// Equips this TDM bot with uniform appearance and era-appropriate weapons for job J.
/mob/living/simple_animal/hostile/human/tdm_bot/proc/arm_for_battle(datum/job/J, faction_flag)
	team_flag = faction_flag
	faction = "[faction_flag]"
	if (J)
		corpse_job = J.title
		name = "[J.title] (Bot)"
	else
		name = "[tdm_battle ? tdm_battle.team_name(faction_flag) : faction_flag] Soldier (Bot)"
	var/era = map ? map.ordinal_age : 0
	if (era >= 3)
		ranged = TRUE
		rapid = era >= 6 ? 1 : 0
		firedelay = era >= 6 ? 5 : 10
		projectiletype = /obj/item/projectile/bullet/pistol/a32
		gun = new /obj/item/weapon/gun/projectile/revolver/coltpolicepositive/standardized(src)
		gun.should_save = FALSE
		attacktext = "butt-strokes"
	else
		ranged = FALSE
		melee_damage_lower = 16
		melee_damage_upper = 26
		attacktext = "slashes"

/// Loads TDM_BOT_MIN_PER_TEAM from the environment once when set.
/datum/tdm_battle/proc/load_bot_config()
	if (bot_config_loaded)
		return
	bot_config_loaded = TRUE
	var/raw = world.GetConfig("env", "TDM_BOT_MIN_PER_TEAM")
	if (istext(raw) && length(raw))
		var/parsed = text2num(raw)
		if (isnum(parsed))
			bot_min_per_team = clamp(round(parsed), 0, TDM_BOT_MIN_CAP)

/// TRUE when this running TDM battle uses squad bot fillers.
/datum/tdm_battle/proc/bots_allowed()
	if (!ticker || ticker.current_state != GAME_STATE_PLAYING || returning || barracks_rotation)
		return FALSE
	if (!map || map.persistence || map.civilizations || map.battleroyale || crew_roster())
		return FALSE
	return islist(map.faction_organization) && length(map.faction_organization) >= 2

/// Returns the combat team flags eligible for bot fillers on the current map.
/datum/tdm_battle/proc/combat_factions()
	. = list()
	if (!map || !islist(map.faction_organization))
		return
	for (var/faction_flag in map.faction_organization)
		if (faction_flag == CIVILIAN && length(map.faction_organization) > 1)
			continue
		. += faction_flag

/// Counts live human players currently deployed on faction_flag.
/datum/tdm_battle/proc/live_humans_on_team(faction_flag)
	. = 0
	for (var/mob/living/human/H in player_list)
		if (!H.client || H.stat == DEAD || !H.original_job)
			continue
		if (H.original_job.base_type_flag() == faction_flag)
			.++

/// Picks an enabled infantry job belonging to faction_flag, avoiding commander/tank-only slots where possible.
/datum/tdm_battle/proc/pick_bot_job(faction_flag)
	if (!job_master || !islist(job_master.occupations))
		return null
	var/datum/job/fallback = null
	var/list/rifle_jobs = list()
	for (var/datum/job/J in job_master.occupations)
		if (!J || !J.enabled || J.base_type_flag() != faction_flag)
			continue
		if (!fallback)
			fallback = J
		if (J.is_commander || J.is_officer || J.is_tankcom)
			continue
		rifle_jobs += J
	if (length(rifle_jobs))
		return pick(rifle_jobs)
	return fallback

/// Maps faction_flag or job J to a valid spawn turf from latejoin_turfs.
/proc/tdm_bot_spawn_key(datum/job/J, faction_flag)
	if (J && length(J.spawn_location) && latejoin_turfs[J.spawn_location] && length(latejoin_turfs[J.spawn_location]))
		return J.spawn_location
	switch (faction_flag)
		if (PIRATES)
			return "JoinLatePirate"
		if (BRITISH, AMERICAN)
			return "JoinLateRN"
		if (INDIANS)
			return "JoinLateIND"
		if (PORTUGUESE)
			return "JoinLatePT"
		if (FRENCH)
			return "JoinLateFR"
		if (SPANISH)
			return "JoinLateSP"
		if (DUTCH)
			return "JoinLateNL"
		if (ITALIAN)
			return "JoinLateIT"
		if (JAPANESE, VIETNAMESE)
			return "JoinLateJP"
		if (RUSSIAN, CHINESE)
			return "JoinLateRU"
		if (FINNISH)
			return "JoinLateFI"
		if (NORWEGIAN)
			return "JoinLateNO"
		if (SWEDISH)
			return "JoinLateSE"
		if (DANISH)
			return "JoinLateDK"
		if (CHECHEN)
			return "JoinLateCC"
		if (GERMAN)
			return "JoinLateGE"
		if (ROMAN)
			return "JoinLateRO"
		if (GREEK)
			return "JoinLateGR"
		if (ARAB)
			return "JoinLateAR"
		if (FILIPINO)
			return "JoinLateFP"
		if (POLISH)
			return "JoinLatePOL"
		if (BLUEFACTION)
			return "JoinLateBlue"
		if (REDFACTION)
			return "JoinLateRed"
	return J ? J.spawn_location : null

/datum/tdm_battle/proc/pick_bot_spawn_turf(datum/job/J, faction_flag)
	var/key = tdm_bot_spawn_key(J, faction_flag)
	if (key && islist(latejoin_turfs[key]) && length(latejoin_turfs[key]))
		for (var/attempt in 1 to 6)
			var/turf/T = pick(latejoin_turfs[key])
			if (T && !T.density)
				return T
	for (var/mob/living/human/H in player_list)
		if (H.stat != DEAD && H.original_job && H.original_job.base_type_flag() == faction_flag && isturf(H.loc))
			for (var/d in cardinal)
				var/turf/N = get_step(H.loc, d)
				if (N && !N.density)
					return N
	return null

/// Total live TDM squad bots across all teams.
/datum/tdm_battle/proc/active_bot_count()
	. = 0
	if (!islist(team_bots))
		return
	for (var/key in team_bots)
		var/list/bots = team_bots[key]
		if (!islist(bots))
			continue
		for (var/mob/living/simple_animal/hostile/human/tdm_bot/B in bots.Copy())
			if (QDELETED(B) || B.stat == DEAD)
				bots -= B
			else
				.++

/// Clears all remaining TDM squad bots at round end or reboot.
/datum/tdm_battle/proc/clear_all_bots()
	if (!islist(team_bots))
		return
	for (var/key in team_bots)
		var/list/bots = team_bots[key]
		if (!islist(bots))
			continue
		for (var/mob/living/simple_animal/hostile/human/tdm_bot/B in bots.Copy())
			if (!QDELETED(B))
				qdel(B)
		bots.Cut()

/// Tops each combat team up to bot_min_per_team and retires bots when human players deploy.
/datum/tdm_battle/proc/sync_bots(force = FALSE)
	load_bot_config()
	if (!bots_allowed() || bot_min_per_team <= 0)
		clear_all_bots()
		return
	if (!force && world.time < next_bot_sync)
		return
	next_bot_sync = world.time + TDM_BOT_SYNC_DELAY
	if (!team_bots)
		team_bots = list()
	var/target_min = clamp(bot_min_per_team, 0, TDM_BOT_MIN_CAP)
	for (var/faction_flag in combat_factions())
		var/key = "[faction_flag]"
		if (!islist(team_bots[key]))
			team_bots[key] = list()
		var/list/bots = team_bots[key]
		for (var/mob/living/simple_animal/hostile/human/tdm_bot/B in bots.Copy())
			if (QDELETED(B) || B.stat == DEAD)
				bots -= B
		var/humans = live_humans_on_team(faction_flag)
		while (humans + length(bots) > target_min && length(bots) > 0)
			var/mob/living/simple_animal/hostile/human/tdm_bot/retire = null
			for (var/mob/living/simple_animal/hostile/human/tdm_bot/candidate in bots)
				if (!candidate.target_mob)
					retire = candidate
					break
			if (!retire)
				retire = bots[length(bots)]
			bots -= retire
			if (!QDELETED(retire))
				qdel(retire)
		var/datum/job/J = null
		while (humans + length(bots) < target_min)
			if (!J)
				J = pick_bot_job(faction_flag)
			var/turf/spawn_turf = pick_bot_spawn_turf(J, faction_flag)
			if (!spawn_turf)
				break
			var/mob/living/simple_animal/hostile/human/tdm_bot/B = new(spawn_turf)
			B.arm_for_battle(J, faction_flag)
			bots += B

#undef TDM_BOT_MIN_DEFAULT
#undef TDM_BOT_MIN_CAP
#undef TDM_BOT_SYNC_DELAY
