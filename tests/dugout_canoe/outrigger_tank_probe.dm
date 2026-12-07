// An outboard tank can only be fitted to an empty canoe.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/outrigger_tank_probe/New()
	map = src

var/outrigger_tank_probe_checks = 0
var/outrigger_tank_probe_failures = 0
var/outrigger_tank_probe_runtime_error = FALSE

/proc/outrigger_tank_probe_check(condition, label)
	outrigger_tank_probe_checks++
	if (!condition)
		outrigger_tank_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	outrigger_tank_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/outrigger_tank_probe
		outrigger_tank_probe_cases()
	catch(var/exception/e)
		outrigger_tank_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = outrigger_tank_probe_checks, "failures" = outrigger_tank_probe_failures, "runtime_error" = outrigger_tank_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/outrigger_tank_probe_cases()
	var/turf/site = locate(3, 4, 1)
	var/turf/bank = locate(3, 3, 1)
	var/mob/living/human/H = new(bank)
	var/mob/living/human/passenger = new(site)
	var/obj/structure/vehicle/raft/dugout/outrigger/C = new(site)
	var/obj/structure/engine/internal/gasoline/E = new(C)
	C.engine = E
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/T = new(bank)
	outrigger_tank_probe_check(H.put_in_active_hand(T), "the mechanic holds the small fuel tank")
	C.ontop += passenger
	C.attackby(T, H)
	outrigger_tank_probe_check(!C.fueltank && T.loc == H && H.get_active_hand() == T && (passenger in C.ontop), "an already boarded passenger prevents fitting and leaves the tank in hand")
	C.ontop -= passenger
	C.fueltank = null
	if (T.loc != H)
		T.forceMove(bank)
		H.put_in_active_hand(T)
	passenger.forceMove(bank)
	spawn(5)
		outrigger_tank_probe_check(!H.may_do_after, "the passenger starts boarding while the mechanic works")
		C.MouseDrop_T(passenger, passenger)
	C.attackby(T, H)
	outrigger_tank_probe_check((passenger in C.ontop) && !C.fueltank && T.loc == H && H.get_active_hand() == T, "boarding during the wait prevents fitting without losing the tank")
	C.unbuckle_mob()
	C.ontop -= passenger
	C.fueltank = null
	if (T.loc != H)
		T.forceMove(bank)
		H.put_in_active_hand(T)
	T.nodrop = TRUE
	C.attackby(T, H)
	outrigger_tank_probe_check(!C.fueltank && T.loc == H && H.get_active_hand() == T, "a tank the mechanic cannot release is not fitted")
	T.nodrop = FALSE
	C.attackby(T, H)
	outrigger_tank_probe_check(C.fueltank == T && T.loc == C && H.get_active_hand() != T && C.engine == E, "an empty canoe takes the original tank and releases the hand")
