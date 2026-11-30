// Isolated native regression for the worn hair layer during medieval visor toggles.
// Mirror the file-local overlay indexes in human/update_icons.dm.
#define MEDIEVAL_VISOR_HAIR_LAYER 15
#define MEDIEVAL_VISOR_HEAD_LAYER 19

/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/medieval_visor_probe/New()
	return

var/medieval_visor_failures = 0
var/medieval_visor_runtime_error = FALSE

/world/Error(exception/e)
	medieval_visor_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/medieval_visor_probe
		var/turf/start = locate(4, 4, 1)
		medieval_visor_check_cycle(start, /obj/item/clothing/head/helmet/sallet/italian, /obj/item/clothing/head/helmet/sallet/italian/verb/toggle_visor, "italian_sallet_o", "italian_sallet")
		medieval_visor_check_cycle(start, /obj/item/clothing/head/helmet/sallet/german, /obj/item/clothing/head/helmet/sallet/german/verb/toggle_visor, "german_sallet_o", "german_sallet")
		medieval_visor_check_cycle(start, /obj/item/clothing/head/helmet/sallet/burg, /obj/item/clothing/head/helmet/sallet/burg/verb/toggle_visor, "burg_sallet_o", "burg_sallet")
		medieval_visor_check_cycle(start, /obj/item/clothing/head/helmet/bascinet, /obj/item/clothing/head/helmet/bascinet/verb/toggle_visor, "bascinet_o", "bascinet_hounskull")
	catch(var/exception/e)
		medieval_visor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = medieval_visor_failures, "runtime_error" = medieval_visor_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/medieval_visor_check(condition, label)
	if (!condition)
		medieval_visor_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/medieval_visor_check_cycle(turf/start, helmet_type, toggle_verb, raised_state, lowered_state)
	var/mob/living/human/wearer = new(start)
	wearer.gender = MALE
	wearer.f_style = "Full Beard"
	var/obj/item/clothing/head/helmet/helmet = new helmet_type(wearer)
	wearer.equip_to_slot(helmet, slot_head)
	wearer.update_hair()
	var/image/visor = wearer.overlays_standing[MEDIEVAL_VISOR_HEAD_LAYER]
	medieval_visor_check(wearer.head == helmet && visor?.icon_state == raised_state && wearer.overlays_standing[MEDIEVAL_VISOR_HAIR_LAYER], "[helmet_type]: starts raised with hair rendered")

	call(helmet, toggle_verb)()
	visor = wearer.overlays_standing[MEDIEVAL_VISOR_HEAD_LAYER]
	medieval_visor_check(visor?.icon_state == lowered_state && (helmet.body_parts_covered & FACE), "[helmet_type]: lowered sprite and face coverage change")
	medieval_visor_check(!wearer.overlays_standing[MEDIEVAL_VISOR_HAIR_LAYER], "[helmet_type]: lowering clears hair immediately")

	// Establish a current closed layer even on a build with the toggle regression.
	wearer.update_hair()
	medieval_visor_check(!wearer.overlays_standing[MEDIEVAL_VISOR_HAIR_LAYER], "[helmet_type]: the renderer suppresses hair with closed coverage")
	call(helmet, toggle_verb)()
	visor = wearer.overlays_standing[MEDIEVAL_VISOR_HEAD_LAYER]
	medieval_visor_check(visor?.icon_state == raised_state && !(helmet.body_parts_covered & FACE), "[helmet_type]: raised sprite and face coverage change")
	medieval_visor_check(wearer.overlays_standing[MEDIEVAL_VISOR_HAIR_LAYER], "[helmet_type]: raising restores hair immediately")

#undef MEDIEVAL_VISOR_HEAD_LAYER
#undef MEDIEVAL_VISOR_HAIR_LAYER
