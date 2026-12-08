// Slice 16 probe: appliance, data cable and uranium reach keep to one storey.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_reach_probe/New()
	map = src

/mob/living/human/storey_reach_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/storey_reach_probe_log = list()

/proc/storey_reach_probe_check(ok, label)
	storey_reach_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_reach_probe_human(x, y)
	var/mob/living/human/storey_reach_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/storey_reach_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_reach_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	new /obj/structure/loft(locate(6, 5, 1))
	var/mob/living/human/storey_reach_probe/up = storey_reach_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/storey_reach_probe/below = storey_reach_probe_human(6, 5)
	var/mob/living/human/storey_reach_probe/up_side = storey_reach_probe_human(6, 6)
	// within_reach kind: appliance downstairs, a person on the loft over it.
	var/obj/structure/postwar_appliance/air_conditioner/AC = new(locate(5, 6, 1))
	storey_reach_probe_check(AC.can_use(below), "appliance_room_use")
	storey_reach_probe_check(!AC.can_use(up), "appliance_refused_from_loft")
	storey_reach_probe_check(civ_data_lan_ready(below, AC) && !civ_data_lan_ready(up, AC), "data_lan_storey")
	// storey_out_of_reach filter kind: uranium extraction with ore and kit on the ground.
	var/obj/item/stack/ore/uranium/U = new(locate(5, 6, 1))
	var/obj/item/weapon/reagent_containers/glass/extraction_kit/ET = new(locate(5, 6, 1))
	storey_reach_probe_check(U.uranium_extraction_valid(below, ET), "uranium_room_ok")
	storey_reach_probe_check(!U.uranium_extraction_valid(up, ET), "uranium_refused_from_loft")
	up_side.loft_floor = null

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_reach_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_reach_probe_log.len, "log" = storey_reach_probe_log, "error" = error, "failures" = error ? 1 : 0)), "result.json")
	del(world)
