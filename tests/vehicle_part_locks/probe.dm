// Locks on vehicle parts: cargo hold lids and padlocks through wheels (vehicle_part_locks.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_part_locks_probe/New()
	return
var/plock_failures = 0
var/plock_runtime_error = FALSE
/proc/plock_check(condition, label)
	if (!condition)
		plock_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	plock_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/plock_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)
	var/mob/user = new(locate(9, 9, 1))

	// A cargo hold takes a lock on its lid.
	var/obj/structure/cargo_hold/hold = new(locate(2, 2, 1))
	plock_check(lock_fit_allowed(hold, LOCK_WARDED, user), "a cargo hold takes a door lock")
	plock_check(lock_fit_allowed(hold, LOCK_PADLOCK, user), "a cargo hold takes a padlock")
	var/obj/item/fitted_lock/padlock/P = new(locate(2, 2, 1))
	var/datum/lock/L = P.make_lock(null)
	host_set_lock(hold, L)
	plock_check(host_lock(hold) == L && hold.fitted_lock == L && hold.lock_image, "the lock sits on the hold's lid and shows")
	plock_check(!lock_fit_allowed(hold, LOCK_PADLOCK, user), "a hold takes one lock")
	var/obj/item/weapon/key/K = new(locate(2, 2, 1))
	K.key_family = L.family
	K.code = L.code
	plock_check(L.matching_key(K) == K, "the padlock's key fits it")
	var/obj/item/stack/material/steel/S = new(locate(2, 2, 1))
	plock_check(hold.factory_accepts(S), "feeder arms load an unlocked hold")
	hold.factory_insert(S)
	L.locked = TRUE
	plock_check(!hold.factory_accepts(new /obj/item/stack/material/steel(locate(2, 2, 1))), "feeder arms cannot load a locked hold")
	plock_check(!hold.factory_offer(), "feeder arms cannot unload a locked hold")
	plock_check(!lock_removal_allowed(hold, L, user), "a locked padlock does not come off")
	L.locked = FALSE
	plock_check(hold.factory_offer() == S, "feeder arms unload it once unlocked")
	host_set_lock(hold, null)
	plock_check(!hold.fitted_lock && !hold.lock_image, "the lock comes off and its picture with it")

	// A car with a wheeled corner.
	var/obj/structure/vehicleparts/axis/car/A = new(locate(5, 5, 1))
	A.dir = NORTH
	var/obj/structure/vehicleparts/frame/F = new(locate(5, 6, 1))
	var/obj/structure/vehicleparts/frame/G = new(locate(5, 5, 1))
	F.dir = NORTH
	G.dir = NORTH
	F.axis = A
	G.axis = A
	A.components = list(F, G)
	var/obj/structure/vehicleparts/movement/W = new(locate(5, 5, 1))
	A.wheels += W
	W.axis = A
	W.connected = G
	G.mwheel = W
	W.forceMove(G)

	plock_check(!lock_fit_allowed(F, LOCK_PADLOCK, user), "a frame with no wheel takes no padlock")
	plock_check(!lock_fit_allowed(G, LOCK_WARDED, user), "only a padlock goes through a wheel")
	plock_check(lock_fit_allowed(G, LOCK_PADLOCK, user) && lock_fit_allowed(G, LOCK_COMBO_PADLOCK, user), "a wheel takes a keyed or combination padlock")
	plock_check(!lock_fit_allowed(new /obj/structure/bed/chair(locate(3, 3, 1)), LOCK_PADLOCK, user), "other things still take no lock")

	var/obj/item/fitted_lock/padlock/WP = new(locate(5, 5, 1))
	var/datum/lock/WL = WP.make_lock(null)
	host_set_lock(G, WL)
	plock_check(host_lock(G) == WL && G.wheel_lock == WL, "the padlock goes through the wheel")
	plock_check(!A.chained_frame() && !G.wheel_chained(), "an open padlock holds nothing")
	WL.locked = TRUE
	plock_check(A.chained_frame() == G, "the vehicle knows a wheel is locked")
	A.moving = TRUE
	plock_check(!A.do_vehicle_check() && !A.moving, "a vehicle with a locked wheel cannot drive")
	var/obj/item/vehicle_jack/J = new(locate(4, 4, 1))
	G.raise_on_jack(J)
	var/list/jobs = G.wrench_jobs(null)
	plock_check(G.jacked && !("Take off the wheel" in jobs) && jobs["Lower the jack"] == "jack", "a locked wheel cannot be unbolted, even jacked")
	G.lower_jack(locate(4, 4, 1))

	var/mob/H = new(locate(5, 4, 1))
	var/obj/item/weapon/key/stranger = new(locate(5, 4, 1))
	stranger.key_family = WL.family
	stranger.code = WL.code + 1
	plock_check(!G.wheel_lock_attackby(stranger, H), "a key that does not fit is left to the vehicle's own locks")
	var/obj/item/weapon/key/WK = new(locate(5, 4, 1))
	WK.key_family = WL.family
	WK.code = WL.code
	plock_check(WL.matching_key(WK) == WK, "the wheel padlock's key fits it")
	WL.locked = FALSE
	plock_check(!A.chained_frame(), "unlocked, the wheel is free")
	G.raise_on_jack(new /obj/item/vehicle_jack(locate(4, 4, 1)))
	jobs = G.wrench_jobs(null)
	plock_check(jobs["Take off the wheel"] == "wheel", "an unlocked padlock lets the wheel come off a jacked corner")
	G.lower_jack(locate(4, 4, 1))
	host_set_lock(G, null)
	plock_check(!G.wheel_lock && !A.chained_frame(), "the padlock comes off the wheel")

/proc/plock_run()
	try
		plock_checks()
	catch(var/exception/e)
		plock_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = plock_failures, "runtime_error" = plock_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_part_locks_probe
	catch(var/exception/e)
		plock_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		plock_run()
