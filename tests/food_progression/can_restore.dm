// Native disk round trip for prefilled cans. Open and unpack with the normal item actions.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 10
	maxz = 1
	fps = 20
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/can_restore_probe/New()
	map = src

var/can_restore_failures = 0
var/can_restore_runtime_error = FALSE

/world/Error(exception/e)
	can_restore_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/can_restore_check(condition, label)
	if (!condition)
		can_restore_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"


/proc/can_restore_roundtrip(obj/item/weapon/can/source, turf/destination, filename)
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new(filename)
	F["/format_version"] << 2
	var/id = map_storage.BuildVarDirectory(F, source, 1)
	F.Flush()
	F = null
	F = new(filename)
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/can/restored = map_storage.Load_Entry(F, id, starting_loc = destination)
	for (var/datum/entry in map_storage.all_loaded)
		entry.after_load()
		entry.persistence_restore_finished()
	return restored

/proc/can_restore_opened(obj/item/weapon/can/source, mob/living/human/cook, label)
	var/turf/site = get_turf(source)
	var/obj/item/weapon/material/kitchen/utensil/knife/knife = new
	cook.put_in_r_hand(knife)
	source.attackby(knife, cook)
	cook.drop_r_hand()
	can_restore_check(source.open && source.stored.len >= 3, "[label]: the normal opening action opens the original full can")
	cook.put_in_l_hand(source)
	source.attack_hand(cook)
	can_restore_check(istype(cook.r_hand, /obj/item/weapon/reagent_containers/food/snacks), "[label]: one serving is removed before saving")
	cook.drop_r_hand()
	cook.drop_l_hand()
	var/remaining = source.stored.len
	var/obj/item/first = source.stored[1]
	var/first_name = first.name
	var/can_name = source.name
	var/color1 = source.customcolor1
	var/color2 = source.customcolor2
	var/obj/item/weapon/can/restored = can_restore_roundtrip(source, site, "[label].sav")
	can_restore_check(restored && restored.open, "[label]: restoring a previously opened can keeps it open")
	var/obj/item/restored_first = restored.stored[1]
	can_restore_check(restored.stored.len == remaining && restored.contents.len == remaining && restored_first?.name == first_name, "[label]: only the saved servings return, in their original order")
	can_restore_check(restored.name == can_name && restored.customcolor1 == color1 && restored.customcolor2 == color2, "[label]: the brand label and both colours are preserved")
	can_restore_check(restored.icon_state == "can_open" && restored.overlays.len == 2, "[label]: the open icon and both colour overlays are rebuilt")
	cook.put_in_l_hand(restored)
	restored.attack_hand(cook)
	can_restore_check(restored.stored.len == remaining - 1 && cook.r_hand && cook.r_hand.name == first_name, "[label]: the next serving can be retrieved without opening the can again")
	if (cook.r_hand)
		cook.drop_r_hand()
	if (cook.l_hand)
		cook.drop_l_hand()

/proc/can_restore_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.stat_set_event = new
	GLOB.destroyed_event = new
	GLOB.name_set_event = new
	movementMachine = new
	new /obj/map_metadata/can_restore_probe
	initialize_chemical_reactions()
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/cook = new(site)
	cook.stat = CONSCIOUS
	cook.hand = 0
	var/obj/item/weapon/can/filled/civilian = new(site)
	var/obj/item/weapon/can/JPNMRE/ration = new(site)
	can_restore_opened(civilian, cook, "civilian")
	can_restore_opened(ration, cook, "ration")

	var/obj/item/weapon/can/filled/sealed = new(site)
	var/remaining = sealed.stored.len
	var/obj/item/weapon/can/reloaded = can_restore_roundtrip(sealed, site, "sealed.sav")
	can_restore_check(!reloaded.open && reloaded.sealed && reloaded.stored.len == remaining && reloaded.contents.len == remaining, "an originally sealed can stays sealed with exactly its saved contents")

/world/New()
	OpenPort("none")
	can_restore_check(!world.port, "fixture has no listening port")
	try
		can_restore_run()
	catch (var/exception/e)
		can_restore_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = can_restore_failures, "runtime_error" = can_restore_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
