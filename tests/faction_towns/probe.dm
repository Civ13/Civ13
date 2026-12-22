// Native faction towns probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/mob/groups/faction_towns.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/town_mark_probe/New()
	map = src
/mob/living/human/town_mark_probe
	var/obj/item/probe_hand = null
/mob/living/human/town_mark_probe/New()
	icon_update = FALSE
	return
/mob/living/human/town_mark_probe/get_active_hand()
	return probe_hand
/mob/living/human/town_mark_probe/get_inactive_hand()
	return null
/mob/living/human/town_mark_probe/restrained()
	return FALSE
/mob/living/human/town_mark_probe/put_in_hands(obj/item/W)
	return FALSE
var/town_m_failures = 0
var/town_m_runtime_error = FALSE
/proc/town_m_check(condition, label)
	if (!condition)
		town_m_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	town_m_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/town_mark_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		town_m_checks()
	catch(var/exception/e)
		town_m_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = town_m_failures, "runtime_error" = town_m_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/town_m_member(name, ckey, x)
	var/mob/living/human/town_mark_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "Eagles"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/town_m_wall(x, y)
	var/obj/covers/C = new(locate(x, y, 1))
	C.density = TRUE
	C.anchored = TRUE

/area/town_m_inside
	location = AREA_INSIDE

/proc/town_m_names(turf/T)
	. = list()
	for (var/list/entry in map.faction_towns_at(T))
		. += "[entry[1]]/[entry[2]["name"]]/[entry[3]["name"]]"
	return jointext(., " ")

/proc/town_m_checks()
	var/mob/living/human/town_mark_probe/L = town_m_member("Ada Reeve", "adareeve", 10)
	map.custom_civs["Eagles"] = list(0, 0, 0, L, 0, 0, 0, 0, 5, 5, list())
	var/mob/living/human/town_mark_probe/M = town_m_member("Bo Tanner", "botanner", 11)
	living_mob_list |= L
	town_m_check(map.can_manage_towns(L, "Eagles") && !map.can_manage_towns(M, "Eagles"), "the leader marks towns, an ordinary member does not")
	map.office_record("Eagles")
	map.office_appoint("Eagles", "Registrar", "botanner", "Bo Tanner", 0)
	town_m_check(map.can_manage_towns(M, "Eagles"), "the registrar does")

	// Areas, and another faction over the same ground.
	town_m_check(islist(map.add_faction_town_place("Eagles", "Newport", "", 12, 12, 4, 4, 1, null, "Ada Reeve")), "an area is marked from either corner")
	town_m_check(town_m_names(locate(4, 12, 1)) == "Eagles/Newport/Newport" && town_m_names(locate(13, 12, 1)) == "", "it covers its rectangle and is named after its town")
	town_m_check(islist(map.add_faction_town_place("Rivermen", "Oldport", "Harbour", 10, 10, 20, 20, 1)), "another faction may mark the same ground")
	town_m_check(town_m_names(locate(11, 11, 1)) == "Eagles/Newport/Newport Rivermen/Oldport/Harbour", "both names are read where they overlap ([town_m_names(locate(11, 11, 1))])")
	town_m_check(map.faction_town_name_at("Rivermen", locate(11, 11, 1)) == "Oldport" && !map.faction_town_name_at("Rivermen", locate(4, 4, 1)), "each faction's own name is found")
	town_m_check(istext(map.add_faction_town_place("Eagles", "Newport", "Wide", 1, 1, 130, 5, 1)), "an area too wide is refused")
	town_m_check(istext(map.add_faction_town_place("Eagles", "newport", "NEWPORT", 1, 1, 2, 2, 1)) && length(map.faction_towns("Eagles")) == 1, "names are told apart without their case")
	town_m_check(!map.land_plot_at(locate(5, 5, 1)), "a mark registers no land")

	// A building: two rooms joined by a door, at x 21-29, y 3-7.
	var/area/town_m_inside/A = new
	for (var/x in 21 to 29)
		for (var/y in 3 to 7)
			A.contents += locate(x, y, 1)
			if (x == 25 && y == 5 || x == 21 && y == 5)
				new /obj/structure/simple_door/key_door/custom(locate(x, y, 1))
			else if (x == 21 || x == 25 || x == 29 || y == 3 || y == 7)
				town_m_wall(x, y)
	town_m_check(isnull(faction_town_building(locate(18, 5, 1))), "open ground is no building")
	var/list/found = faction_town_building(locate(23, 5, 1))
	town_m_check(islist(found) && found.len == 45, "a building takes in both rooms and its walls ([islist(found) ? found.len : found])")
	var/list/box = faction_town_runs(found)
	town_m_check(box[1] == 21 && box[2] == 3 && box[3] == 29 && box[4] == 7 && length(box[5]) == 15, "its shape is one run a row ([json_encode(box)])")
	var/list/hall = map.add_faction_town_place("Eagles", "Newport", "Town Hall", box[1], box[2], box[3], box[4], 1, box[5])
	town_m_check(islist(hall) && town_m_names(locate(29, 7, 1)) == "Eagles/Newport/Town Hall" && town_m_names(locate(20, 5, 1)) == "", "a building is marked to its walls")
	map.add_faction_town_place("Eagles", "Newport", "Town Hall", 21, 3, 25, 4, 1, list(3, 21, 25, 4, 21, 22))
	town_m_check(town_m_names(locate(22, 4, 1)) == "Eagles/Newport/Town Hall" && town_m_names(locate(23, 4, 1)) == "" && town_m_names(locate(29, 7, 1)) == "", "marking a rebuilt building again replaces its shape")

	// Walking in.
	var/list/told = L.faction_town_entering(map.faction_towns_at(locate(5, 5, 1)))
	town_m_check(told.len == 1 && findtext(faction_town_chat_line(told), "<b>Newport</b>, a town of Eagles"), "walking in names the town")
	town_m_check(!length(L.faction_town_entering(map.faction_towns_at(locate(6, 5, 1)))), "the next step says nothing")
	told = L.faction_town_entering(map.faction_towns_at(locate(11, 11, 1)))
	town_m_check(told.len == 1 && findtext(faction_town_chat_line(told), "<b>Harbour</b> in Oldport, a town of Rivermen"), "walking onto overlapping ground names only what is new")
	L.faction_town_entering(list())
	town_m_check(!length(L.faction_town_entering(map.faction_towns_at(locate(5, 5, 1)))), "stepping out and back in says nothing")
	L.loc = locate(11, 11, 1)
	var/list/section = faction_town_here_section(L)
	town_m_check(section && length(section["items"]) == 2, "Look Around lists both towns")
	town_m_check(length(map.faction_town_sections("Eagles", L)) == 2 && length(map.faction_town_sections("none", L)) == 1, "the panel lists the reader's own towns")

	// Growing an area, and back for the checks below.
	var/list/district = map.faction_town_named("Eagles", "Newport")["places"][1]
	town_m_check(isnull(expand_faction_town_area(district, 15, 8)) && district["x1"] == 4 && district["x2"] == 15 && district["y1"] == 4 && district["y2"] == 12 && town_m_names(locate(15, 8, 1)) == "Eagles/Newport/Newport", "an area stretches to a spot outside it and keeps its other sides")
	town_m_check(istext(expand_faction_town_area(district, 200, 8)) && district["x2"] == 15, "an area is not stretched past its limit")
	district["x2"] = 12
	faction_towns_changed()

	// Renames, saves and removal.
	var/list/town = map.faction_town_named("Eagles", "Newport")
	town_m_check(isnull(map.rename_faction_town("Eagles", town, "Highport")) && town_m_names(locate(4, 4, 1)) == "Eagles/Highport/Highport", "a renamed town renames the area named after it")
	town_m_check(istext(rename_faction_town_place(town, town["places"][1], "town hall")), "two places of a town keep different names")
	map.recruitment_rename_faction("Eagles", "Hawks")
	town_m_check(town_m_names(locate(4, 4, 1)) == "Hawks/Highport/Highport", "towns follow a renamed faction")
	map.faction_recruitment = json_decode(json_encode(map.faction_recruitment))
	town_m_check(town_m_names(locate(22, 4, 1)) == "Hawks/Highport/Town Hall", "a loaded world's towns are read afresh")
	town = map.faction_town_named("Hawks", "Highport")
	map.remove_faction_town_place("Hawks", town, town["places"][1])
	town_m_check(length(map.faction_towns("Hawks")) == 1 && town_m_names(locate(4, 4, 1)) == "", "a removed mark is gone and its town stays")
	map.remove_faction_town_place("Hawks", town, town["places"][1])
	town_m_check(!length(map.faction_towns("Hawks")) && town_m_names(locate(11, 11, 1)) == "Rivermen/Oldport/Harbour", "a town ends with its last mark, and the other faction's stays")
	for (var/i in 1 to 9)
		map.add_faction_town_place("Hawks", "Town [i]", "", i, 1, i, 1, 1)
	town_m_check(length(map.faction_towns("Hawks")) == 8, "a faction keeps at most eight towns")
	var/list/towns = map.town_state()
	towns["Rivermen"][1]["places"][1]["x2"] = "broken"
	faction_towns_changed()
	town_m_check(town_m_names(locate(11, 11, 1)) == "" && !length(map.faction_towns("Rivermen")), "a malformed mark is dropped")
