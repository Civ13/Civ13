// Run with tests/ecology_spawning/run_linux.py against full Civ13 source.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 6
	maxy = 6
	maxz = 1
	turf = /turf/floor/dirt
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/rich_seam_pile_probe/New()
	map = src
	province_map_loaded = TRUE
	province_map_cache = new
	province_map_cache.maxx = 6
	province_map_cache.maxy = 6
	province_map_cache.surface_z = 1
	province_map_cache.rows = list("AAAAAA", "AAAAAA", "AAAAAA", "AAAAAA", "AAAAAA", "AAAAAA")
	province_map_cache.names = list("A" = "Test Province")

var/rich_pile_failures = 0
var/rich_pile_runtime = FALSE

/world/Error(exception/e)
	rich_pile_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/rich_pile_check(ok, label)
	if (!ok)
		rich_pile_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/proc/rich_pile_count(turf/T)
	. = 0
	for (var/obj/item/stack/ore/copper/O in T)
		if (QDELETED(O))
			continue
		rich_pile_check(O.amount > 0 && O.amount <= O.max_amount, "ore stack remains within its legal size ([O.amount])")
		. += O.amount

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		makeDatumRefLists()
		movementMachine = new
		new /obj/map_metadata/rich_seam_pile_probe
		var/turf/site = locate(4, 4, 1)
		province_rich_cache = list("A" = "copper")
		province_rich_spots = list("A" = site)
		var/mob/living/human/miner = new(locate(4, 3, 1))
		miner.hand = 0
		var/obj/item/weapon/material/pickaxe/steel/pick = new(miner.loc)
		pick.usespeed = 50
		rich_pile_check(miner.put_in_r_hand(pick), "miner holds the pickaxe")
		var/obj/item/stack/ore/copper/pile = new(site, 49, FALSE)
		var/before = province_rich_left("A")
		rich_pile_check(province_rich_attackby(site, pick, miner), "pickaxe on the province seam is handled")
		var/total = rich_pile_count(site)
		rich_pile_check(total >= 55 && total <= 59, "49 existing ore plus the full 6 to 10 ore load ([total])")
		rich_pile_check(pile.amount == pile.max_amount, "existing pile is filled before starting a new one")
		rich_pile_check(province_rich_left("A") == before - 1, "mining spends exactly one daily load")
		rich_pile_check(!province_rich_busy.len, "mining clears the busy flags")
	catch (var/exception/e)
		rich_pile_runtime = TRUE
		world.log << "exception [e] [e.file]:[e.line]"
	text2file(json_encode(list("failures" = rich_pile_failures, "runtime_error" = rich_pile_runtime)), "result.json")
	del(world)
