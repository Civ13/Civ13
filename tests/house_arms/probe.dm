// Native unaligned-house arms probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/game/mob/groups/house_arms.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/house_arms_probe/New()
	map = src
// The probe has no clients, so the house is looked up by character name.
/obj/map_metadata/house_arms_probe/player_house_of(mob/living/human/H)
	return H && H.real_name == "Ada Reeve" ? "house-reeve" : null
/mob/living/human/house_arms_probe/New()
	icon_update = FALSE
	return
var/arms_p_failures = 0
var/arms_p_runtime_error = FALSE
/proc/arms_p_check(condition, label)
	if (!condition)
		arms_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	arms_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/house_arms_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(20, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		arms_p_checks()
	catch(var/exception/e)
		arms_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = arms_p_failures, "runtime_error" = arms_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/arms_p_member(name, faction)
	var/mob/living/human/house_arms_probe/H = new(locate(5, 5, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = faction
	return H

/proc/arms_p_checks()
	var/list/t = house_arms_tinctures()
	arms_p_check(house_arms_valid(list("star", t["Or (gold)"], t["Azure (blue)"])), "a charge on a field of another tincture is valid arms")
	arms_p_check(!house_arms_valid(list("star", t["Or (gold)"], t["Or (gold)"])), "a charge the colour of its field is refused")
	arms_p_check(!house_arms_valid(list("dragon", t["Or (gold)"], t["Azure (blue)"])) && !house_arms_valid(list("star", "#123456", t["Azure (blue)"])) && !house_arms_valid("star"), "unknown charges, colours and shapes are refused")
	arms_p_check(house_arms_blazon(list("sun", t["Azure (blue)"], t["Or (gold)"])) == "a or (gold) sun on azure (blue)", "arms read as a blazon")

	var/mob/living/human/house_arms_probe/A = arms_p_member("Ada Reeve", "none")
	var/mob/living/human/house_arms_probe/B = arms_p_member("Bo Tanner", "none")
	var/mob/living/human/house_arms_probe/E = arms_p_member("Ada Reeve", "Eagles")
	map.player_houses_state["house-reeve"] = list("name" = "Reeve", "owner_ckey" = "adareeve")
	arms_p_check(isnull(map.player_house_arms("house-reeve")) && !house_banner_may_craft(A), "a house without arms cannot raise a banner")
	map.player_houses_state["house-reeve"]["arms"] = list("moon", t["Vert (green)"], t["Argent (silver)"])
	arms_p_check(house_banner_may_craft(A), "an unaligned house with arms may make a faction banner")
	arms_p_check(!house_banner_may_craft(B), "a character without a registered house may not")
	arms_p_check(!house_banner_may_craft(E), "a house in a faction flies the faction's banner instead")
	map.player_houses_state["house-reeve"]["arms"] = list("moon", "#FFFFFF", t["Argent (silver)"])
	arms_p_check(!house_banner_may_craft(A), "damaged arms on the record are ignored")
	map.player_houses_state["house-reeve"]["arms"] = list("moon", t["Vert (green)"], t["Argent (silver)"])

	var/obj/structure/banner/faction/banner_a/FB = new(locate(6, 6, 1))
	arms_p_check(house_banner_dress(A, FB), "the banner takes the house's arms")
	arms_p_check(FB.faction == "House Reeve" && FB.house_arms && FB.symbol == "moon" && FB.color1 == t["Argent (silver)"] && FB.color2 == t["Vert (green)"], "the banner names the house and shows its charge on its field")
	var/obj/structure/banner/faction/banner_a/FB2 = new(locate(7, 6, 1))
	arms_p_check(!house_banner_dress(B, FB2) && FB2.faction == "none" && !FB2.house_arms, "a banner made without a house is left alone")
