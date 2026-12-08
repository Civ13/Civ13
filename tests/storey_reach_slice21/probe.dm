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

/obj/map_metadata/storey_reach_slice21_probe/New()
	map = src

/mob/living/human/storey_reach_slice21_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_reach_slice21_probe_log = list()

/proc/storey_reach_slice21_probe_check(ok, label)
	storey_reach_slice21_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_reach_slice21_probe_human(x, y)
	var/mob/living/human/storey_reach_slice21_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_slice21_probe_run()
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
	map = new /obj/map_metadata/storey_reach_slice21_probe
	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/mob/living/human/storey_reach_slice21_probe/up = storey_reach_slice21_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/storey_reach_slice21_probe/below = storey_reach_slice21_probe_human(5, 6)
	var/mob/living/human/storey_reach_slice21_probe/side = storey_reach_slice21_probe_human(4, 6)
	// within_reach: touch spells (covenant.dm).
	storey_reach_slice21_probe_check(!divine_target_legal(up, "mercy", below) && !divine_target_legal(below, "vigil", up), "touch_spell_keeps_to_storey")
	storey_reach_slice21_probe_check(divine_target_legal(side, "mercy", below), "touch_spell_same_storey")
	// storey filter on an orange(1) sweep (arcane_altars.dm).
	var/obj/structure/table/T = new(locate(6, 5, 1))
	T.storey_fitting = 1
	var/obj/structure/table/G = new(locate(4, 5, 1))
	var/list/near_below = below.arcane_altar_beside()
	var/list/near_up = up.arcane_altar_beside()
	storey_reach_slice21_probe_check(!(T in near_below) && (G in near_below), "altar_below_skips_loft_table")
	storey_reach_slice21_probe_check((T in near_up) && !(G in near_up), "altar_up_sees_only_loft_table")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_slice21_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("failures" = error ? 1 : 0, "runtime_error" = error)), "result.json")
	text2file(json_encode(list("checks" = storey_reach_slice21_probe_log.len, "log" = storey_reach_slice21_probe_log, "error" = error)), "receipt.json")
	del(world)
