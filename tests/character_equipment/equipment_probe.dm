// Character equipment record: visible items with their examine text, read without a client.
// python3 tests/ecology_spawning/run_linux.py . tests/character_equipment/equipment_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/equipment_probe_fixture/New()
	// Only initialize dependencies examined by the real proc, not live mob startup.
	gender = MALE
	species = new /datum/species/human
	species.has_limbs = list()
	icon = 'icons/mob/animal.dmi'
	icon_state = "cow"

/obj/map_metadata/equipment_probe_fixture/New()
	map = src

/obj/item/clothing/head/equipment_probe_hat
	name = "felt hat"
	desc = "A soft felt hat with a narrow brim."
	icon = 'icons/mob/animal.dmi'
	icon_state = "cow"

/obj/item/equipment_probe_hidden
	name = "hidden thing"
	icon = 'icons/mob/animal.dmi'
	icon_state = "cow"

/proc/equipment_probe_check(condition, label)
	if (!condition)
		throw EXCEPTION(label)
	world.log << "PASS: [label]"

var/equipment_probe_runtime_error = FALSE
/world/Error(exception/e)
	equipment_probe_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	var/failures = 0
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/obj/map_metadata/equipment_probe_fixture/setup = new(null)
		gender_datums[MALE] = new /datum/gender/male
		var/mob/living/human/equipment_probe_fixture/H = new(locate(3, 3, 1))
		var/list/body = H.character_equipment_body(2)
		equipment_probe_check(body["slot"] == 2 && islist(body["items"]) && !length(body["items"]) && body["hash"], "nothing worn still makes a record, so old gear is cleared")
		H.head = new /obj/item/clothing/head/equipment_probe_hat(H)
		body = H.character_equipment_body(2)
		var/list/items = body["items"]
		equipment_probe_check(items.len == 1, "the worn hat is listed")
		var/list/hat = items[1]
		world.log << "hat: [json_encode(hat)]"
		equipment_probe_check(hat["slot"] == "head" && hat["name"] == "felt hat", "the hat keeps its slot and plain name")
		equipment_probe_check(findtext(hat["text"], "felt hat") && findtext(hat["text"], "A soft felt hat with a narrow brim.") && !findtext(hat["text"], "<") && !findtext(hat["text"], "You look at"), "the hat keeps its plain examine text without the onlooker's own line")
		var/first_hash = body["hash"]
		equipment_probe_check(H.character_equipment_body(2)["hash"] == first_hash, "the same gear gives the same hash, so no new record is written")
		qdel(setup)
	catch(var/exception/e)
		failures++
		world.log << "FAIL: [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = failures, "runtime_error" = equipment_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
