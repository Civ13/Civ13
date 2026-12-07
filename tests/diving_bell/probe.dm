// Native diving bell probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/diving_bell.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/bell_probe
	sea_layer_surface_z = 2
/obj/map_metadata/bell_probe/New()
	map = src
/mob/living/human/bell_probe
	var/obj/item/probe_hand = null
/mob/living/human/bell_probe/New()
	icon_update = FALSE
	return
/mob/living/human/bell_probe/get_active_hand()
	return probe_hand
/mob/living/human/bell_probe/get_inactive_hand()
	return null
/mob/living/human/bell_probe/restrained()
	return FALSE
/mob/living/human/bell_probe/put_in_hands(obj/item/W)
	return FALSE
var/bell_p_failures = 0
var/bell_p_runtime_error = FALSE
/proc/bell_p_check(condition, label)
	if (!condition)
		bell_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	bell_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/bell_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		bell_p_checks()
		bell_p_save_movement()
	catch(var/exception/e)
		bell_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = bell_p_failures, "runtime_error" = bell_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/bell_p_person(name, ckey, x)
	var/mob/living/human/bell_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "none"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/bell_p_coins(type, amount, issuer, atom/where)
	var/obj/item/stack/money/M = new type(where, amount)
	M.apply_coin_mark(issuer, 1)
	return M

/proc/bell_p_worth(turf/T, issuer)
	var/worth = 0
	for (var/obj/item/stack/money/M in T)
		if (isnull(issuer) || M.issuer == issuer)
			worth += M.amount * M.value
	return round(worth, 0.1)

/proc/bell_p_checks()
	var/mob/living/human/bell_probe/D = bell_p_person("Ada Diver", "ada", 10)
	var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = locate(15, 15, 1)
	S.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer, FALSE, FALSE)
	S = locate(15, 15, 1)
	var/obj/structure/diving_bell/B = new(S)
	bell_p_check(B in diving_bells, "a bell is on the bell list")
	bell_p_check(B.on_seabed() && diving_bell_at(S) == B, "a bell on the sea layer is on the seabed")
	bell_p_check(diving_bell_near(locate(17, 17, 1)) == B && !diving_bell_near(locate(19, 15, 1)), "divers within three tiles work from the bell")
	var/air = B.air
	bell_p_check(B.breathe() && B.air == air - 1, "a diver in the bell breathes its air")
	B.air = 0
	bell_p_check(!B.breathe() && !diving_bell_at(S) && !diving_bell_near(S), "an empty bell gives no air and no depth")
	var/obj/structure/diving_bell/Dry = new(locate(5, 5, 1))
	bell_p_check(!Dry.on_seabed() && !Dry.breathe(), "a bell out of the water gives no air")
	bell_p_check(Dry.lower_refusal() && B.lower_refusal(), "a bell can't go down from dry land or the seabed")

	var/obj/structure/diving_air_pump/P = new(locate(14, 14, 1))
	var/obj/item/pressure_tank/air_hose/H = new(get_turf(D))
	bell_p_check(H.air_seconds == 0 && H.refill_need() == 0, "a hose starts empty and holds no bottled air")
	H.couple(P)
	bell_p_check(H.pump == P && (H in P.hoses), "a hose couples to the pump")
	bell_p_check(P.stroke() == 2 && H.air_seconds == 30 && B.air == 30, "a stroke feeds the hose and tops up the bell")
	for (var/i in 1 to 10)
		P.stroke()
	bell_p_check(H.air_seconds == 120, "a hose holds only a short reserve")
	var/obj/item/pressure_tank/air_hose/Far = new(locate(29, 29, 1))
	Far.couple(P)
	Far.air_seconds = 0
	P.stroke()
	bell_p_check(Far.air_seconds == 0, "a hose beyond the pump's reach gets no air")
	bell_p_check(diving_pump_reaches(P, locate(24, 24, 1)) && !diving_pump_reaches(P, locate(25, 14, 1)), "the pump reaches ten tiles across")
	qdel(P)
	bell_p_check(!H.pump && !Far.pump, "a destroyed pump lets its hoses go")
	qdel(B)
	bell_p_check(!(B in diving_bells), "a destroyed bell leaves the list")

// A save can begin during the timed bell action. Call the production completion
// methods under the owned save lock, then retry through the same paths.
/proc/bell_p_save_movement()
	var/turf/floor/beach/water/deep/saltwater/surface = locate(20, 20, 2)
	surface = surface.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/bottom = locate(20, 20, 1)
	bottom = bottom.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer, FALSE, FALSE)
	bottom.depth_zone = SEA_ZONE_SHELF
	var/obj/structure/diving_bell/B = new(surface)
	var/mob/living/human/bell_probe/H = new(surface)
	H.stat = CONSCIOUS
	H.free_diving = FALSE
	H.swim_breath = 17
	B.air = 90
	bell_p_check(free_dive_target(surface) == bottom && !B.lower_refusal(), "the bell is in valid open water before the save")
	var/datum/persistence_world_operation/operation = new
	operation.kind = "save"
	persistence_active_operation = operation
	bell_p_check(persistence_save_active() && !persistence_movement_allowed(B, bottom), "the owned save bars cross-level movement")
	bell_p_check(!B.lower(), "blocked lowering reports failure")
	bell_p_check(B.loc == surface && H.loc == surface && !H.free_diving && H.swim_breath == 17 && B.air == 90, "refused descent leaves bell, diver and air unchanged")
	persistence_active_operation = null
	bell_p_check(B.lower() && B.loc == bottom && H.loc == bottom && H.free_diving && B.air == 90, "retry lowers both bell and diver without refilling")
	B.air = 42
	bell_p_check(!B.raise_refusal(), "the bell has an open route to the surface")
	persistence_active_operation = operation
	bell_p_check(!B.raise() && B.loc == bottom && B.air == 42, "blocked raising reports failure without refilling underwater")
	persistence_active_operation = null
	bell_p_check(B.raise() && B.loc == surface && H.loc == bottom && B.air == initial(B.air), "raising succeeds and refills only on the surface")
	qdel(operation)
