// Exercises the player-facing water actions on ice and beside liquid water.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/ice_water_probe/New()
	map = src

/mob/living/human/ice_water_probe/New()
	icon_update = FALSE
	hand = FALSE

/mob/living/human/ice_water_probe/body_motion_kneel(atom/patient, duration, min_level = BODY_MOTION_REDUCED)
	return 0

/mob/living/human/ice_water_probe/catch_dirty_water_illness(chance)
	return FALSE

var/ice_water_failures = 0
var/ice_water_checks = 0
var/ice_water_runtime_error = FALSE

/proc/ice_water_check(result, label)
	ice_water_checks++
	if (!result)
		ice_water_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	ice_water_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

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
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		new /obj/map_metadata/ice_water_probe
		ice_water_use_checks()
	catch(var/exception/e)
		ice_water_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = ice_water_checks, "failures" = ice_water_failures, "runtime_error" = ice_water_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/ice_water_use_checks()
	var/turf/liquid = locate(6, 7, 1).ChangeTurf(/turf/floor/beach/water)
	var/turf/ice = locate(5, 6, 1).ChangeTurf(/turf/floor/beach/water/ice)
	var/turf/salt_ice = locate(7, 6, 1).ChangeTurf(/turf/floor/beach/water/ice/salty)
	var/mob/living/human/ice_water_probe/H = new(locate(6, 6, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(H)
	H.r_hand = B
	ice.attackby(B, H)
	ice_water_check(!B.reagents.total_volume, "freshwater ice cannot fill an ordinary bucket")
	B.reagents.clear_reagents()
	salt_ice.attackby(B, H)
	ice_water_check(!B.reagents.total_volume, "saltwater ice cannot fill an ordinary bucket")
	B.reagents.clear_reagents()
	liquid.attackby(B, H)
	ice_water_check(B.reagents.get_reagent_amount("water") > 0, "open water still fills the same bucket")

	H.a_intent = I_GRAB
	H.water = 100
	H.bladder = 0
	ice.attack_hand(H)
	ice_water_check(H.water == 100 && H.bladder == 0, "drinking from solid ice does not restore hydration")
	H.water = 100
	H.bladder = 0
	liquid.attack_hand(H)
	ice_water_check(H.water == 175 && H.bladder == 25, "ordinary liquid water still restores hydration")

	var/obj/item/clothing/CL = new(H)
	CL.dirtyness = 50
	H.r_hand = CL
	ice.attackby(CL, H)
	ice_water_check(CL.dirtyness == 50, "solid ice cannot wash a dirty garment")
	CL.dirtyness = 50
	liquid.attackby(CL, H)
	ice_water_check(!CL.dirtyness, "the same garment can still be washed in liquid water")

	B.reagents.clear_reagents()
	H.r_hand = B
	spawn(1)
		locate(6, 7, 1).ChangeTurf(/turf/floor/beach/water/ice)
	liquid.attackby(B, H)
	ice_water_check(!B.reagents.total_volume, "freezing before a draw finishes leaves the bucket empty")

	liquid = locate(6, 7, 1).ChangeTurf(/turf/floor/beach/water)
	H.water = 100
	H.bladder = 0
	spawn(1)
		locate(6, 7, 1).ChangeTurf(/turf/floor/beach/water/ice)
	liquid.attack_hand(H)
	ice_water_check(H.water == 100 && H.bladder == 0, "freezing before drinking finishes does not restore hydration")
