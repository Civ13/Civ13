// Isolated physical antenna and wirecutter gameplay on shared-grid storeys.
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 2
	turf = /turf
	area = /area
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/storey_telecom_fixture
	building_levels = TRUE
	sea_layer_surface_z = 0
/obj/map_metadata/storey_telecom_fixture/New()
	return

var/storey_telecom_failures = 0
var/storey_telecom_runtime = FALSE
/world/Error(exception/e)
	storey_telecom_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/storey_telecom_check(value, label)
	if (!value)
		storey_telecom_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/storey_telecom_fixture
		if (!all_species.len)
			makeDatumRefLists()
		run_storey_telecom_checks()
	catch (var/exception/e)
		storey_telecom_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = storey_telecom_failures, "runtime_error" = storey_telecom_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/storey_telecom_amount(turf/T, path, storey)
	var/total = 0
	for (var/obj/item/stack/data_lan_cable/C in T)
		if (C.type == path && storey_of(C) == storey)
			total += C.amount
	return total

/proc/run_storey_telecom_checks()
	var/turf/T = locate(5, 5, 1)
	var/obj/structure/loft/L = new(T)
	var/mob/living/human/H = new(T)
	H.loft_floor = L
	var/obj/item/weapon/wirecutters/W = new(H)
	H.r_hand = W
	var/obj/item/stack/data_lan_cable/fibre/ground_coil = new(T, 7)
	var/obj/structure/data_lan_cable/fibre/ground = new(T)
	var/obj/structure/data_lan_cable/fibre/upper = new(T)
	upper.storey_fitting_put(L.storey)
	var/revision = computer_lan_revision()
	ground.attackby(W, H)
	storey_telecom_check(!QDELETED(ground) && computer_lan_revision() == revision, "wirecutters upstairs cannot cut the downstairs segment")
	upper.attackby(W, H)
	storey_telecom_check(QDELETED(upper) && !QDELETED(ground) && computer_lan_revision() > revision, "real cut removes only the selected segment and invalidates its network")
	storey_telecom_check(storey_telecom_amount(T, ground_coil.type, L.storey) == 1 && storey_telecom_amount(T, ground_coil.type, 0) == 7, "one recovered fibre coil stays upstairs; ground pile remains unchanged")
	var/before = storey_telecom_amount(T, ground_coil.type, 0)
	H.loft_floor = null
	ground.attackby(W, H)
	storey_telecom_check(QDELETED(ground) && storey_telecom_amount(T, ground_coil.type, 0) == before + 1, "ground level still returns exactly one coil")

	// A sealed coil on the seabed must not resurface when wirecutters recover it.
	for (var/turf/S in block(locate(8, 2, 1), locate(16, 14, 1)))
		S.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	var/turf/sea = locate(13, 8, 1)
	var/bottom = sea_seabed_storey(sea)
	var/obj/structure/loft/sea_water/B = sea_storey_piece(sea, bottom)
	storey_telecom_check(bottom < 0 && B?.storey == bottom, "water tile has a real logical seabed")
	if (B)
		H.forceMove(sea)
		H.loft_floor = B
		var/obj/structure/data_lan_cable/sealed/wet = new(sea)
		wet.storey_fitting_put(bottom)
		wet.attackby(W, H)
		storey_telecom_check(QDELETED(wet) && storey_telecom_amount(sea, /obj/item/stack/data_lan_cable/sealed, bottom) == 1 && !storey_telecom_amount(sea, /obj/item/stack/data_lan_cable/sealed, 0), "one sealed coil stays at the seabed, not the surface")

	var/obj/structure/telecom/station/desk = new(T)
	desk.storey_fitting_put(L.storey)
	var/obj/structure/loft/neighbor_floor = new(locate(6, 5, 1))
	var/obj/structure/telecom/antenna/A = new(neighbor_floor.loc)
	var/obj/structure/telecom/antenna/other_z = new(locate(6, 5, 2))
	other_z.storey_fitting_put(L.storey)
	storey_telecom_check(!desk.has_antenna(), "antenna downstairs or on another native z cannot connect to the loft desk")
	A.storey_fitting_put(neighbor_floor.storey)
	storey_telecom_check(desk.has_antenna(), "the loft desk still finds its adjacent same-floor antenna")
	A.storey_fitting_put(0)
	desk.storey_fitting_put(0)
	storey_telecom_check(desk.has_antenna(), "an ordinary ground desk still finds an adjacent antenna")
