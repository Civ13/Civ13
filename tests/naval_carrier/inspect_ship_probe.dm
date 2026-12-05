// Inspect ship (docs/vehicle-maintenance.md part 7c, naval/hull_inspection.dm):
// the tiller's window rows and jobs over the hull ledger's existing ship's work.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// Probe bodies have no species or organs: count the damage dealt instead.
/mob/living/human/naval_probe/var/probe_damage = 0
/mob/living/human/naval_probe/Weaken(amount)
	return TRUE
/mob/living/human/naval_probe/apply_damage(damage = 0, damagetype = BRUTE, def_zone = null, blocked = 0, used_weapon = null, sharp = 0, edge = 0)
	probe_damage += damage
	return TRUE
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/probe_gun
	name = "probe gun"
	anchored = TRUE
/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// A plank laid the way a player lays one, with its first update already run.
/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/hull_planks(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		.++

/proc/steel_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/steelplating/C = new(T)
	C.updateturf()
	return C

/proc/bilge_hull(x1, y1, x2, y2, hull_name, steel = FALSE)
	for (var/x = x1, x <= x2, x++)
		for (var/y = y1, y <= y2, y++)
			if (steel)
				steel_lay(x, y)
			else
				hull_lay(x, y)
	var/obj/structure/hull_tiller/tiller = new(locate(x1, y1, 2))
	naval_check(isnull(tiller.commission(hull_name, NORTH)) && tiller.craft, "the [hull_name] is commissioned")
	return tiller

/proc/near(a, b, slack = 0.01)
	return abs(a - b) <= slack

/proc/naval_checks()
	hull_ledger_timer_off = TRUE
	naval_fixture()
	var/obj/structure/hull_tiller/tiller = bilge_hull(36, 20, 38, 29, "Galiot")
	var/datum/craft/C = tiller.craft
	var/datum/hull_ledger/L = C.ledger
	var/list/sec = tiller.ship_sections(null)
	naval_check(sec.len == 3, "the window has Condition, Hull and Sails sections ([sec.len])")
	naval_check(!length(tiller.ship_jobs(null)), "a new hull wants no work")
	naval_check(!length(tiller.hull_holes()), "a new hull has no holes")

	// A hole.
	var/turf/hole = locate(38, 25, 2)
	for (var/obj/covers/P in hole)
		qdel(P)
	L.survey()
	naval_check(tiller.hull_holes().len == 1 && tiller.hull_holes()[1] == hole, "a lifted plank shows as a hole")
	var/list/job = tiller.parse_ship_job("patch:38:25")
	naval_check(job && job[2] == hole, "the window's patch button names the hole")
	naval_check(!tiller.parse_ship_job("patch:37:25") && !tiller.parse_ship_job("sink") && !tiller.parse_ship_job("mend_sail:1"), "bad job ids are refused")
	var/mob/living/human/naval_probe/H = new(locate(36, 22, 2))
	var/datum/vehicle_jobs/ship/Q = new(H, null, tiller)
	naval_check(Q.missing(job) == "2 pieces of wood", "patching names the wood it needs ([Q.missing(job)])")
	var/obj/item/stack/material/wood/W = new(locate(36, 22, 2))
	W.amount = 5
	naval_check(Q.missing(job) == "a hammer", "then a hammer")
	naval_check(Q.deck_beside(hole) && Q.deck_beside(hole) != hole && C.body.contains(Q.deck_beside(hole)), "the worker patches from her deck beside the hole")

	// Bilge, seams and deck.
	L.water = 5
	naval_check(Q.missing(list("bail", null, null)) == "an empty bucket", "bailing wants an empty bucket")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(locate(36, 22, 2))
	naval_check(!Q.missing(list("bail", null, null)), "with a bucket on deck she can be bailed")
	naval_check(tiller.hull_plank(TRUE) != null, "there is a wet plank to bail from")
	L.water = 0
	L.seams = 0.9
	L.deck_dry = 0.8
	naval_check(L.caulk_due() && L.swab_due(), "worn seams and a dry deck are asked for")
	naval_check(Q.missing(list("caulk", null, null)) == "tarred oakum", "caulking wants tarred oakum")
	naval_check(Q.missing(list("swab", null, null)) == "a mop or bucket with water in it", "swabbing wants water")
	B.reagents.add_reagent("water", 20)
	naval_check(!Q.missing(list("swab", null, null)), "a bucket of water will swab")
	var/list/jobs = tiller.ship_jobs(H)
	var/kinds = ""
	for (var/list/J in jobs)
		kinds += "[J[1]] "
	naval_check(findtext(kinds, "swab") && !findtext(kinds, "patch") && !findtext(kinds, "caulk"), "do-all queues only what the worker can do ([kinds])")
	// Swab for real: the worker stands on a plank.
	H.loc = locate(37, 24, 2)
	var/before = L.deck_dry
	naval_check(Q.do_job(list("swab", null, null)) && L.deck_dry < before, "the swab job swabs her deck ([before] to [L.deck_dry])")

	// Sails.
	var/obj/structure/vehicleparts/movement/sail/mast = new(locate(37, 27, 2))
	mast.sails = TRUE
	C.fit_drives()
	naval_check(L.duty_masts().len == 1, "her mast is listed")
	mast.torn = TRUE
	mast.chafe = 0.7
	naval_check(mast.splice_due(), "chafed rigging wants splicing")
	var/list/sail_job = tiller.parse_ship_job("mend_sail:1")
	naval_check(sail_job && sail_job[2] == mast, "the window's mend button names the mast")
	naval_check(Q.missing(sail_job) == "two pieces of cloth", "mending wants cloth")
	naval_check(Q.missing(list("splice", mast, null)) == "a length of rope", "splicing wants rope")
	var/obj/item/stack/material/rope/R = new(locate(37, 24, 2))
	R.amount = 2
	H.loc = locate(37, 26, 2)
	qdel(B) // a probe body has no bag to put the bucket away in
	var/spliced = Q.do_job(list("splice", mast, null))
	naval_check(spliced && mast.chafe == 0, "the splice job splices the rigging ([spliced] [mast.chafe] [H.get_active_hand()] [Q.missing(list("splice", mast, null))] [mast.handled_here()])")
	sec = tiller.ship_sections(H)
	naval_check(sec.len == 3, "the window still draws with work in hand")
	qdel(Q)
	qdel(mast)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
