// Run with tests/ecology_spawning/run_linux.py . tests/job_loadouts/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/civilian_loadouts_probe/New()
	return
var/civilian_loadout_failures = 0
var/civilian_loadout_runtime_error = FALSE
/proc/civilian_loadout_check(condition, label)
	if (!condition)
		civilian_loadout_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	civilian_loadout_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/civilian_loadouts_probe
		civilian_loadout_checks()
	catch(var/exception/e)
		civilian_loadout_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = civilian_loadout_failures, "runtime_error" = civilian_loadout_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/civilian_loadout_checks()
	var/turf/T = locate(4, 4, 1)
	for (var/medic_type in list(/datum/job/british/civilian/medic, /datum/job/french/civilian/medic, /datum/job/spanish/civilian/medic, /datum/job/portuguese/civilian/medic))
		var/mob/living/human/medic = new(T)
		var/datum/job/job = new medic_type
		job.equip(medic)
		civilian_loadout_check(istype(medic.l_store, /obj/item/weapon/doctor_handbook), "[medic_type] keeps the handbook")
		civilian_loadout_check(istype(medic.r_store, /obj/item/stack/money/real), "[medic_type] keeps the real")
	var/mob/living/human/teller = new(T)
	var/datum/job/civilian/bank_teller_pioneer/bank_job = new
	bank_job.equip(teller)
	civilian_loadout_check(istype(teller.l_store, /obj/item/stack/money/real/twenty), "teller keeps the reales")
	civilian_loadout_check(istype(teller.r_store, /obj/item/weapon/key/civ/hall), "teller keeps the hall key")
	civilian_loadout_check(istype(teller.r_hand, /obj/item/stack/money/dollar/five), "teller keeps the dollars")
	var/mob/living/human/rancher = new(T)
	var/datum/job/civilian/townrancher/ranch_job = new
	ranch_job.equip(rancher)
	civilian_loadout_check(istype(rancher.l_hand, /obj/item/weapon/plough), "rancher keeps the plough")
	civilian_loadout_check(istype(rancher.r_hand, /obj/item/weapon/gun/projectile/revolver/peacemaker), "rancher keeps the revolver")
