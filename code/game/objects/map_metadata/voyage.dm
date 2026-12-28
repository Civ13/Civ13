
/obj/map_metadata/voyage
	ID = MAP_VOYAGE
	title = "Voyage"
	description = "Your crew of pirates assembles for the first voyage. Will you get rich, or perish like the others?"
	no_winner ="The ship is on the way."
	lobby_icon = "icons/lobby/imperial.png"
	caribbean_blocking_area_types = list(/area/caribbean/no_mans_land/invisible_wall/)
	faction_organization = list(PIRATES)
	roundend_condition_sides = list(list(PIRATES) = /area/caribbean/no_mans_land)
	age = "1713"
	gamemode = "Pirate Ship"
	ordinal_age = 3
	faction_distribution_coeffs = list(PIRATES = 1)
	battle_name = "Pirate life"
	mission_start_message = "<font size=4>Your crew of pirates assembles for the first voyage. Will you get rich, or perish like the others?</font>"
	is_singlefaction = TRUE
	is_RP = TRUE
	has_hunger = TRUE
	respawn_delay = 1800 //3 minutes

	var/longitude = 71 //71 to 77 W
	var/latitude = 21 //21 to 27 N
	var/list/mapgen = list()
	var/list/islands = list()
	var/list/forts = list()
	var/list/sea = list()
	var/list/ships = list()
	var/navmoving = FALSE //if the ship is moving
	var/navdirection = "North" // Last cardinal heading, even while approaching a destination.
	var/list/nav_approach
	var/navprogress = 0 //how far along on moving to a neighbouring tile the ship is
	var/navspeed = 0
	var/inzone = FALSE //if the ship is currently in an event zone
	var/ship_anchored = TRUE
	var/roundend_msg = "The round has ended!"
	var/list/statistics = list(0,0,list(0,0,0,0,0,0)) //roundend statistics: treasure, places visited, ships faced (per level)
	var/no_spam = FALSE
/// Returns how far the ship has sunk, as a flooding percentage of the lower decks.
/obj/map_metadata/voyage/proc/get_sink()
	var/t_level = 0
	for(var/obj/effect/flooding/F in get_area_all_atoms(/area/caribbean/pirates/ship/voyage/lower))
		t_level += F.flood_level*2
	for(var/obj/effect/flooding/F in get_area_all_atoms(/area/caribbean/pirates/ship/voyage/lower/storage/kitchen))
		t_level += F.flood_level*2
	for(var/obj/effect/flooding/F in get_area_all_atoms(/area/caribbean/pirates/ship/voyage/lower/storage))
		t_level += F.flood_level*2
	for(var/obj/effect/flooding/F in get_area_all_atoms(/area/caribbean/pirates/ship/voyage/lower/storage/magazine))
		t_level += F.flood_level*2
	return t_level

/// Ends the round when the ship has sunk or another end condition is reached.
/obj/map_metadata/voyage/proc/check_roundend_conditions()
	//sinking
	if (get_sink() >= 100)
		roundend_msg = "The ship has sank due to flooding in the lower decks!<br><font color='red'>You have lost!</font>"
		map.next_win = world.time - 100
		return
	//everyone dead
	if(processes && processes.ticker && processes.ticker.playtime_elapsed >= 6000) //10 mins
		var/found = FALSE
		for(var/mob/living/human/H in mob_list)
			if (H.stat == CONSCIOUS)
				found = TRUE
		if (!found)
			roundend_msg = "The whole crew has succumbed!<br><font color='red'>You have lost!</font>"
			map.next_win = world.time - 100
			return

/// Shows the voyage statistics to the world.
/obj/map_metadata/voyage/proc/show_stats()
	if (no_spam)
		return
	var/tally = 0
	var/list/t_turfs = get_area_turfs(/area/caribbean/pirates/ship/voyage/upper/inside/treasury)
	for(var/turf/sel_turf in t_turfs)
		for(var/obj/structure/closet/crate/chest/treasury/ship/S in sel_turf) // any storey: the whole treasury is counted
			for(var/obj/item/stack/money/M in S)
				tally += M.value*M.amount
			for(var/obj/item/stack/money/M1 in storey_contents(S.loc, S))
				tally += M1.value*M1.amount
	to_chat(world, "<font size=4 color='yellow'>Total Treasure: [tally]</font>")
	to_chat(world, "<font size=4 color='yellow'>Islands Visited: [statistics[2]]</font>")
	to_chat(world, "<font size=4 color='yellow'>Ships Defeated:</font>")
	to_chat(world, "<font size=4 color='yellow'>	Xebecs (lvl 1): [statistics[3][1]]</font>")
	to_chat(world, "<font size=4 color='yellow'>	Schooners (lvl 2): [statistics[3][2]]</font>")
	to_chat(world, "<font size=4 color='yellow'>	Flutes (lvl 3): [statistics[3][3]]</font>")
	to_chat(world, "<font size=4 color='yellow'>	Brigs (lvl 4): [statistics[3][4]]</font>")
	to_chat(world, "<font size=4 color='yellow'>	Galleons (lvl 5): [statistics[3][5]]</font>")
	to_chat(world, "<font size=4 color='yellow'>	Man-O-Wars (lvl 6): [statistics[3][6]]</font>")
	no_spam = TRUE
/// Returns the kind of approach for destination, such as island, fort or ship.
/obj/map_metadata/voyage/proc/approach_kind(destination)
	if (destination == "island" || destination == "fort")
		return destination
	if (findtext(destination, "ship") == 1)
		return "ship"
	return null

/// Returns the approach available at the ship's current map cell, or null.
/obj/map_metadata/voyage/proc/current_approach()
	var/list/cell = mapgen["[latitude],[longitude]"]
	if (!cell)
		return null
	var/destination = cell[3]
	var/kind = approach_kind(destination)
	if (!kind)
		return null
	return list(latitude, longitude, kind, destination)

/// Returns TRUE when the offered order still matches the ship's current position and approach.
/obj/map_metadata/voyage/proc/approach_is_current(list/order)
	if (!order || order[1] != latitude || order[2] != longitude)
		return FALSE
	var/list/cell = mapgen["[latitude],[longitude]"]
	return cell && cell[3] == order[4]

/// Returns TRUE when the island or fort in the order was visited too recently to approach again.
/obj/map_metadata/voyage/proc/approach_is_on_cooldown(list/order)
	var/list/places = order[3] == "island" ? islands : (order[3] == "fort" ? forts : null)
	for (var/list/place in places)
		if (place[2] == order[1] && place[3] == order[2] && world.time <= place[4])
			return TRUE
	return FALSE

/// Returns the course the ship is following, either its approach target or its set direction.
/obj/map_metadata/voyage/proc/navigation_course()
	return nav_approach ? nav_approach[3] : navdirection

/// Moves the ship one navigation step, checking for end conditions, ships and events.
/obj/map_metadata/voyage/proc/nav()
	check_roundend_conditions()
	if (navmoving && !ship_anchored)
		if (!inzone)
			navspeed = calc_speed()
			navprogress += navspeed
			if (navprogress >= 100)
				navprogress = 0
				if (approach_is_current(nav_approach) && !approach_is_on_cooldown(nav_approach))
					enter_event(nav_approach[3], nav_approach[4])
				else
					nav_approach = null
					switch(navdirection)
						if ("North")
							if(latitude < 27)
								latitude++
								check_ships()
							else
								for(var/obj/structure/voyage/anchor_capstan/AC in world)
									AC.lower_anchor()

						if ("South")
							if(latitude > 21)
								latitude--
								check_ships()
							else
								for(var/obj/structure/voyage/anchor_capstan/AC in world)
									AC.lower_anchor()
						if ("East")
							if(longitude < 77)
								longitude++
								check_ships()
							else
								for(var/obj/structure/voyage/anchor_capstan/AC in world)
									AC.lower_anchor()
						if ("West")
							if(longitude > 71)
								longitude--
								check_ships()
							else
								for(var/obj/structure/voyage/anchor_capstan/AC in world)
									AC.lower_anchor()
	spawn(600) // 1 minute
		nav()
//checks for ships when the player ship arrives in new coordinate
/// Announces any ship at the current coordinates and starts the encounter.
/obj/map_metadata/voyage/proc/check_ships()
	for(var/list/L in ships)
		if (L[3] == latitude && L[4] == longitude)
			to_chat(world, "<font size=4 color='yellow'>A ship approaches!</font>")
			navmoving = FALSE
			for(var/obj/effect/sailing_effect/S in world)
				S.icon_state = "sailing_effect_stopped"
				S.update_icon()
			inzone = TRUE
			ship_anchored = TRUE
			for(var/obj/structure/voyage/anchor_capstan/AC in world)
				AC.update_icon()
			load_map(mapgen["[latitude],[longitude]"][3])
			return


//0 means random for numerical values
/// Generates a ship of the given faction and size at slat and slon, choosing randomly when not set.
/obj/map_metadata/voyage/proc/gen_ship(sfaction = "random", ssize = 0, slat = 0, slon = 0)
	if (sfaction == "random" || !(sfaction in list("pirates","merchant","spanish","british","undead")))
		sfaction = pick("pirates","merchant","spanish","british","undead")
	if (ssize <= 0 || ssize > 6)
		ssize = pick(1,2,3,4,5,6)
	else
		ssize = round(ssize)

	var/csloc = pick(src.sea)
	if (slat == 0 || !(slat in list(21,22,23,24,25,26,27)))
		slat = csloc[2]
	if (slon == 0 || !(slon in list(71,72,73,74,75,76,77)))
		slon = csloc[3]

	if(mapgen["[slat],[slon]"])
		mapgen["[slat],[slon]"][3] = "ship[ssize]_[sfaction]"
	ships += list(list(ssize,sfaction,slat,slon))
/// Returns the ship's speed from its masts.
/obj/map_metadata/voyage/proc/calc_speed()
	var/spd = 0
	var/snum = 0
	for(var/obj/structure/barricade/ship/mast/large/S in world)
		if (S.owner == "ship")
			if (S.mast_is_upgraded == TRUE)
				spd += (S.sailstat+S.sailhealth+S.rigginghealth)/150
				snum++
			else
				spd += (S.sailstat+S.sailhealth+S.rigginghealth)/300
				snum++
	if (spd != 0 && snum != 0)
		spd/=snum //divide by number of masts
	spd*=33 //how much % of progress per minute for each spd unit, ex: 2 masts in full condition = 1*33 = 33, 3 mins to change tiles
	return spd+1

/// Stops the ship and starts the event of the given kind at destination.
/obj/map_metadata/voyage/proc/enter_event(kind, destination)
	navmoving = FALSE
	for(var/obj/effect/sailing_effect/S in world)
		S.icon_state = "sailing_effect_stopped"
		S.update_icon()
	inzone = TRUE
	ship_anchored = TRUE
	for(var/obj/structure/voyage/anchor_capstan/AC in world)
		AC.update_icon()
	to_chat(world, "<font size=4 color='yellow'>The ship arrives at the destination.</font>")
	if (kind == "island")
		load_place(island_place(latitude, longitude)) // voyage_islands.dm
		return
	else if (kind == "fort")
		load_map(pick("islandfort1","islandfort2"),"south")
	else if (kind == "ship")
		load_map(destination)
	return

/// Abandons the current approach and sets the ship sailing again.
/obj/map_metadata/voyage/proc/abandon_event()
	nav_approach = null
	navmoving = TRUE
	for(var/obj/effect/sailing_effect/S in world)
		S.icon_state = "sailing_effect"
		S.update_icon()
	inzone = FALSE
	ship_anchored = FALSE
	for(var/obj/structure/voyage/anchor_capstan/AC in world)
		AC.update_icon()
	to_chat(world, "<font size=4 color='yellow'>The ship returns to the high seas.</font>")
	for(var/obj/structure/grapplehook/G in world)
		G.undeploy()
	clear_map()
	//convert looted autofire cannons to normal cannons and looted grappling hooks to normal hooks
	for(var/obj/structure/cannon/modern/voyage/autofire/C in world)
		new/obj/structure/cannon/modern/voyage(C.loc)
		qdel(C)
	for(var/obj/structure/grapplehook/auto/D in world)
		new/obj/structure/grapplehook(D.loc)
		qdel(D)

	var/retired_ship = FALSE
	for (var/i = ships.len, i >= 1, i--)
		var/list/encounter = ships[i]
		if (encounter[3] == latitude && encounter[4] == longitude)
			statistics[3][encounter[1]]++
			ships.Cut(i, i + 1)
			retired_ship = TRUE
	var/list/cell = mapgen["[latitude],[longitude]"]
	if (retired_ship && cell && approach_kind(cell[3]) == "ship")
		cell[3] = "sea"
	for(var/list/L1 in islands)
		if (L1[2] == latitude && L1[3] == longitude)
			statistics[2]++
			L1[4] = world.time + 18000
	for(var/list/L2 in forts)
		if (L2[2] == latitude && L2[3] == longitude)
			statistics[2]++
			L2[4] = world.time + 18000
	return

/// Clears mobs and objects from the sea areas around the ship.
/obj/map_metadata/voyage/proc/clear_map()
	undress_met_ship() // voyage_hull.dm
	//North
	for(var/turf/T in get_area_turfs(/area/caribbean/sea/top))
		for (var/mob/living/M in T) // any storey: the whole tile is cleared
			qdel(M)
		for (var/obj/O in T) // any storey: the whole tile is cleared
			qdel(O)
		if (!istype(T,/turf/floor/beach/water/deep/saltwater))
			for(var/atom/movable/lighting_overlay/LO in T)
				qdel(LO)
			var/turf/floor/beach/water/deep/saltwater/newturf = new/turf/floor/beach/water/deep/saltwater(T)
			for (var/i = 1 to 4)
				if (newturf.get_corner(i))
					continue
				newturf.set_corner(i, new/datum/lighting_corner(newturf, LIGHTING_CORNER_DIAGONAL[i]))
		for (var/atom/movable/lighting_overlay/LO in T)
			LO.update_overlay()
	sleep(1)
	for(var/turf/T1 in get_area_turfs(/area/caribbean/sea/top/roofed))
		for (var/mob/living/M in T1) // any storey: the whole tile is cleared
			qdel(M)
		for (var/obj/O in T1) // any storey: the whole tile is cleared
			qdel(O)
		if (!istype(T1,/turf/floor/beach/water/deep/saltwater))
			for(var/atom/movable/lighting_overlay/LO in T1)
				qdel(LO)
			var/turf/floor/beach/water/deep/saltwater/newturf = new/turf/floor/beach/water/deep/saltwater(T1)
			for (var/i = 1 to 4)
				if (newturf.get_corner(i))
					continue
				newturf.set_corner(i, new/datum/lighting_corner(newturf, LIGHTING_CORNER_DIAGONAL[i]))
		new/area/caribbean/sea/top(T1)
		for (var/atom/movable/lighting_overlay/LO in T1)
			LO.update_overlay()
	sleep(1)
	//South
	for(var/turf/T2 in get_area_turfs(/area/caribbean/sea/bottom))
		for (var/mob/living/M in T2) // any storey: the whole tile is cleared
			qdel(M)
		for (var/obj/O in T2) // any storey: the whole tile is cleared
			qdel(O)
		if (!istype(T2,/turf/floor/beach/water/deep/saltwater))
			for(var/atom/movable/lighting_overlay/LO in T2)
				qdel(LO)
			var/turf/floor/beach/water/deep/saltwater/newturf = new/turf/floor/beach/water/deep/saltwater(T2)
			for (var/i = 1 to 4)
				if (newturf.get_corner(i))
					continue
				newturf.set_corner(i, new/datum/lighting_corner(newturf, LIGHTING_CORNER_DIAGONAL[i]))
		for (var/atom/movable/lighting_overlay/LO in T2)
			LO.update_overlay()
	sleep(1)
	for(var/turf/T3 in get_area_turfs(/area/caribbean/sea/bottom/roofed))
		for (var/mob/living/M in T3) // any storey: the whole tile is cleared
			qdel(M)
		for (var/obj/O in T3) // any storey: the whole tile is cleared
			qdel(O)
		if (!istype(T3,/turf/floor/beach/water/deep/saltwater))
			for(var/atom/movable/lighting_overlay/LO in T3)
				qdel(LO)
			var/turf/floor/beach/water/deep/saltwater/newturf = new/turf/floor/beach/water/deep/saltwater(T3)
			for (var/i = 1 to 4)
				if (newturf.get_corner(i))
					continue
				newturf.set_corner(i, new/datum/lighting_corner(newturf, LIGHTING_CORNER_DIAGONAL[i]))
		new/area/caribbean/sea/bottom(T3)
		for (var/atom/movable/lighting_overlay/LO in T3)
			LO.update_overlay()

/obj/map_metadata/voyage/update_win_condition()
	if (world.time >= next_win && next_win != -1)
		if (win_condition_spam_check)
			return FALSE
		ticker.finished = TRUE
		to_chat(world, "<font size=4>[roundend_msg]</font>")
		win_condition_spam_check = TRUE
		return FALSE

////////////////////////////////////////////////////////////////
//////////////////LOADING AND SAVING PARTIAL MAPS//////////////
/obj/map_metadata/voyage/proc/load_map(mapname = "ship1", location = "random")
	if (location == "random")
		location = pick("south","north")
	var/y_offset = 0 //for north maps
	if (location == "north")
		y_offset = 51
	var/dmm_file = "maps/zones/voyage/[location]/[mapname].dmm"
	if(!isfile(file(dmm_file)))
		var/newName_p1 = splittext(mapname,"_")
		var/newName = newName_p1[1]
		dmm_file = "maps/zones/voyage/[location]/[newName].dmm"
	var/dmm_text = file2text(dmm_file)
	var/dmm_suite/suite = new()
	suite.read_map(dmm_text, 1, y_offset, 1)
	dress_met_ship(mapname, max(1, y_offset)) // voyage_hull.dm

///////////////////////////////////////////////////////////////////
/obj/map_metadata/voyage/proc/list2text_assoc(var/atom/A, nx = -1, ny = -1, nz = -1)
	. = list()
	if (istype(A, /obj/structure/wild) || (!istype(A, /obj/item) && !istype(A, /obj/structure) && !istype(A, /obj/map_metadata) && !istype(A, /obj/covers)))
		return "SIMPLE_OBJ;[A.x];[A.y];[A.z];[A.type]"
	else
		var/keylist = list("name","desc","icon_state","dir")
		if (istype(A, /obj/item/stack))
			keylist += "amount"
		for (var/key in keylist)
			if (A.vars[key] && A.vars[key] != initial(A.vars[key]))
				if (islist(A.vars[key]))
					if (isemptylist(A.vars[key]))
						. += "[key]===EMPTYLIST"
					else
						. += "[key]==={{"
						for(var/i in A.vars[key])
							. += "[i]|"
						. += "}}"
				else
					. += "[key]===[A.vars[key]]"
		if (nx == -1)
			nx = A.x
		if (ny == -1)
			ny = A.y
		if (nz == -1)
			nz = A.z
		return "OBJECT;[nx];[ny];[nz];[A.type];[list2text(.)]"

/// Saves the game state to files in the saveloc folder.
/obj/map_metadata/voyage/proc/do_export(saveloc = "maps/test")
	to_chat(world, "<i><b>Saving the game... Might lag for a few seconds.</b></i>")
	world.log << "Started saving at [time2text(world.realtime,"YYYY-MM-DD-(hh-mm-ss)")]."
	var/F = file("[saveloc]/mobs.txt")
	if (fexists(F))
		fdel(F)
	var/F1 = file("[saveloc]/turfs.txt")
	if (fexists(F1))
		fdel(F1)
	var/F2 = file("[saveloc]/objs.txt")
	if (fexists(F2))
		fdel(F2)
	var/F3 = file("[saveloc]/areas.txt")
	if (fexists(F3))
		fdel(F3)
	spawn(10)
		for (var/turf/T in world)
			if (!istype(T, /turf/floor/beach/water/deep/saltwater))
				text2file("TURF;[T.x];[T.y];[T.z];[T.type]",F1)
			var/area/AR = get_area(T)
			if (istype(AR,/area/caribbean/sea/bottom/roofed) || istype(AR,/area/caribbean/sea/top/roofed))
				text2file("AREA;[T.x];[T.y];[T.z];[AR.type]",F3)
			for (var/mob/living/A in T) // any storey: the whole tile is saved
				if (A.loc == T)
					text2file("MOB;[A.x];[A.y];[A.z];[A.type];[A.stat]",F)
			for (var/obj/O in T) // any storey: the whole tile is saved
				if (O.loc == T)
					if (!istype(O,/obj/screen) && !istype(O,/atom/movable/lighting_overlay) && !istype(O,/obj/map_metadata) && !istype(O,/obj/effect))
						if(istype(O, /obj/structure/closet) && (istype(O, /obj/structure/closet/crate/empty) || !istype(O, /obj/structure/closet/crate)))
							for(var/obj/CT in O)
								text2file(list2text_assoc(CT, O.x, O.y, O.z),F2)
						text2file(list2text_assoc(O),F2)
	sleep(1)
	world.log << "Finished saving at [time2text(world.realtime,"YYYY-MM-DD-(hh-mm-ss)")]."
	to_chat(world, "<i><b>Finished saving.</b></i>")
	return saveloc

/////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////////////////

/obj/map_metadata/voyage/New()
	..()
	nav()
	addtimer(CALLBACK(src, PROC_REF(dress_own_ship)), 1 SECOND) // voyage_hull.dm, once the whole map stands
	for(var/lon = 71, lon <= 77, lon++)
		for(var/lat = 21, lat <= 27, lat++)
			mapgen["[lat],[lon]"] = list(lat, lon, "sea")
			if (prob(25))
				if (prob(15))
					mapgen["[lat],[lon]"][3] = "fort"
					forts += list(list(pick("island_fortress1","island_fortress2"),lat, lon, 0))
				else
					mapgen["[lat],[lon]"][3] = "island"
					islands += list(list(pick("island1","island2","island3","island4","island5"),lat, lon, 0))
			else
				sea += list(list("sea",lat,lon))
	chart_islands() // voyage_islands.dm
	gen_ship(sfaction = "pirates", ssize = 1, slat = 0, slon = 0)
	gen_ship(sfaction = "spanish", ssize = 1, slat = 0, slon = 0)
	gen_ship(sfaction = "pirates", ssize = 1, slat = 0, slon = 0)
	gen_ship(sfaction = "spanish", ssize = 2, slat = 0, slon = 0)
	gen_ship(sfaction = "pirates", ssize = 2, slat = 0, slon = 0)
	gen_ship(sfaction = "pirates", ssize = 2, slat = 0, slon = 0)
	gen_ship(sfaction = "spanish", ssize = 3, slat = 0, slon = 0)
	gen_ship(sfaction = "spanish", ssize = 5, slat = 0, slon = 0)
	gen_ship(sfaction = "spanish", ssize = 6, slat = 0, slon = 0)
	spawn(100)
		load_new_recipes("config/crafting/material_recipes_voyage.txt")
		override_global_recipes = "voyage"
		config.no_respawn_delays = FALSE
/obj/map_metadata/voyage/cross_message()
	return ""
/obj/map_metadata/voyage/reverse_cross_message()
	return ""

///////////////Specific objects////////////////////
/obj/structure/voyage
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/voyage/bullet_act(var/obj/item/projectile/P, def_zone)
	P.on_hit(src, FALSE, def_zone)
	return

/obj/structure/voyage/ex_act(severity)
	return
/obj/structure/voyage/attackby(obj/P, mob/user)
	return
/obj/structure/voyage/shipwheel
	name = "ship wheel"
	desc = "Used to steer the ship."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "ship_wheel"
	dir = EAST // the ship's bow
	layer = 2.99
	density = TRUE
	anchored = TRUE
	attack_hand(mob/living/human/H)
		var/obj/map_metadata/voyage/nmap = map
		if (!istype(nmap) || !can_use_wheel(H))
			return
		if (nmap.ship_anchored)
			WWalert(H, "The ship is anchored! Raise the anchor first", "Ship Anchored")
			return

		var/list/options = list("North", "South", "East", "West")
		var/list/offered = nmap.current_approach()
		var/approach_choice
		if (offered)
			approach_choice = "Approach [offered[3]]"
			options.Insert(1, approach_choice)
		var/choice = choose_course(H, nmap.navigation_course(), approach_choice ? approach_choice : nmap.navdirection, options)
		if (!(choice in options) || !steering_is_allowed(H, nmap))
			return
		var/approaching = choice == approach_choice
		if (approaching && !can_approach(H, nmap, offered))
			return
		if (!approaching && choice == nmap.navdirection && !nmap.nav_approach)
			return
		if (!turn_wheel(H) || !steering_is_allowed(H, nmap))
			return
		if (approaching)
			if (!can_approach(H, nmap, offered))
				return
			nmap.nav_approach = offered
		else
			nmap.navdirection = choice
			nmap.nav_approach = null
		visible_message("<font size=3 color='yellow'>The ship heads to the <b>[nmap.navigation_course()]</b>.</font>")

/// Returns TRUE when H is able to use the ship wheel: adjacent, awake and not incapacitated.
/obj/structure/voyage/shipwheel/proc/can_use_wheel(mob/living/human/H)
	return istype(H) && !QDELETED(H) && !QDELETED(src) && !H.incapacitated() && Adjacent(H)

/// Returns TRUE when H may steer the ship on map nmap, which must not be anchored or in a zone.
/obj/structure/voyage/shipwheel/proc/steering_is_allowed(mob/living/human/H, obj/map_metadata/voyage/nmap)
	return map == nmap && !nmap.ship_anchored && !nmap.inzone && can_use_wheel(H)

/// Returns TRUE when H may approach the offered destination, warning H if it has changed.
/obj/structure/voyage/shipwheel/proc/can_approach(mob/living/human/H, obj/map_metadata/voyage/nmap, list/offered)
	if (!nmap.approach_is_current(offered))
		to_chat(H, SPAN_WARNING("That destination has changed. Use the ship wheel again."))
		return FALSE
	if (nmap.approach_is_on_cooldown(offered))
		WWalert(H, "You've visited this destination too recently!", "Destination")
		return FALSE
	return TRUE

/// Asks H which direction to head from the options and returns the choice.
/obj/structure/voyage/shipwheel/proc/choose_course(mob/living/human/H, course, default_course, list/options)
	return WWinput(H, "The ship is currently heading to the [course]. Which direction do you want to head?", "Ship Wheel", default_course, options)

/// Returns TRUE if H finishes the delay for turning the wheel.
/obj/structure/voyage/shipwheel/proc/turn_wheel(mob/living/human/H)
	return do_after(H, 50, src)

/obj/structure/voyage/tablemap
	name = "map"
	desc = "A map of the region. Used by the captain to plan the next moves."
	icon = 'icons/obj/items.dmi'
	icon_state = "table_map"
	layer = 3.2
	var/mob/living/user = null
	anchored = TRUE
	var/image/img
	var/icon/img_flattened
	New()
		..()
		spawn(30)
			img = image(icon = 'icons/minimaps.dmi', icon_state = "voyage")
			get_updated_img()
	proc/get_updated_img()
		img_flattened = new /icon('icons/minimaps.dmi', "voyage")
		if(map.ID == MAP_VOYAGE)
			var/obj/map_metadata/voyage/nmap = map
			for(var/list/L in nmap.islands)
				var/icon/newisland = new /icon('icons/minimap_effects.dmi', L[1])
				img_flattened.Blend(newisland, ICON_OVERLAY, 1 + 49+((L[3]-71)*69), 1 + 81+((L[2]-21)*68))
			for(var/list/L in nmap.forts)
				var/icon/newfort = new /icon('icons/minimap_effects.dmi', L[1])
				img_flattened.Blend(newfort, ICON_OVERLAY, 1 + 49+((L[3]-71)*69), 1 + 81+((L[2]-21)*68))
			for(var/list/L in nmap.ships)
				var/icon/newship = new /icon('icons/minimap_effects.dmi', "ship[L[1]]")
				img_flattened.Blend(newship, ICON_OVERLAY, 1 + 49+((L[4]-71)*69), 1 + 81+((L[3]-21)*68))
				var/icon/newship_s = new /icon('icons/minimap_effects.dmi', "size[L[1]]")
				img_flattened.Blend(newship_s, ICON_OVERLAY, 1 + 49+((L[4]-71)*69), 1 + 81+((L[3]-21)*68))
				var/icon/newship_f = new /icon('icons/minimap_effects.dmi', L[2])
				img_flattened.Blend(newship_f, ICON_OVERLAY, 1 + 49+((L[4]-71)*69), 1 + 81+((L[3]-21)*68))

	examine(mob/user)
		get_updated_img()
		show_browse(user, img_flattened,"window=popup;size=630x630")

	attack_hand(mob/user)
		examine(user)

/obj/structure/voyage/boatswain_book
	name = "crew log"
	desc = "A book listing all the ship's crew and their assigned jobs."
	icon = 'icons/obj/library.dmi'
	icon_state = "book_bs"
	layer = 3.2
	anchored = TRUE

	attack_hand(mob/living/human/H)
		ui_interact(H)

	proc/can_read_crew_log(mob/user)
		if (!ishuman(user))
			return FALSE
		var/mob/living/human/H = user
		return H.original_job_title == "Pirate Boatswain" || H.title == "Deputy Boatswain" || H.original_job_title == "Pirate Captain"

	ui_interact(mob/user, ui_key = "crew_log", var/datum/nanoui/ui = null, var/force_open = TRUE)
		if (!can_read_crew_log(user) || !nano_viewer_present(user))
			if (ui)
				ui.close()
			return
		// Reusing the book refreshes; manager updates keep the existing snapshot.
		if (ui)
			ui.push_data(null, TRUE)
			return
		if (default_state.can_use_topic(src, user) != STATUS_INTERACTIVE)
			return
		var/list/data = crew_log_data()
		ui = GLOB.nanomanager.try_update_ui(user, src, ui_key, null, data, TRUE)
		if (!ui)
			var/datum/topic_state/reader/crew_log/reader_state = new(src, user)
			ui = new /datum/nanoui/tgui(user, src, ui_key, "crew_log.tmpl", "Crew Log", 500, 520, _state = reader_state)
			ui.use_on_close_logic(FALSE)
			ui.set_initial_data(data)
			ui.open()

	proc/crew_log_data()
		var/list/entries = list()
		// Every non-dead human, including NPCs and non-pirate jobs, from the
		// human list rather than a walk over everything in the world.
		for(var/mob/living/human/HM in human_mob_list)
			if (HM.stat != DEAD)
				var/t_title = HM.original_job_title
				if (t_title == "Pirate")
					t_title = "Sailor"
				else
					t_title = replacetext(HM.original_job_title,"Pirate ","")
				entries += list(list("name" = html_encode(HM.name), "job" = html_encode("[t_title]")))
		return list("crew" = entries)

// Bound to the original reader/book; roles are rechecked on status/transport.
/datum/topic_state/reader/crew_log/reader_allowed(mob/user)
	var/obj/structure/voyage/boatswain_book/book = subject
	return istype(book) && book.can_read_crew_log(user)

/obj/structure/voyage/quartermaster_book
	name = "ship inventory"
	desc = "A diary tracking the current inventory in the ship."
	icon = 'icons/obj/library.dmi'
	icon_state = "book_qm"
	layer = 3.2
	anchored = TRUE

	attack_hand(mob/living/human/H)
		ui_interact(H)

	ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
		if (!ishuman(user) || !nano_viewer_present(user))
			if (ui)
				ui.close()
			return
		// Preserve the old reader's snapshot until the book is used again.
		// Manager refreshes must not rescan distant storage or poll the world.
		if (ui)
			ui.push_data(null, TRUE)
			return
		if (default_state.can_use_topic(src, user) != STATUS_INTERACTIVE)
			return

		var/list/mats = tally_materials()
		var/list/food = tally_food()
		var/list/wep = tally_weapons()
		var/list/data = list("stocks" = list(
			list("label" = "Treasury", "amount" = tally_treasure(), "unit" = "reales"),
			list("label" = "Wood", "amount" = mats["wood"], "unit" = "logs"),
			list("label" = "Cloth", "amount" = mats["cloth"], "unit" = "sheets"),
			list("label" = "Rope", "amount" = mats["rope"], "unit" = "coils"),
			list("label" = "Food", "amount" = food["food"], "unit" = "doses"),
			list("label" = "Water", "amount" = food["water"], "unit" = "units"),
			list("label" = "Cannon Ammo", "amount" = wep["cannonballs"], "unit" = "balls"),
			list("label" = "Musket Ammo", "amount" = wep["musket"], "unit" = "projectiles"),
			list("label" = "Pistol Ammo", "amount" = wep["pistol"], "unit" = "projectiles"),
			list("label" = "Blunderbuss Ammo", "amount" = wep["blunderbuss"], "unit" = "projectiles")))
		ui = GLOB.nanomanager.try_update_ui(user, src, ui_key, null, data, TRUE)
		if (!ui)
			var/datum/topic_state/reader/ship_stocks/reader_state = new(src, user)
			ui = new /datum/nanoui/tgui(user, src, ui_key, "ship_stocks.tmpl", "Ship Stocks", 500, 520, _state = reader_state)
			ui.set_initial_data(data)
			ui.use_on_close_logic(FALSE)
			ui.open()

	proc/tally_treasure()
		var/tally = 0
		var/list/t_turfs = get_area_turfs(/area/caribbean/pirates/ship/voyage/upper/inside/treasury)
		for(var/turf/sel_turf in t_turfs)
			for(var/obj/structure/closet/crate/chest/treasury/ship/S in sel_turf) // any storey: the whole treasury is counted
				for(var/obj/item/stack/money/M in S)
					tally += M.value*M.amount
			for(var/obj/item/stack/money/M1 in sel_turf) // any storey: the whole treasury is counted
				tally += M1.value*M1.amount
		return tally

	proc/tally_materials()
		var/list/tally = list("cloth" = 0, "wood" = 0, "rope" = 0)
		var/list/t_turfs = get_area_turfs(/area/caribbean/pirates/ship/voyage/lower/storage)
		for(var/turf/sel_turf in t_turfs)
			for(var/obj/structure/closet/crate/S in sel_turf) // any storey: the whole hold is counted
				for(var/obj/item/stack/material/cloth/M in S)
					tally["cloth"] += M.amount
				for(var/obj/item/stack/material/rope/M1 in S)
					tally["rope"] += M1.amount
				for(var/obj/item/stack/material/wood/M2 in S)
					tally["wood"] += M2.amount
			for(var/obj/item/stack/material/cloth/M in sel_turf) // any storey: the whole hold is counted
				tally["cloth"] += M.amount
			for(var/obj/item/stack/material/rope/M1 in sel_turf) // any storey: the whole hold is counted
				tally["rope"] += M1.amount
			for(var/obj/item/stack/material/wood/M2 in sel_turf) // any storey: the whole hold is counted
				tally["wood"] += M2.amount
		return tally

	// One level of storage only: loose provisions and provisions directly
	// inside a crate. Do not read inventories or recurse into containers.
	proc/tally_provisions(atom/container, galley, list/tally)
		if (galley)
			for (var/obj/item/weapon/reagent_containers/food/F in container)
				if (!istype(F, /obj/item/weapon/reagent_containers/food/drinks) || F.reagents?.total_volume > 0)
					tally["food"]++
		for (var/obj/item/weapon/reagent_containers/glass/barrel/B in container)
			tally["water"] += tally_barrel_water(B.reagents)

	proc/tally_barrel_water(datum/reagents/contents)
		var/total = 0
		if (contents)
			for (var/datum/reagent/R in contents.reagent_list)
				if (istype(R, /datum/reagent/water))
					total += R.volume
		return total

	proc/tally_food()
		var/list/tally = list("food" = 0, "water" = 0)
		var/list/t_turfs = get_area_turfs(/area/caribbean/pirates/ship/voyage/lower/storage)
		for (var/turf/sel_turf in t_turfs)
			var/area/storage = get_area(sel_turf)
			var/galley = istype(storage, /area/caribbean/pirates/ship/voyage/lower/storage/kitchen)
			if (!galley && storage.type != /area/caribbean/pirates/ship/voyage/lower/storage)
				continue // Not the galley or general supply hold (e.g. the magazine).
			tally_provisions(sel_turf, galley, tally)
			for (var/obj/structure/closet/crate/S in sel_turf) // any storey: the whole hold is counted
				tally_provisions(S, galley, tally)
			for (var/obj/structure/reagent_dispensers/largebarrel/L in sel_turf) // any storey: the whole hold is counted
				tally["water"] += tally_barrel_water(L.reagents)
		return tally

	proc/tally_weapons()
		var/list/tally = list("musket" = 0, "pistol" = 0, "blunderbuss" = 0, "cannonballs" = 0)
		var/list/t_turfs = get_area_turfs(/area/caribbean/pirates/ship/voyage/lower/storage/magazine)
		for(var/turf/sel_turf in t_turfs)
			for(var/obj/structure/closet/crate/S in sel_turf) // any storey: the whole hold is counted
				for(var/obj/item/ammo_casing/musketball/MB in S)
					tally["musket"]++
				for(var/obj/item/ammo_casing/musketball_pistol/MBP in S)
					tally["pistol"]++
				for(var/obj/item/ammo_casing/blunderbuss/MBB in S)
					tally["blunderbuss"]++
				for(var/obj/item/cannon_ball/CB in S)
					tally["cannonballs"]++
			for(var/obj/item/ammo_casing/musketball/MB in sel_turf) // any storey: the whole hold is counted
				tally["musket"]++
			for(var/obj/item/ammo_casing/musketball_pistol/MBP in sel_turf) // any storey: the whole hold is counted
				tally["pistol"]++
			for(var/obj/item/ammo_casing/blunderbuss/MBB in sel_turf) // any storey: the whole hold is counted
				tally["blunderbuss"]++
			for(var/obj/item/cannon_ball/CB in sel_turf) // any storey: the whole hold is counted
				tally["cannonballs"]++
		return tally

// A detached ledger snapshot can stay readable while walking, but cannot be
// used by a transferred body or forward actions through either renderer.
/datum/topic_state/reader/ship_stocks/reader_allowed(mob/user)
	return ishuman(user)

/obj/structure/voyage/sextant
	name = "sextant"
	desc = "Used to determine the current latitude and longitude using the sun and stars."
	icon = 'icons/obj/items.dmi'
	icon_state = "sextant_tool"
	layer = 3.2
	anchored = TRUE

	attack_hand(mob/living/human/H)
		examine(H)

	examine(mob/H)
		..()
		if (map.ID == MAP_VOYAGE)
			var/obj/map_metadata/voyage/nmap = map
			if (nmap)
				to_chat(H, "The ship is currently at <b>[nmap.latitude]</b>°N, <b>[nmap.longitude]</b>°W.")
				to_chat(H, "The ship is heading to the <b>[nmap.navigation_course()]</b>, progress: <b>[nmap.navprogress]%</b>")
				to_chat(H, "Sinking progress: <b>[nmap.get_sink()]%</b>")
				if(nmap.ship_anchored)
					to_chat(H, "The ship is <font color='red'><b>anchored</b></font>.")

/obj/structure/voyage/shipbell
	name = "ship's bell"
	desc = "Used to relay signals to the crew."
	icon = 'icons/obj/structures.dmi'
	icon_state = "bell_stand"
	layer = 4
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	var/cooldown_bell_stand = 0

	attack_hand(mob/living/human/user)
		if(!ishuman(user))
			return
		if (world.time >= cooldown_bell_stand)
			user.limb_music_strike("rope")
		play()

	proc/play()
		if (world.time >= cooldown_bell_stand)
			for (var/mob/M in player_list)
				M.client << sound("sound/effects/bell_stand.ogg", repeat = FALSE, wait = TRUE, channel = 777)
			to_chat(world, "<font size=4 color='yellow'>You hear the ship's bell!</font>")
			cooldown_bell_stand = world.time+50
			icon_state = "bell_stand_ringing"
			spawn(15)
				icon_state = "bell_stand"


/obj/structure/voyage/ropeladder
	name = "rope ladder"
	desc = "A strong rope ladder leading up the mast."
	icon = 'icons/turf/64x64.dmi'
	icon_state = "ropeladder"
	layer = 5
	density = FALSE
	anchored = TRUE

/obj/structure/voyage/anchor
	name = "anchor"
	desc = "A large iron anchor."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "anchor"
	layer = 5
	density = FALSE
	anchored = TRUE

/obj/structure/voyage/anchor_capstan
	name = "anchor capstan"
	desc = "A vertical-axled rotating machine used to raise and lower the ship's anchor."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "capstan"
	layer = 4
	density = TRUE
	anchored = TRUE
	var/image/anchor

	New()
		..()
		anchor = image(icon = 'icons/obj/vehicles/vehicleparts.dmi', icon_state = "anchor", layer = 5, pixel_y = -32)

	update_icon()
		if(map.ID == MAP_VOYAGE)
			overlays.Cut()
			var/obj/map_metadata/voyage/nmap = map
			if(nmap.ship_anchored)
				overlays += anchor

	proc/raise_anchor()
		if(map.ID == MAP_VOYAGE)
			var/obj/map_metadata/voyage/nmap = map
			to_chat(world, "<font size=3 color='yellow'>The ship starts moving.</font>")
			nmap.ship_anchored = FALSE
			nmap.navmoving = TRUE
			for(var/obj/effect/sailing_effect/S in world)
				S.icon_state = "sailing_effect"
				S.update_icon()
			update_icon()
	proc/lower_anchor()
		if(map.ID == MAP_VOYAGE)
			var/obj/map_metadata/voyage/nmap = map
			nmap.ship_anchored = TRUE
			nmap.navmoving = FALSE
			for(var/obj/effect/sailing_effect/S in world)
				S.icon_state = "sailing_effect_stopped"
				S.update_icon()
			update_icon()
	attack_hand(mob/user)
		if(map.ID == MAP_VOYAGE && ishuman(user))
			var/obj/map_metadata/voyage/nmap = map
			if (nmap.inzone == 1)
				if (nmap.ship_anchored)
					var/resp = WWinput(user, "You are currently in an event, are you sure you want to raise the anchor and leave? It will take two minutes.","Anchor","No",list("Yes","No"))
					if (resp == "No")
						return
					else
						to_chat(world, "<font size=4 color='yellow'>The ship is getting ready to leave, ALL crew outside must return within <b>2</b> minutes or be left behind!</font>")
						spawn(600) // 1 minute
							to_chat(world, "<font size=4 color='yellow'>The ship is leaving, ALL crew outside must return within <b>1</b> minute or be left behind!</font>")
						spawn(1200)
							raise_anchor()
							nmap.abandon_event()
				else
					to_chat(user, "You start [nmap.ship_anchored ? "raising" : "lowering"] the anchor...")
					if (do_after(user, 60, src))
						to_chat(user, "You lower the anchor.")
						lower_anchor()
			else
				to_chat(user, "You start [nmap.ship_anchored ? "raising" : "lowering"] the anchor...")
				if (do_after(user, 60, src))
					if (nmap.ship_anchored)
						to_chat(user, "You raise the anchor.")
						raise_anchor()
					else
						to_chat(user, "You lower the anchor.")
						lower_anchor()

/obj/structure/voyage/ropeladder/thin
	icon_state = "ropeladder_thin"

/obj/structure/closet/crate/chest/treasury/ship
	name = "ship's treasury"
	desc = "Where the ship's treasury is stored."
	faction = "ship"
	anchored = TRUE

/obj/structure/voyage/grid
	name = "loading gate"
	desc = "A large gridded gate, used to load the ship."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "grid"
	layer = 2.99
	density = FALSE
	anchored = TRUE
	var/opened = FALSE
	var/initial_icon_state = "grid"

	update_icon()
		if (opened)
			icon_state = "[initial_icon_state]_open"
		else
			icon_state = initial_icon_state

/obj/structure/voyage/grid/middle
	icon_state = "grid_middle"
	initial_icon_state = "grid_middle"

/obj/structure/voyage/lever
	name = "loading gate lever"
	desc = "A lever used to open and close the loading gate."
	icon = 'icons/obj/vehicles/train_lever.dmi'
	icon_state = "lever_none"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/switched = FALSE

/obj/structure/voyage/lever/update_icon()
	if (!switched)
		icon_state = "lever_none"
	else
		icon_state = "lever_pulled"

/obj/structure/voyage/lever/attack_hand(mob/living/human/H as mob)
	if(!ishuman(H))
		return
	visible_message("[H] starts [switched ? "closing" : "opening"] the loading gate...","You start [switched ? "closing" : "opening"] the loading gate...")
	if(do_after(H, 80, src, can_move = FALSE))
		switched = !switched
		update_icon()
		for (var/obj/structure/voyage/grid/S in range(5,src))
			S.opened = switched
			S.update_icon()
			var/turf/TF = locate(S.x,S.y,S.z-1)
			if(TF)
				if(S.opened)
					new/area/caribbean/pirates/ship/voyage/upper(TF)
				else
					new/area/caribbean/pirates/ship/voyage/lower(TF)
			if(istype(S.loc, /turf/floor/broken_floor) && S.opened)
				for(var/atom/movable/AT in storey_contents(S.loc, S))
					S.loc.Entered(AT)
		playsound(loc, "sound/effects/lever.ogg",100, TRUE)
		return

/// Returns the lazy registry of voicepipes in the world so broadcasts avoid scanning every human.
/proc/world_voicepipes()
	var/static/list/pipes
	if (!pipes)
		pipes = list()
	return pipes

/obj/structure/voyage/voicepipe
	name = "voicepipe"
	desc = "A brass tube used to communicate with different areas of the ship."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "voicepipe"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/vp_reference = null
	var/directional = FALSE //if you need to stand right in front to broadcast

/obj/structure/voyage/voicepipe/New()
	..()
	var/list/pipes = world_voicepipes()
	pipes |= src

/obj/structure/voyage/voicepipe/after_load()
	..()
	var/list/pipes = world_voicepipes()
	pipes |= src

/obj/structure/voyage/voicepipe/Destroy()
	var/list/pipes = world_voicepipes()
	pipes -= src
	return ..()

/obj/structure/voyage/voicepipe/cannons
	vp_reference = "Gun Deck"
	name = "voicepipe (gun deck)"

/obj/structure/voyage/voicepipe/upper
	vp_reference = "Upper Deck"
	name = "voicepipe (upper deck)"

/obj/structure/voyage/voicepipe/medical
	vp_reference = "Medical"
	name = "voicepipe (medical)"

/obj/structure/voyage/voicepipe/kitchen
	vp_reference = "Kitchen"
	name = "voicepipe (kitchen)"

/obj/structure/voyage/voicepipe/prow
	vp_reference = "Prow"
	name = "voicepipe (prow post)"

/// Passes msg spoken by speaker to the connected voice pipe listeners, ignoring emotes.
/obj/structure/voyage/voicepipe/proc/broadcast(var/msg, var/mob/living/human/speaker, var/verbage = "says")

	// ignore emotes.
	if (dd_hasprefix(msg, "*") || !vp_reference)
		return

	var/list/tried_mobs = list()

	for (var/obj/structure/voyage/voicepipe/phone in world_voicepipes())
		if (QDELETED(phone) || phone == src || phone.vp_reference != vp_reference)
			continue
		var/turf/T = get_turf(phone)
		if (!T)
			continue
		for (var/mob/living/human/hearer in view(7, T))
			if (tried_mobs[hearer] || hearer.stat != CONSCIOUS || !hearer.broadcast_online())
				continue
			tried_mobs[hearer] = TRUE
			hearer.hear_voicepipe(msg, verbage, speaker.default_language, speaker, src, phone)

/obj/effect/sailing_effect
	name = "waves"
	desc = "Waves caused by the ship's movement."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "sailing_effect_stopped"
	layer = 4
	density = FALSE
	anchored = TRUE

/obj/effect/mast
	name = "mast"
	desc = "Waves caused by the ship's movement."
	icon = 'icons/obj/vehicles/mast_vertical.dmi'
	icon_state = "blank"
	layer = 4
	density = FALSE
	anchored = TRUE
	mouse_opacity = FALSE
	var/obj/structure/barricade/ship/mast/large/mast
	var/image/olay
	var/image/mlay

	New()
		..()
		mlay = image(icon='icons/obj/vehicles/mast_vertical.dmi',icon_state="mast_overlay", pixel_x = -32, pixel_y = -192, layer=10)
		olay = image(icon='icons/obj/vehicles/mast_vertical.dmi',icon_state="sails_overlay_h100", pixel_x = 32, pixel_y = -192, layer=10)
		update_icon()

	update_icon()
		if(mast)
			overlays.Cut()
			overlays += mlay
			if (mast.sailstat <= 0)
				olay.icon_state = "sails_overlay0"
			else if (mast.sailhealth > 75)
				olay.icon_state = "sails_overlay_h100"
			else if (mast.sailhealth <= 75 && mast.sailhealth > 50)
				olay.icon_state = "sails_overlay_h75"
			else if (mast.sailhealth <= 50 && mast.sailhealth > 25)
				olay.icon_state = "sails_overlay_h50"
			else if (mast.sailhealth <= 25)
				olay.icon_state = "sails_overlay_h25"
			overlays += olay

/obj/effect/flooding
	name = "flooded floor"
	desc = "The water seems to be about 50cm deep."
	icon = 'icons/turf/beach.dmi'
	icon_state = "flood_overlay1"
	layer = 2.3
	density = FALSE
	anchored = TRUE
	var/flood_level = 1
	var/tmp/evaporation_timer

	New()
		..()
		spawn(30)
			for(var/obj/effect/flooding/FLD in loc)
				if (src != FLD && !QDELETED(FLD) && FLD.storey_fitting == storey_fitting)
					flood_level = min(3,flood_level+FLD.flood_level)
					qdel(FLD)
			if (QDELETED(src))
				return
			// A floor drain on or beside the puddle takes it (floor_drains.dm).
			if (floor_drain_take_puddle(src))
				return
			update_icon()
			flooding_refresh_neighbors(loc, src)
		evaporation_timer = addtimer(CALLBACK(src, PROC_REF(evaporate)), evaporation_delay(), TIMER_STOPPABLE)

	proc/evaporation_delay()
		return 10 MINUTES

	proc/evaporate()
		evaporation_timer = null
		if (remove_flood_layer())
			evaporation_timer = addtimer(CALLBACK(src, PROC_REF(evaporate)), evaporation_delay(), TIMER_STOPPABLE)

	// A scoop and a dry tick both take one layer and leave the same appearance.
	proc/remove_flood_layer()
		if (QDELETED(src))
			return FALSE
		flood_level--
		if (flood_level <= 0)
			qdel(src)
			return FALSE
		update_icon()
		return TRUE

	update_icon()
		icon_state = "flood_overlay[flood_level]"
		desc = "The water seems to be about [flood_level*50]cm deep."
		// The water and its edges are this puddle's own overlays, raised over
		// mobs so people wade in it. They leave with the puddle; drawing them
		// on the turf stranded water on dry ground (and wiped the turf's own
		// edges) once the puddle dried up or was scooped away.
		overlays.Cut()
		var/turf/T = get_turf(src)
		if (!T)
			return
		var/image/water_img = image(icon, icon_state)
		water_img.layer = MOB_LAYER + 0.1
		overlays += water_img
		var/edge_state = "flood_overlay[flood_level]_edges"
		for (var/dir in cardinal)
			if (flooding_edge_toward(T, dir, storey_fitting))
				var/image/edge_img = image('icons/turf/beach.dmi', edge_state, dir=dir)
				edge_img.layer = MOB_LAYER + 0.2
				overlays += edge_img

	Destroy()
		if (evaporation_timer)
			deltimer(evaporation_timer)
			evaporation_timer = null
		var/turf/T = get_turf(src)
		. = ..()
		if (T)
			flooding_refresh_neighbors(T, src)

	attackby(obj/item/I, mob/living/human/user)
		if (user && storey_of(user) != storey_fitting)
			return TRUE
		if(istype(I, /obj/item/weapon/reagent_containers/glass))
			if (I.reagents.get_free_space() >= 50)
				to_chat(user, "You start filling \the [I]...")
				if (do_after(user, 15, src) && !QDELETED(src) && storey_of(user) == storey_fitting)
					if (I.reagents.get_free_space() >= 50)
						I.reagents.add_reagent("sodiumchloride", 8)
						I.reagents.add_reagent("water", 42)
						user.visible_message(SPAN_NOTICE("[user] fills \the [I] with water."), SPAN_NOTICE("You fill \the [I] with water."))
						playsound(loc, "sound/effects/watersplash.ogg", 100, TRUE)
						remove_flood_layer()
			else
				to_chat(user, SPAN_WARNING("There is not enough free capacity in \the [I] to fill it."))
		return TRUE

// TRUE when the puddle on T needs an edge on its dir side: the map edge, a
// different kind of ground, or the same ground with no puddle of its own.
/// Returns TRUE when no same-storey flooding effect borders T in direction dir.
/proc/flooding_edge_toward(turf/T, dir, storey = 0)
	var/turf/neighbor = get_step(T, dir)
	if (!neighbor || neighbor.type != T.type)
		return TRUE
	for (var/obj/effect/flooding/F in neighbor) // any storey: the storey is checked below
		if (!QDELETED(F) && F.storey_fitting == storey)
			return FALSE
	return TRUE

// Redraws the puddles beside T, so their edges follow one appearing or drying.
/// Refreshes the flooding effects on turfs next to T, other than except.
/proc/flooding_refresh_neighbors(turf/T, obj/effect/flooding/except)
	for (var/dir in cardinal)
		var/turf/neighbor = get_step(T, dir)
		if (!neighbor)
			continue
		for (var/obj/effect/flooding/F in neighbor) // any storey: each patch of water redraws itself
			if (F != except && !QDELETED(F))
				F.update_icon()
