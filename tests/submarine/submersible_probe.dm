// Personal submersible on the surface (code/modules/naval/personal_submersible.dm).
// Diving, docking in a moon pool and surfacing down the water storeys are in
// tests/naval_carrier/sea_storey_dive_probe.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 30
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/submersible_probe/New()
	return
var/submersible_failures = 0
var/submersible_runtime_error = FALSE
/proc/submersible_check(condition, label)
	if (!condition)
		submersible_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	submersible_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// A bare crew member: the full human constructor needs a running game.
/mob/living/human/submersible_probe_crew/New(newloc)
	loc = newloc
	human_mob_list |= src
	species = new /datum/species/human
/mob/living/human/submersible_probe_crew/adjustOxyLoss(amount)
	oxyloss += amount
/mob/living/human/submersible_probe_crew/restrained()
	return FALSE

/obj/structure/life_support/submersible_charger/submersible_probe/has_power()
	return TRUE

/obj/structure/submersible_probe_rock
	density = TRUE

/proc/submersible_board(obj/structure/submersible/S, mob/living/M)
	M.forceMove(S)
	if (!S.pilot)
		S.pilot = M

/proc/submersible_checks()
	// Surface (z2): land at x 1-3, deep ocean beyond. Below (z1): rock.
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/wall/rockwall)
			locate(x, y, 2).ChangeTurf(x <= 3 ? /turf/floor/dirt : /turf/floor/beach/water/deep/saltwater)

	// ---- On the surface ----
	var/obj/structure/submersible/S = new(locate(8, 15, 2))
	submersible_check(S.pixel_x == -16 && "submersible" in icon_states(S.icon), "a submersible stands on the water with its 64px art centred")
	submersible_check(!S.submerged() && S.can_enter(locate(9, 15, 2)) && !S.can_enter(locate(3, 15, 2)), "on the surface it runs over water but not onto land")
	var/mob/living/human/submersible_probe_crew/P = new(locate(7, 15, 2))
	var/mob/living/human/submersible_probe_crew/Q = new(locate(9, 16, 2))
	submersible_check(!S.board_refusal(P), "on the surface its hatch lets people in")
	submersible_board(S, P)
	submersible_board(S, Q)
	var/mob/living/human/submersible_probe_crew/R = new(locate(7, 14, 2))
	submersible_check(S.board_refusal(R) == "Both seats are taken.", "it seats two")
	qdel(R)
	submersible_check(S.pilot == P && S.sealed_cabin() && P.sheltering_cabin() == S.cabin(), "the first aboard pilots it, and the crew sit in its cabin")
	// ---- The DIVE display (submersible_mfd.dm) ----
	var/list/pages = S.mfd_pages(P)
	submersible_check(S.mfd_kind() == "submersible" && pages && pages.len == 1 && pages[1] == "DIVE", "it offers one display page, DIVE")
	submersible_check(S.mfd_usable(P) && S.mfd_usable(Q) && !S.mfd_usable(null), "everyone inside may watch it")
	var/list/D = S.mfd_reading("DIVE", P, null)
	submersible_check(D["state"] == "surface" && isnull(D["zone"]) && D["rating"] == "open water" && D["hull"] == 1 && D["battery"] == 1 && D["breathable"] && length(D["crew"]) == 2, "DIVE reads it on the surface, full, with both aboard ([json_encode(D)])")
	var/list/keys = D["controls"]
	submersible_check(("Dive" in keys) && ("Lamps on" in keys) && !("Surface" in keys) && !("Sonar ping" in keys), "the pilot's keys on the surface: dive and the lamps ([json_encode(keys)])")
	keys = S.mfd_dive_controls(Q)
	submersible_check(!("Dive" in keys) && ("Lamps on" in keys), "the passenger works only the lamps")
	var/datum/vehicle_mfd/view = new
	submersible_check(S.mfd_order("DIVE", "control", "Dive", Q, view) == "That control is not to hand where you sit." && !S.submerged(), "the passenger cannot dive it")
	submersible_check(isnull(S.mfd_order("DIVE", "control", "Lamps on", Q, view)) && S.lamps, "the lamps key lights the lamps")
	submersible_check(isnull(S.mfd_order("DIVE", "control", "Lamps off", Q, view)) && !S.lamps, "and puts them out")
	submersible_check(S.mfd_order("DIVE", "throttle", "1", P, view) == "The display makes nothing of that.", "an order the page does not have is refused")
	var/charge = S.battery
	submersible_check(S.relaymove(P, EAST) && S.x == 9 && S.battery < charge, "the pilot's keys drive it, drawing on the battery")
	S.next_move = 0
	submersible_check(!S.relaymove(Q, EAST) && S.x == 9, "the passenger's keys do nothing")

	// ---- Battery, lamps and the charger ----
	submersible_check(S.board_refusal(Q) != "Its hatch cannot open under water." && S.eject(Q) && Q.loc != S && isturf(Q.loc), "on the surface the hatch opens")
	qdel(Q)
	S.set_lamps(TRUE)
	submersible_check(S.lamps_lit() && S.light_range > 0, "its lamps light the water")
	S.battery = 2
	S.last_process = 0
	S.process()
	submersible_check(!S.battery && !S.lamps && !S.light_range && !S.light, "a lamp goes out on the systems tick that spends its last charge")
	S.next_move = 0
	submersible_check(!S.relaymove(P, EAST), "a flat battery cannot move it")
	S.battery = 600
	var/obj/structure/life_support/submersible_charger/submersible_probe/G = new(locate(S.x, S.y + 2, 2))
	S.last_process = world.time - 20
	S.process()
	submersible_check(S.battery > 600, "a powered charger nearby recharges it ([S.battery])")
	qdel(G)

	// ---- Research and art ----
	build_research_tree()
	submersible_check(get_recipe_node_req("/obj/structure/submersible") == "naval_aviation" && get_recipe_node_req("/obj/structure/life_support/submersible_charger") == "naval_aviation", "the submersible and its charger are gated on Naval Aviation")
	var/list/states = icon_states('icons/obj/vehicles/submersible.dmi')
	var/art = TRUE
	for (var/s in list("submersible", "submersible_moving", "submersible_lights", "submersible_docked"))
		if (!(s in states))
			art = FALSE
	submersible_check(art, "every submersible state has its art")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/submersible_probe
		map.ordinal_age = 9
		submersible_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		submersible_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			submersible_checks()
		catch(var/exception/run_error)
			submersible_check(FALSE, "exception [run_error] [run_error.file]:[run_error.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = submersible_failures, "runtime_error" = submersible_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
