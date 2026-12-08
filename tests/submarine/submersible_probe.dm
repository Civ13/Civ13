// Personal submersible and the moon pool docking bay
// (code/modules/naval/personal_submersible.dm).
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
/obj/map_metadata/submersible_probe
	sea_layer_surface_z = 2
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
	// Surface (z2): land at x 1-3, deep ocean beyond. Below (z1): rock under
	// the land, sea beyond: shelf x 4-10, open water x 11-25, the deep x 26-40.
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/B = locate(x, y, 1)
			if (x <= 3)
				locate(x, y, 2).ChangeTurf(/turf/floor/dirt)
				B.ChangeTurf(/turf/wall/rockwall)
			else
				locate(x, y, 2).ChangeTurf(/turf/floor/beach/water/deep/saltwater)
				var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = B.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
				S.depth_zone = x <= 10 ? SEA_ZONE_SHELF : (x <= 25 ? SEA_ZONE_OPEN : SEA_ZONE_DEEP)
	seabed_zones_ready = TRUE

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

	// ---- Diving ----
	S.forceMove(locate(15, 15, 2))
	var/datum/persistence_world_operation/operation = new
	operation.kind = "save"
	var/turf/dive_origin = get_turf(S)
	var/charge_before_dive = S.battery
	persistence_active_operation = operation
	submersible_check(!persistence_movement_allowed(S, locate(15, 15, 1)), "the active save denies the submersible's cross-level move")
	submersible_check(!S.dive(P), "a save-blocked dive reports failure")
	submersible_check(S.loc == dive_origin && P.loc == S && Q.loc == S && S.pilot == P && !S.busy && S.battery == charge_before_dive, "the refused dive leaves the hull and its crew together and ready to retry")
	persistence_active_operation = null
	submersible_check(S.dive(P) && S.submerged() && S.z == 1, "it dives to the seabed below open sea")
	D = S.mfd_reading("DIVE", P, null)
	submersible_check(D["state"] == "submerged" && D["zone"] == "open water" && !D["too_deep"] && ("Surface" in D["controls"]) && ("Sonar ping" in D["controls"]) && !("Dive" in D["controls"]), "DIVE reads it down in open water, with keys to surface and ping ([json_encode(D)])")
	submersible_check(isnull(S.mfd_order("DIVE", "control", "Sonar ping", Q, view)) && length(S.last_sonar) == 4, "anyone aboard can ping the sonar")
	D = S.mfd_reading("DIVE", P, null)
	var/list/echo = D["sonar"]
	submersible_check(echo && echo.len == 4 && isnum(echo["north"]) && findtext(json_encode(echo), "{"), "DIVE shows the last ping, a reading for each way, keyed by direction ([json_encode(echo)])")
	submersible_check(S.board_refusal(Q) == "Its hatch cannot open under water." && !S.eject(Q) && Q.loc == S, "under water nobody gets in or out")
	submersible_check(!sea_diver(P), "crew inside are not divers in the water")
	P.handle_drowning()
	submersible_check(!P.drowning, "the crew do not drown inside")
	submersible_check(P.outside_exposure_step(get_turf(S)) == FALSE, "they breathe the cabin air")
	var/flask = S.oxygen_flask
	for (var/i = 1, i <= 20, i++)
		S.cabin_step(10)
	submersible_check(S.cabin().breathable() && S.oxygen_flask < flask, "the scrubbers and the oxygen flask keep the cabin air good")
	S.next_move = 0
	submersible_check(S.relaymove(P, NORTH) && S.y == 16, "it moves through open sea")
	S.forceMove(locate(25, 16, 1))
	S.next_move = 0
	submersible_check(!S.relaymove(P, EAST) && S.x == 25, "it will not go deeper than open water")
	S.forceMove(locate(11, 16, 1))
	S.next_move = 0
	submersible_check(!S.relaymove(P, NORTHWEST) || S.x == 10, "the shelf is fine")
	S.forceMove(locate(15, 16, 1))

	// ---- Lamps and predators ----
	S.set_lamps(TRUE)
	submersible_check(S.lamps_lit() && S.light_range > 0, "its lamps light the water")
	var/mob/living/simple_animal/sea/shoal/F = new(locate(17, 16, 1))
	submersible_check(F.sea_scare() == get_turf(S), "they scare a shoal")
	qdel(F)
	submersible_check(sea_hull_at(get_turf(S)) == S && sea_hull_lit(S), "a lit submersible is a boat to a large predator")
	var/hp = S.health
	sea_hull_ram(S, get_turf(S), null)
	submersible_check(S.health == hp - 25, "a ram dents the hull ([S.health])")
	for (var/i = 1, i <= 10, i++)
		sea_hull_ram(S, get_turf(S), null)
	submersible_check(S.health == 25 && S.depth_rating() == SEA_ZONE_SHELF, "rams alone never wreck it, but a battered hull is only fit for the shelf")
	S.health = 150
	S.battery = 2
	S.last_process = 0
	S.process()
	submersible_check(!S.battery && !S.lamps && !S.light_range && !S.light, "a lamp goes out on the systems tick that spends its last charge")
	S.battery = 20
	S.set_lamps(TRUE)
	submersible_check(S.ping(P) && !S.battery && !S.lamps && !S.light_range && !S.light, "an exactly funded sonar ping succeeds and puts out the lamps immediately")
	S.battery = 1
	S.set_lamps(TRUE)
	S.process()
	S.last_process = world.time - 20
	S.process()
	submersible_check(!S.lamps && S.battery == 0, "a flat battery puts the lamps out")
	S.next_move = 0
	submersible_check(!S.relaymove(P, NORTH), "and it cannot move")
	S.battery = 600

	// ---- Surfacing ----
	var/obj/structure/submersible_probe_rock/rock = new(locate(15, 16, 2))
	submersible_check(!S.surface(P) && S.submerged(), "it cannot surface under something")
	rock.loc = null
	qdel(rock)
	var/turf/surface_origin = get_turf(S)
	persistence_active_operation = operation
	submersible_check(!S.surface(P), "a save-blocked ascent reports failure")
	submersible_check(S.loc == surface_origin && S.submerged() && P.loc == S && Q.loc == S && S.pilot == P && !S.busy, "refused surfacing leaves controls and crew with the submerged hull")
	persistence_active_operation = null
	qdel(operation)
	submersible_check(S.surface(P) && !S.submerged() && S.z == 2, "it surfaces under open sky")
	submersible_check(S.eject(Q) && Q.loc != S && isturf(Q.loc), "on the surface the hatch opens")
	qdel(Q)
	var/obj/structure/life_support/submersible_charger/submersible_probe/G = new(locate(15, 18, 2))
	S.last_process = world.time - 20
	S.process()
	submersible_check(S.battery > 600, "a powered charger nearby recharges it ([S.battery])")
	qdel(G)

	// ---- Docking in a moon pool ----
	S.forceMove(locate(20, 18, 2))
	S.dive(P)
	var/obj/structure/habitat_core/moon_pool/M = habitat_unfold(locate(20, 22, 1), "moon pool", /obj/structure/habitat_core/moon_pool)
	submersible_check(istype(M) && M.submerged() && submersible_bay_site(M) == get_turf(M), "a submerged moon pool is a docking bay")
	submersible_check(S.bay_near() == M && S.dock_into(M) && S.docked == M && get_turf(S) == get_turf(M) && S.icon_state == "submersible_docked", "it docks up into the moon pool")
	submersible_check(submersible_in_bay(M) == S, "the bay holds it")
	D = S.mfd_reading("DIVE", P, null)
	submersible_check(D["state"] == "docked" && D["docked_in"] && ("Launch" in D["controls"]) && !("Surface" in D["controls"]), "DIVE reads it docked, with a key to launch ([json_encode(D["controls"])])")
	var/obj/structure/submersible/S2 = new(locate(20, 17, 1))
	submersible_check(S2.dock_refusal(M) == "The bay already holds a submersible.", "a bay holds one submersible")
	qdel(S2)
	submersible_check(!S.board_refusal(new /mob/living/human/submersible_probe_crew(get_step(S, EAST))), "docked, its hatch opens")
	var/turf/out = S.exit_turf()
	submersible_check(out && istype(out, /turf/floor/habitat), "the crew climb out into the module ([out ? out.type : "none"])")
	var/obj/structure/life_support/submersible_charger/submersible_probe/H = new(locate(21, 22, 1))
	S.battery = 100
	S.last_process = world.time - 20
	S.process()
	submersible_check(S.battery > 100, "a charger in the module recharges it")
	qdel(H)
	submersible_check(S.undock() && !S.docked && S.submerged() && get_dist(S, M) <= 3, "it launches back out into the sea")
	S.set_lamps(FALSE)

	// Keep a plain swimmer's first clear exit in open water, with only a
	// later exit on the shelf. The docked craft's damaged hull is shelf-only.
	submersible_check(S.dock_into(M), "the craft returns to the moon pool before comparing launch exits")
	var/turf/open_exit = M.dive_exit()
	var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/shelf_exit = locate(M.x + 3, M.y + 3, M.z)
	submersible_check(open_exit && open_exit != shelf_exit && istype(shelf_exit) && sea_zone_of(open_exit) == SEA_ZONE_OPEN, "the swimmer's first clear exit is open water")
	if (open_exit && open_exit != shelf_exit && istype(shelf_exit))
		S.health = 25
		shelf_exit.depth_zone = SEA_ZONE_SHELF
		submersible_check(S.undock() && get_turf(S) == shelf_exit && S.pilot == P && P.loc == S, "a damaged craft skips open water for a clear shelf exit")
		if (!S.docked)
			S.dock_into(M)
		submersible_check(M.dive_exit() == open_exit, "a swimmer still uses the first clear exit while the craft is in the bay")
		shelf_exit.depth_zone = SEA_ZONE_OPEN
		var/turf/bay_turf = get_turf(M)
		submersible_check(!S.undock(), "a damaged craft refuses to launch when every exit is open water")
		submersible_check(S.docked == M && S.anchored && get_turf(S) == bay_turf && S.pilot == P && P.loc == S, "refusal leaves the anchored hull and its crew in the same bay")
		S.health = S.hull_max
		if (!S.docked)
			S.dock_into(M)
		submersible_check(S.undock() && get_turf(S) == open_exit, "the repaired craft can use the original open-water exit")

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
