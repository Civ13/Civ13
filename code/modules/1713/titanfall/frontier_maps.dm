// Multi-Z Frontier Maps (Angel City, Forwardbase Kodai) and Timed Dropship Evacuation Finale.

/obj/map_metadata/train_raid/angel_city
	ID = MAP_FRONTIER_ANGEL_CITY
	title = "Frontier: Angel City"
	description = "Multi-level Frontier harbor city built for wallrunning, XCOM/Commando squad tactics, Titan combat, and dropship evacuation."
	gamemode = "Titanfall Frontier"

/obj/map_metadata/train_raid/angel_city/New()
	..()
	frontier_current_mission().evac_turf = locate(32, 32, min(2, world.maxz))

/obj/map_metadata/train_raid/kodai
	ID = MAP_FRONTIER_KODAI
	title = "Frontier: Forwardbase Kodai"
	description = "Fortified two-tier Frontier outpost with rooftop sniper lanes, XCOM/Commando squad objectives, and orbital drop zones."
	gamemode = "Titanfall Frontier"

/obj/map_metadata/train_raid/kodai/New()
	..()
	frontier_current_mission().evac_turf = locate(32, 32, min(2, world.maxz))

// Timed Dropship Evacuation Finale
/obj/structure/frontier_dropship
	name = "Crow evacuation dropship"
	desc = "Frontier orbital dropship holding at the evac beacon. Click to board before warp-out!"
	icon = 'icons/obj/titanfall.dmi'
	icon_state = "dropship"
	anchored = TRUE
	density = FALSE
	var/boarding_open = FALSE
	var/list/boarded_ckeys

/obj/structure/frontier_dropship/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (!boarding_open)
		to_chat(H, "Dropship ramp is sealed.")
		return
	LAZYINITLIST(boarded_ckeys)
	var/key = H.ckey ? H.ckey : "\ref[H]"
	if (key in boarded_ckeys)
		return
	boarded_ckeys += key
	H.forceMove(src)
	to_chat(H, "<span class='notice'>You board the evacuation dropship! Hold tight for orbital jump.</span>")

/// Initiates a timed Dropship Evacuation sequence at evac_turf (arrival_ds countdown + board_ds window).
/proc/frontier_start_dropship_evac(turf/evac_turf, arrival_ds = 300, board_ds = 200)
	if (!istype(evac_turf))
		return null
	for (var/mob/living/M in range(30, evac_turf))
		to_chat(M, "<span class='warning'>EVACUATION: Dropship inbound to the evac beacon in [arrival_ds / 10] seconds!</span>")
	var/obj/structure/frontier_dropship/ship = new(evac_turf)
	ship.invisibility = 101
	addtimer(CALLBACK(GLOBAL_PROC, /proc/frontier_dropship_land, ship, evac_turf, board_ds), arrival_ds)
	return ship

/// Opens boarding on the evacuation dropship and schedules orbital jump-out.
/proc/frontier_dropship_land(obj/structure/frontier_dropship/ship, turf/evac_turf, board_ds)
	if (QDELETED(ship))
		return
	ship.invisibility = 0
	ship.boarding_open = TRUE
	for (var/mob/living/M in range(30, evac_turf))
		to_chat(M, "<span class='notice'>Dropship has landed! Boarding window open for [board_ds / 10] seconds!</span>")
	addtimer(CALLBACK(GLOBAL_PROC, /proc/frontier_dropship_depart, ship), board_ds)

/// Departs the evacuation dropship with all boarded Pilots.
/proc/frontier_dropship_depart(obj/structure/frontier_dropship/ship)
	if (QDELETED(ship))
		return
	ship.boarding_open = FALSE
	var/evac_count = islist(ship.boarded_ckeys) ? ship.boarded_ckeys.len : 0
	var/turf/safe_turf = get_turf(ship)
	var/obj/structure/dagger_terminal/shuttle_term = locate(/obj/structure/dagger_terminal) in world
	if (shuttle_term)
		var/turf/st = get_turf(shuttle_term)
		if (st)
			safe_turf = st
	for (var/mob/living/human/H in ship.contents)
		if (safe_turf)
			H.forceMove(safe_turf)
		to_chat(H, "<span class='notice'>Orbital jump complete! You escaped the Frontier sector alive.</span>")
	to_chat(world, "<span class='notice'>Frontier Dropship jumped to orbit with [evac_count] Pilot\s aboard!</span>")
	qdel(ship)
