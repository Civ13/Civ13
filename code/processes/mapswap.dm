/process/epochswap
	// epoch = required players

	var/list/epochs = list(
		//"Stone Age (?-3000 B.C.)" = 0,
		"PvE (Voyage, Antarctica, etc)" = 0,
		"Chad Mode" = 0,
		"Pre-Firearms (3000 B.C-1650 A.D.)" = 0,
		//"Bronze Age (3000 B.C.-400 A.D.)" = 0,
		//"Dark Ages (400-700)" = 0,
		//"Middle Ages (700-1450)" = 0,
		//"Renaissance (1450-1650)" = 0,
		//"Imperial Age (1650-1780)" = 0,
		//"Industrial Age (1850-1895)" = 0,
		//"Early Modern Era (1896-1930)" = 0,
		"Early Fire Arms (1650-1930)" = 0,
		"World War II (1931-1948)" = 0,
		//"Cold War Era (1949-1984)" = 0,
		//"Modern Era (1985-2020)" = 0,
		"Modern Fire Arms (1949-2021)" = 0,
		"HRP TDM (Gulag, Occupation, AOTD, etc)" = 10,
		"Civilization 13 (Nomads)" = 0,
		"Civilization 13 (Colony & Pioneers)" = 0,
		//"Civilization 13 (Prison Camps)" = 15,
		"Civilization 13 (Others)" = 0,
		"Battle Royale" = 0,
		"Fiction" = 0,
	)
	var/list/epoch_desc = list(
		"Chad Mode"                              = "Stone Age survival with scarce resources, hostile wildlife, and no research. A brutal, unforgiving experience.",
		"Pre-Firearms (3000 B.C-1650 A.D.)"      = "Ancient to early-medieval warfare: swords, spears, bows, and siege weapons across iconic historical battlefields.",
		"PvE (Voyage, Antarctica, etc)"          = "Co-operative PvE adventures. Lowpop friendly maps.",
		"Early Fire Arms (1650-1930)"            = "Muskets, rifles, and early artillery spanning the colonial era, Napoleonic wars, and WWI.",
		"World War II (1931-1948)"               = "Full-scale industrial warfare across iconic WWII theatres, from Stalingrad to Normandy.",
		"Modern Fire Arms (1949-2021)"           = "Post-war conflicts from Vietnam to modern-day special operations and urban combat.",
		"HRP TDM (Gulag, Occupation, AOTD, etc)" = "Heavy roleplay scenarios: prison camps, occupied territories, and narrative-driven missions.",
		"Civilization 13 (Nomads)"               = "Open-ended civilization-building starting from the Stone Age across diverse landscapes.",
		"Civilization 13 (Colony & Pioneers)"    = "Colonial-era settlement and frontier expansion: carve out a new world.",
		"Civilization 13 (Others)"               = "Miscellaneous Civ13 scenarios including tribal conflicts, hunts, and kingdom struggles.",
		"Battle Royale"                          = "Last-man-standing combat across multiple historical eras. Only one survives.",
		"Fiction"                                = "Fictional and fantasy settings: space battles, Skyrim, and beyond.",
	)
	var/ready = TRUE
	var/restart_triggered = FALSE
	var/finished_at = -1

/process/epochswap/setup()
	name = "epochswap"
	schedule_interval = 5 SECONDS
	start_delay = 5 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_IRRELEVANT
	processes.epochswap = src

/process/epochswap/fire()
	// no SCHECK here
	if (is_ready())
		spawn(20)
			map.save_awards()
		if(map.ID == MAP_VOYAGE)
			var/obj/map_metadata/voyage/nmap = map
			nmap.show_stats()
		// A TDM server, and the battle world of a TDM shard pair whatever its
		// ALLOWED_GAMEMODES, offers only team battle epochs: no PvE, Battle
		// Royale, HRP or Chad Mode (Val, 2026-11-08).
		// A battle with a fixed map (BATTLE_FIXED_MAP) holds no epoch vote.
		// Nor does a server that plays one map round after round (round_server_active).
		if ((tdm_battle_active() && tdm_fixed_battle_map()) || round_server_active())
			ready = FALSE
			return
		if (config.allowedgamemodes == "TDM" || tdm_battle_active())
			epochs = tdm_epochs()
		else if (config.allowedgamemodes == "RP")
			epochs = list(
//				"The Art of the Deal" = 10,
				"Civilization 13 (Nomads)" = 0,
				"Civilization 13 (Colony & Pioneers)" = 0,
//				"Civilization 13 (Prison Camps)" = 15,
				"Civilization 13 (Others)" = 0,)

		else if (config.allowedgamemodes == "PERSISTENCE")
			epochs = list(
				"Civilization 13 (Nomads)" = 0,)

		else if (config.allowedgamemodes == "BR")
			epochs = list(
				"Battle Royale" = 6,)

		ready = FALSE
		vote.initiate_vote("epoch", "EpochSwap Process", TRUE, list(src, "swap"))

/// The battle map a TDM group runs every round without a vote (config BATTLE_FIXED_MAP), or null.
/// Only a map the battle could be voted onto counts.
/proc/tdm_fixed_battle_map()
	var/fixed = config ? config.battle_fixed_map : null
	if (!istext(fixed) || !length(fixed))
		return null
	return (fixed in tdm_battle_map_choices()) ? fixed : null

/// The epochs a TDM server votes between. Each one's map list is in /process/mapswap/fire().
/proc/tdm_epochs()
	return list(
		"Pre-Firearms (3000 B.C-1650 A.D.)" = 0,
		"Early Fire Arms (1650-1930)" = 0,
		"World War II (1931-1948)" = 0,
		"Modern Fire Arms (1949-2021)" = 0,
		"Fiction" = 0,
	)

/// Returns TRUE when the epoch vote result can be applied: no persistent round is active and the round is ending.
/process/epochswap/proc/is_ready()
	. = FALSE
	if (persistence_round_active())
		return FALSE
	if (ready)
		if (restart_triggered)
			. = TRUE
		// round will end soon (tm)
		else if (map && map.admins_triggered_roundend)
			. = TRUE
		else if (ticker.finished)
			. = TRUE
	return .

/// Records winner as the voted epoch unless a persistent round blocks the epoch vote.
/process/epochswap/proc/swap(var/winner = "Imperial Age (1650-1780)")
	if (persistence_blocks_vote("epoch"))
		return
	vote.voted_epoch = winner


/process/mapswap
	// map = required players
	var/list/maps = list(MAP_KARAK = 0,)
	var/epoch = "Imperial Age (1650-1780)"
	var/ready = TRUE
	var/restart_triggered = FALSE
	var/finished_at = -1
	var/next_map_title = "TBD"
	var/done = FALSE

/process/mapswap/setup()
	name = "mapswap"
	schedule_interval = 5 SECONDS
	start_delay = 5 SECONDS
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_IRRELEVANT
	processes.mapswap = src

/process/mapswap/fire()
	// no SCHECK here
	done = FALSE
	if (is_ready())
		// A server of rounds keeps the one map it is built with.
		if (round_server_active())
			ready = FALSE
			return
		var/selected = selected_extraction_map()
		if (selected)
			var/obj/map_metadata/extraction_survival/M = map
			maps = M.hub_map_catalog()
			ready = FALSE
			swap(selected)
			return
		// A battle with a fixed map holds no vote: it moves onto that map if it is not on it,
		// and otherwise keeps its map (the update between rounds builds it again).
		var/fixed = tdm_battle_active() ? tdm_fixed_battle_map() : null
		if (fixed)
			ready = FALSE
			if (!map || uppertext(map.ID) != fixed)
				maps = list()
				maps[fixed] = 0
				swap(fixed)
			return
		ready = FALSE
		epoch = vote.voted_epoch
		// An epoch from outside the TDM list (a stale or forced result) falls back to one inside it.
		if ((config.allowedgamemodes == "TDM" || tdm_battle_active()) && !(epoch in tdm_epochs()))
			epoch = pick(tdm_epochs())
		var/list/epoch_maps = mapswap_epoch_maps(epoch)
		if (epoch_maps.len)
			maps = epoch_maps
		spawn(10)
			vote.initiate_vote("map", "MapSwap Process", TRUE, list(src, "swap"))
			return

/// Each epoch's maps and the players each one needs. The battle world's round-end
/// vote and the Barracks battle map vote (tdm_barracks/barracks_map_vote.dm) both read it.
/proc/mapswap_epoch_maps(epoch)
	. = list()
	switch(epoch)
		if ("Stone Age (?-3000 B.C.)")
			. = list(
				MAP_FOUR_KINGDOMS = 0,
				MAP_TRIBES = 0,
			)
		if ("Pre-Firearms (3000 B.C-1650 A.D.)")
//			1013 - TDM
			. = list(
				MAP_KARAK = 0,
				MAP_CAMP = 0,
				MAP_OASIS = 0,
				MAP_CLASH = 0,
				MAP_SIEGE = 0,
				MAP_GLADIATORS = 0,
				MAP_TEUTOBURG = 8,
				MAP_HERACLEA = 8,
				MAP_IDES_OF_MARCH = 0,
				MAP_SAMMIRHAYEED = 10,
				MAP_TWOTRIBES = 0,
			)
		if ("Early Fire Arms (1650-1930)")
// 			1903 - TDM
			. = list(
				MAP_HILL_203 = 0,
				MAP_YPRES = 0,
				MAP_VERDUN = 8,
				MAP_SIBERSYN = 6,
				MAP_TSARITSYN = 6,
				MAP_PORT_ARTHUR = 10,
				MAP_SANTO_TOMAS = 8,
				MAP_CALOOCAN = 0,
				MAP_LITTLE_CREEK_TDM = 0,
				MAP_MISSIONARY_RIDGE = 10,
				MAP_NAVAL = 0,
				MAP_BROADSIDE = 0,
//					MAP_SKULLISLAND = 0,
				MAP_SUPPLY_RAID = 0,
				MAP_BRIDGE = 0,
				MAP_RECIFE = 10,
				MAP_FIELDS = 10,
				MAP_RUHR_UPRISING = 14,
				MAP_ROBUSTA = 15,
				MAP_SEKIGAHARA = 6,
			)
		if ("World War II (1931-1948)")
//	 		1943 - TDM
			. = list(
				MAP_REICHSTAG = 0,
				MAP_MICROMAHA = 0,
				MAP_NANKOU = 0,
				MAP_MARCO_POLO_BRIDGE = 0,
				MAP_SMALLINGRAD = 0,
				MAP_REICHFLAKTURM = 0,
				MAP_PAVLOV_HOUSE = 0,
				MAP_HOTEL = 0,
				MAP_KHALKHYN_GOL = 8,
				MAP_KURSK = 10,
				MAP_BARBAROSSA = 10,
				MAP_VITEBSK = 10,
				MAP_STALINGRAD = 10,
				MAP_LONG_MARCH = 12,
				MAP_ARDENNES = 12,
				MAP_SMALLSIEGEMOSCOW = 12,
				MAP_INTRAMUROS = 14,
				MAP_RIZAL_STADIUM = 14,
				MAP_WAKE_ISLAND = 14,
				MAP_NANJING = 14,
				MAP_WARSAW = 14,
				MAP_OMAHA = 20,
//					MAP_BIGSIEGEMOSCOW = 20,
				MAP_FOREST = 20,
//					MAP_KARELIA = 14,
				MAP_BERLIN = 20,
//					MAP_IWO_JIMA = 40,
			)
		if ("Modern Fire Arms (1949-2021)")
// 			2013 - TDM
			. = list(
				MAP_RETREAT = 6,
				MAP_ROAD_TO_DAK_TO = 0,
				MAP_COMPOUND = 6,
				MAP_ONG_THAHN = 12,
				MAP_HUE = 15,
				MAP_AFRICAN_WARLORDS = 6,
				MAP_TADOJSVILLE = 12,
				MAP_ZHENBAO = 10,
				MAP_MAGISTRAL = 10,
				MAP_HILL_3234 = 12,
				MAP_KANDAHAR = 16,
				MAP_ALLEYWAY = 0,
				MAP_WACO = 0,
				MAP_YELTSIN = 6,
				MAP_GROZNY = 10,
				MAP_BANK_ROBBERY = 0,
				MAP_DRUG_BUST = 0,
				MAP_ARAB_TOWN = 0,
				MAP_ARAB_TOWN_2 = 0,
				MAP_HOSTAGES = 0,
				MAP_SYRIA = 6,
				MAP_CAPITOL_HILL = 6,
				MAP_THE_ART_OF_THE_DEAL = 8,
			)
		if ("Fiction")
			. = list(
				MAP_TANTIVEIV = 0,
				MAP_WHITERUN = 10,
				MAP_ROTSTADT = 12,
			)
		if ("HRP TDM (Gulag, Occupation, AOTD, etc)")
			. = list(
//					MAP_HUNT = 6,
//					MAP_FOOTBALL = 6,
				MAP_GULAG13 = 6,
//					MAP_ABASHIRI = 6,
//					MAP_RIVER_KWAI = 0,
				MAP_LITTLE_CREEK = 6,
				MAP_OCCUPATION = 10,
				MAP_THE_ART_OF_THE_DEAL = 18,
			)
		if ("Battle Royale")
			. = list(
				MAP_BATTLEROYALE_MEDIEVAL = 0,
				MAP_BATTLEROYALE_IMPERIAL = 0,
				MAP_BATTLEROYALE_WILDWEST = 0,
				MAP_BATTLEROYALE_MODERN = 0,
				MAP_HUNGERGAMES = 4,
			)
		if ("MilSim (BETA TESTING)")
//			MilSim 2014 to 2023 - TDM
			. = list(
				MAP_OPERATION_FALCON = 0,
			)
		if ("Chad Mode")
			. = list(
				MAP_JUNGLE_OF_THE_CHADS = 0,
			)
		if ("PvE (Voyage, Antarctica, etc)")
			. = list(
				MAP_ANTARCTICA = 0,
				MAP_DEEP_CREW = 0,
				MAP_LANDING_PARTY = 0,
				MAP_STATION_CREW = 0,
				MAP_LIMINAL_FACILITY = 0,
				MAP_LIMINAL_FACILITY_2 = 0,
				MAP_LIMINAL_FACILITY_3 = 0,
				MAP_LIGHTS_OUT = 0,
				MAP_WIZARD_BOY = 0,
				MAP_FOOTBALL = 4,
				//MAP_HUNT = 4,
				MAP_CURSED_ISLAND = 4,
				MAP_VOYAGE = 6,
			)

		if ("Civilization 13 (Nomads)")
			. = list(
//					MAP_CIVILIZATIONS = 0,
				MAP_NOMADS = 0,
				MAP_NOMADS_DESERT = 0,
				MAP_NOMADS_ICE_AGE = 0,
				MAP_NOMADS_JUNGLE = 0,
				MAP_NOMADS_DIVIDE = 10,
				MAP_NOMADS_CONTINENTAL = 10,
				MAP_NOMADS_PANGEA = 10,
				MAP_NOMADS_WASTELAND = 0,
				MAP_NOMADS_WASTELAND_2 = 0,
				//MAP_NOMADS_WASTELAND_3 = 0,
				MAP_NOMADS_NEW_WORLD = 5,
				MAP_NOMADS_MEDITERRANEAN = 0,
//					MAP_NOMADS_ISLAND = 0,
				MAP_NOMADS_KARAFUTO = 0,
				MAP_NOMADS_EUROPE = 10,
				MAP_NOMADS_ASIA = 10,
//					MAP_NOMADS_UK = 10,
//					MAP_NOMADS_OCEANIA = 10,
			)
		if ("Civilization 13 (Colony & Pioneers)")
			. = list(
				MAP_COLONY = 0,
				MAP_JUNGLE_COLONY = 4,
				MAP_PIONEERS = 5,
				MAP_PIONEERS_WASTELAND_2 = 0,
				MAP_BOHEMIA = 10,
				MAP_FOUR_COLONIES = 20,
			)
		if ("Civilization 13 (Others)")
			. = list(
				MAP_TRIBES = 12,
				MAP_HUNT = 0,
				MAP_LITTLE_CREEK = 10,
				MAP_THE_ART_OF_THE_DEAL = 10,
				MAP_FOUR_KINGDOMS = 0,
				MAP_GULAG13 = 0,
//					MAP_ABASHIRI = 6,
//					MAP_RIVER_KWAI = 0,
				MAP_OCCUPATION = 10,
			)

/// Returns TRUE when the map swap can be applied: no persistent round is active and the round is ending.
/process/mapswap/proc/is_ready()
	. = FALSE
	if (persistence_round_active())
		return FALSE
	if (ready)
		if (restart_triggered)
			. = TRUE
		// round will end soon (tm)
		else if (map && map.admins_triggered_roundend)
			. = TRUE
		else if (ticker.finished)
			. = TRUE
	return .

/// Sets the next map to winner (a map id or title), falling back to a random map if unknown, and starts the swap.
/process/mapswap/proc/swap(var/winner = "Karak")
	if (persistence_blocks_vote("map"))
		return
	if (map_title_to_id[winner])
		winner = map_title_to_id[winner]
	next_map_title = (map_id_to_title[winner] ? map_id_to_title[winner] : winner)
	winner = uppertext(winner)
	if (!maps.Find(winner))
		winner = pick(maps)
	if (!done)
		execute_map_swap(winner)
		done = TRUE

/process/gamemode
	var/ready = TRUE
	var/restart_triggered = FALSE
	var/finished_at = -1
	var/list/gamemode_desc = list(
		"Normal"                         = "No respawn delays, standard damage.",
		"Competitive"                    = "Respawn delay enabled, increased damage.",
		"Hardcore"                       = "No respawns, increased damage. Field of View enabled. Awards active.",
		"Classic (Stone Age Start)"      = "Starting epoch is the Stone Age, research active.",
		"Auto-Research Mode"             = "Starting epoch is the Stone Age, research active but automatic.",
		"Resource-Based Research"        = "Starting epoch is the Stone Age, research requires the sale of items through Research Desks.",
		"Chad Mode"                      = "Stone Age survival with scarce resources, hostile wildlife, and no research.",
		"Chad Mode +"                    = "Stone Age survival where research is fueled by player sacrifice.",
		"Bronze Age (No Research)"       = "The game starts in the Bronze Age. Research is disabled.",
		"Medieval (No Research)"         = "The game starts in the Medieval Age. Research is disabled.",
		"Imperial Age (No Research)"     = "The game starts in the Imperial Age. Research is disabled.",
		"Industrial Age (No Research)"   = "The game starts in the Industrial Age. Research is disabled.",
		"Early Modern Age (No Research)" = "The game starts in the Early Modern Age. Research is disabled.",
		"WW2 Age (No Research)"          = "The game starts in the World War II era. Research is disabled.",
		"Modern Age (No Research)"       = "The game starts in the Modern Age. Research is disabled.",
		"Digital Age (No Research)"      = "The game starts in the Digital Age (2026). Research is disabled.",
		"Siege"                          = "Defend a strategic objective against an attacking force within a time limit.",
		"Protect the VIP"                = "Defenders must protect a High-Value Target from attackers.",
		"Area Capture"                   = "Teams compete to control strategic areas and gain points.",
		"Kills"                          = "A direct confrontation where teams compete for the most eliminations.",
		"After the Fall"                 = "Survival in a desolate, post-apocalyptic world.",
		"Nuclear"                        = "Survival mode where a nuclear strike is imminent.",
		"Zombie Apocalypse"              = "Survive against the undead horde in a fallen society.",
		"Team Escape"                    = "Up to 12 players start together and hold the exit together.",
		"Scattered"                      = "Up to 24 players start apart and get out one by one. Every death brings another creature."
	)

/process/gamemode/setup()
	name = "gamemode"
	schedule_interval = 5 SECONDS
	start_delay = 5 SECONDS
	fires_at_gamestates = list()
	priority = PROCESS_PRIORITY_IRRELEVANT
	processes.gamemode = src
/process/gamemode/fire()
	// no SCHECK here
	if (is_ready())
		ready = FALSE
		vote.initiate_vote("gamemode", "Gamemode Process", TRUE, list(src, "swap"))

/// Returns TRUE when the gamemode vote result can be applied because a restart or round end was triggered.
/process/gamemode/proc/is_ready()
	. = FALSE

	if (ready)
		if (restart_triggered)
			. = TRUE
		// round will end soon (tm)
		else if (map && map.admins_triggered_roundend)
			. = TRUE
		else if (ticker.finished)
			. = FALSE
	return .

/// Applies the winning gamemode vote, resolving Random to a choice, and announces the mode to the world.
/process/gamemode/proc/swap(var/winner = "Classic (Stone Age Start)")
	vote.voted_gamemode = winner
	round_progressing = TRUE
	ticker.delay_end = FALSE
	ticker.pregame_timeleft = 10
	if (vote.voted_gamemode == "Random")
		vote.voted_gamemode = pick("Classic (Stone Age Start)", "Auto-Research Mode", "Resource-Based Research", "Bronze Age (No Research)","Medieval (No Research)","Imperial Age (No Research)", "Industrial Age (No Research)", "Early Modern Age (No Research)", "WW2 Age (No Research)", "Modern Age (No Research)", "Digital Age (No Research)")

	map.gamemode = vote.voted_gamemode
	switch (vote.voted_gamemode)
		if ("Classic (Stone Age Start)")
			to_chat(world, "<big>Starting <b>Classic</b> mode. Starting epoch is the Stone Age, research active.</big>")
			map.ordinal_age = 0
			return

		if ("Chad Mode")
			to_chat(world, "<font color=#CECE00><big>Starting <b>Chad Mode</b>. Game epoch is the Stone Age, research inactive. Reduced starting items and more hostile conditions.</big></font>")
			map.ordinal_age = 0
			map.research_active = FALSE
			map.chad_mode = TRUE
			for (var/obj/effect/spawner/mobspawner/MS)
				MS.buff()
			for (var/obj/structure/wild/tree/T)
				T.amount *= 0.5
				T.amount = round(T.amount)
			for (var/obj/structure/wild/jungle/J)
				J.amount *= 0.5
				J.amount = round(J.amount)
			for (var/obj/structure/wild/palm/P)
				P.amount *= 0.5
				P.amount = round(P.amount)
			for (var/obj/structure/wild/junglebush/V)
				if (prob(75) && !istype(V,/obj/structure/wild/junglebush/cinchona))
					qdel(V)
			spawn(10)
				if (map.ID == MAP_NOMADS_ICE_AGE)
					for (var/turf/floor/dirt/winter/W)
						if (prob(40))
							W.ChangeTurf(/turf/floor/winter)
					for (var/turf/floor/winter/grass/WW)
						if (prob(40))
							WW.ChangeTurf(/turf/floor/winter)
				else if (map.ID == MAP_NOMADS_JUNGLE)
					for (var/turf/floor/dirt/winter/W)
						if (prob(40))
							W.ChangeTurf(/turf/floor/winter)
					for (var/turf/floor/winter/grass/WW)
						if (prob(40))
							WW.ChangeTurf(/turf/floor/winter)
			return

		if ("Chad Mode +")
			to_chat(world, "<font color=#CECE00><big>Starting <b>Chad Mode +</b>. Starting epoch is the Stone Age, research is done by sacrificing players. Reduced starting items and more hostile conditions.</big></font>")
			map.ordinal_age = 0
			map.research_active = TRUE
			map.chad_mode = TRUE
			map.chad_mode_plus = TRUE
			for (var/obj/effect/spawner/mobspawner/MS)
				MS.buff()
			for (var/obj/structure/wild/tree/T)
				T.amount *= 0.5
				T.amount = round(T.amount)
			for (var/obj/structure/wild/jungle/J)
				J.amount *= 0.5
				J.amount = round(J.amount)
			for (var/obj/structure/wild/palm/P)
				P.amount *= 0.5
				P.amount = round(P.amount)
			for (var/obj/structure/wild/junglebush/V)
				if (prob(75) && !istype(V,/obj/structure/wild/junglebush/cinchona))
					qdel(V)
			spawn(10)
				if (map.ID == MAP_NOMADS_ICE_AGE)
					for (var/turf/floor/dirt/winter/W)
						if (prob(40))
							W.ChangeTurf(/turf/floor/winter)
					for (var/turf/floor/winter/grass/WW)
						if (prob(40))
							WW.ChangeTurf(/turf/floor/winter)
				else if (map.ID == MAP_NOMADS_JUNGLE)
					for (var/turf/floor/dirt/winter/W)
						if (prob(40))
							W.ChangeTurf(/turf/floor/winter)
					for (var/turf/floor/winter/grass/WW)
						if (prob(40))
							WW.ChangeTurf(/turf/floor/winter)
			return

		if ("Bronze Age (No Research)")
			to_chat(world, "<big>Starting <b>Bronze Age</b> mode. Game epoch is the Bronze Age, research inactive.</big>")
			map.ordinal_age = 1
			map.age = "313 B.C."
			map.age1_done = TRUE
			map.research_active = FALSE
			var/customresearch = 35
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Auto-Research Mode")
			to_chat(world, "<big>Starting <b>Auto-Research mode</b>. Starting epoch is the Stone Age, research active but automatic.</big>")
			map.research_active = FALSE //well, it is, but we dont get research kits.
			map.autoresearch = TRUE
			map.ordinal_age = 0
			spawn(100)
				map.autoresearch_proc()
			return

		if ("Resource-Based Research")
			to_chat(world, "<big>Starting <b>Resource-Based Research</b>. Starting epoch is the Stone Age, research active and requires the sale of items through <b>Research Desks</b>.</big>")
			map.research_active = FALSE //well, it is, but we dont get research kits.
			map.resourceresearch = TRUE
			map.ordinal_age = 0
			return

		if ("Bronze Age Start")
			to_chat(world, "<big>Starting Classic mode with <b>Bronze Age</b> start. Starting epoch is the Bronze Age, research active.</big>")
			map.ordinal_age = 1
			map.age = "313 B.C."
			map.age1_done = TRUE
			map.research_active = TRUE
			var/customresearch = 35
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Medieval (No Research)")
			to_chat(world, "<big>Starting <b>Medieval Age</b> mode. Game Epoch is the Medieval Age, research inactive.</big>")
			map.ordinal_age = 2
			map.age = "1013"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.research_active = FALSE
			var/customresearch = 50
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Imperial Age (No Research)")
			to_chat(world, "<big>Starting <b>Imperial Age</b> mode. Game Epoch is the Imperial Age, research inactive.</big>")
			map.ordinal_age = 3
			map.age = "1713"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.research_active = FALSE
			var/customresearch = 90
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Industrial Age (No Research)")
			to_chat(world, "<big>Starting <b>Industrial Age</b> mode. Game Epoch is the Industrial Age, research inactive.</big>")
			map.ordinal_age = 4
			map.age = "1873"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.age4_done = TRUE
			map.research_active = FALSE
			var/customresearch = 105
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Early Modern Age (No Research)")
			to_chat(world, "<big>Starting <b>Early Modern Age</b> mode. Game Epoch is the EarLy Modern Age, research inactive.</big>")
			map.ordinal_age = 5
			map.age = "1903"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.age4_done = TRUE
			map.age5_done = TRUE
			map.research_active = FALSE
			var/customresearch = 135
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("WW2 Age (No Research)")
			to_chat(world, "<big>Starting <b>WW2 Age</b> mode. Game Epoch is the WW2 Age, research inactive.</big>")
			map.ordinal_age = 6
			map.age = "1943"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.age4_done = TRUE
			map.age5_done = TRUE
			map.age6_done = TRUE
			map.research_active = FALSE
			var/customresearch = 152
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Modern Age (No Research)")
			to_chat(world, "<big>Starting <b>Modern Age</b> mode. Game Epoch is the Modern Age, research inactive.</big>")
			map.ordinal_age = 8
			map.age = "2013"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.age4_done = TRUE
			map.age5_done = TRUE
			map.age6_done = TRUE
			map.age7_done = TRUE
			map.age8_done = TRUE
			map.research_active = FALSE
			var/customresearch = 230
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		if ("Digital Age (No Research)")
			to_chat(world, "<big>Starting <b>Digital Age</b> mode. Game Epoch is the Digital Age (2026), research inactive.</big>")
			map.ordinal_age = 9
			map.age = "2026"
			map.age1_done = TRUE
			map.age2_done = TRUE
			map.age3_done = TRUE
			map.age4_done = TRUE
			map.age5_done = TRUE
			map.age6_done = TRUE
			map.age7_done = TRUE
			map.age8_done = TRUE
			map.age9_done = TRUE
			map.research_active = FALSE
			var/customresearch = LEGACY_RESEARCH_MAX
			map.default_research = customresearch
			map.civa_research = list(customresearch,customresearch,customresearch,null)
			map.civb_research = list(customresearch,customresearch,customresearch,null)
			map.civc_research = list(customresearch,customresearch,customresearch,null)
			map.civd_research = list(customresearch,customresearch,customresearch,null)
			map.cive_research = list(customresearch,customresearch,customresearch,null)
			map.civf_research = list(customresearch,customresearch,customresearch,null)
			return

		/// TDM MODES ///
		if ("Normal")
			to_chat(world, "<font color='green'><big>Normal Mode</big><br>No respawn delays.</big></font>")
			config.disable_fov = TRUE
			config.no_respawn_delays = TRUE
			map.gamemode = "Normal"
			global_damage_modifier = 1
			return

		if ("Competitive")
			to_chat(world, "<font color='yellow'><big>Competitive Mode</big><br>Respawn delay enabled, increased damage.</big></font>")
			config.disable_fov = TRUE
			config.no_respawn_delays = FALSE
			map.gamemode = "Competitive"
			global_damage_modifier = 1.15
			return

		if ("Hardcore")
			to_chat(world, "<font color='red'><big>HARDCORE Mode</big><br>No respawns, increased damage. Field of View enabled. Awards active.</big></font>")
			config.disable_fov = FALSE
			config.no_respawn_delays = FALSE
			map.gamemode = "Hardcore"
			global_damage_modifier = 1.15
			return

		/// CAPITOL MODES //
		if ("Siege")
			if (map && map.ID == MAP_CAPITOL_HILL)
				to_chat(world, "<font color='yellow'><big>Siege</big><br>The <b>National Guard</b> must defend the Chambers of the <b>Congress</b> and the <b>Senate</b></big> for <b>40 minutes</b>!</font>")
			else if (map && map.ID == MAP_YELTSIN)
				to_chat(world, "<font color='yellow'><big>Siege</big><br>The <b>Militia</b> must defend the <b>Parliamental Hall</b></big> until <b>40 minutes</b>!<br><font size=4>All factions have <b>10 minutes</b> to prepare before the battle.</font>")
			else if (map && map.ID == MAP_WACO)
				to_chat(world, "<font color='yellow'><big>Siege</big><br>The <b>Branch Davidians</b> must defend the <b>Mount Carmel Compound</b></big> until <b>20 minutes</b> have elapsed!<br><font size=4>All factions have <b>3 minutes</b> to prepare before the battle.</font>")
			config.disable_fov = TRUE
			config.no_respawn_delays = TRUE
			map.gamemode = "Siege"
			if (map && map.ID == MAP_WACO)
				for (var/turf/T in get_area_turfs(/area/caribbean/british/land/inside/objective))
					new /area/caribbean/no_mans_land/capturable(T)
			else
				for (var/turf/T in get_area_turfs(/area/caribbean/no_mans_land/capturable/one))
					new /area/caribbean/british/land/inside/objective(T)
				for (var/turf/T in get_area_turfs(/area/caribbean/no_mans_land/capturable/two))
					new /area/caribbean/british/land/inside/objective(T)
			return

		if ("Protect the VIP")
			if (map && map.ID == MAP_CAPITOL_HILL)
				to_chat(world, "<font color='yellow'><big>Protect the VIP</big><br>The <b>HVT</b> is being guarded by the <b>FBI</b> inside the National Guard-controlled Capitol. Protestors must find him!<br>They have <b>25 minutes to do it!</b></big></font>")
			else if (map && map.ID == MAP_YELTSIN)
				to_chat(world, "<font color='yellow'><big>Protect the VIP</big><br>The <b>HVT</b> is being guarded by the <b>KGB</b> inside the Militia-controlled Capitol. The Soviet Army must find them!<br>They have <b>40 minutes to do it!</b></big></font>")
			if (map && map.ID == MAP_WACO)
				to_chat(world, "<font color='yellow'><big>Protect the VIP</big><br><b>David Koresh</b> is being guarded by the <b>Branch Davidians</b> inside the Mount Carmel Compound. The ATF must find him!<br>They have <b>20 minutes to do it!</b></big></font>")
			config.disable_fov = TRUE
			config.no_respawn_delays = TRUE
			map.gamemode = "Protect the VIP"
			return

		if ("Area Capture")
			to_chat(world, "<font color='yellow'><big>Area Capture</big><br>Capture the <b>Congress</b> and the <b>Senate</b> to gain points. First team to <b>40 points</b> wins!</big></font>")
			config.disable_fov = TRUE
			config.no_respawn_delays = TRUE
			map.gamemode = "Area Capture"
			var/obj/map_metadata/capitol_hill/CP = map
			CP.points_check()
			return

		if ("Kills")
			if (map && map.ID == MAP_CAPITOL_HILL)
				to_chat(world, "<font color='yellow'><big>Kills</big><br>The <b>American Militia</b> storms the  <b>National Guard</b>-controlled Capitol!</b></big></font>")
				var/obj/map_metadata/capitol_hill/CP = map
				CP.points_check()
			else if (map && map.ID == MAP_YELTSIN)
				to_chat(world, "<font color='yellow'><big>Kills</big><br>The <b>Soviet Army</b> storms the <b>Militia</b>-controlled Capitol!</b></big></font>")
				var/obj/map_metadata/yeltsin/CP = map
				CP.points_check()
			config.disable_fov = TRUE
			config.no_respawn_delays = TRUE
			map.gamemode = "Kills"
			return

		/// WASTELAND MODES //
		if ("After the Fall")
			to_chat(world, "<font color='yellow'><big>After the Fall</big><br>The world has long since become lost and desolate. Can you survive?</big><br><b>Wiki Guide: https://civ13.github.io/Civ13/wiki/gamemodes/Civilizations_and_Nomads</b>")
			map.gamemode = "After the Fall"
			map.is_zombie = FALSE
			map.hasnukes = FALSE
			return

		if ("Nuclear")
			to_chat(world, "<font color='yellow'><big>Nuclear</big><br>To make things worse sometime between 2 and 3.5 hours a nuclear missile will be hitting somewhere nearby. Can you survive?</big><br><b>Wiki Guide: https://civ13.github.io/Civ13/wiki/gamemodes/Civilizations_and_Nomads</b>")
			map.gamemode = "Nuclear"
			map.is_zombie = FALSE
			map.hasnukes = TRUE
			return

		if ("Zombie Apocalypse")
			to_chat(world, "<font color='yellow'><big>Zombie Apocalypse</big><br>Something has gone terribly wrong. Monsters roam the world and society has fallen. Can you survive?</big><br><b>Wiki Guide: https://civ13.github.io/Civ13/wiki/gamemodes/Civilizations_and_Nomads</b>")
			map.gamemode = "Zombie Apocalypse"
			map.is_zombie = TRUE
			map.hasnukes = FALSE
			return
