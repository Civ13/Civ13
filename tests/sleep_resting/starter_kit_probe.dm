// Bounded headless probe. The owner keys stand in for connected BYOND clients.
/world
	hub = ""
	hub_password = ""
	maxx = 3
	maxy = 3
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0

/world/OpenPort(port)
	if(port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/obj/map_metadata/starter_kit_probe/New()
	map = src
	ID = MAP_NOMADS_MOUNTAIN
	persistence = TRUE
	ordinal_age = 0

/mob/living/human/starter_kit_probe
	var/list/issued = list()

/mob/living/human/starter_kit_probe/New()
	return

/mob/living/human/starter_kit_probe/equip_to_slot_or_del(obj/item/item, slot)
	issued["[slot]"] = item.type
	return TRUE

/mob/living/human/starter_kit_probe/update_icons()
	return

/obj/structure/bed/starter_kit_probe/New()
	return

var/starter_kit_failures = 0
var/starter_kit_runtime_error = FALSE

/world/Error(exception/error)
	starter_kit_runtime_error = TRUE
	world.log << "runtime error [error] [error.file]:[error.line]"

/proc/starter_kit_check(condition, label)
	if(!condition)
		starter_kit_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/starter_kit_probe_outfit(owner, label, expected)
	var/mob/living/human/starter_kit_probe/body = new(locate(1, 1, 1))
	body.give_clothes(persistence_starter_kit_allowed(owner))
	sleep(6)
	if(expected)
		starter_kit_check(body.issued["[slot_w_uniform]"] == /obj/item/clothing/under/loinleather && body.issued["[slot_back]"] == /obj/item/weapon/material/pickaxe/bone && body.issued["[slot_belt]"] == /obj/item/weapon/material/shovel/bone, label)
	else
		starter_kit_check(!length(body.issued), label)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/starter_kit_probe
		if(world.params["region"])
			shard_group.enabled = TRUE
			shard_group.region = world.params["region"]
		var/owner = "starterprobe"
		var/other_slot = owner_key_for(owner, 2)
		if(world.params["phase"] == "read")
			starter_kit_probe_outfit(owner, "fresh process still suppresses kit", FALSE)
			starter_kit_probe_outfit(other_slot, "fresh process keeps another slot eligible", TRUE)
		else
			starter_kit_probe_outfit(owner, "first spawn issues normal clothes and tools", TRUE)
			starter_kit_probe_outfit(owner, "replacement before any bed issues normal kit", TRUE)
			var/obj/structure/bed/bed = new /obj/structure/bed/starter_kit_probe(locate(1, 2, 1))
			bed.persistence_bed_owner_ckey = owner
			persistence_retire_starter_kit(owner, bed)
			starter_kit_check(persistence_starter_kit_allowed(owner), "old assigned bed has no placement evidence")
			bed.persistence_bed_placed_by = other_slot
			persistence_retire_starter_kit(owner, bed)
			starter_kit_check(persistence_starter_kit_allowed(owner), "another slot's placement cannot retire this kit")
			bed.persistence_bed_placed_by = owner
			bed.persistence_bed_owner_ckey = null
			starter_kit_check("persistence_bed_placed_by" in bed.get_saved_vars(), "world saver includes placement evidence")
			persistence_retire_starter_kit(owner, bed)
			starter_kit_probe_outfit(owner, "placement alone leaves replacement kit eligible", TRUE)
			bed.persistence_bed_owner_ckey = owner
			persistence_retire_starter_kit(owner, bed)
			starter_kit_probe_outfit(owner, "qualified completion suppresses clothes and tools", FALSE)
			persistence_retire_starter_kit(owner, bed)
			qdel(bed)
			starter_kit_check(QDELETED(bed), "bed was destroyed")
			starter_kit_probe_outfit(owner, "further replacements stay suppressed after bed loss", FALSE)
			starter_kit_probe_outfit(other_slot, "another slot on the same account keeps its kit", TRUE)
		map.persistence = FALSE
		starter_kit_probe_outfit(owner, "ordinary Nomads still issues normal kit", TRUE)
		map.ID = MAP_NOMADS
		starter_kit_check(persistence_starter_kit_allowed(owner), "round-based kit gate allows old marker")
	catch(var/exception/error)
		starter_kit_check(FALSE, "exception [error] [error.file]:[error.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = starter_kit_failures, "runtime_error" = starter_kit_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
