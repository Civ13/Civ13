// Native check of pulling, bolting and breaking up anvils, with the shipped recipe rows and a wooden hammer.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Error(exception/e)
	anvil_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/anvil_probe/New()
	return

var/anvil_probe_failures = 0
var/anvil_probe_runtime_error = FALSE

/proc/anvil_probe_check(condition, label)
	if (!condition)
		anvil_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/anvil_probe_person(turf/site)
	var/mob/living/human/P = new(site)
	P.canmove = TRUE
	P.stat = CONSCIOUS
	P.a_intent = I_HELP
	P.stats = list("strength" = list(100, 100), "crafting" = list(100, 100))
	return P

/proc/anvil_probe_use(obj/structure/anvil/A, mob/living/human/P, obj/item/tool)
	P.l_hand = tool
	P.hand = TRUE
	tool.loc = P
	A.attackby(tool, P)

/proc/anvil_probe_pull(mob/living/human/P, obj/structure/anvil/A)
	usr = P
	P.stop_pulling()
	P.start_pulling(A)
	return P.pulling == A

/proc/anvil_probe_stone(turf/T)
	. = 0
	for (var/obj/item/stack/material/stone/S in T)
		if (!QDELETED(S))
			. += S.amount

/proc/anvil_probe_reload(obj/structure/anvil/A, turf/site)
	var/savefile/F = new("anvil.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, A, 1)
	qdel(A)
	map_storage.clear_bookkeeping()
	var/obj/structure/anvil/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored?.after_load()
	return restored

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/anvil_probe
		map.ordinal_age = 1
		map.persistence = TRUE
		start_timers()
		var/list/rows = list()
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1 && findtext(line, " anvil,"))
				rows += list(splittext(copytext(line, 9), ","))
		anvil_probe_check(rows.len == 3, "loaded the three shipped anvil recipe rows")
		craftlist_lists = list("global" = rows)

		var/turf/spot = locate(5, 5, 1)
		var/mob/living/human/P = anvil_probe_person(locate(5, 4, 1))
		var/obj/item/weapon/hammer/hammer = new(P)
		var/obj/item/weapon/wrench/wrench = new(P)
		var/obj/structure/anvil/A = new(spot)
		anvil_probe_check(A.anchored && !A.wrenched_down, "a new anvil stands firmly and is not bolted")
		anvil_probe_check(anvil_probe_pull(P, A) && !A.anchored, "bare hands pull it off its spot")
		usr = P
		A.set_in_place()
		anvil_probe_check(A.anchored && !A.wrenched_down && !P.pulling, "it can be set in place without a tool")
		A.in_use = TRUE
		anvil_probe_check(!anvil_probe_pull(P, A) && A.anchored, "it stays while somebody works at it")
		A.in_use = FALSE
		anvil_probe_use(A, P, wrench)
		anvil_probe_check(A.anchored && A.wrenched_down, "a wrench bolts it down")
		anvil_probe_check(!anvil_probe_pull(P, A) && A.anchored, "bare hands cannot move a bolted anvil")
		A = anvil_probe_reload(A, spot)
		anvil_probe_check(A && A.anchored && A.wrenched_down, "the bolts outlast a save and load")
		anvil_probe_use(A, P, wrench)
		anvil_probe_check(!A.anchored && !A.wrenched_down, "a wrench frees a bolted anvil")
		P.a_intent = I_HARM
		anvil_probe_use(A, P, hammer)
		anvil_probe_check(!QDELETED(A), "a hammer does not break an iron anvil")

		var/obj/structure/furnace/bench = new(locate(12, 12, 1))
		anvil_probe_check(!anvil_probe_pull(P, bench) && bench.anchored, "other fastened things still cannot be pulled")

		var/turf/place = locate(5, 3, 1)
		var/obj/structure/anvil/stone/S = new(place)
		P.a_intent = I_HELP
		anvil_probe_use(S, P, hammer)
		anvil_probe_check(!QDELETED(S) && !anvil_probe_stone(place), "a hammer without harm intent leaves the stone anvil whole")
		P.a_intent = I_HARM
		S.in_use = TRUE
		anvil_probe_use(S, P, hammer)
		anvil_probe_check(!QDELETED(S), "it cannot be broken while somebody works at it")
		S.in_use = FALSE
		var/mob/living/human/Q = anvil_probe_person(locate(6, 3, 1))
		Q.a_intent = I_HARM
		spawn(1)
			anvil_probe_use(S, Q, new /obj/item/weapon/hammer/tribalhammer(Q))
		anvil_probe_use(S, P, hammer)
		sleep(100)
		anvil_probe_check(QDELETED(S), "a wooden hammer breaks up a stone anvil nobody freed first")
		anvil_probe_check(anvil_probe_stone(place) == 12, "two people breaking it at once get 12 stone between them ([anvil_probe_stone(place)])")
	catch(var/exception/e)
		anvil_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = anvil_probe_failures, "runtime_error" = anvil_probe_runtime_error)), "result.json")
	del(world)
