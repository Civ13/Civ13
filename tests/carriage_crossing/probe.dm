#include "../draft_carriage/load_transactions.dm"

// Carriage edge crossing (code/modules/persistence/region_edge_carriage.dm):
// the record keeps id, name, papers, pace, team state and crate names and
// locks; arrival puts the driver on the reins; a refused crossing gives back
// the same carriage; a replay removes only the carriage with the recorded id;
// old four-field records still load; the old refusals still hold.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/carriage_probe/New()
	return
var/carriage_failures = 0
var/carriage_checks = 0
var/carriage_runtime_error = FALSE
/proc/carriage_check(condition, label)
	carriage_checks++
	if (!condition)
		carriage_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	carriage_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Nobody has a client in the fixture; the drivers are awake all the same.
/mob/living/human/carriage_probe/ssd_check()
	return FALSE

var/carriage_owners_about = FALSE
/datum/craft_register/carriage_probe/owners_online()
	return party ? carriage_owners_about : FALSE

/proc/carriage_ground()
	var/area/A = get_area(locate(1, 1, 1))
	A.location = AREA_OUTSIDE
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		T.ChangeTurf(/turf/floor/plating/road, FALSE, FALSE)

/proc/carriage_person(x, y, char_name, faction = "Reds")
	var/mob/living/human/carriage_probe/H = new(locate(x, y, 1))
	H.real_name = char_name
	H.name = char_name
	H.civilization = faction
	return H

/proc/carriage_step(obj/structure/vehicle/carriage/C)
	C.moving = TRUE
	C.next_step = 0
	. = C.do_move(C.facing)
	C.moving = FALSE

/proc/audit_new(p, loc)
	var/path = text2path(p)
	if (!ispath(path))
		world.log << "NOTE: missing type [p]"
		return null
	return new path(loc)

/proc/audit_wagon(x, y)
	var/obj/structure/vehicle/carriage/C = new(locate(x, y, 1))
	var/mob/living/simple_animal/horse/h = new(locate(x, y - 1, 1))
	h.stamina = 77
	h.simplehunger = 40
	h.name = "Dobbin"
	C.hitch(h)
	return C

/proc/crossing_checks()
	carriage_ground()
	// ---- record and rebuild ----
	var/obj/structure/vehicle/carriage/C = audit_wagon(20, 30)
	var/datum/craft/vehicle/carriage/craft = C.carriage_craft()
	var/datum/craft_register/reg = new
	reg.party = "reds_party"
	reg.name = "Mail Coach"
	reg.crew["Bob"] = "helmsman"
	craft.register = reg
	C.name = "Ann's coach"
	C.health = 120
	C.gear = 2
	var/obj/structure/closet/crate/crate = new(locate(25, 30, 1))
	crate.name = "Ann's grain crate"
	new /obj/item/weapon/paper(crate)
	crate.close()
	var/datum/lock/L = new
	L.kind = "warded"
	L.code = 4242
	L.locked = TRUE
	L.owner_name = "Ann"
	host_set_lock(crate, L)
	C.take_seat(crate, 2)
	var/list/R = region_edge_wagon_record(C)
	carriage_check(islist(R) && R.len == 5, "record has the extras field")
	var/list/back = json_decode(json_encode(list("wagon" = R)))
	R = back["wagon"]
	carriage_check(region_edge_wagon_valid(R), "record validates after json")
	carriage_check(region_edge_bike_id_valid(R[5]["id"]) && R[5]["id"] == C.region_crossing_id, "C1 id recorded")
	carriage_check(region_edge_wagon_valid(list(R[1], R[2], R[3], R[4])), "legacy four-field record still valid")
	var/list/bad = json_decode(json_encode(R))
	bad[5]["team"][1]["owner_hack"] = 1
	carriage_check(!region_edge_wagon_valid(bad), "unknown animal field refused")
	bad = json_decode(json_encode(R))
	bad[5]["name"] = "<b>x</b>"
	carriage_check(!region_edge_wagon_valid(bad), "unsafe name refused")
	var/obj/structure/vehicle/carriage/N = region_edge_wagon_build(R, locate(40, 30, 1), NORTH)
	carriage_check(istype(N), "rebuilt")
	if (N)
		carriage_check(N.name == "Ann's coach", "C2 name kept (got [N.name])")
		var/datum/craft/vehicle/carriage/c2 = N.carriage_craft(FALSE)
		carriage_check(c2 && c2.register && c2.register.party == "reds_party" && c2.register.crew["Bob"] == "helmsman" && length(N.register_state), "C2 papers and crew kept")
		carriage_check(N.region_crossing_id == C.region_crossing_id && (N in region_edge_wagons), "C1 id set and registered")
		var/mob/living/simple_animal/horse/h2 = N.team.len ? N.team[1] : null
		carriage_check(h2 && h2.stamina == 77 && h2.simplehunger == 40 && h2.name == "Dobbin", "C3 stamina, hunger, name kept")
		var/obj/structure/closet/crate/k2 = N.seats[2]
		carriage_check(istype(k2) && k2.name == "Ann's grain crate", "C4 crate name kept")
		var/datum/lock/L2 = istype(k2) ? k2.fitted_lock : null
		carriage_check(istype(L2) && L2.code == 4242 && L2.locked && L2.owner_name == "Ann", "C4 fitted lock kept")
		carriage_check(istype(k2) && (locate(/obj/item/weapon/paper) in k2), "crate contents kept")
		qdel(N)
	// legacy record builds
	var/obj/structure/vehicle/carriage/O = region_edge_wagon_build(list(R[1], R[2], R[3], R[4]), locate(40, 10, 1), NORTH)
	carriage_check(istype(O) && O.name == "carriage", "legacy record still builds")
	qdel(O)

	// ---- C7: refused crossing gives back the same carriage ----
	var/mob/living/human/carriage_probe/ann = carriage_person(19, 31, "Ann")
	var/obj/structure/region_gate/land_edge/gate = new(get_turf(C))
	gate.wagon = C
	gate.wagon_gear = 2
	var/list/packed = gate.pack_wagon(ann)
	carriage_check(islist(packed) && packed[5]["gear"] == 2, "C5 gear carried in record")
	carriage_check(!QDELETED(C) && C.loc == gate && crate.loc == gate, "C7 carriage and crate held, not deleted")
	gate.release_wagon()
	carriage_check(!QDELETED(C) && isturf(C.loc) && C.seats[2] == crate && C.team.len == 1 && !QDELETED(crate) && crate.fitted_lock == L, "C7 same carriage, crate and lock returned")
	gate.wagon = C
	gate.pack_wagon(ann)
	var/obj/structure/vehicle/carriage/held = C
	gate.wagon_departed()
	carriage_check(QDELETED(held), "C7 departed carriage removed")
	qdel(gate)

	// ---- C5: driver arrives on the reins ----
	var/mob/living/human/carriage_probe/drv = carriage_person(30, 50, "Drv")
	var/before = length(region_edge_wagons)
	region_edge_wagon_arrived(drv, list("wagon" = packed), "north")
	var/obj/structure/vehicle/carriage/A = drv.driver_vehicle
	carriage_check(istype(A) && A.driver == drv && length(region_edge_wagons) == before + 1, "C5 driver arrives holding the reins")
	if (istype(A))
		carriage_check(A.gear == min(2, carriage_top_gear(A.team_pull())), "C5 pace restored (gear [A.gear])")
		A.stopmovementloop()

	// ---- C1: replay removes only the recorded carriage ----
	var/obj/structure/vehicle/carriage/E1 = audit_wagon(10, 45)
	var/obj/structure/vehicle/carriage/E2 = audit_wagon(14, 45)
	var/list/RE = json_decode(json_encode(region_edge_wagon_record(E2)))
	E1.ensure_region_crossing_id()
	var/mob/living/human/carriage_probe/rp = carriage_person(12, 46, "Rp")
	region_edge_wagon_replayed(rp, list("wagon" = RE))
	carriage_check(!QDELETED(E1) && QDELETED(E2), "C1 replay deletes the recorded carriage only")
	var/obj/structure/vehicle/carriage/E3 = audit_wagon(18, 45)
	var/list/legacy = region_edge_wagon_record(E3)
	legacy.Cut(5)
	region_edge_wagon_replayed(rp, list("wagon" = legacy))
	carriage_check(!QDELETED(E1) && !QDELETED(E3), "C1 legacy replay without id deletes nothing")

	// ---- still refused ----
	var/obj/structure/vehicle/carriage/D = audit_wagon(20, 10)
	var/obj/structure/closet/cl = new(locate(25, 10, 1))
	D.take_seat(cl, 1)
	carriage_check(!islist(region_edge_wagon_record(D)), "closet on a seat still refuses")
	D.let_off(cl, locate(26, 10, 1))
	var/mob/living/human/carriage_probe/bob = carriage_person(19, 10, "Bob")
	D.take_seat(bob, 1)
	carriage_check(!islist(region_edge_wagon_record(D)), "seated passenger still refuses")
	D.let_off(bob, locate(28, 10, 1))
	var/obj/structure/closet/crate/big = new(locate(25, 10, 1))
	for (var/i = 1 to 61)
		new /obj/item/weapon/paper(big)
	big.close()
	D.take_seat(big, 1)
	carriage_check(!islist(region_edge_wagon_record(D)), "crate with 61 items still refuses")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		movementMachine = new
		map = new /obj/map_metadata/carriage_probe
		if (!all_species.len)
			makeDatumRefLists()
		crossing_checks()
	catch(var/exception/e)
		carriage_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("checks" = carriage_checks, "failures" = carriage_failures, "runtime_error" = carriage_runtime_error)), "result.json")
	del(world)
