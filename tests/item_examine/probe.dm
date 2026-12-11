// Native item examine probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. Examines every item type through the Examine verb
// and fails on a runtime or on output without the "That's ..." name line.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/item_examine/probe.dm 900
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/obj/map_metadata/examine_probe/New()
	map = src
/mob/living/human/examine_tester/New()
	return
var/examine_failures = 0
var/examine_runtime_error = FALSE
var/examine_phase = ""
var/examine_type
var/list/examine_failed_types
/proc/examine_check(condition, label)
	if (!condition)
		examine_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	if (examine_phase == "examine")
		examine_runtime_error = TRUE
		LAZYINITLIST(examine_failed_types)
		examine_failed_types["[examine_type]"] = "[e] [e.file]:[e.line]"
	world.log << "runtime error ([examine_phase] [examine_type]) [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/examine_probe
		var/inscription = "Garden beds {A, B}"
		examine_check(extract_json_message(inscription) == inscription, "plain sign descriptions keep their closing brace in chat")
		var/wrapped = json_encode(list("message" = inscription))
		examine_check(extract_json_message(wrapped) == json_encode(inscription), "a wrapped chat line strips only the envelope")
		examine_all_items()
	catch(var/exception/e)
		examine_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = examine_failures, "runtime_error" = examine_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Item types whose own examine deliberately shows no "That's ..." line: books
// and maps open a window, wands, keychains, paper bins and photos print their
// own text. Subtypes are covered too.
/proc/examine_probe_own_text()
	return list(/obj/item/weapon/book/research, /obj/item/weapon/book/holybook, /obj/item/weapon/material/magic/wand, /obj/item/weapon/storage/belt/keychain, /obj/item/weapon/paper_bin, /obj/item/weapon/photo, /obj/item/weapon/map, /obj/item/weapon/map_tdm)

/proc/examine_probe_exempt(obj/item/I)
	if (istype(I, /obj/item/weapon/compass/modern/tacmap))
		var/obj/item/weapon/compass/modern/tacmap/tablet = I
		return !isnull(tablet.img)
	for (var/base in examine_probe_own_text())
		if (istype(I, base))
			return TRUE
	return FALSE

// Item types the probe must examine cleanly, held and on the ground.
/proc/examine_probe_must_pass()
	return list(/obj/item/weapon/material/hatchet, /obj/item/weapon/material/hatchet/steel, /obj/item/weapon/material/pickaxe, /obj/item/weapon/material/shovel, /obj/item/weapon/wrench, /obj/item/weapon/hammer, /obj/item/weapon/material/sword, /obj/item/weapon/material/kitchen/utensil/knife)

/proc/examine_all_items()
	var/turf/T = locate(30, 30, 1)
	var/mob/living/human/examine_tester/H = new(T)
	H.real_name = "Examiner"
	H.name = "Examiner"
	var/datum/agent_character/AC = new
	AC.body = H
	agent_characters[H] = AC
	var/list/must = examine_probe_must_pass()
	var/list/seen_must = list()
	var/tested = 0
	var/list/silent = list()
	var/percent = 0
	for (var/path in typesof(/obj/item))
		var/obj/item/I
		examine_phase = "new"
		examine_type = path
		try
			I = new path(locate(31, 30, 1))
		catch
			I = null
		if (QDELETED(I) || I.loc != locate(31, 30, 1))
			continue
		for (var/held in list(FALSE, TRUE))
			if (held)
				I.forceMove(H)
			AC.messages = list()
			examine_phase = "examine"
			try
				H.examinate(I)
			catch(var/exception/x)
				examine_runtime_error = TRUE
				LAZYINITLIST(examine_failed_types)
				examine_failed_types["[path]"] = "[x] [x.file]:[x.line]"
			examine_phase = ""
			var/named = FALSE
			var/has_percent = FALSE
			for (var/list/entry in AC.messages)
				if (findtext(entry["text"], "That's"))
					named = TRUE
				if (findtext(entry["text"], "%"))
					has_percent = TRUE
			if (has_percent && !held)
				percent++
			if (!named && !examine_probe_exempt(I))
				silent["[path][held ? " (held)" : ""]"] = TRUE
			if (path in must)
				seen_must[path] = TRUE
		tested++
		examine_phase = "del"
		qdel(I)
	examine_phase = ""
	world.log << "examined [tested] item types; [percent] show a percent sign (the chat page must not decode those again)"
	for (var/path in examine_failed_types)
		examine_check(FALSE, "[path] examines without a runtime: [examine_failed_types[path]]")
	for (var/key in silent)
		examine_check(FALSE, "[key] shows its name line when examined")
	for (var/path in must)
		examine_check(seen_must[path], "[path] was created and examined")
	examine_check(tested > 500, "the probe examined most item types")
