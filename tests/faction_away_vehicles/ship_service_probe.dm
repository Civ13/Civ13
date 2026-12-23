// Native away ship servicing probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME: a worker boards the faction's moored ship, patches her, bails her and
// mends her sail and rigging, then comes ashore; also when caught aboard by a restart.
#include "until.dm"

/datum/craft/max_speed()
	return VESSEL_SPEED_FULL
/datum/craft_drive/ready()
	return TRUE

/proc/hull_p_left(obj/structure/hull_tiller/T)
	var/datum/hull_ledger/L = T.craft.ledger
	. = length(T.hull_holes()) + (L.water >= 1)
	for (var/obj/structure/vehicleparts/movement/sail/M in L.duty_masts())
		. += !!M.torn + !!M.splice_due()
/proc/hull_p_sound(obj/structure/hull_tiller/T)
	return !hull_p_left(T)
/proc/hull_p_ashore(mob/living/human/W)
	return !craft_at(W.loc)
/proc/hull_p_aboard(mob/living/human/W)
	return !!craft_at(W.loc)

/proc/build_p_checks()
	for (var/turf/T in block(locate(20, 1, 1), locate(30, 30, 1)))
		T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/mob/living/human/W = build_p_worker()
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/obj/structure/berth/quay/post = new(locate(19, 15, 1))
	post.harbour = "Mill Quay"
	post.dir = EAST
	for (var/x in 24 to 26)
		for (var/y in 12 to 17)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 1))
			F.updateturf()
			for (var/d in cardinal)
				var/turf/N = get_step(F, d)
				if (N.x < 24 || N.x > 26 || N.y < 12 || N.y > 17)
					var/obj/structure/railing/built/gunwale/G = new(F.loc)
					G.set_dir(d)
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(25, 15, 1))
	mast.sails = TRUE
	var/obj/structure/hull_tiller/tiller = new(locate(25, 12, 1))
	var/why = tiller.commission("Tern", NORTH)
	if (why)
		build_p_check(FALSE, "she is commissioned: [why]")
		return
	map.record_faction_ship("Eagles", tiller, "C13SHIP", W)
	tiller.craft.set_anchor(FALSE)
	build_p_stock(/obj/item/stack/material/wood, 20, 13, 21)
	new /obj/item/weapon/hammer(locate(14, 21, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/bucket = new(locate(15, 21, 1))
	bucket.reagents.clear_reagents()
	build_p_stock(/obj/item/stack/material/cloth, 10, 16, 21)
	build_p_stock(/obj/item/stack/material/rope, 10, 13, 22)
	var/datum/hull_ledger/L = tiller.craft.ledger
	L.water = 3
	var/datum/agent_character/disconnect/away/idle = until_p_idle(W)
	build_p_check(!idle.find_repair(), "a ship lying off is left alone")
	build_p_check(tiller.craft.order_dock(post), "she makes for the post: [tiller.craft.last_refusal]")
	var/until = world.time + 20 SECONDS
	while (world.time < until && tiller.craft.berth != post)
		timer_subsystem().fire()
		sleep(1)
	build_p_check(tiller.craft.berth == post, "and lies there: [tiller.x],[tiller.y]")
	mast = L.duty_masts()[1]
	mast.torn = TRUE
	mast.chafe = 1
	// A hole amidships, clear of the mast.
	var/turf/hole = get_step(tiller, NORTH)
	for (var/obj/covers/C in hole)
		qdel(C)
	L.water = 3
	build_p_check(hull_p_left(tiller) == 4, "she has a hole, a wet bilge, a torn sail and chafed rigging: [hull_p_left(tiller)]")
	build_p_check(until_p(W, 200, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hull_p_sound), tiller)), "a member mends them all, [hull_p_left(tiller)] left: water [L.water], [until_p_state(W)]")
	build_p_check(until_p(W, 30, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hull_p_ashore), W)), "and comes ashore: [until_p_state(W)]")
	until_p(W, 20, null)
	build_p_check(isturf(bucket.loc) && map.faction_stockpile_stored_at("Eagles", bucket.loc, 0), "the bucket is back in the stockpile: [bucket.loc]")
	// The world restarts while they are aboard.
	mast.torn = TRUE
	until_p(W, 60, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hull_p_aboard), W))
	build_p_check(hull_p_aboard(W), "they go aboard again for a torn sail")
	W.away_worker?.stop()
	W.away_up = TRUE
	mast.torn = FALSE
	build_p_check(until_p(W, 40, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(hull_p_ashore), W)), "left aboard with nothing to do they still come ashore: [until_p_state(W)]")
