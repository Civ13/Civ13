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

/obj/map_metadata/starter_kit_probe/uses_durable_metadata()
	return TRUE

/datum/controller/occupations/starter_kit_probe/relocate(mob/living/human/H)
	return

/obj/item/organ/external/starter_kit_probe/New()
	return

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

var/starter_kit_bodies = 0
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
	body.real_name = "Starter Kit Probe [++starter_kit_bodies]"
	body.mind = new
	body.mind.original = body
	body.persistence_owner_ckey = owner
	body.organs_by_name["l_foot"] = new /obj/item/organ/external/starter_kit_probe(body)
	starter_kit_check(job_master.EquipRank(body, "Nomad", TRUE) == body && body.original_job?.is_nomad, "ordinary job equip admits [label]")
	sleep(6)
	if(expected)
		starter_kit_check(body.issued["[slot_w_uniform]"] == /obj/item/clothing/under/loinleather && body.issued["[slot_back]"] == /obj/item/weapon/material/pickaxe/bone && body.issued["[slot_belt]"] == /obj/item/weapon/material/shovel/bone, label)
	else
		starter_kit_check(!length(body.issued), label)

/proc/starter_kit_save_bed_site(turf/site)
	var/map_storage/codec = new
	codec.saving_z = site.z
	var/savefile/checkpoint = new("starter-bed-site.sav")
	checkpoint["/format_version"] << 3
	checkpoint["/probe_site"] << codec.BuildVarDirectory(checkpoint, site, TRUE)

/proc/starter_kit_read_bed_site(other_slot)
	var/map_storage/codec = new
	codec.loading_z = 1
	var/savefile/checkpoint = new("starter-bed-site.sav")
	var/ref = checkpoint["/probe_site"]
	var/turf/site = codec.Load_Entry(checkpoint, ref, locate(1, 2, 1))
	var/list/beds = list()
	for(var/obj/structure/bed/bed in site)
		beds += bed
	starter_kit_check(length(beds) == 1, "saved site restores only the surviving bed")
	if(length(beds) == 1)
		var/obj/structure/bed/survivor = beds[1]
		starter_kit_check(survivor.persistence_bed_placed_by == other_slot && survivor.persistence_bed_owner_ckey == other_slot, "saved bed restores the sibling slot's placement and assignment")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/starter_kit_probe
		job_master = new /datum/controller/occupations/starter_kit_probe
		job_master.occupations = list(new /datum/job/civilian/civnomad)
		processes.job_data = new
		all_languages["English"] = new /datum/language/english
		if(world.params["region"])
			shard_group.enabled = TRUE
			shard_group.region = world.params["region"]
		var/owner = "starterprobe"
		var/other_slot = owner_key_for(owner, 2)
		if(world.params["phase"] == "read")
			if(fexists("starter-bed-site.sav"))
				starter_kit_read_bed_site(other_slot)
			starter_kit_probe_outfit(owner, "fresh process still suppresses kit", FALSE)
			starter_kit_probe_outfit(other_slot, "fresh process keeps another slot eligible", TRUE)
		else
			var/mob/living/human/starter_kit_probe/joined_body = new(locate(2, 1, 1))
			joined_body.mind = new
			joined_body.mind.original = joined_body
			joined_body.persistence_owner_ckey = owner
			starter_kit_check(persistence_starter_kit_spawn_owner(joined_body, null, TRUE) == owner, "a clientless fresh late Join passes its attached owner")
			joined_body.persistence_restored = TRUE
			starter_kit_check(!persistence_starter_kit_spawn_owner(joined_body, null, TRUE), "a restored clientless body cannot supply fresh admission ownership")
			starter_kit_probe_outfit(owner, "first spawn issues normal clothes and tools", TRUE)
			starter_kit_probe_outfit(owner, "replacement before any bed issues normal kit", TRUE)
			var/obj/structure/bed/bed = new /obj/structure/bed/starter_kit_probe(locate(1, 2, 1))
			bed.persistence_bed_owner_ckey = owner
			persistence_retire_starter_kit(owner, bed)
			starter_kit_check(persistence_starter_kit_allowed(owner), "old assigned bed has no placement evidence")
			bed.persistence_bed_placed_by = other_slot
			persistence_retire_starter_kit(owner, bed)
			starter_kit_check(persistence_starter_kit_allowed(owner), "another slot's placement cannot retire this kit")
			bed.note_persistence_bed_placement(joined_body)
			bed.persistence_bed_owner_ckey = null
			starter_kit_check("persistence_bed_placed_by" in bed.get_saved_vars(), "world saver includes placement evidence")
			persistence_retire_starter_kit(owner, bed)
			starter_kit_probe_outfit(owner, "placement alone leaves replacement kit eligible", TRUE)
			bed.persistence_bed_owner_ckey = owner
			joined_body.forceMove(bed.loc)
			joined_body.apply_saved_bed_sleep(bed, owner)
			starter_kit_check(joined_body.inducedSSD && joined_body.sleeping && !persistence_starter_kit_allowed(owner), "completed bed sleep applies sleep and retires the kit together")
			starter_kit_probe_outfit(owner, "qualified completion suppresses clothes and tools", FALSE)
			persistence_retire_starter_kit(owner, bed)
			qdel(bed)
			starter_kit_check(QDELETED(bed), "bed was destroyed")
			var/turf/site = locate(1, 2, 1)
			var/obj/structure/bed/survivor = new /obj/structure/bed/starter_kit_probe(site)
			survivor.persistence_bed_owner_ckey = other_slot
			survivor.persistence_bed_placed_by = other_slot
			starter_kit_save_bed_site(site)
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
