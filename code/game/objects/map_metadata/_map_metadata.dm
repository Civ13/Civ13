var/global/obj/map_metadata/map = null
var/global/list/map_id_to_title = list()
var/global/list/map_title_to_id = list()
var/global/list/map_id_to_desc = list()

/// Startup hook that records the title and description of every map type by its id.
/hook/startup/proc/init_map_titles()
	for (var/map_type in typesof(/obj/map_metadata))
		var/obj/map_metadata/M = map_type
		var/id = initial(M.ID)
		var/title = initial(M.title)
		var/desc = initial(M.description)
		if (id && title)
			map_id_to_title[id] = title
			map_title_to_id[title] = id
			if (desc)
				map_id_to_desc[id] = desc
	return TRUE
//Max levels showing players how far to advance, appears on the Character tab
var/civmax_research = list(LEGACY_RESEARCH_MAX,LEGACY_RESEARCH_MAX,LEGACY_RESEARCH_MAX)

/// The rules of the map being played: its title, era, factions and jobs, round timers, win conditions and feature switches.
///
/// Each map has one subtype, and the active instance is the global `map`.
/obj/map_metadata
	var/tmp/season_retired = FALSE
	var/tmp/season_busy = FALSE
	var/tmp/season_epoch = 0
	var/tmp/list/season_queue = list()
	var/tmp/season_loop_scheduled = FALSE
	var/season_duration_minutes = null // Null inherits server config; map-specific calendars may override.
	var/list/season_cycle = null // Null uses the ordinary four-season order; author policy, not saved state.
	name = "control"
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x2"
	anchored = TRUE
	simulated = FALSE
	invisibility = 0
	var/ID = null // MUST be text, or aspects will break
	var/pins_zone_weather = FALSE // TRUE when the map script sets wet weather on its own areas (weather_zones_wet)
	var/no_winner = "Neither side has captured the other side's base."
	var/capture_objective_name = null // shared capture countdown: objective name, or null for "<defender> base"
	var/capture_verb = "have" // shared capture countdown: "The <army> have captured..."
	var/capture_notice_in_font = FALSE // shared capture countdown: older maps wrap the notice span in the font tag
	var/title = null
	var/description = ""
	var/lobby_icon = ""
	var/lobby_icon_wide = "" // optional 672x480 picture that fills the 21x15 widescreen view; lobby_icon serves the square view
	var/list/caribbean_blocking_area_types = list()
	var/list/allow_bullets_through_blocks = list()
	var/last_crossing_block_status[3]
	var/admin_ended_all_grace_periods = FALSE
	var/min_autobalance_players = 0
	var/respawn_delay = 3000
	var/list/valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME, WEATHER_NONE, WEATHER_SMOG)
	var/availablefactions_run = FALSE
	var/list/availablefactions = list("Red Goose Tribesman")
	var/override_global_recipes = "global"

	var/victory_time = 36000
	var/grace_wall_timer = 0
//faction stuff
	var/faction1 = BRITISH
	var/faction2 = PIRATES
	var/faction1_points = 0
	var/faction2_points = 0
	var/list/faction_organization = list()
	var/list/initial_faction_organization = list()
	var/list/faction_distribution_coeffs = list(INFINITY) // list(INFINITY) = no hard locks on factions
	var/list/roundend_condition_sides = list(
		list(PIRATES) = /area/caribbean/pirates,
		list(BRITISH) = /area/caribbean/british)
	var/list/ambience = list("sound/ambience/ship1.ogg")
	var/list/ambience_area_types // If set, only these area types may play ambience on this map.
	var/list/songs = list(
		"Nassau Shores:1" = "sound/music/nassau_shores.ogg",)
	var/mission_start_message = "Round will start soon!"
	var/is_RP = FALSE
	var/mosinonly = FALSE
	var/squads = 1
	var/fob_spawns = FALSE
	var/gamemode_vote = TRUE
	var/list/list/faction1_squads = alist(
		1 = list(),
		2 = list(),
		3 = list(),
		4 = list(),
		5 = list(),
		6 = list(),
		7 = list(),
	)
	var/list/list/faction2_squads = alist(
		1 = list(),
		2 = list(),
		3 = list(),
		4 = list(),
		5 = list(),
		6 = list(),
		7 = list(),
	)
	var/list/mob/living/human/faction1_squad_leaders = alist(
		1 = null,
		2 = null,
		3 = null,
		4 = null,
		5 = null,
		6 = null,
		7 = null,
	)
	var/list/mob/living/human/faction2_squad_leaders = alist(
		1 = null,
		2 = null,
		3 = null,
		4 = null,
		5 = null,
		6 = null,
		7 = null,
	)
	var/required_players = 1
	var/time_both_sides_locked = -1
	var/admins_triggered_roundend = FALSE
	var/admins_triggered_noroundend = FALSE
	var/list/faction_targets = list()

	// win conditions 3.0 - Kachnov
	var/datum/win_condition/win_condition = null
	var/current_win_condition = "Neither side has captured the other side's base."
	var/last_win_condition = null // this is a hash
	var/current_winner = null
	var/current_loser = null
	var/next_win = -1
	var/win_condition_spam_check = FALSE
	var/can_spawn_on_base_capture = FALSE
	var/list/awards = list()
	var/list/scores = list()
	var/list/warrants = list()
	var/list/vehicle_registrations = list()
	var/list/gun_registrations = list()
	// lighting
	var/list/times_of_day = list("Early Morning", "Morning", "Midday", "Afternoon", "Evening", "Night")
	var/list/zlevels_without_lighting = list()
	var/list/areas_without_lighting = list()

	var/round_finished = FALSE

	// fluff
	var/no_time_of_day_cycle = FALSE
	var/battle_name = null

	//age (313 B.C., 1013, 1713, etc)
	var/age = "5000 B.C."
	var/ordinal_age = 0

	//weather
	var/blizzard = FALSE
	var/heat_wave = FALSE
	var/sandstorm = FALSE
	var/triggered_heatwave = FALSE
	var/triggered_blizzard = FALSE
	var/triggered_sandstorm = FALSE
	//civ stuff
	var/civilizations = FALSE
	var/nomads = FALSE
	// Map traits, set in each map's own file instead of listing map IDs in shared code.
	var/tribes = FALSE // tribal faction maps (Tribes, Three Tribes, Four Kingdoms)
	var/nationsrp = FALSE // the NationsRP family
	var/campaign = FALSE // the campaign maps (old campaign and every campaign_new stage)
	var/has_hunger = FALSE
	var/list/custom_faction_nr = list()
	var/list/list/custom_civs = list()
	var/list/list/custom_religions = list()
	var/list/custom_religion_nr = list()
	var/list/list/custom_company = list() //name; percentage; realized (withdrawable) profits
	var/list/custom_company_nr = list()
	var/list/custom_company_value = list()
	var/list/custom_company_fiat_value = list()
	var/list/sales_registry = list()
	var/list/custom_company_colors = list("Global" = list("#000000","#FFFFFF")) //1st color, 2nd color
	var/is_singlefaction = FALSE
	//1st value: industrial (crafting, philosophy) 2nd value: military (gunpowder, fencing, archery), 3rd value: health (anatomy, medical), 4th value: leader. 5th value: victory points
	var/civa_research = list(0,0,0,null,0)
	var/civb_research = list(0,0,0,null,0)
	var/civc_research = list(0,0,0,null,0)
	var/civd_research = list(0,0,0,null,0)
	var/cive_research = list(0,0,0,null,0)
	var/civf_research = list(0,0,0,null,0)

	var/list/facl = list()

	var/chad_mode = FALSE //Virgins BTFO
	var/chad_mode_plus = FALSE //SUPER CHAD
	var/gamemode = "Team Deathmatch"
	var/research_active = FALSE //if research can be done
	var/default_research = 0 //the starting research level
	var/is_zombie = FALSE
	var/is_fantrace = FALSE
	var/perschadplus = FALSE
	var/is_wasteland = FALSE
	var/hasnukes = FALSE
	//autoresearch
	var/autoresearch = FALSE //if autoresearch is active
	var/tmp/autoresearch_pending = FALSE // non-durable profiles have one outstanding sleeper
	var/autoresearch_mult = 0.03 // the amount research goes up per minute. Can be edited by admins.
	var/resourceresearch = FALSE

	var/age1_lim = 75
	var/age1_done = 0
	var/age1_top = 35

	var/age2_lim = 135
	var/age2_done = 0
	var/age2_timer = 24*36000
	var/age2_top = 65

	var/age3_lim = 230
	var/age3_done = 0
	var/age3_timer = 2*24*36000
	var/age3_top = 95

	var/age4_lim = 290
	var/age4_done = 0
	var/age4_timer = 3*24*36000
	var/age4_top = 105

	var/age5_lim = 335
	var/age5_done = 0
	var/age5_timer = 4*24*36000
	var/age5_top = 125

	var/age6_lim = 420
	var/age6_done = 0
	var/age6_timer = 5*24*36000
	var/age6_top = 178

	var/age7_lim = 540
	var/age7_done = 0
	var/age7_timer = 6*24*36000
	var/age7_top = 195

	var/age8_lim = 620
	var/age8_done = 0
	var/age8_timer = 7*24*36000
	var/age8_top = 225

	var/age9_lim = 700
	var/age9_done = 0
	var/age9_timer = 8*24*36000
	var/orespawners = 0

	var/list/list/globalmarketplace = list()
	var/list/marketplaceaccounts = list()
	var/list/pending_warrants = list()
	var/list/list/emails = list("support@monkeysoft.ug" = list())

	var/list/assign_precursors = list(
		"Rednikov Industries" = list("verdine crystals","indigon crystals","galdonium crystals"),
		"Giovanni Blu Stocks" = list("crimsonite crystals","verdine crystals","galdonium crystals"),
		"Kogama Kraftsmen" = list("crimsonite crystals","indigon crystals","galdonium crystals"),
		"Goldstein Solutions" = list("crimsonite crystals","indigon crystals","verdine crystals"),
)
	var/list/precursor_stocks = list(
		"indigon crystals" = list(7,60),
		"crimsonite crystals" = list(7,60),
		"verdine crystals" = list(7,60),
		"galdonium crystals" = list(7,60),
	)
	var/winddirection = "East"
	var/windspeedvar = 1 // 0 to 4
	var/windspeed = "a light breeze" // calm, light breeze, moderate breeze, strong breeze, gale
	var/winddesc = "A light Eastern breeze."
	var/list/ocean_state = list()
	var/list/weather_state = list()

	var/artillery_count = 0
	var/artillery_timer = 3000
	var/artillery_last = 0
	var/list/valid_artillery = list("Explosive","Napalm","White Phosphorus")

	var/list/orc = list()
	var/list/human = list()
	var/list/gorilla = list()
	var/list/ant = list()
	var/list/lizard = list()
	var/list/wolfman = list()
	var/list/crab = list()
	var/list/goblin = list()
	var/list/droid = list()

	var/list/berryeffects = list(list("neutral","neutral","water"), list("tinto","neutral","water"), list("amar","neutral","water"), list("majo","neutral","water"), list("narco","neutral","water"), list("azul","neutral","water"), list("zelenyy","neutral","water"), list("marron","neutral","water"), list("corcairghorm","neutral","water"))

	var/persistence = FALSE
	/// Optional override for Sparse Bubble Atlas 1:1 OVERLAY tracking (TRUE forces on, FALSE disables, null auto-enables on persistence/ocean/orbit/large maps).
	var/use_sparse_atlas_overlay = null
	/// Optional override for Area-Driven Lazy Daylight on fixed maps (TRUE forces on, FALSE disables, null auto-enables on persistence/ocean/station/large maps).
	var/use_lazy_daylight = null
	var/battleroyale = FALSE
	var/override_mapgen = FALSE
	var/force_mapgen = FALSE

	var/lastcheck = 0

	var/ar_to_close = ""
	var/ar_to_close_string = "None"
	var/ar_to_close_timeleft = 0

	var/no_hardcore = FALSE
	var/is_campaign_map = FALSE

/obj/map_metadata/New()
	..()
	map = src
	icon = null
	icon_state = null
	human = faction_organization.Copy()
	initial_faction_organization = faction_organization.Copy()

	// makes win condition helper datum
	win_condition = new
	if (berryeffects.len)
		for (var/list/i in berryeffects)
			i[2] = pick("neutral", "poisonous", "drug", "healing", "tasty", "disgusting")
			if (i[2] == "poisonous")
				i[3] = pick("amatoxin","cyanide", "food_poisoning", "solanine")
			else if (i[2] == "drug")
				i[3] = pick("peyote", "psilocybin","mindbreaker")
			else if (i[2] == "healing")
				i[3] = pick("paracetamol", "penicillin", "opium", "cocaine", "sal_acid")
//	spawn(5000)
//		pollution()
	if(!durable_schedule("wind", 2400))
		spawn(2400)
			wind()
	if(!durable_schedule("tips", 2000))
		spawn(2000)
			tip_process()

	if (nomads || civilizations || ID==MAP_COLONY || ID==MAP_FOUR_COLONIES || ID==MAP_PIONEERS)
		var/amt_to_create = (world.maxx*world.maxy)/5000
		if (grass_turf_list.len)
			// Each kind of berry bush on its share of the open grass. A land with
			// little grass (the ice lands) gets fewer, and a full or crowded
			// grass list gives up after a bounded number of picks instead of
			// spinning forever.
			amt_to_create = min(amt_to_create, round(grass_turf_list.len / 16))
			for (var/kind in list(/obj/structure/wild/berrybush/tinto, /obj/structure/wild/berrybush/azul, /obj/structure/wild/berrybush/amar, /obj/structure/wild/berrybush/majo, /obj/structure/wild/berrybush/narco, /obj/structure/wild/berrybush/zelenyy, /obj/structure/wild/berrybush/marron, /obj/structure/wild/berrybush/corcairghorm))
				var/placed = 0
				for (var/tries = 1, placed < amt_to_create && tries <= amt_to_create * 20, tries++)
					var/turf/floor/grass/G = pick(grass_turf_list)
					if (G.isemptyfloor())
						new kind(G)
						placed++

/// Returns the time of day this map starts at, or null for the usual pick.
/obj/map_metadata/proc/starting_time_of_day()
	return null

/// Retired: faith points are gone. Kept only so a saved world whose timer queue
/// still holds the old "religion" callback loads; it fires once and stops.
/obj/map_metadata/proc/religious_timer()
	return

/// Reschedules the next global wind callback.
/obj/map_metadata/proc/wind_reschedule()
	var/next_wind_delay = rand(3600,6000)
	if(durable_schedule("wind", next_wind_delay)) return
	spawn(next_wind_delay)
		wind()

/// Updates the wind direction and speed with a random drift.
/obj/map_metadata/proc/wind()
	// When the local air grid or cross-shard weather drives wind, hold global
	// wind vars steady and suppress conflicting world-wide wind announcements.
	if (weather_air || weather_shared_on())
		wind_reschedule()
		return
	var/oldwind = winddirection
	var/oldspeed = windspeedvar
	// With the weather switched off the wind holds steady and nothing is announced (weather_policy.dm).
	if (!weather_switched_off())
		winddirection = weather_veer(winddirection)
		windspeedvar += pick(-1,0,1)
	if (windspeedvar > 4)
		windspeedvar = 4
	if (windspeedvar < 0)
		windspeedvar = 0
	switch (windspeedvar)
		if (0)
			windspeed = "calm"
			winddesc = "No wind."
		if (1)
			windspeed = "a light breeze"
			winddesc = "A light [winddirection]ern breeze."
		if (2)
			windspeed = "a moderate breeze"
			winddesc = "A moderate [winddirection]ern breeze."
		if (3)
			windspeed = "a strong breeze"
			winddesc = "A strong [winddirection]ern breeze."
		if (4)
			windspeed = "a gale"
			winddesc = "A [winddirection]ern gale."
	if (windspeedvar != oldspeed)
		to_chat(world, "<big>The wind changes strength. It is now <b>[windspeed]</b>.</big>")
	if (winddirection != oldwind)
		to_chat(world, "<big>The wind changes direction. It is now blowing from the <b>[winddirection]</b>.</big>")
	wind_reschedule()

/// Applies pollution effects, changing the weather to smog when global pollution is high.
/obj/map_metadata/proc/pollution()

	if (global_pollution >= 2000)
		change_weather(WEATHER_SMOG)
		to_chat(world, SPAN_NOTICE("<font size = 3>The air gets smoggy...</font>"))
	if (global_pollution < 0)
		if (weather == WEATHER_SMOG)
			to_chat(world, SPAN_NOTICE("<font size = 3>The smog clears...</font>"))
			weather = WEATHER_NONE
		set_global_pollution(0)
	else
		change_global_pollution(-80)
	if(durable_schedule("pollution", 9000)) return
	spawn(9000) //every 15 mins
		pollution()

/// Shows a random tip to players and schedules the next one.
/obj/map_metadata/proc/tip_process()
	var/list/tips = file2list("config/tips.txt")
	show_tip(tips)
	if(durable_schedule("tips", 6000)) return
	spawn(6000) //every 10 mins
		tip_process()

/// Shows a random tip from the list tips to every player who has tips enabled.
/obj/map_metadata/proc/show_tip(var/list/tips)
	if (tips.len)
		for(var/client/C in clients)
			if(C.is_preference_enabled(/datum/client_preference/show_tips))
				to_chat(C, "<font color='#5194BB'>---</font>")
				to_chat(C, "<font color='#5194BB'><b>Tip:</b> [pick(tips)]</font>")
				to_chat(C, "<font color='#5194BB'>---</font>")

/// Sets the numeric ordinal age from the map's age text.
/obj/map_metadata/proc/set_ordinal_age()
	var/prev_ordinal = ordinal_age
	if (age == "5000 B.C.")
		ordinal_age = 0
	else if (age == "313 B.C.")
		ordinal_age = 1
	else if (age == "1013")
		ordinal_age = 2
	else if (age == "1713")
		ordinal_age = 3
	else if (age == "1873")
		ordinal_age = 4
	else if (age == "1903")
		ordinal_age = 5
	else if (age == "1943")
		ordinal_age = 6
	else if (age == "1969")
		ordinal_age = 7
	else if (age == "2013")
		ordinal_age = 8
	else if (age == "2026")
		ordinal_age = 9
#ifdef CORE_HAS_ASSETS
	if (ordinal_age != prev_ordinal)
		civ13_assets_on_era_change()
#endif
	return


/// Schedules the next automatic research increase when auto research is on.
/obj/map_metadata/proc/autoresearch_proc()
	if (autoresearch && default_research < LEGACY_RESEARCH_MAX)
		if(durable_schedule("autoresearch", 600)) return
		if(autoresearch_pending) return
		autoresearch_pending = TRUE
		spawn(600) //1 minute = 0.03 points (by default)
			autoresearch_pending = FALSE
			if(autoresearch && default_research < LEGACY_RESEARCH_MAX)
				autoresearch_step()

/// Adds one step of automatic research to the default research level and the civilization research lists.
/obj/map_metadata/proc/autoresearch_step()
	default_research += autoresearch_mult
	if (map.ID == MAP_CIVILIZATIONS)
		civa_research = list(default_research,default_research,default_research,null,0)
		civb_research = list(default_research,default_research,default_research,null,0)
		civc_research = list(default_research,default_research,default_research,null,0)
		civd_research = list(default_research,default_research,default_research,null,0)
		cive_research = list(default_research,default_research,default_research,null,0)
		civf_research = list(default_research,default_research,default_research,null,0)
	else
		for(var/i = 1, i <= map.custom_civs.len, i++)
			var/key = map.custom_civs[i]
			map.custom_civs[key][1] = default_research
			map.custom_civs[key][2] = default_research
			map.custom_civs[key][3] = default_research
	autoresearch_proc()
// called from the map process
/// Runs one periodic tick of the map, announcing crossing changes and updating timers.
/obj/map_metadata/proc/tick()
	if (ar_to_close_timeleft > 0)
		ar_to_close_timeleft--
	if (last_crossing_block_status[faction1] == FALSE)
		if (faction1_can_cross_blocks() && cross_message(faction1) != "")
			to_chat(world, cross_message(faction1))

	else if (last_crossing_block_status[faction1] == TRUE)
		if (!faction1_can_cross_blocks() && reverse_cross_message(faction1) != "")
			to_chat(world, reverse_cross_message(faction1))


	if (last_crossing_block_status[faction2] == FALSE)
		if (faction2_can_cross_blocks() && cross_message(faction2) != "")
			to_chat(world, cross_message(faction2))
			if (battleroyale)
				var/warning_sound = sound("sound/effects/siren.ogg", repeat = FALSE, wait = TRUE, channel = 777)
				for (var/mob/M in player_list)
					M.client << warning_sound

	else if (last_crossing_block_status[faction2] == TRUE)
		if (!faction2_can_cross_blocks() && reverse_cross_message(faction2) != "")
			to_chat(world, reverse_cross_message(faction2))

	last_crossing_block_status[faction2] = faction2_can_cross_blocks()
	last_crossing_block_status[faction1] = faction1_can_cross_blocks()

	if (!persistence_round_active() && processes.ticker.playtime_elapsed > 6000 && world.realtime > lastcheck && !is_singlefaction && !is_RP && !nomads && !civilizations)
		if (!(alive_n_of_side(faction1)))
			current_winner = roundend_condition_def2army(faction2)
			current_loser = roundend_condition_def2army(faction1)
			ticker.finished = TRUE
			next_win = world.time - 100
		else if (!(alive_n_of_side(faction2)))
			current_winner = roundend_condition_def2army(faction1)
			current_loser = roundend_condition_def2army(faction2)
			ticker.finished = TRUE
			next_win = world.time - 100

		lastcheck = world.realtime + 600

	if (!persistence_round_active())
		update_win_condition()
	check_events()
	if (nomads)
		sync_autoresearch_baselines()
		// With book research the era moves only when a capstone is finished
		// (book_research_node_finished), never by faction research points.
		if (book_research_enabled())
			return
		if (!age1_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age1_lim && research_time() > 36000)
					legacy_age_advance(1, "313 B.C.", "<big>The world has advanced into the Bronze Age!</big>")
					age1_done = TRUE
					age2_timer = (research_time() + age2_timer)
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 25
					break

		else if (!age2_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age2_lim && research_time() >= age2_timer)
					legacy_age_advance(2, "1013", "<big>The world has advanced into the Medieval Age!</big>")
					age2_done = TRUE
					age3_timer = (research_time() + age3_timer)
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 50
					break

		else if (!age3_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age3_lim && research_time() >= age3_timer)
					legacy_age_advance(3, "1713", "<big>The world has advanced into the Imperial Age!</big>")
					age3_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 80
					break

		else if (!age4_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age4_lim && research_time() >= age4_timer)
					legacy_age_advance(4, "1873", "<big>The world has advanced into the Industrial Age!</big>")
					age4_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 105
					break
		else if (!age5_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age5_lim && research_time() >= age5_timer)
					legacy_age_advance(5, "1903", "<big>The world has advanced into the Early Modern Age!</big>")
					age5_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 120
					break
		else if (!age6_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age6_lim && research_time() >= age6_timer)
					legacy_age_advance(6, "1943", "<big>The world has advanced into the Second World War!</big>")
					age6_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 145
					break
		else if (!age7_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age7_lim && research_time() >= age7_timer)
					legacy_age_advance(7, "1969", "<big>The world has advanced into the Cold War!</big>")
					age7_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 175
					break
		else if (!age8_done)
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age8_lim && research_time() >= age8_timer)
					legacy_age_advance(8, "2013", "<big>The world has advanced into the Modern Age!</big>")
					age8_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 210
					break
		else if (!age9_done && ordinal_age < 9) // age9_done is not saved; a restored 2026 world keeps its ordinal age
			var/count = 0
			for(var/i = 1, i <= custom_faction_nr.len, i++)
				count = custom_civs[custom_faction_nr[i]][1]+custom_civs[custom_faction_nr[i]][2]+custom_civs[custom_faction_nr[i]][3]
				if (count > age9_lim && research_time() >= age9_timer)
					legacy_age_advance(9, "2026", "<big>The world has advanced into the Digital Age!</big>")
					age9_done = TRUE
					if (!map.chad_mode && !map.chad_mode_plus)
						default_research = 240
					break
// Legacy pacing never moves the world backward. An era capstone (see
// complete_node) can raise ordinal_age without setting the age flags, so a
// later legacy step for an older age only marks that age done.
/// Advances the age to new_ordinal and new_year, announcing message. Returns FALSE if already at or past it.
/obj/map_metadata/proc/legacy_age_advance(new_ordinal, new_year, message)
	if (ordinal_age >= new_ordinal)
		return FALSE
	to_chat(world, message)
	age = new_year
	set_ordinal_age()
	return TRUE

/// Hook for map events. Returns TRUE by default.
/obj/map_metadata/proc/check_events()
	return TRUE

// Opt-in helper for maps with fixed faction-specific side walls.
// Shared faction grace wall. Inside wall_area, a tile of one_area holds back
// one_faction and a tile of two_area holds back two_faction for the whole round;
// any other wall_area tile blocks everyone until the grace timer of grace_side
// (1 or 2) ends. Pass null for two_area on maps with a single faction wall.
/// Returns TRUE when H on turf T is blocked by a faction grace wall in wall_area.
/obj/map_metadata/proc/check_faction_grace_wall(var/mob/living/human/H, var/turf/T, one_faction, two_faction, grace_side = 1, wall_area = /area/caribbean/no_mans_land/invisible_wall, one_area = /area/caribbean/no_mans_land/invisible_wall/one, two_area = /area/caribbean/no_mans_land/invisible_wall/two)
	if (!istype(H) || !istype(T))
		return FALSE
	var/area/A = get_area(T)
	if (!istype(A, wall_area))
		return FALSE
	if (istype(A, one_area))
		return H.faction_text == one_faction
	if (two_area && istype(A, two_area))
		return H.faction_text == two_faction
	if (grace_side == 2)
		return !faction2_can_cross_blocks()
	return !faction1_can_cross_blocks()

/// Returns TRUE when H on turf T is blocked by a Caribbean blocking area.
/obj/map_metadata/proc/check_caribbean_block(var/mob/living/human/H, var/turf/T)
	if (!istype(H) || !istype(T))
		return FALSE
	var/area/A = get_area(T)
	if (caribbean_blocking_area_types.Find(A.type))
		if (!H.original_job)
			return FALSE
		else
			if (H.faction_text == faction1)
				return !faction1_can_cross_blocks()
			if (H.faction_text == faction2)
				return !faction2_can_cross_blocks()
	return FALSE

/// Returns TRUE when faction 2 may cross the grace wall blocks.
/obj/map_metadata/proc/faction2_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= grace_wall_timer || admin_ended_all_grace_periods)

/// Returns TRUE when faction 1 may cross the grace wall blocks.
/obj/map_metadata/proc/faction1_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= grace_wall_timer || admin_ended_all_grace_periods)


/// Returns TRUE when the special faction may cross blocks. Always TRUE by default.
/obj/map_metadata/proc/specialfaction_can_cross_blocks()
	return TRUE

/// Returns TRUE when both main factions may cross, meaning the game has really started.
/obj/map_metadata/proc/game_really_started()
	return (faction1_can_cross_blocks() && faction2_can_cross_blocks())

/// Returns whether job J is enabled on this map, using its allowed maps list when it has one.
/obj/map_metadata/proc/job_enabled_specialcheck(var/datum/job/J)
	// new logic: if the job specifies which maps it belongs to, use that exclusively
	if (J.allowed_maps.len > 0)
		. = (ID in J.allowed_maps)
		return .

/// Returns the message announcing that faction may now cross the invisible wall.
/obj/map_metadata/proc/cross_message(faction)
	return "<font size = 4>The [faction_const2name(faction,ordinal_age)] may now cross the invisible wall!</font>"

/// Returns the message announcing that faction may no longer cross the invisible wall.
/obj/map_metadata/proc/reverse_cross_message(faction)
	return "<span class = 'userdanger'>The [faction_const2name(faction,ordinal_age)] may no longer cross the invisible wall!</span>"


// old game mode stuff
/// Returns TRUE when enough players are ready for the round to start.
/obj/map_metadata/proc/can_start()

	var/playercount = 0
	var/only_client_is_host = FALSE
	for (var/mob/new_player/player in new_player_mob_list)
		if (player.client)
			if (!player.client.is_minimized())
				++playercount
			if (player && player.key == world.host) // client.is_minimized() takes a while, so the player may not still exist
				only_client_is_host = TRUE

	if (playercount >= required_players || only_client_is_host)
		to_chat(world, mission_start_message)
		return TRUE

	return FALSE

/// Updates the win condition each tick, ending the round when a capture countdown completes.
/obj/map_metadata/proc/update_win_condition()

	if (capture_countdown_elapsed())
		return FALSE
	if (!nomads && !is_singlefaction && map.ID != MAP_NOMADS_PERSISTENCE_BETA && map.ID != MAP_NATIONSRP_COLDWAR_CMP)
		update_capture_state()
		return TRUE

// Shared objective-capture countdown. Maps that keep the standard two-side
// capture rules call capture_countdown_elapsed() and update_capture_state()
// from their update_win_condition() and keep their own deadline and battle
// report around them. The capture_* vars only change the announcement text.

// Ends the round once a held objective's countdown runs out. Returns TRUE when
// update_win_condition() must stop and return FALSE.
/// Returns TRUE and ends the round when the win countdown has elapsed.
/obj/map_metadata/proc/capture_countdown_elapsed()
	if (world.time < next_win || next_win == -1)
		return FALSE
	if (win_condition_spam_check)
		return TRUE
	ticker.finished = TRUE
	var/message = ""
	if (!map.civilizations)
		message = "The [battle_name ? battle_name : "battle"] has ended in a stalemate!"
	else
		message = "The round has ended!"
	if (current_winner && current_loser)
		message = "The battle is over! The [current_winner] was victorious over the [current_loser][battle_name ? " in the [battle_name]" : ""]!"
	if (capture_notice_in_font)
		to_chat(world, "<font size = 4><span class = 'notice'>[message]</span></font>")
	else
		to_chat(world, SPAN_NOTICE("<font size = 4>[message]</font>"))
	win_condition_spam_check = TRUE
	return TRUE

// Starts, keeps or cancels the capture countdown. Side 1 taking side 2's base
// is checked first, then side 2 taking side 1's; a 1.33 majority uses the short
// timer and a 1.01 majority the long one.
/// Updates which side is capturing the objective, announcing when control is lost.
/obj/map_metadata/proc/update_capture_state()
	if (!capture_branch(1, 2, 1.33, FALSE) && !capture_branch(1, 2, 1.01, TRUE) && !capture_branch(2, 1, 1.33, FALSE) && !capture_branch(2, 1, 1.01, TRUE))
		if (current_win_condition != no_winner && current_winner && current_loser)
			if (capture_objective_name)
				to_chat(world, "<font size = 3>The [current_winner] has lost control of the [capture_objective_name]!</font>")
			else
				to_chat(world, "<font size = 3>The [current_winner] has lost control of the [army2name(current_loser)] base!</font>")
			current_winner = null
			current_loser = null
		next_win = -1
		current_win_condition = no_winner
		win_condition.hash = 0
	last_win_condition = win_condition.hash

// One step of the capture chain. Returns TRUE when the attackers hold the
// defenders' base by the threshold, which ends the chain even if the defenders
// also hold the attackers' base (then nothing changes this tick).
/// Checks one capture direction for attacker against defender, using threshold and long_timer. Returns FALSE if no capture applies.
/obj/map_metadata/proc/capture_branch(attacker, defender, threshold, long_timer)
	if (!win_condition.check(typesof(roundend_condition_sides[roundend_condition_sides[defender]]), roundend_condition_sides[attacker], roundend_condition_sides[defender], threshold, TRUE))
		return FALSE
	if (!win_condition.check(typesof(roundend_condition_sides[roundend_condition_sides[attacker]]), roundend_condition_sides[defender], roundend_condition_sides[attacker], threshold))
		if (last_win_condition != win_condition.hash)
			var/defender_flag = roundend_condition_sides[defender][1]
			var/objective = capture_objective_name ? capture_objective_name : "[roundend_condition_def2name(defender_flag)] base"
			current_win_condition = "The [roundend_condition_def2army(roundend_condition_sides[attacker][1])] [capture_verb] captured the [objective]! They will win in {time} minute{s}."
			next_win = world.time + (long_timer ? long_win_time(defender_flag) : short_win_time(defender_flag))
			announce_current_win_condition()
			current_winner = roundend_condition_def2army(roundend_condition_sides[attacker][1])
			current_loser = roundend_condition_def2army(roundend_condition_sides[defender][1])
	return TRUE

// Message for capture_step's message_id; maps with their own capture chain
// override it. Built only when a capture is announced.
/// Returns the capture message for id. Null by default.
/obj/map_metadata/proc/capture_message(id)
	return null

// capture_branch with a map-specific message and timer argument, for maps
// whose copied capture chains differ only in wording and timers.
/// Applies one capture step for attacker against defender, setting the win condition message and timer.
/obj/map_metadata/proc/capture_step(attacker, defender, threshold, long_timer, timer_arg, message_id)
	if (!win_condition.check(typesof(roundend_condition_sides[roundend_condition_sides[defender]]), roundend_condition_sides[attacker], roundend_condition_sides[defender], threshold, TRUE))
		return FALSE
	if (!win_condition.check(typesof(roundend_condition_sides[roundend_condition_sides[attacker]]), roundend_condition_sides[defender], roundend_condition_sides[attacker], threshold))
		if (last_win_condition != win_condition.hash)
			current_win_condition = capture_message(message_id)
			next_win = world.time + (long_timer ? long_win_time(timer_arg) : short_win_time(timer_arg))
			announce_current_win_condition()
			current_winner = roundend_condition_def2army(roundend_condition_sides[attacker][1])
			current_loser = roundend_condition_def2army(roundend_condition_sides[defender][1])
	return TRUE

/// Returns whether side currently occupies the base, using the current win condition.
/obj/map_metadata/proc/has_occupied_base(side)

	// hack
	if (current_win_condition == no_winner)
		return FALSE

	var/list/soldiers = list(
		CIVILIAN = 0,
		BRITISH = 0,
		PORTUGUESE = 0,
		SPANISH = 0,
		FRENCH = 0,
		INDIANS = 0,
		PIRATES = 0,
		DUTCH = 0,
		ITALIAN = 0,
		ROMAN = 0,
		GREEK = 0,
		ARAB = 0,
		JAPANESE = 0,
		RUSSIAN = 0,
		CHECHEN = 0,
		FINNISH = 0,
		POLISH = 0,
		NORWEGIAN = 0,
		SWEDISH = 0,
		DANISH = 0,
		GERMAN = 0,
		AMERICAN = 0,
		VIETNAMESE = 0,
		CHINESE = 0,
		FILIPINO = 0,
		BLUEFACTION = 0,
		REDFACTION = 0,
		CAFR = 0,
		TSFSR = 0,
		)

	if (!(side in soldiers))
		soldiers[side] = 0

	var/s1 = 0
	var/s2 = 0

	for (var/mob/living/human/H in human_mob_list)

		var/datum/job/job = H.original_job

		if (!job)
			continue

		if (H.stat != DEAD && H.stat != UNCONSCIOUS && !H.restrained() && ((H.weakened+H.stunned) == 0) && H.client && roundend_condition_sides.len >= 2)
			if (job.base_type_flag() in soldiers)
				var/H_area = get_area(H)
				if (job.base_type_flag() in roundend_condition_sides[1])
					if (istype(H_area, roundend_condition_sides[roundend_condition_sides[2]]))
						++s1
				else if (job.base_type_flag() in roundend_condition_sides[2])
					if (istype(H_area, roundend_condition_sides[roundend_condition_sides[1]]))
						++s2
			else
				var/M = "WARNING: could not find '[job.base_type_flag()]' in local list soldiers in proc '/obj/map/proc/has_occupied_base()'. Please contact a coder."
				log_admin(M)
				message_admins(M)
				log_debug(M)

	if (side in roundend_condition_sides[1])
		return s2 > s1
	else if (side in roundend_condition_sides[2])
		return s1 > s2

	return FALSE

/// Returns the minutes remaining until the round is won.
/obj/map_metadata/proc/next_win_time()
	return round((next_win - world.time)/600)

/// Returns the current win condition text with the time and plural filled in.
/obj/map_metadata/proc/current_stat_message()
	var/next_win_time = max(0, next_win_time())
	. = current_win_condition
	. = replacetext(., "{time}", next_win_time)
	if (next_win_time == 1)
		. = replacetext(., "{s}", "")
	else
		. = replacetext(., "{s}", "s")
	return .

/// Announces the current win condition to the whole world.
/obj/map_metadata/proc/announce_current_win_condition()
	to_chat(world, "<font size = 3>[current_stat_message()]</font>")

/// Returns the short capture time for faction, based on player count and who is alive.
/obj/map_metadata/proc/short_win_time(faction)
	if (!(alive_n_of_side(faction1)) || !(alive_n_of_side(faction2)))
		return 600
	else
		if (clients.len >= 20)
			return 3000 // 5 minutes
		else
			return 1200 // 2 minutes

/// Returns the long capture time for faction, based on player count and who is alive.
/obj/map_metadata/proc/long_win_time(faction)
	if (!(alive_n_of_side(faction1)) || !(alive_n_of_side(faction2)))
		return 600
	else
		if (clients.len >= 20)
			return 4200 // 7 minutes
		else
			return 2400 // 4 minutes

/// Returns the display name of the faction define.
/obj/map_metadata/proc/roundend_condition_def2name(define)
	switch (define)
		if (BRITISH)
			return "British"
		if (PIRATES)
			return "Pirate"
		if (CIVILIAN)
			return "Colonist"
		if (INDIANS)
			return "Native"
		if (FRENCH)
			return "French"
		if (PORTUGUESE)
			return "Portuguese"
		if (SPANISH)
			return "Spanish"
		if (DUTCH)
			return "Dutch"
		if (ITALIAN)
			return "Italian"
		if (ROMAN)
			if(map.ID == MAP_WHITERUN)
				return "Empire"
			else
				return "Roman"
		if (GERMAN)
			return "German"
		if (GREEK)
			return "Greek"
		if (ARAB)
			return "Arab"
		if (JAPANESE)
			return "Japanese"
		if (RUSSIAN)
			return "Russian"
		if (CHECHEN)
			return "Chechen"
		if (FINNISH)
			return "Finnish"
		if (NORWEGIAN)
			return "Norwegian"
		if (SWEDISH)
			return "Swedish"
		if (DANISH)
			return "Danish"
		if (AMERICAN)
			return "American"
		if (VIETNAMESE)
			return "Vietnamese"
		if (CHINESE)
			return "Chinese"
		if (FILIPINO)
			return "Filipino"
		if (POLISH)
			return "Polish"
		if (BLUEFACTION)
			return "Blugoslavia"
		if (REDFACTION)
			return "Redmenia"

/// Returns the army name of the faction define, which can depend on the map.
/obj/map_metadata/proc/roundend_condition_def2army(define)
	switch (define)
		if (BRITISH)
			if (map.ID == MAP_TWOTRIBES)
				return "Red Tribe"
			else
				return "British Empire"
		if (PIRATES)
			return "Pirate crew"
		if (CIVILIAN)
			return "Colonists"
		if (INDIANS)
			return "Native Tribe"
		if (FRENCH)
			if (map.ID == MAP_TWOTRIBES)
				return "Blue Tribe"
			else
				return "French Empire"
		if (PORTUGUESE)
			return "Portuguese Empire"
		if (SPANISH)
			return "Spanish Empire"
		if (DUTCH)
			return "Dutch Republic"
		if (ITALIAN)
			return "Italian Royal Army"
		if (ROMAN)
			if (map.ID == MAP_WHITERUN)
				return "Imperial Army"
			else
				return "Roman Republic"
		if (GREEK)
			return "Greek States"
		if (ARAB)
			return "Arabic Caliphate"
		if (JAPANESE)
			return "Japanese Empire"
		if (RUSSIAN)
			return "Russian Empire"
		if (CHECHEN)
			return "Chechen Republic of Ichkeria"
		if (FINNISH)
			return "Republic of Finland"
		if (NORWEGIAN)
			return "Kingdom of Norway"
		if (SWEDISH)
			return "Kingdom of Sweden"
		if (DANISH)
			return "Kingdom of Denmark"
		if (GERMAN)
			return "German Empire"
		if (AMERICAN)
			return "United States"
		if (VIETNAMESE)
			return "Vietcong group"
		if (CHINESE)
			return "People's Liberation Army"
		if (FILIPINO)
			return "Philippine Revolutionary Army"
		if (POLISH)
			return "Polish Home Army"
		if (BLUEFACTION)
			return "Blugoslavian Armed Forces"
		if (REDFACTION)
			if (map.ID == MAP_ROTSTADT)
				return "Rotstadt People's Republic"
			else
				return "Redmenia Defence Force"
		if (CAFR)
			return "CAFR Armed Forces"
		if (TSFSR)
			return "Turkestan Red Army"
/// Returns the short faction name for the army name.
/obj/map_metadata/proc/army2name(army)
	switch (army)
		if ("British Empire")
			return "British"
		if ("Pirate crew")
			return "Pirate"
		if ("Colonists")
			return "Colonist"
		if ("Native Tribe")
			return "Native"
		if ("French Empire")
			return "French"
		if ("Portuguese Empire")
			return "Portuguese"
		if ("Spanish Empire")
			return "Spanish"
		if ("Dutch Republic")
			return "Dutch"
		if ("Italian Royal Army")
			return "Italian"
		if ("Roman Republic")
			return "Roman"
		if ("Imperial Army")
			return "Empire"
		if ("Greek States")
			return "Greek"
		if ("Arabic Caliphate")
			return "Arab"
		if ("Japanese Empire")
			return "Japanese"
		if ("Russian Empire")
			return "Russian"
		if ("German Empire")
			return "German"
		if ("United States")
			return "American"
		if ("Vietcong group")
			return "Vietnamese"
		if ("People's Liberation Army")
			return "Chinese"
		if ("Philippine Revolutionary Army")
			return "Filipino"
		if ("Polish Home Army")
			return "Polish"
		if ("Blugoslavian Armed Forces")
			return "Blugoslavian"
		if ("Redmenia Defence Force")
			return "Redmenian"
		if ("CAFR Armed Forces")
			return "Central Asian"
		if ("Turkestan Red Army")
			return "Turkestani"

/// Hook to relocate mob M specially. Returns FALSE by default.
/obj/map_metadata/proc/special_relocate(var/mob/M)
	return FALSE

/////////////////////////////////SEASONS//////////////////////////
/obj/map_metadata/Destroy()
	if(durable_callbacks)
		durable_callbacks.Destroy()
		durable_callbacks = null
	season_retired = TRUE
	season_epoch++
	season_queue = list()
	return ..()

/// Returns TRUE when A is a live atom, and of expected_type if one is given.
/obj/map_metadata/proc/season_candidate_valid(var/atom/A, var/expected_type)
	return A && !A.gcDestroyed && (!expected_type || istype(A, expected_type))

/// Returns TRUE when the season worker for epoch is still current.
/obj/map_metadata/proc/season_worker_valid(var/epoch)
	return !season_retired && map == src && season_epoch == epoch

// Discovery is cheap; mutation can run constructors and icon callbacks.
/// Yields periodically during season work so it does not hog the server. Returns FALSE if the work became stale.
/obj/map_metadata/proc/season_work_pause(var/epoch, var/work, var/discovery = FALSE)
	if (season_retired || map != src || season_epoch != epoch)
		return FALSE
	var/batch = discovery ? 4096 : 256
	if (world.tick_usage >= 20)
		sleep(world.tick_lag)
	else if (!(work % batch))
		// Service ready events without idling a full tick while budget remains.
		sleep(0)
	return !season_retired && map == src && season_epoch == epoch

/// Returns a list of atoms of atom_type in the world for the season work, or null if stale.
/obj/map_metadata/proc/season_world_candidates(var/atom_type, var/epoch)
	if (!season_worker_valid(epoch))
		return null
	var/list/candidates = list()
	var/work = 0
	// Native category scans avoid unrelated atoms without caching membership.
	if (ispath(atom_type, /turf))
		// Level by level: an added building level that is still all open air
		// (building_lighting.dm) holds no ground turf and is not walked.
		var/only_sky = ispath(atom_type, /turf/sky) ? null : text2path("/proc/building_level_only_sky")
		for (var/z = 1 to world.maxz)
			if (only_sky && call(only_sky)(z))
				continue
			for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
				work++
				if (!(work % 64) && !season_work_pause(epoch, work, TRUE))
					return null
				if (istype(T, atom_type) && !T.gcDestroyed)
					candidates += T
	else if (ispath(atom_type, /obj))
		var/registry_proc = null
		if (ispath(atom_type, /obj/structure/window/barrier/snowwall) || ispath(atom_type, /obj/covers/snow_wall) || ispath(atom_type, /obj/item/weapon/snowwall))
			registry_proc = text2path("/proc/env_snowwalls_registry")
		else if (ispath(atom_type, /obj/structure/sink))
			registry_proc = text2path("/proc/env_sinks_registry")
		else if (ispath(atom_type, /obj/structure/wild/tree/live_tree))
			registry_proc = text2path("/proc/env_live_trees_registry")
		if (registry_proc)
			var/list/registry = call(registry_proc)()
			if (registry)
				for (var/obj/O in registry)
					work++
					if (!(work % 64) && !season_work_pause(epoch, work, TRUE))
						return null
					if (istype(O, atom_type) && !O.gcDestroyed)
						candidates += O
		else
			for (var/obj/O in world)
				work++
				if (!(work % 64) && !season_work_pause(epoch, work, TRUE))
					return null
				if (istype(O, atom_type) && !O.gcDestroyed)
					candidates += O
	else
		for (var/atom/A in world)
			work++
			if (!(work % 64) && !season_work_pause(epoch, work, TRUE))
				return null
			if (istype(A, atom_type) && !A.gcDestroyed)
				candidates += A
	if (!season_worker_valid(epoch))
		return null
	return candidates

/// Schedules the named season phase after delay if the worker is still current.
/obj/map_metadata/proc/season_schedule_phase(var/delay, var/phase, var/epoch)
	if (!season_worker_valid(epoch))
		return
	if(durable_schedule(phase, delay)) return
	spawn(delay)
		if (!season_worker_valid(epoch))
			return
		season_queue += list(phase, epoch, FALSE, FALSE)
		season_run_queue()

/// Returns the delay in ticks before the next season change.
/obj/map_metadata/proc/season_loop_delay()
	// On the world calendar the loop wakes at the calendar's next season (world_calendar.dm).
	if (map == src && world_calendar_seasons_on())
		var/list/c = world_calendar_season()
		return max(100, round(c[3] * 600) + 50)
	var/minutes = season_duration_minutes
	if (isnull(minutes))
		minutes = config ? config.season_duration_minutes : DEFAULT_SEASON_DURATION_MINUTES
	if (!isnum(minutes) || minutes < 1 || minutes > 1440)
		minutes = DEFAULT_SEASON_DURATION_MINUTES
	return minutes * 600

/// Returns the next season phase in the cycle, or null if the cycle is invalid.
/obj/map_metadata/proc/season_next_phase()
	var/list/cycle = isnull(season_cycle) ? list("SPRING", "SUMMER", "FALL", "WINTER") : season_cycle
	if (!islist(cycle) || cycle.len < 2 || cycle.len > 4)
		return null
	var/list/seen = list()
	for (var/phase in cycle)
		if (!(phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || (phase in seen) || !isnull(cycle[phase]))
			return null
		seen += phase
	// Validate every edge before accepting any part of this installed cycle.
	for (var/i = 1, i <= cycle.len, i++)
		if (!season_edge_supported(cycle[i], cycle[(i % cycle.len) + 1]))
			return null
	var/position = cycle.Find(season)
	if (!position)
		return null
	return cycle[(position % cycle.len) + 1]

/// Returns TRUE when the season change from previous_phase to next_phase is supported.
/obj/map_metadata/proc/season_edge_supported(previous_phase, next_phase)
	if (!(previous_phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || !(next_phase in list("SPRING", "SUMMER", "FALL", "WINTER")) || previous_phase == next_phase)
		return FALSE
	// Retain the reviewed flow admission; new cold-entry edges need separate review.
	return next_phase != "WINTER" || previous_phase == "FALL"

/// Returns TRUE when next_phase follows previous_phase in the normal season order.
/obj/map_metadata/proc/season_edge_is_default(previous_phase, next_phase)
	switch (previous_phase)
		if ("SPRING") return next_phase == "SUMMER"
		if ("SUMMER") return next_phase == "FALL"
		if ("FALL") return next_phase == "WINTER"
		if ("WINTER") return next_phase == "SPRING"
	return FALSE

// The lowest level the dry season dries (flooded ground, desert swamps). Most
// maps keep the old rule, levels above 1, from when z 1 was underground; every
// region land of the persistent world has its surface at z 1 and sets 1.
/obj/map_metadata/var/season_dry_min_z = 2

// Constant source profiles only, never executable configuration. Every fresh
// filtered snapshot and mutation shares the current worker's budget/epoch.
/// Replaces turfs of old_type with new_type in area_type for the season change. Returns FALSE if the work became stale.
/obj/map_metadata/proc/season_replace_terrain(area_type, old_type, new_type, epoch, climate = null, upper_only = FALSE)
	var/season_work = 0
	for (var/turf/T in get_area_turfs(area_type, null, old_type, src, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return FALSE
		if (!season_candidate_valid(T, old_type))
			continue
		var/area/A = get_area(T)
		if ((climate && A.climate != climate) || (upper_only && T.z < season_dry_min_z))
			continue
		T.ChangeTurf(new_type)
	return season_worker_valid(epoch)

/// Removes snow walls when the season turns warm. Returns FALSE if the work became stale.
/obj/map_metadata/proc/season_reconcile_warm(epoch)
	var/season_work = 0
	for (var/snow_type in list(/obj/structure/window/barrier/snowwall, /obj/covers/snow_wall, /obj/item/weapon/snowwall))
		for (var/obj/S in season_world_candidates(snow_type, epoch))
			if (!season_work_pause(epoch, ++season_work))
				return FALSE
			if (!season_candidate_valid(S, snow_type))
				continue
			var/area/A = get_area(S)
			if (A.climate != "tundra" && A.climate != "taiga")
				qdel(S)
	return season_worker_valid(epoch)

/// Updates sinks for the wet or dry season of next_phase. Returns FALSE if the work became stale.
/obj/map_metadata/proc/season_reconcile_water(next_phase, epoch)
	var/wet = next_phase == "SPRING"
	var/season_work = 0
	for (var/obj/structure/sink/S in season_world_candidates(/obj/structure/sink, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return FALSE
		if (!season_candidate_valid(S, /obj/structure/sink))
			continue
		if (!istype(S, /obj/structure/sink/well) && !istype(S, /obj/structure/sink/puddle))
			continue
		if (!wet && !istype(get_area(S), /area/caribbean/nomads/desert))
			continue
		S.dry = !wet
		S.update_icon()
	var/list/changes
	if (wet)
		changes = list(
			list(/area, /turf/floor/dirt/flooded, /turf/floor/beach/water/flooded),
			list(/area, /turf/floor/dirt/ploughed/flooded, /turf/floor/beach/water/flooded),
			list(/area/caribbean/nomads/desert, /turf/floor/beach/drywater, /turf/floor/beach/water/swamp),
			list(/area/caribbean/nomads/desert, /turf/floor/beach/drywater2, /turf/floor/beach/water/deep/swamp))
	else
		changes = list(
			list(/area/caribbean/nomads/desert, /turf/floor/beach/water/swamp, /turf/floor/beach/drywater),
			list(/area/caribbean/nomads/desert, /turf/floor/beach/water/deep/swamp, /turf/floor/beach/drywater2),
			list(/area, /turf/floor/beach/water/flooded, /turf/floor/dirt/flooded))
	for (var/list/change in changes)
		if (!season_replace_terrain(change[1], change[2], change[3], epoch, null, !wet))
			return FALSE
	return season_worker_valid(epoch)

/// Cleans up the world for a non-standard season change from previous_phase to next_phase. Returns FALSE if unsupported.
/obj/map_metadata/proc/season_reconcile_edge(previous_phase, next_phase, epoch)
	if (!season_worker_valid(epoch) || !season_edge_supported(previous_phase, next_phase))
		return FALSE
	if (season_edge_is_default(previous_phase, next_phase))
		return TRUE // No additional cleanup on canonical edges.
	if (!season_reconcile_warm(epoch))
		return FALSE
	return season_reconcile_water(next_phase, epoch)

/// Schedules the repeating season loop if it is not already scheduled.
/obj/map_metadata/proc/season_schedule_loop()
	if (season_retired || season_loop_scheduled || map != src)
		return
	season_loop_scheduled = TRUE
	var/delay = season_loop_delay()
	season_note_next_change(delay)
	if(durable_schedule("season_loop", delay)) return
	spawn(delay)
		season_loop_scheduled = FALSE
		if (!season_retired && map == src)
			seasons()

/// Queues a season change, optionally looping and forcing it, and advances decay if requested.
/obj/map_metadata/proc/seasons(var/looping = TRUE, var/force = FALSE, var/advance_decay = null)
	if (season_retired || map != src)
		return
	advance_decay = season_decay_requested(force, advance_decay)
	// Anchor the recurring cadence to requests while terrain work yields.
	if (looping)
		season_schedule_loop()
	// On the world calendar a natural change only steps toward the calendar's
	// season; a forced (admin) change holds until the calendar's next season.
	if (world_calendar_seasons_on())
		if (force)
			var/list/c = world_calendar_season()
			world_calendar_season_hold = world.time + round(c[3] * 600)
		else if (!world_calendar_season_due())
			return
	// Flat scalar records retain each natural request and no actor/turf references.
	if (force)
		for (var/i = 1, i <= season_queue.len, i += 4)
			if (season_queue[i] == "transition" && season_queue[i+2])
				season_queue[i+1] = looping
				season_queue[i+3] = advance_decay
				return
	season_queue += list("transition", looping, force, advance_decay)
	season_run_queue()

/// Processes queued season changes one at a time.
/obj/map_metadata/proc/season_run_queue()
	if (season_busy)
		return
	season_busy = TRUE
	try
		while (season_queue.len && !season_retired && map == src)
			var/kind = season_queue[1]
			var/value = season_queue[2]
			var/force = season_queue[3]
			var/advance_decay = season_queue[4]
			season_queue.Cut(1, 5)
			if(kind == "nomads_transition")
				durable_nomads_apply(value, advance_decay)
			else if (kind == "transition")
				// Reject author policy before retiring delayed work or touching climate.
				if (!isnull(season_cycle) && !season_next_phase())
					continue
				var/epoch = season_epoch
				if ((force || config.seasons_on) && (season in list("FALL", "WINTER", "SPRING", "SUMMER")))
					var/previous_phase = season
					season_epoch++
					durable_cancel_season_phases()
					epoch = season_epoch
					season_apply(force, advance_decay, epoch)
					if (season_worker_valid(epoch) && !season_reconcile_edge(previous_phase, season, epoch))
						continue
				// Subtype completion historically also ran when seasons were disabled.
				if (season_worker_valid(epoch))
					season_transition_complete(epoch)
			else if (season_worker_valid(value))
				call(src, kind)(value)
	catch (var/exception/E)
		if(uses_durable_metadata())
			durable_nomads_fail("calendar phase failure")
		season_queue = list()
		season_busy = FALSE
		throw E
	if (season_retired || map != src)
		season_queue = list()
	season_busy = FALSE

/// Hook called when a season transition for epoch is complete. Does nothing by default.
/obj/map_metadata/proc/season_transition_complete(var/epoch)
	return

/obj/map_metadata/persistence_runtime_var(var/key)
	if(key == "nomads_event_busy" || key == "nomads_active_event" || key == "nomads_recovery_required") return TRUE
	if (key in list("construction_last_season", "elevation_default_metres", "elevation_regions", "elevation_regions_text", "elevation_profile_cache", "season_duration_minutes", "season_cycle", "weather_timing", "weather_transitions", "durable_callbacks", "research_clock_offset", "autoresearch_pending", "season_retired", "season_busy", "season_epoch", "season_queue", "season_loop_scheduled"))
		return TRUE
	return ..(key)

/// Applies the season change for epoch, moving to the next season phase and scheduling its follow-up work.
/obj/map_metadata/proc/season_apply(var/force, var/advance_decay, var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	var/next_phase = season_next_phase()
	if (!next_phase)
		return
	if (force || config.seasons_on)
		if (next_phase == "WINTER")
			season = "WINTER"
			record_abandonment_season_change(advance_decay)
			to_chat(world, "<big>The <b>Winter</b> has started. In the hot climates, the wet season has started.</big>")
			change_weather_somehow()
			season_schedule_phase(1200, "season_phase_1", epoch)
			for (var/turf/floor/dirt/flooded/D in season_world_candidates(/turf/floor/dirt/flooded, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(D, /turf/floor/dirt/flooded))
					continue
				D.ChangeTurf(/turf/floor/beach/water/flooded)
			for (var/turf/floor/dirt/ploughed/flooded/D in season_world_candidates(/turf/floor/dirt/ploughed/flooded, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(D, /turf/floor/dirt/ploughed/flooded))
					continue
				D.ChangeTurf(/turf/floor/beach/water/flooded)
			for (var/obj/structure/sink/S in season_world_candidates(/obj/structure/sink, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(S, /obj/structure/sink))
					continue
				if (istype(S, /obj/structure/sink/well) || istype(S, /obj/structure/sink/puddle))
					S.dry = FALSE
					S.update_icon()
			for (var/turf/floor/beach/drywater/B in get_area_turfs(/area/caribbean/nomads/desert, null, /turf/floor/beach/drywater, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(B, /turf/floor/beach/drywater))
					continue
				B.ChangeTurf(/turf/floor/beach/water/swamp)
			for (var/turf/floor/beach/drywater2/C in get_area_turfs(/area/caribbean/nomads/desert, null, /turf/floor/beach/drywater2, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(C, /turf/floor/beach/drywater2))
					continue
				C.ChangeTurf(/turf/floor/beach/water/deep/swamp)
			for (var/turf/floor/dirt/jungledirt/JD in get_area_turfs(/area/caribbean/nomads/forest/Jungle, null, /turf/floor/dirt/jungledirt, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(JD, /turf/floor/dirt/jungledirt))
					continue
				if (prob(50))
					JD.ChangeTurf(/turf/floor/grass/jungle)
			for (var/turf/floor/dirt/dry_lava/JD in get_area_turfs(/area/caribbean/nomads/forest/Jungle, null, /turf/floor/dirt/dry_lava, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(JD, /turf/floor/dirt/dry_lava))
					continue
				if (prob(50))
					JD.ChangeTurf(/turf/floor/grass/jungle)
			for (var/turf/floor/dirt/jungledirt/JD2 in get_area_turfs(/area/caribbean/nomads/forest/savanna, null, /turf/floor/dirt/jungledirt, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(JD2, /turf/floor/dirt/jungledirt))
					continue
				if (prob(50))
					JD2.ChangeTurf(/turf/floor/grass/jungle)
			for (var/turf/floor/dirt/burned/BD in get_area_turfs(/area/caribbean/nomads/desert, null, /turf/floor/dirt/burned, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(BD, /turf/floor/dirt/burned))
					continue
				if (prob(75))
					BD.ChangeTurf(/turf/floor/dirt)
			for (var/turf/floor/dirt/burned/BDD in get_area_turfs(/area/caribbean/nomads/forest/Jungle, null, /turf/floor/dirt/burned, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(BDD, /turf/floor/dirt/burned))
					continue
				if (prob(75))
					BDD.ChangeTurf(/turf/floor/dirt/jungledirt)
			for (var/turf/floor/dirt/burned/BDD2 in get_area_turfs(/area/caribbean/nomads/forest/savanna, null, /turf/floor/dirt/burned, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(BDD2, /turf/floor/dirt/burned))
					continue
				if (prob(75))
					BDD2.ChangeTurf(/turf/floor/dirt/jungledirt)
		else if (next_phase == "SUMMER")
			season = "SUMMER"
			record_abandonment_season_change(advance_decay)
			to_chat(world, "<big>The <b>Summer</b> has started. In the hot climates, the dry season has started.</big>")
			change_weather_somehow()
			season_schedule_phase(300, "season_phase_2", epoch)
			for(var/obj/structure/sink/S in get_area_turfs(/area/caribbean/nomads/desert, null, null, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(S, /obj/structure/sink))
					continue
				if (istype(S, /obj/structure/sink/well) || istype(S, /obj/structure/sink/puddle))
					S.dry = TRUE
					S.update_icon()
			for (var/turf/floor/beach/water/swamp/D in get_area_turfs(/area/caribbean/nomads/desert, null, /turf/floor/beach/water/swamp, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(D, /turf/floor/beach/water/swamp))
					continue
				if (D.z >= season_dry_min_z)
					D.ChangeTurf(/turf/floor/beach/drywater)
			for (var/turf/floor/beach/water/deep/swamp/DS in get_area_turfs(/area/caribbean/nomads/desert, null, /turf/floor/beach/water/deep/swamp, src, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(DS, /turf/floor/beach/water/deep/swamp))
					continue
				if (DS.z >= season_dry_min_z)
					DS.ChangeTurf(/turf/floor/beach/drywater2)
			for (var/turf/floor/beach/water/flooded/DF in season_world_candidates(/turf/floor/beach/water/flooded, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(DF, /turf/floor/beach/water/flooded))
					continue
				if (DF.z >= season_dry_min_z)
					DF.ChangeTurf(/turf/floor/dirt/flooded)
		else if (next_phase == "SPRING")
			season = "SPRING"
			record_abandonment_season_change(advance_decay)
			to_chat(world, "<big>The weather is getting warmer. It is now <b>Spring</b>. In the hot climates, the wet season continues.</big>")
			season_schedule_phase(900, "season_phase_3", epoch)
			season_schedule_phase(150, "season_phase_4", epoch)
			season_schedule_phase(3000, "season_phase_5", epoch)
		else if (next_phase == "FALL")
			season = "FALL"
			record_abandonment_season_change(advance_decay)
			to_chat(world, "<big>The leaves start to fall and the weather gets colder. It is now <b>Fall</b>. In the hot climates, the dry season continues.</big>")
			season_schedule_phase(900, "season_phase_6", epoch)
			for (var/turf/floor/dirt/burned/BD in season_world_candidates(/turf/floor/dirt/burned, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(BD, /turf/floor/dirt/burned))
					continue
				var/area/A = get_area(BD)
				if (istype(A, /area/caribbean/nomads/forest/Jungle) || istype(A, /area/caribbean/nomads/forest/savanna))
					BD.ChangeTurf(/turf/floor/dirt/jungledirt)
				else
					BD.ChangeTurf(/turf/floor/dirt)
			for (var/turf/floor/grass/G in season_world_candidates(/turf/floor/grass, epoch))
				if (!season_work_pause(epoch, ++season_work))
					return
				if (!season_candidate_valid(G, /turf/floor/grass))
					continue
				G.update_icon()
			season_schedule_phase(100, "season_phase_7", epoch)
			season_schedule_phase(15000, "season_phase_8", epoch)

/// Season follow-up phase 1, which updates trees for the new season.
/obj/map_metadata/proc/season_phase_1(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	for (var/obj/structure/wild/tree/live_tree/TREES in season_world_candidates(/obj/structure/wild/tree/live_tree, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(TREES, /obj/structure/wild/tree/live_tree))
			continue
		TREES.change_season()

/// Season follow-up phase 2, which updates trees for the new season.
/obj/map_metadata/proc/season_phase_2(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	for (var/obj/structure/wild/tree/live_tree/TREES in season_world_candidates(/obj/structure/wild/tree/live_tree, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(TREES, /obj/structure/wild/tree/live_tree))
			continue
		TREES.change_season()

/// Season follow-up phase 3, which updates trees for the new season.
/obj/map_metadata/proc/season_phase_3(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	for (var/obj/structure/wild/tree/live_tree/TREES in season_world_candidates(/obj/structure/wild/tree/live_tree, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(TREES, /obj/structure/wild/tree/live_tree))
			continue
		TREES.change_season()

/// Season follow-up phase 4, which clears weather and updates snow structures.
/obj/map_metadata/proc/season_phase_4(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	change_weather(WEATHER_NONE)
	for (var/obj/structure/window/barrier/snowwall/SW1 in season_world_candidates(/obj/structure/window/barrier/snowwall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW1, /obj/structure/window/barrier/snowwall))
			continue
		var/area/A = get_area(SW1)
		if (A.climate != "tundra" && A.climate != "taiga")
			if (prob(60))
				qdel(SW1)
	for (var/obj/covers/snow_wall/SW2 in season_world_candidates(/obj/covers/snow_wall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW2, /obj/covers/snow_wall))
			continue
		var/area/A = get_area(SW2)
		if (A.climate != "tundra" && A.climate != "taiga")
			if (prob(60))
				qdel(SW2)
	for (var/obj/item/weapon/snowwall/SW3 in season_world_candidates(/obj/item/weapon/snowwall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW3, /obj/item/weapon/snowwall))
			continue
		var/area/A = get_area(SW3)
		if (A.climate != "tundra" && A.climate != "taiga")
			if (prob(60))
				qdel(SW3)

/// Season follow-up phase 5, which updates dirt turfs in semi-arid areas.
/obj/map_metadata/proc/season_phase_5(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	for (var/turf/floor/dirt/D in get_area_turfs(/area/caribbean/nomads/semiarid, null, /turf/floor/dirt, src, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(D, /turf/floor/dirt))
			continue
		var/area/A = get_area(D)
		if (A.climate == "semiarid" && !istype(D, /turf/floor/dirt/dust) && !istype(D, /turf/floor/dirt/underground))
			if (prob(40))
				D.ChangeTurf(/turf/floor/grass)

	// Cut grass grows back unless something is built over it (grass_regrowth.dm).
	for (var/turf/floor/dirt/cut_grass/CG in season_world_candidates(/turf/floor/dirt/cut_grass, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(CG, /turf/floor/dirt/cut_grass))
			continue
		CG.spring_regrow()

	for (var/obj/structure/window/barrier/snowwall/SW1 in season_world_candidates(/obj/structure/window/barrier/snowwall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW1, /obj/structure/window/barrier/snowwall))
			continue
		var/area/A = get_area(get_turf(SW1))
		if (A.climate != "tundra" && A.climate != "taiga")
			qdel(SW1)
	for (var/obj/covers/snow_wall/SW2 in season_world_candidates(/obj/covers/snow_wall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW2, /obj/covers/snow_wall))
			continue
		var/area/A = get_area(get_turf(SW2))
		if (A.climate != "tundra" &&A.climate != "taiga")
			qdel(SW2)
	for (var/obj/item/weapon/snowwall/SW3 in season_world_candidates(/obj/item/weapon/snowwall, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(SW3, /obj/item/weapon/snowwall))
			continue
		var/area/A = get_area(get_turf(SW3))
		if (A.climate != "tundra" && A.climate != "taiga")
			qdel(SW3)

/// Season follow-up phase 6, which updates trees for the new season.
/obj/map_metadata/proc/season_phase_6(var/epoch)
	if (!season_worker_valid(epoch))
		return
	var/season_work = 0
	for (var/obj/structure/wild/tree/live_tree/TREES in season_world_candidates(/obj/structure/wild/tree/live_tree, epoch))
		if (!season_work_pause(epoch, ++season_work))
			return
		if (!season_candidate_valid(TREES, /obj/structure/wild/tree/live_tree))
			continue
		TREES.change_season()

/// Season follow-up phase 7, which rolls for wet weather.
/obj/map_metadata/proc/season_phase_7(var/epoch)
	if (!season_worker_valid(epoch))
		return
	weather_roll(WEATHER_WET)

/// Season follow-up phase 8, which rolls for wet weather and schedules phase 9.
/obj/map_metadata/proc/season_phase_8(var/epoch)
	if (!season_worker_valid(epoch))
		return
	weather_roll(WEATHER_WET)
	season_schedule_phase(1200, "season_phase_9", epoch)

/// Season follow-up phase 9, the last phase of the season change.
/obj/map_metadata/proc/season_phase_9(var/epoch)
	if (!season_worker_valid(epoch))
		return
//loads faction-specific recipes, if called on /New()

/// Loads material recipes from the config file F3, or the default Caribbean file when none is given.
/obj/map_metadata/proc/load_new_recipes(F3)
	if (!F3)
		F3 = file("config/crafting/material_recipes_carib.txt")

	if (fexists(F3))
		var/list/craftlist_temp = file2list(F3,"\n")
		var/current_list = replacetext(F3,"material_recipes_","")
		current_list = replacetext(current_list,".txt","")
		for (var/i in craftlist_temp)
			if (findtext(i, ",") && findtext(i,"RECIPE: ") && !(findtext(i,"//")))
				var/tmpi = replacetext(i, "RECIPE: ", "")
				var/list/current = splittext(tmpi, ",")
				craftlist_lists[current_list] += list(current)
				if (current.len != 13)
					world.log << "Error! Recipe [current[2]] has a length of [current.len] (should be 13)."
/// Adds value stock points to the bank entries of tfaction in the global marketplace.
/obj/map_metadata/proc/give_stock_points(tfaction = "", value = 0)
	if (value == 0)
		return
	for (var/i in map.globalmarketplace)
		var/list/entry = map.globalmarketplace[i]
		if (entry[7]==0 && entry[5]=="bank" && entry[2] && entry[1]==tfaction)
			if (istype(entry[2],/mob/living/human))
				var/mob/living/human/holder = entry[2]
				map.marketplaceaccounts[holder.name] += value/2.5

/// Spawns canopy strangler mobs on jungle grass turfs, each with the given chance.
/obj/map_metadata/proc/spawn_canopy_stranglers(var/chance = 3)
	if (grass_turf_list && grass_turf_list.len)
		for (var/turf/floor/grass/jungle/T in grass_turf_list)
			if (prob(chance))
				new /mob/living/simple_animal/hostile/canopy_strangler(T)
	else
		for (var/turf/floor/grass/jungle/T in world)
			if (prob(chance))
				new /mob/living/simple_animal/hostile/canopy_strangler(T)

//this shows up alongside the global report of X alive, X injured etc
/// Hook to show the map report at round end. Does nothing by default.
/obj/map_metadata/proc/show_map_report()
	return

/// Returns TRUE when the unified environmental simulation (atmos, radiation, gravity) is enabled on level z.
/obj/map_metadata/proc/env_sim_enabled(z = 0)
	return FALSE

/// Returns the default ambient profile id for turf T on storey when no area override is set.
/obj/map_metadata/proc/env_ambient_profile_at(turf/T, storey = 0)
	return ENV_AMBIENT_EARTH

/// Returns the radiation profile datum for level z, or null to use the default for its ambient profile.
/obj/map_metadata/proc/env_rad_profile_at(z = 0)
	return null

/// Returns the base gravity in Earth Gs at turf T on storey, or null to fall back to the ambient profile.
/obj/map_metadata/proc/env_gravity_at(turf/T, storey = 0)
	return null

/// Returns the lowercase ocean basin or world region identifier for this map.
/obj/map_metadata/proc/ocean_basin_id()
	if (istext(world_region) && length(world_region))
		return lowertext(world_region)
	var/oid = (src == map) ? ocean_id() : null
	if (!istext(oid) || !length(oid))
		var/obj/map_metadata/nomads/ocean/O = src
		if (istype(O) && istext(O.ocean) && length(O.ocean))
			oid = O.ocean
	if (istext(oid) && length(oid))
		return lowertext(oid)
	if (istext(ID) && length(ID))
		return lowertext(ID)
	return ""

/// Returns TRUE when this ocean basin wraps periodically along the east-west edge.
/obj/map_metadata/proc/ocean_wraps_x()
	var/basin = ocean_basin_id()
	return (basin == "arctic" || basin == "southern")

/// Returns -1 in the southern hemisphere (negative sun_latitude) and 1 otherwise.
/obj/map_metadata/proc/ocean_hemisphere_sign()
	return (isnum(sun_latitude) && sun_latitude < 0) ? -1 : 1

/// Returns the primary sea-surface z-level for this map.
/obj/map_metadata/proc/ocean_surface_z()
	var/obj/map_metadata/nomads/N = src
	if (istype(N) && isnum(N.new_player_start_z) && N.new_player_start_z >= 1)
		return N.new_player_start_z
	return 1
