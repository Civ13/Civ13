// Multi-Z Frontier Maps (Angel City, Forwardbase Kodai) and Timed Dropship Evacuation Finale.

/obj/map_metadata/train_raid/angel_city
	ID = MAP_FRONTIER_ANGEL_CITY
	title = "Frontier: Angel City"
	description = "Multi-level Frontier harbor city with wide Titan combat avenues, opposing faction drop zones, Titan-proof Scav stealth interiors, sewer manhole exits, and dropship evacuation."
	gamemode = "Titanfall Frontier"

/obj/map_metadata/train_raid/angel_city/New()
	..()
	frontier_current_mission().evac_turf = locate(32, 32, min(2, world.maxz))

/obj/map_metadata/train_raid/kodai
	ID = MAP_FRONTIER_KODAI
	title = "Frontier: Forwardbase Kodai"
	description = "Fortified two-tier Frontier outpost with wide Titan avenues, rooftop sniper lanes, fortified 1-tile infantry interiors, sewer drain exits, and orbital drop zones."
	gamemode = "Titanfall Frontier"

/obj/map_metadata/train_raid/kodai/New()
	..()
	frontier_current_mission().evac_turf = locate(32, 32, min(2, world.maxz))

/// Returns TRUE when a Titan chassis can physically occupy turf T (open ground, no 1-tile choke or manhole exit).
/proc/frontier_titan_can_enter(turf/T)
	if (!istype(T) || T.density)
		return FALSE
	if (locate(/obj/effect/frontier_titan_choke) in T) // any storey: choke blocks the whole tile
		return FALSE
	if (locate(/obj/structure/frontier_scav_exit) in T) // any storey: exit occupies the tile
		return FALSE
	if (locate(/obj/effect/extraction_exit/manhole) in T) // any storey: manhole occupies the tile
		return FALSE
	return TRUE

/// Bounces a Titan chassis out of a narrow infantry-only turf back toward an open avenue tile.
/proc/frontier_bounce_titan_from_choke(obj/structure/titan/T, turf/choke_turf)
	if (!istype(T) || !istype(choke_turf) || QDELETED(T))
		return FALSE
	var/turf/back = get_step(choke_turf, turn(T.dir, 180))
	if (!frontier_titan_can_enter(back))
		back = null
		for (var/d in cardinal)
			var/turf/cand = get_step(choke_turf, d)
			if (frontier_titan_can_enter(cand))
				back = cand
				break
	if (back)
		T.forceMove(back)
	if (T.pilot)
		to_chat(T.pilot, "<span class='warning'>Passage too narrow for a Titan chassis. Disembark to enter.</span>")
	else
		T.visible_message("<span class='warning'>[T] cannot fit through the narrow infantry passage.</span>")
	return !!back

// 1-tile doorway and stealth interior clearance marker blocking Titan chassis entry.
/obj/effect/frontier_titan_choke
	name = "narrow infantry passage"
	desc = "Too narrow for a Titan chassis. Scavs, infantry, and Pilots can slip through."
	icon = null
	anchored = TRUE
	density = FALSE
	invisibility = 101

/obj/effect/frontier_titan_choke/CanPass(atom/movable/mover, turf/target, height = 1.5, air_group = FALSE)
	if (istype(mover, /obj/structure/titan))
		return FALSE
	return ..()

/obj/effect/frontier_titan_choke/Crossed(atom/movable/O)
	..()
	if (istype(O, /obj/structure/titan))
		frontier_bounce_titan_from_choke(O, get_turf(src))

// Scav and Pilot-only sewer manhole extraction hatch (Titans cannot enter).
/obj/structure/frontier_scav_exit
	name = "sewer manhole exit"
	desc = "Tight maintenance drain hatch. Titans cannot fit. Scavs and Pilots can slip out to safety."
	icon = 'icons/obj/frontier/ground.dmi'
	icon_state = "hatch"
	layer = TURF_LAYER + 0.1
	anchored = TRUE
	density = FALSE
	var/exit_label = "Sewer Drain"
	var/list/extracted_ckeys

/obj/structure/frontier_scav_exit/CanPass(atom/movable/mover, turf/target, height = 1.5, air_group = FALSE)
	if (istype(mover, /obj/structure/titan))
		return FALSE
	return ..()

/obj/structure/frontier_scav_exit/Crossed(atom/movable/O)
	..()
	if (istype(O, /obj/structure/titan))
		frontier_bounce_titan_from_choke(O, get_turf(src))

/obj/structure/frontier_scav_exit/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (!isturf(H.loc))
		to_chat(H, "Disembark before squeezing into the [exit_label].")
		return
	var/obj/structure/dagger_terminal/shuttle_term = locate(/obj/structure/dagger_terminal) in world
	var/obj/effect/extraction_hub_terminal/hub_term = locate(/obj/effect/extraction_hub_terminal) in world
	var/turf/safe_turf = null
	if (shuttle_term)
		safe_turf = get_turf(shuttle_term)
	if ((!safe_turf || safe_turf.z == z) && hub_term)
		var/turf/hub_turf = get_turf(hub_term)
		if (hub_turf && hub_turf.z != z)
			safe_turf = hub_turf
	if (!safe_turf || (safe_turf.z == z && get_dist(src, safe_turf) <= 2))
		to_chat(H, "The [exit_label] hatch is clear, ready for extraction once staging is open.")
		return
	LAZYINITLIST(extracted_ckeys)
	var/key = H.ckey ? H.ckey : "\ref[H]"
	if (!(key in extracted_ckeys))
		extracted_ckeys += key
	H.forceMove(safe_turf)
	to_chat(H, "<span class='notice'>You slip through the [exit_label] away from the warzone.</span>")

// Timed Dropship Evacuation Finale
/obj/structure/frontier_dropship
	name = "Crow evacuation dropship"
	desc = "Frontier orbital dropship holding at the evac beacon. Click to board before warp-out!"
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
	ship.fly_in(arrival_ds)
	addtimer(CALLBACK(GLOBAL_PROC, /proc/frontier_dropship_land, ship, evac_turf, board_ds), arrival_ds)
	return ship

/// Opens boarding on the evacuation dropship and schedules orbital jump-out.
/proc/frontier_dropship_land(obj/structure/frontier_dropship/ship, turf/evac_turf, board_ds)
	if (QDELETED(ship))
		return
	ship.invisibility = 0
	ship.landed()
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
	ship.departure_drawn()
	qdel(ship)
