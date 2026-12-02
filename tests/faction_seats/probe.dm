// Stubs for durable_faction_seats.dm; the logic under test is the production
// code copied next to this file by run.py.
#define QDELETED(X) (!X || X:gc_destroyed)
#define FACTION_SEATS_PROBE 1
var/global/obj/map_metadata/map
var/global/list/probe_failures = list()
var/global/list/probe_log = list()
var/global/list/probe_admin = list()

/world
	maxx = 5
	maxy = 5
	maxz = 1

/proc/log_game(text)
	probe_log += text
/proc/message_admins(text)
	probe_admin += text
/proc/get_turf(atom/A)
	for(var/i = 1, i <= 16 && A && !isturf(A), i++)
		A = A.loc
	return A

/datum/var/gc_destroyed = null
/atom/movable/var/should_save = TRUE
/obj/screen
/mob/new_player
/mob/living/human
/obj/item/probe_box

/obj/map_metadata
	var/list/custom_civs = list()
	var/list/faction_research_director = list()

/proc/check(condition, label)
	if(!condition)
		probe_failures += label

/world/New()
	..()
	try
		run_probe()
	catch(var/exception/E)
		probe_failures += "runtime: [E.name] line [E.line]"
	text2file(probe_failures.len ? "FAIL: [jointext(probe_failures, "; ")]\n" : "PASS\n", "result.txt")
	del(world)

/proc/run_probe()
	map = new
	var/turf/T = locate(2, 2, 1)
	var/mob/living/human/standing = new(T)
	standing.name = "Standing"
	var/obj/item/probe_box/box = new(T)
	var/mob/living/human/carried = new(box)
	carried.name = "Carried"
	var/mob/living/human/deleted = new(T)
	deleted.name = "Deleted"
	// Still on its turf while qdel runs: deletion alone must vacate the seat.
	deleted.gc_destroyed = 1
	var/mob/living/human/nowhere = new
	nowhere.name = "Nowhere"
	var/mob/living/human/unsaved = new(T)
	unsaved.name = "Unsaved"
	unsaved.should_save = FALSE
	var/mob/new_player/lobby = new(T)
	map.custom_civs["Kept"] = list(0, 0, 0, standing, 0, "star")
	map.custom_civs["Inside"] = list(0, 0, 0, carried, 0, "star")
	map.custom_civs["Gone"] = list(1, 2, 3, deleted, 5, "star", "#000000")
	map.custom_civs["Lost"] = list(0, 0, 0, nowhere, 0)
	map.custom_civs["Unsaved"] = list(0, 0, 0, unsaved, 0)
	map.custom_civs["Lobby"] = list(0, 0, 0, lobby, 0)
	map.custom_civs["Vacant"] = list(0, 0, 0, null, 0)
	map.custom_civs["Short"] = list(0, 0)
	map.faction_research_director["Kept"] = standing
	map.faction_research_director["Gone"] = deleted
	map.faction_research_director["Vacant"] = null

	var/released = map.release_unsaved_faction_seats()
	check(released == 5, "released [released] seats, expected 5")
	check(map.custom_civs["Kept"][4] == standing, "a leader standing on the map keeps the seat")
	check(map.custom_civs["Inside"][4] == carried, "a leader inside something on the map keeps the seat")
	check(isnull(map.custom_civs["Gone"][4]), "a deleted leader's seat is vacant")
	check(isnull(map.custom_civs["Lost"][4]), "a leader off the map leaves the seat vacant")
	check(isnull(map.custom_civs["Unsaved"][4]), "an unsaved leader leaves the seat vacant")
	check(isnull(map.custom_civs["Lobby"][4]), "a lobby mob leaves the seat vacant")
	var/list/gone = map.custom_civs["Gone"]
	check(gone.len == 7 && gone[1] == 1 && gone[2] == 2 && gone[3] == 3 && gone[5] == 5 && gone[6] == "star" && gone[7] == "#000000", "the rest of the faction record is unchanged")
	check(map.custom_civs["Short"].len == 2, "a short record is left alone")
	check(map.faction_research_director["Kept"] == standing, "a director on the map keeps the seat")
	check(isnull(map.faction_research_director["Gone"]) && ("Gone" in map.faction_research_director), "a deleted director's seat is vacant")
	check(probe_log.len == 5, "each vacated seat is logged")
	check(probe_admin.len == 1, "admins hear once per save")
	check(map.release_unsaved_faction_seats() == 0, "a second pass changes nothing")
	check(probe_admin.len == 1, "nothing vacated, nothing announced")
