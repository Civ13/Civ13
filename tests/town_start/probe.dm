// Native probe of code/modules/provinces/province_town_start.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 220
	maxy = 220
	maxz = 1
	turf = /turf/floor/grass
	area = /area/town_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/area/town_probe
	climate = "temperate"
/obj/map_metadata/nomads/town_probe
	new_player_start_z = 1
/obj/map_metadata/nomads/town_probe/New()
	map = src
/mob/new_player/town_probe/New()
	return
var/town_failures = 0
var/town_runtime_error = FALSE
/proc/town_check(condition, label)
	if (!condition)
		town_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	town_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
// West half the Lowlands (A), east half the Hills (B).
/proc/town_probe_provinces()
	var/list/lines = list("civ13-provinces 1", "size 220 220", "z 1", "province A Lowlands", "province B Hills")
	var/row = ""
	for (var/x in 1 to 220)
		row += x <= 110 ? "A" : "B"
	for (var/y in 1 to 220)
		lines += row
	return province_map_parse(jointext(lines, "\n"), 220, 220)
/proc/town_probe_hold(c, faction, rank)
	map.province_holders()[c] = list("faction:[faction]", 0, 0, null, 0)
	map.province_ranks()[c] = list(rank, 0)
/world/New()
	OpenPort("none")
	try
		var/obj/map_metadata/nomads/town_probe/M = new
		var/datum/province_map/P = town_probe_provinces()
		town_check(!P.error, "the probe's province map parses ([P.error])")
		M.province_map_cache = P
		M.province_map_loaded = TRUE
		town_check(!town_start_choices().len && !town_listing().len && town_listing_field() == "towns=", "a land with no held settlement offers no town")
		var/obj/structure/faction_hall/hall = new(locate(100, 100, 1))
		hall.faction = "Rivermen"
		hall.tier = 1
		town_probe_hold("A", "Rivermen", 1)
		town_check(!town_start_choices().len, "a Camp is not offered")
		town_probe_hold("A", "Rivermen", 3)
		var/list/choices = town_start_choices()
		town_check(choices.len == 1 && choices["Near the Town of Rivermen in the Lowlands"] == "A", "a Town is offered by rank, holder and province ([json_encode(choices)])")
		var/obj/structure/faction_hall/far = new(locate(180, 100, 1))
		far.faction = "Hillfolk"
		far.tier = 1
		town_probe_hold("B", "Hillfolk", 4)
		choices = town_start_choices()
		town_check(choices.len == 2 && choices[1] == "Near the City of Hillfolk in the Hills", "a City is listed before a Town")
		var/list/listing = town_listing()
		town_check(listing.len == 2 && listing[1] == "City of Hillfolk in the Hills" && listing[2] == "Town of Rivermen in the Lowlands", "the bot listing names the same towns, best first")
		town_check(town_listing_field() == "towns=City+of+Hillfolk+in+the+Hills&Town+of+Rivermen+in+the+Lowlands" && !findtext(url_encode("a;b&c"), ";") && !findtext(url_encode("a;b&c"), "&"), "the heartbeat field is url-encoded and joined by & ([town_listing_field()])")
		town_check(town_listing(1).len == 1, "the listing is capped")
		M.add_faction_town_place("Hillfolk", "Overlap", "", 90, 90, 110, 110, 1)
		town_check(town_title("A") == "Town of Rivermen in the Lowlands", "another faction's town over the hall does not name the settlement")
		M.add_faction_town_place("Rivermen", "Newport", "", 95, 95, 105, 105, 1)
		town_check(town_start_label("A") == "Near the Town of Newport (Rivermen) in the Lowlands", "a settlement whose hall stands in a town of its faction carries its name ([town_start_label("A")])")
		var/safe = TRUE
		var/found = 0
		for (var/i in 1 to 100)
			var/turf/T = town_start_ground(hall)
			if (!T)
				continue
			found++
			var/away = sqrt((T.x - hall.x) ** 2 + (T.y - hall.y) ** 2)
			if (away < 43 || away > 61 || !M.new_player_has_exit(T))
				safe = FALSE
		town_check(found == 100 && safe, "newcomers start on a safe tile 44 to 60 tiles from the hall, outside the settlement ([found] of 100 found)")
		var/mob/new_player/town_probe/lobby = new
		lobby.town_start_choice = "A"
		var/turf/start = town_start_turf(lobby)
		town_check(start && isnull(lobby.town_start_choice), "a chosen town gives a start once")
		town_check(isnull(town_start_turf(lobby)), "the choice is used up")
		lobby.town_start_choice = "A"
		town_probe_hold("A", "Rivermen", 1)
		town_check(isnull(town_start_turf(lobby)), "a town that fell to Camp before the character was made gives no start")
		town_probe_hold("A", "Rivermen", 2)
		hall.tier = 0
		town_check(isnull(town_start_seat("A")) && !("A" in town_listing_choices_chars()), "a settlement with no standing hall is not offered")
		hall.tier = 1
		M.new_player_start_z = 2
		town_check(!town_start_choices().len && town_listing().len == 2, "a land without random starts on that level offers no town start but still lists its towns")
		M.new_player_start_z = 1
		town_check(isnull(town_start_turf(null)), "no lobby gives no start")
	catch(var/exception/e)
		town_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = town_failures, "runtime_error" = town_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
/proc/town_listing_choices_chars()
	var/list/out = list()
	var/list/choices = town_start_choices()
	for (var/label in choices)
		out += choices[label]
	return out
