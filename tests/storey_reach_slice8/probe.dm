// Full-source probe: reach and sight across storeys (loft_storeys.dm).
// in_range() and Adjacent() keep to one storey (stairs reach both, turfs are
// every storey's ground), nothing changes in a world with no lofts, the loft
// piece and wall lists the checks run on, and wall sight from the wall list.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_reach_slice8_probe/New()
	map = src

/mob/living/human/storey_reach_slice8_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_reach_slice8_probe_log = list()
var/storey_reach_slice8_probe_failed = FALSE

/proc/storey_reach_slice8_probe_check(ok, label)
	storey_reach_slice8_probe_log += ok ? label : "FAIL [label]"
	if (!ok)
		storey_reach_slice8_probe_failed = TRUE

/proc/storey_reach_slice8_probe_human(x, y)
	var/mob/living/human/storey_reach_slice8_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_slice8_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_reach_slice8_probe

	var/obj/structure/loft/L = new(locate(5, 5, 1))
	var/mob/living/human/storey_reach_slice8_probe/up = storey_reach_slice8_probe_human(5, 5)
	up.loft_floor = L
	var/mob/living/human/storey_reach_slice8_probe/below = storey_reach_slice8_probe_human(5, 6)
	storey_reach_slice8_probe_check(storey_out_of_reach(up, below), "setup_storeys_differ")

	// loft_reach_refused: the oven Empty verb (range(1)) from the room below.
	var/obj/structure/oven/O = new(locate(5, 5, 1))
	O.storey_fitting = 1
	var/obj/item/weapon/W = new(O)
	usr = below
	O.empty()
	storey_reach_slice8_probe_check(W.loc == O, "oven_empty_refused_across_storeys")
	usr = up
	O.empty()
	storey_reach_slice8_probe_check(W.loc == get_turf(O), "oven_empty_same_storey")

	// storey filter: a lit oven up on the loft does not heat a pot below.
	var/obj/structure/pot/P = new(locate(5, 6, 1))
	O.on = TRUE
	storey_reach_slice8_probe_check(!P.meal_heat(), "loft_oven_heats_no_pot_below")
	P.storey_fitting = 1
	storey_reach_slice8_probe_check(P.meal_heat(), "loft_oven_heats_loft_pot")

	// within_reach: buying at a fuel pump from the other storey.
	var/obj/structure/fuelpump/storey_reach_slice8_probe/F = new(locate(5, 7, 1))
	F.storey_fitting = 1
	var/datum/nanoui/storey_reach_slice8_probe/U = new(below, F, "buy", "x")
	F.ui_act("action", list("value" = "buy_yes"), below, U)
	storey_reach_slice8_probe_check(!F.bought, "fuel_purchase_refused_across_storeys")
	F.storey_fitting = 0
	U = new(below, F, "buy", "x")
	F.ui_act("action", list("value" = "buy_yes"), below, U)
	storey_reach_slice8_probe_check(F.bought, "fuel_purchase_same_storey")

/obj/structure/fuelpump/storey_reach_slice8_probe/var/bought = FALSE
/obj/structure/fuelpump/storey_reach_slice8_probe/complete_purchase(mob/living/human/user, quote)
	bought = TRUE

/datum/nanoui/storey_reach_slice8_probe/close()
	return

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_slice8_probe_run()
		if (storey_reach_slice8_probe_failed)
			error = "checks failed"
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_reach_slice8_probe_log.len, "log" = storey_reach_slice8_probe_log, "error" = error)), "receipt.json")
	del(world)
