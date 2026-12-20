// Crew displays of frame vehicles (code/modules/1713/machinery/modular_vehicles/vehicle_mfd.dm,
// docs/vehicle-mfd.md): the hand-assembled tank of tank_crew_probe.dm with all
// four seats; the pages each station gets, what DRIVE, HULL, GUN, CREW and
// STORES read, the fuel feed, and that the keys work the wheel, lever and gun under their rules.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// A HUD without a client: the real New() puts plane masters on a screen.
/datum/hud/tank_probe/New(mob/owner)
	mymob = owner
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/beach/sand)

/proc/crew_person(turf/T)
	var/mob/living/human/naval_probe/H = new(T)
	H.hud_used = new /datum/hud/tank_probe(H)
	return H

// Sits H in a seat without the seat's own buckling, which opens windows for a client.
/proc/crew_sit(mob/living/human/H, obj/structure/bed/chair/C)
	H.forceMove(get_turf(C))
	H.buckled = C
	C.buckled_mob = H

/proc/crew_stand(mob/living/human/H)
	var/obj/structure/bed/chair/C = H.buckled
	if (C)
		C.buckled_mob = null
	H.buckled = null


/proc/naval_checks()
	naval_fixture()
	for (var/dx = 0, dx < 3, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame(locate(10 + dx, 10 + dy, 1))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(locate(10, 11, 1))
	E.anchored = FALSE
	new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline(locate(11, 11, 1))
	var/obj/structure/bed/chair/drivers/D = new(locate(11, 10, 1))
	D.anchored = FALSE
	for (var/turf/T in list(locate(10, 10, 1), locate(12, 10, 1), locate(10, 12, 1), locate(12, 12, 1)))
		new /obj/structure/vehicleparts/movement(T)
	var/obj/structure/vehicleparts/axis/heavy/tank = new(locate(10, 10, 1))
	var/turf/ring = locate(11, 11, 1)
	var/obj/structure/turret/built/turret = new(ring)
	var/obj/structure/cannon/modern/tank/gun = new(ring)
	var/obj/structure/bed/chair/gunner/gseat = new(ring)
	var/obj/structure/bed/chair/loader/lseat = new(ring)
	var/obj/structure/bed/chair/commander/cseat = new(ring)
	var/obj/item/weapon/gun/projectile/automatic/stationary/dshk/hmg = new(ring)
	tank.name = "Ox"
	var/why = tank.assemble(NORTH)
	naval_check(isnull(why) && turret.gunner_seat == gseat && (gun in turret.weapons) && (hmg in turret.weapons), "the tank assembles with its turret and seats ([why])")
	naval_check(tank.mfd_kind() == "vehicle", "a vehicle's displays are drawn as a vehicle's")

	// ---- Who gets which pages ----
	var/mob/living/human/naval_probe/ann = crew_person(locate(20, 20, 1))
	naval_check(isnull(tank.mfd_pages(ann)) && !tank.mfd_usable(ann), "standing on the sand gives no display")
	crew_sit(ann, D)
	var/list/P = tank.mfd_pages(ann)
	naval_check(tank.mfd_usable(ann) && P && P.len == 3 && P[1] == "DRIVE" && P[2] == "HULL" && P[3] == "STORES", "the driver gets DRIVE, HULL and STORES ([json_encode(P)])")
	var/mob/living/human/naval_probe/bob = crew_person(locate(20, 21, 1))
	crew_sit(bob, gseat)
	turret.gunner = bob
	P = tank.mfd_pages(bob)
	naval_check(P && P.len == 3 && P[1] == "GUN" && P[2] == "HULL" && P[3] == "STORES", "the gunner gets GUN, HULL and STORES ([json_encode(P)])")
	var/mob/living/human/naval_probe/cat = crew_person(locate(20, 22, 1))
	crew_sit(cat, lseat)
	turret.loader = cat
	P = tank.mfd_pages(cat)
	naval_check(P && P.len == 2 && P[1] == "GUN" && P[2] == "STORES", "the loader gets GUN and STORES ([json_encode(P)])")
	var/mob/living/human/naval_probe/dan = crew_person(locate(20, 23, 1))
	crew_sit(dan, cseat)
	turret.commander = dan
	P = tank.mfd_pages(dan)
	naval_check(P && P.len == 5 && P[1] == "CREW" && P[2] == "GUN" && P[3] == "DRIVE" && P[4] == "HULL" && P[5] == "STORES", "the commander gets CREW, GUN, DRIVE, HULL and STORES ([json_encode(P)])")

	// ---- DRIVE ----
	var/list/R = tank.mfd_reading("DRIVE", ann, null)
	naval_check(R["engine"] == "off" && isnull(R["gear"]) && R["fuel"] > 0 && R["fuel_left"] > 0 && R["fuel_max"] > 0 && R["range"] > 0 && R["kmh"] == 0 && R["top_kmh"] > 0, "DRIVE reads the engine off, fuel in litres and the range it gives ([json_encode(R)])")
	var/list/keys = R["controls"]
	naval_check(("Start the engine" in keys) && ("Shift to reverse" in keys) && !("Gear up" in keys), "the driver's keys start the engine and work the lever ([json_encode(keys)])")
	var/list/dk = tank.mfd_reading("DRIVE", dan, null)
	naval_check(!length(dk["controls"]), "the commander reads DRIVE with no keys")
	var/datum/vehicle_mfd/view = new
	naval_check(tank.mfd_order("DRIVE", "control", "Shift to reverse", dan, view) == "That control is not to hand where you sit." && !tank.reverse, "the commander cannot work the lever")
	naval_check(isnull(tank.mfd_order("DRIVE", "control", "Shift to reverse", ann, view)) && tank.reverse, "the driver shifts into reverse")
	R = tank.mfd_reading("DRIVE", ann, null)
	naval_check(("Shift to forward" in R["controls"]), "and the key now shifts to forward")
	var/found = FALSE
	for (var/list/W in R["warn"])
		if (W[1] == "IN REVERSE")
			found = TRUE
	naval_check(found, "DRIVE warns she is in reverse")
	naval_check(isnull(tank.mfd_order("DRIVE", "control", "Shift to forward", ann, view)) && !tank.reverse, "and back to forward")
	naval_check(isnull(tank.mfd_order("DRIVE", "control", "Start the engine", ann, view)) && E.on, "Start the engine starts it through the wheel")
	R = tank.mfd_reading("DRIVE", ann, null)
	naval_check(R["engine"] == "on" && R["gear"] == 0 && ("Gear up" in R["controls"]) && ("Stop the engine" in R["controls"]), "running in neutral, the keys are gear up and stop ([json_encode(R["controls"])])")
	naval_check(tank.mfd_order("DRIVE", "control", "Fire", ann, view) == "That control is not to hand where you sit.", "the driver has no gun keys on DRIVE")
	naval_check(isnull(tank.mfd_order("DRIVE", "control", "Stop the engine", ann, view)) && !E.on, "Stop the engine stops it")
	naval_check(tank.mfd_order("DRIVE", "throttle", "1", ann, view) == "The display makes nothing of that.", "an order the page does not have is refused")

	// ---- HULL ----
	R = tank.mfd_reading("HULL", ann, null)
	var/list/wheels = R["wheels"]
	naval_check(wheels.len == 4 && R["frames"] == 9 && !R["leaking"], "HULL reads four wheels on nine frames ([json_encode(R)])")
	var/lefts = 0
	for (var/list/W in wheels)
		if (W["side"] == "left")
			lefts++
	naval_check(lefts == 2 && wheels[1]["band"] == "good" && wheels[1]["condition"] == 1, "two wheels run on her left, all in good order")
	var/obj/structure/vehicleparts/movement/west = null
	for (var/obj/structure/vehicleparts/movement/MV in tank.wheels)
		if (!west || MV.x < west.x)
			west = MV
	west.broken = TRUE
	R = tank.mfd_reading("HULL", ann, null)
	found = FALSE
	for (var/list/W in R["warn"])
		if (W[1] == "LEFT OUT")
			found = TRUE
	naval_check(found, "a broken west track is a left running gear warning ([json_encode(R["warn"])])")
	west.broken = FALSE

	// ---- GUN ----
	turret.selected_weapon = turret.weapons.Find(gun)
	turret.azimuth = 90
	turret.distance = 10
	R = tank.mfd_reading("GUN", bob, null)
	naval_check(R["turret"] && R["bearing"] == 90 && R["range"] == 10 && R["weapons"] == 2 && R["weapon"]["cannon"], "GUN reads the bearing, range and the cannon ([json_encode(R)])")
	keys = R["controls"]
	naval_check(("Traverse left" in keys) && ("Fire" in keys) && ("Switch weapon" in keys) && ("Cycle breech" in keys), "the gunner has traverse, range, weapon, breech and fire keys")
	var/list/lk = tank.mfd_reading("GUN", cat, null)
	naval_check(lk["controls"].len == 1 && lk["controls"][1] == "Cycle breech", "the loader has the breech key only")
	naval_check(tank.mfd_order("GUN", "control", "Fire", cat, view) == "That control is not to hand where you sit.", "the loader cannot fire")
	var/aim = turret.azimuth_to_target
	naval_check(isnull(tank.mfd_order("GUN", "control", "Traverse right", bob, view)) && turret.azimuth_to_target != aim, "Traverse right sets the turret turning")
	var/was = turret.distance
	naval_check(isnull(tank.mfd_order("GUN", "control", "Range up", bob, view)) && turret.distance == was + 1, "Range up adds a tile ([turret.distance])")
	var/sel = turret.selected_weapon
	naval_check(isnull(tank.mfd_order("GUN", "control", "Switch weapon", bob, view)) && turret.selected_weapon != sel, "Switch weapon changes the weapon")

	// ---- CREW ----
	R = tank.mfd_reading("CREW", dan, null)
	var/list/crew = R["crew"]
	naval_check(crew[TANK_STATION_DRIVER] == "fit" && crew[TANK_STATION_GUNNER] == "fit" && crew[TANK_STATION_LOADER] == "fit" && crew[TANK_STATION_COMMANDER] == "fit", "CREW reads all four stations manned ([json_encode(crew)])")
	naval_check(isnum(R["range_left"]) && islist(R["warn"]), "and the vehicle's range and warnings")
	// ---- STORES (vehicle_store.dm) ----
	R = tank.mfd_reading("STORES", cat, null)
	naval_check(islist(R["stores"]) && !length(R["stores"]), "STORES lists no store on a bare tank; her own fuel tank is not one ([json_encode(R["stores"])])")
	var/obj/structure/closet/crate/box = new(locate(12, 12, 1))
	for (var/i in 1 to 3)
		new /obj/item/ammo_casing/a45(box)
	new /obj/item/weapon/wrench(box)
	var/obj/structure/closet/crate/shut = new(locate(10, 12, 1))
	new /obj/item/weapon/wrench(shut)
	var/obj/item/fitted_lock/padlock/PL = new(locate(30, 30, 1))
	var/datum/lock/SL = PL.make_lock(null)
	SL.locked = TRUE
	host_set_lock(shut, SL)
	var/obj/item/weapon/screwdriver/loose = new(locate(10, 11, 1))
	new /obj/structure/closet/crate(locate(25, 25, 1))
	tank.vehicle_store(TRUE)
	R = tank.mfd_reading("STORES", cat, null)
	var/list/stores = R["stores"]
	naval_check(stores.len == 2, "STORES reads the stores aboard and not one parked beside her ([json_encode(stores)])")
	var/list/crate_row = null
	var/list/shut_row = null
	for (var/list/row in stores)
		if (row["kind"] == "crate" && !row["locked"])
			crate_row = row
		else if (row["locked"])
			shut_row = row
	naval_check(crate_row && crate_row["weight"] > 0 && length(crate_row["items"]) == 2 && crate_row["items"][1]["count"] == 3, "an open crate lists what it holds, most first, with its weight ([json_encode(crate_row)])")
	naval_check(shut_row && !length(shut_row["items"]) && shut_row["weight"] > 0, "a padlocked crate shows its weight and not what is in it ([json_encode(shut_row)])")
	var/obj/item/weapon/reagent_containers/glass/barrel/water = new(locate(12, 11, 1))
	water.reagents.add_reagent("water", 50)
	naval_check(tank.vehicle_store().len == 2, "the store is not walked again at once")
	tank.vehicle_store(TRUE)
	R = tank.mfd_reading("STORES", cat, null)
	stores = R["stores"]
	naval_check(stores.len == 3, "a fresh look finds the barrel stowed since ([json_encode(stores)])")
	var/list/barrel_row = null
	for (var/list/row in stores)
		if (row["kind"] == "barrel")
			barrel_row = row
	naval_check(barrel_row && barrel_row["liquid"] && barrel_row["liquid"]["volume"] == 50 && barrel_row["liquid"]["name"] == "Water", "a barrel shows its liquid ([json_encode(barrel_row)])")
	naval_check(length(R["loose"]) == 1 && R["loose"][1]["name"] == "[loose.name]" && R["weight"] > 0, "what lies loose on the deck is listed too ([json_encode(R["loose"])])")
	naval_check(tank.vehicle_store_find(/obj/item/weapon/screwdriver) == loose, "the store finds a loose tool on the deck")
	var/obj/item/taken = tank.vehicle_store_find(/obj/item/weapon/wrench)
	naval_check(taken && taken.loc == box, "a feed takes from the open crate, never the locked one")
	naval_check(tank.vehicle_store_count(/obj/item/ammo_casing/a45) == 3, "the store counts the rounds aboard")
	// ---- Crafting from the stores aboard (vehicle_store.dm) ----
	var/mob/living/human/fitter = crew_person(locate(10, 10, 1))
	var/obj/item/ammo_casing/round = locate() in box
	storage_mark_seen(round, fitter)
	tank.vehicle_store(TRUE)
	var/list/aboard = craft_storage_aboard_holders(fitter)
	naval_check((box in aboard) && !(shut in aboard), "aboard, a crafter reaches the crate at the far end and not the padlocked one ([aboard.len])")
	naval_check((round in craft_storage_items(fitter)) && craft_storage_holder_of(fitter, round) == box, "what the crafter has seen in it counts for crafting")
	var/fetch = craft_storage_fetch_time(fitter, list(round, loose))
	naval_check(fetch == get_dist(fitter, box) * 2 * 5, "the walk to the far crate and back adds to the craft; the tool beside her adds nothing ([fetch])")
	fitter.forceMove(locate(30, 30, 1))
	naval_check(!length(craft_storage_aboard_holders(fitter)), "off the vehicle, its stores are out of reach")
	qdel(fitter)
	qdel(box)
	naval_check(!(box in tank.vehicle_store()), "a store gone is dropped at once")

	// ---- Fuel feed (vehicle_fuel_feed.dm) ----
	naval_check(E.fueltank && !(E.fueltank in tank.vehicle_store(TRUE)), "her engine's own tank is not a store")
	var/datum/reagents/fuel = E.fueltank.reagents
	fuel.remove_any(fuel.total_volume)
	fuel.add_reagent("gasoline", 10)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/reserve = new(locate(12, 11, 1))
	reserve.reagents.add_reagent("gasoline", 100)
	naval_check(reserve in tank.vehicle_store(TRUE), "a reserve fuel tank aboard is a store")
	naval_check(!tank.fuel_feed(TRUE) && fuel.get_reagent_amount("gasoline") == 10, "with no pump aboard nothing feeds the tank")
	var/obj/structure/fuel_pump/pump = new(locate(10, 11, 1))
	var/moved = tank.fuel_feed(TRUE)
	naval_check(moved > 0 && fuel.get_reagent_amount("gasoline") == 10 + moved && reserve.reagents.get_reagent_amount("gasoline") == 100 - moved, "a pump aboard tops the tank up from the reserve ([moved])")
	naval_check(!tank.fuel_feed(TRUE), "a tank above a quarter is left alone")
	pump.forceMove(locate(30, 30, 1))
	fuel.remove_any(fuel.total_volume)
	naval_check(!tank.fuel_feed(TRUE), "a pump set down off the vehicle feeds nothing")
	fuel.add_reagent("gasoline", 50)

	ann.stat = UNCONSCIOUS
	naval_check(tank.mfd_order("DRIVE", "control", "Start the engine", ann, view) == "You cannot work the controls like this." && !E.on, "out cold, the driver works nothing")
	ann.stat = CONSCIOUS
	crew_stand(ann)
	naval_check(!tank.mfd_usable(ann) && isnull(tank.mfd_pages(ann)), "out of the seat, the display goes")
	qdel(view)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
