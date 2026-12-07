// Native gameplay check: a hole may hit its expiry before its cleanup timer runs.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	fps = 20
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/ice_cast_probe/New()
	map = src

var/ice_cast_failures = 0
var/ice_cast_runtime = FALSE

/proc/ice_cast_check(ok, label)
	if (!ok)
		ice_cast_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	ice_cast_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		makeDatumRefLists()
		initialize_chemical_reagents()
		movementMachine = new
		new /obj/map_metadata/ice_cast_probe
		ice_cast_case(3, "before")
		ice_cast_case(6, "during")
		ice_cast_case(9, "open")
	catch (var/exception/e)
		ice_cast_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = ice_cast_failures, "runtime_error" = ice_cast_runtime)), "result.json")
	del(world)

/proc/ice_cast_case(x, expire)
	fishing_grounds = list()
	var/turf/T = locate(x, 6, 1)
	T.ChangeTurf(/turf/floor/beach/water/ice, FALSE, FALSE)
	T = locate(x, 6, 1)
	var/obj/structure/ice_hole/hole = new(T)
	var/mob/living/human/H = new(get_step(T, SOUTH))
	H.hand = 0
	var/obj/item/weapon/fishing/modern/rod = new(H.loc)
	rod.bait_uses = 2
	ice_cast_check(H.put_in_r_hand(rod) && hole.open(), "a baited rod and an open hole are ready")
	var/datum/fishing_ground/G = hole.ground()
	if (expire == "before")
		hole.cut_at = trap_minutes_text(trap_now_minutes() - 21)
	else if (expire == "during")
		spawn(4)
			ice_cast_check(H.ocean_fishing && hole.open(), "expiry occurs during the cast")
			hole.cut_at = trap_minutes_text(trap_now_minutes() - 21)
	hole.attackby(rod, H)
	ice_cast_check(!H.ocean_fishing, "the cast clears the fishing flag")
	if (expire == "open")
		ice_cast_check(rod.bait_uses == 1, "a completed cast in an open hole spends one bait")
	else
		ice_cast_check(!hole.open() && !QDELETED(hole), "the hole has expired but its cleanup has not run")
		ice_cast_check(rod.bait_uses == 2 && G.stock == G.capacity, "expiry [expire] the cast spends neither bait nor fish stock")
