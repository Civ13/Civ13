// Exercise paper bin pickup with full and free hands.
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

/obj/map_metadata/paper_bin_probe/New()
	map = src

var/paper_bin_probe_checks = 0
var/paper_bin_probe_failures = 0
var/paper_bin_probe_runtime_error = FALSE

/proc/paper_bin_probe_check(condition, label)
	paper_bin_probe_checks++
	if (!condition)
		paper_bin_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	paper_bin_probe_runtime_error = TRUE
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
		new /obj/map_metadata/paper_bin_probe
		var/mob/living/human/reader = new(locate(3, 2, 1))
		var/turf/T = get_turf(reader)
		var/obj/item/weapon/paper_bin/empty/bin = new(T)
		var/obj/item/weapon/paper/note = new
		note.name = "a signed note"
		bin.add(note)
		var/obj/item/kitchen/snack_bowl/left = new
		var/obj/item/kitchen/snack_bowl/right = new
		paper_bin_probe_check(reader.put_in_l_hand(left) && reader.put_in_r_hand(right), "reader starts with both hands full")
		bin.attack_hand(reader)
		paper_bin_probe_check(bin.amount == 1 && note.loc == bin && bin.papers.len == 1, "taking with full hands leaves the signed note in the bin")
		paper_bin_probe_check(reader.l_hand == left && reader.r_hand == right, "the refusal leaves both held items alone")
		reader.drop_from_inventory(right)
		bin.attack_hand(reader)
		paper_bin_probe_check(reader.r_hand == note && note.loc == reader, "a free hand receives the original note")
		paper_bin_probe_check(bin.amount == 0 && !bin.papers.len && bin.icon_state == "paper_bin0", "taking the last sheet empties the bin and updates its sprite")
		reader.drop_from_inventory(reader.r_hand)
		var/obj/item/weapon/paper_bin/fresh = new(T)
		fresh.attack_hand(reader)
		var/obj/item/weapon/paper/blank = reader.r_hand
		paper_bin_probe_check(istype(blank) && blank.loc == reader && fresh.amount == 29, "an ordinary stocked bin gives one blank sheet")
	catch(var/exception/e)
		paper_bin_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = paper_bin_probe_checks, "failures" = paper_bin_probe_failures, "runtime_error" = paper_bin_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
