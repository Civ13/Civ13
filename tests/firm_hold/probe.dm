// Native check of moving furniture with a firm hold, bolting it down and breaking up a stone anvil, with the shipped recipe rows and a wooden hammer.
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
	hold_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/hold_probe/New()
	return

var/hold_probe_failures = 0
var/hold_probe_runtime_error = FALSE

/proc/hold_probe_check(condition, label)
	if (!condition)
		hold_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/hold_probe_person(turf/site)
	var/mob/living/human/P = new(site)
	P.canmove = TRUE
	P.stat = CONSCIOUS
	P.a_intent = I_HELP
	P.stats = list("strength" = list(100, 100), "crafting" = list(100, 100))
	return P

/proc/hold_probe_use(obj/structure/A, mob/living/human/P, obj/item/tool)
	P.l_hand = tool
	P.hand = TRUE
	tool.loc = P
	A.attackby(tool, P)

/// Pulls A as a click would, with grab intent when firmly is TRUE.
/proc/hold_probe_pull(mob/living/human/P, obj/structure/A, firmly = TRUE)
	usr = P
	P.stop_pulling()
	P.l_hand = null
	P.r_hand = null
	P.a_intent = firmly ? I_GRAB : I_HELP
	P.start_pulling(A)
	. = P.pulling == A
	P.a_intent = I_HELP

/proc/hold_probe_can_settle(obj/structure/A)
	return /obj/structure/proc/set_in_place in A.verbs

/proc/hold_probe_stone(turf/T)
	. = 0
	for (var/obj/item/stack/material/stone/S in T)
		if (!QDELETED(S))
			. += S.amount

/proc/hold_probe_reload(obj/structure/A, turf/site)
	var/savefile/F = new("held.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, A, 1)
	qdel(A)
	map_storage.clear_bookkeeping()
	var/obj/structure/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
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
		map = new /obj/map_metadata/hold_probe
		map.ordinal_age = 1
		map.persistence = TRUE
		start_timers()
		var/list/rows = list()
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1 && findtext(line, " anvil,"))
				rows += list(splittext(copytext(line, 9), ","))
		hold_probe_check(rows.len == 3, "loaded the three shipped anvil recipe rows")
		craftlist_lists = list("global" = rows)

		var/turf/spot = locate(5, 5, 1)
		var/mob/living/human/P = hold_probe_person(locate(5, 4, 1))
		var/obj/item/weapon/hammer/hammer = new(P)
		var/obj/item/weapon/wrench/wrench = new(P)
		var/obj/structure/anvil/A = new(spot)
		hold_probe_check(A.anchored && !A.wrenched_down, "a new anvil stands firmly and is not bolted")
		hold_probe_check(!hold_probe_pull(P, A, FALSE) && A.anchored, "a plain pull does not move it")
		P.r_hand = hammer
		P.hand = FALSE
		P.a_intent = I_GRAB
		usr = P
		P.start_pulling(A)
		hold_probe_check(!P.pulling && A.anchored, "nor does a hold with a full hand")
		hold_probe_check(!hold_probe_can_settle(A), "a standing anvil offers no Set in Place")
		var/began = world.time
		hold_probe_check(hold_probe_pull(P, A) && !A.anchored, "a firm hold pulls it off its spot")
		hold_probe_check(world.time - began >= 5 SECONDS, "getting a firm hold of an anvil takes 5 seconds")
		hold_probe_check(hold_probe_can_settle(A), "a loose anvil offers Set in Place")
		hold_probe_check(hold_probe_pull(P, A, FALSE), "a loose one is pulled like anything else")
		usr = P
		A.set_in_place()
		hold_probe_check(A.anchored && !A.wrenched_down && !P.pulling && !hold_probe_can_settle(A), "it can be set in place without a tool")
		A.in_use = TRUE
		hold_probe_check(!hold_probe_pull(P, A) && A.anchored, "it stays while somebody works at it")
		A.in_use = FALSE
		hold_probe_use(A, P, wrench)
		hold_probe_check(A.anchored && A.wrenched_down, "a wrench bolts it down")
		hold_probe_check(!hold_probe_pull(P, A) && A.anchored, "bare hands cannot move a bolted anvil")
		A = hold_probe_reload(A, spot)
		hold_probe_check(A && A.anchored && A.wrenched_down, "the bolts outlast a save and load")
		hold_probe_use(A, P, wrench)
		hold_probe_check(!A.anchored && !A.wrenched_down, "a wrench frees a bolted anvil")
		P.a_intent = I_HARM
		hold_probe_use(A, P, hammer)
		hold_probe_check(!QDELETED(A), "a hammer does not break an iron anvil")

		// Furniture: a loose piece outlasts a save, and what stands firmly in other ways is left alone.
		var/turf/corner = locate(12, 5, 1)
		P.loc = locate(12, 4, 1)
		for (var/path in list(/obj/structure/bed/chair/wood, /obj/structure/bed/wood, /obj/structure/table/wood, /obj/structure/loom, /obj/structure/spinning, /obj/structure/bookcase, /obj/structure/compost, /obj/structure/gong, /obj/structure/piano, /obj/structure/bell))
			var/obj/structure/F = new path(corner)
			var/moved = !hold_probe_pull(P, F, FALSE) && hold_probe_pull(P, F) && !F.anchored
			usr = P
			F.set_in_place()
			hold_probe_check(moved && F.anchored, "[F] moves with a firm hold and is set down again")
			hold_probe_use(F, P, new /obj/item/weapon/wrench(P))
			if (istype(F, /obj/structure/table)) // a table takes a wrench on harm intent only
				P.a_intent = I_HARM
				hold_probe_use(F, P, new /obj/item/weapon/wrench(P))
			hold_probe_check(F.anchored && F.wrenched_down && !hold_probe_pull(P, F), "a wrench bolts [F] down and then it stays")
			qdel(F)
		var/list/stuck = list()
		var/list/built = list()
		var/kinds = 0
		for (var/line in splittext(file2text("config/crafting/material_recipes_global.txt"), "\n"))
			if (findtext(line, "RECIPE: ") == 1)
				built |= text2path(splittext(copytext(line, 9), ",")[3])
		for (var/path in built)
			if (!ispath(path, /obj/structure))
				continue
			var/obj/structure/kind = path
			if (initial(kind.firm_hold_time))
				kinds++
				if (initial(kind.not_movable) && initial(kind.anchored))
					stuck += path
		hold_probe_check(!stuck.len && kinds > 50, "every kind with a hold time that players build can be moved ([kinds] kinds; stuck: [jointext(stuck, ", ")])")
		var/obj/structure/loom/L = new(corner)
		hold_probe_pull(P, L)
		P.stop_pulling()
		L = hold_probe_reload(L, corner)
		hold_probe_check(L && !L.anchored && hold_probe_can_settle(L), "a loose loom is still loose, and can be set down, after a save and load")
		qdel(L)
		var/obj/structure/bed/chair/wood/seat = new(corner)
		var/mob/living/human/sitter = hold_probe_person(corner)
		seat.buckled_mob = sitter
		hold_probe_check(!hold_probe_pull(P, seat) && seat.anchored, "a chair somebody sits on stays")
		seat.buckled_mob = null
		seat.not_movable = TRUE
		hold_probe_check(!hold_probe_pull(P, seat) && seat.anchored, "furniture that belongs to its place stays")
		qdel(seat)
		for (var/path in list(/obj/structure/furnace, /obj/structure/bed/chair/drivers, /obj/structure/bed/chair/wood/rowing_bench, /obj/structure/bed/hammock, /obj/structure/fluid_pipe))
			var/obj/structure/F = new path(corner)
			F.anchored = TRUE
			hold_probe_check(!hold_probe_pull(P, F) && F.anchored, "[F] is fastened and stays")
			qdel(F)
		P.loc = locate(5, 4, 1)

		var/turf/place = locate(5, 3, 1)
		var/obj/structure/anvil/stone/S = new(place)
		P.a_intent = I_HELP
		hold_probe_use(S, P, hammer)
		hold_probe_check(!QDELETED(S) && !hold_probe_stone(place), "a hammer without harm intent leaves the stone anvil whole")
		P.a_intent = I_HARM
		S.in_use = TRUE
		hold_probe_use(S, P, hammer)
		hold_probe_check(!QDELETED(S), "it cannot be broken while somebody works at it")
		S.in_use = FALSE
		var/mob/living/human/Q = hold_probe_person(locate(6, 3, 1))
		Q.a_intent = I_HARM
		spawn(1)
			hold_probe_use(S, Q, new /obj/item/weapon/hammer/tribalhammer(Q))
		hold_probe_use(S, P, hammer)
		sleep(100)
		hold_probe_check(QDELETED(S), "a wooden hammer breaks up a stone anvil nobody freed first")
		hold_probe_check(hold_probe_stone(place) == 12, "two people breaking it at once get 12 stone between them ([hold_probe_stone(place)])")
	catch(var/exception/e)
		hold_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hold_probe_failures, "runtime_error" = hold_probe_runtime_error)), "result.json")
	del(world)
