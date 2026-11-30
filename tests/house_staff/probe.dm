// Native houses admin panel probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/admin/house_staff.dm.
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
/obj/map_metadata/house_staff_probe/New()
	map = src
/mob/living/human/house_staff_probe
	var/obj/item/probe_hand = null
/mob/living/human/house_staff_probe/New()
	icon_update = FALSE
	return
/mob/living/human/house_staff_probe/get_active_hand()
	return probe_hand
/mob/living/human/house_staff_probe/get_inactive_hand()
	return null
/mob/living/human/house_staff_probe/restrained()
	return FALSE
/mob/living/human/house_staff_probe/put_in_hands(obj/item/W)
	return FALSE
var/house_p_failures = 0
var/house_p_runtime_error = FALSE
/proc/house_p_check(condition, label)
	if (!condition)
		house_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	house_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/house_staff_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		house_p_checks()
	catch(var/exception/e)
		house_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = house_p_failures, "runtime_error" = house_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/house_p_member(name, ckey, x, faction)
	var/mob/living/human/house_staff_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = faction
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/house_p_row(list/rows, house)
	for (var/list/R in rows)
		if (R["house"] == house)
			return R
	return null

/proc/house_p_checks()
	var/mob/living/human/house_staff_probe/A = house_p_member("Ada Reeve", "adareeve", 10, "Eagles")
	var/mob/living/human/house_staff_probe/A2 = house_p_member("Bea Reeve", "@2adareeve", 11, "Eagles")
	var/mob/living/human/house_staff_probe/B = house_p_member("Bo Tanner", "botanner", 12, "Eagles")
	var/mob/living/human/house_staff_probe/C = house_p_member("Cy <b>Miller</b>", "cymiller", 13, "none")
	var/mob/living/human/house_staff_probe/D = house_p_member("Di Weaver", "diweaver", 14, "Hawks")
	map.custom_civs["Eagles"] = list(0, 0, 0, A, 0, 0, 0, 0, 5, 5, list())
	map.custom_civs["Hawks"] = list(0, 0, 0, D, 0, 0, 0, 0, 5, 5, list())
	map.faction_roster_add("Eagles", "adareeve")
	map.faction_roster_add("Eagles", "botanner")
	map.faction_roster_add("Hawks", "diweaver")
	map.office_appoint("Eagles", "Treasurer", "botanner", "Bo Tanner", 0)

	var/list/rows = map.house_staff_rows()
	house_p_check(rows.len == 4, "one row per house, a second character slot shares its house's row")
	var/list/R = house_p_row(rows, "adareeve")
	house_p_check(R && length(R["characters"]) == 2 && R["faction"] == "Eagles" && R["leader"], "a house lists all its characters, its faction and the leader's seat")
	house_p_check(R && R["joined"] > 0 && R["seen"] > 0, "a house shows its roster place")
	R = house_p_row(rows, "botanner")
	house_p_check(R && ("Treasurer" in R["offices"]) && !R["leader"], "a house shows the offices it holds")
	R = house_p_row(rows, "cymiller")
	house_p_check(R && isnull(R["faction"]), "a factionless house with a living character is listed")
	var/list/order = list()
	for (var/list/X in rows)
		order += X["name"]
	house_p_check(order.len == 4 && order[1] == "House <b>Miller</b>" && order[2] == "House Reeve" && order[4] == "House Weaver", "houses are sorted by name")

	map.faction_house_record_leave("cymiller", "Eagles")
	C.left_factions += list(list("Eagles", world.realtime + 864000))
	R = house_p_row(map.house_staff_rows(), "cymiller")
	house_p_check(R && R["cooldowns"]["Eagles"] >= 1, "a house shows its rejoin cooldowns in hours")
	house_p_check(C.faction_rejoin_blocked("Eagles") && map.house_staff_clear_cooldown("cymiller", "Eagles") && !C.faction_rejoin_blocked("Eagles"), "staff clear a cooldown from the house and its characters")
	house_p_check(!map.house_staff_clear_cooldown("cymiller", "Eagles"), "clearing a cooldown twice changes nothing")

	house_p_check(map.house_staff_move("botanner", "Hawks") == "Eagles" && B.civilization == "Hawks", "staff put a house into another faction")
	house_p_check(map.faction_on_roster("Hawks", "botanner") && !map.faction_on_roster("Eagles", "botanner"), "its roster place moves with it")
	house_p_check(!map.faction_house_rejoin_blocked("botanner", "Eagles"), "a staff move leaves no rejoin cooldown")
	house_p_check(isnull(map.house_staff_move("botanner", "Hawks")) && isnull(map.house_staff_move("botanner", "Owls")), "moving to the same or an unknown faction changes nothing")
	house_p_check(map.house_staff_move("adareeve", "none") == "Eagles" && A.civilization == "none" && A2.civilization == "none", "staff remove a whole house from its faction")
	house_p_check(!map.faction_on_roster("Eagles", "adareeve") && isnull(map.house_staff_move("adareeve", "none")), "a removed house has no roster place")
	house_p_check(map.house_staff_move("cymiller", "Eagles") == "" && C.civilization == "Eagles", "staff put a factionless house into a faction")

	var/html = house_staff_html(map.house_staff_rows())
	house_p_check(findtext(html, "House Reeve") && findtext(html, "Bea Reeve") && findtext(html, "Hawks"), "the panel shows houses, characters and factions")
	house_p_check(!findtext(html, "<b>Miller") && findtext(html, "&lt;b&gt;"), "names are escaped in the panel")
	house_p_check(!findtext(house_staff_html(list()), "<table"), "an empty land says so")
	text2file(house_staff_style() + html, "house_staff.html")
