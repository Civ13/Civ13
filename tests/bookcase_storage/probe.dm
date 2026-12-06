// Exercise the bookcase click handler and ordinary held-item transfers.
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

/obj/map_metadata/bookcase_storage_probe/New()
	map = src

var/bookcase_storage_probe_checks = 0
var/bookcase_storage_probe_failures = 0
var/bookcase_storage_probe_runtime_error = FALSE

/proc/bookcase_storage_probe_check(condition, label)
	bookcase_storage_probe_checks++
	if (!condition)
		bookcase_storage_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	bookcase_storage_probe_runtime_error = TRUE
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
		new /obj/map_metadata/bookcase_storage_probe
		var/mob/living/human/H = new(locate(3, 3, 1))
		var/obj/structure/bookcase/shelf = new(locate(3, 4, 1))
		shelf.update_icon()
		var/empty_state = shelf.icon_state
		var/obj/item/weapon/book/B = new
		B.name = "a signed ledger"
		B.author = "A. Reader"
		var/obj/item/kitchen/snack_bowl/bowl = new
		bookcase_storage_probe_check(H.put_in_l_hand(B) && H.put_in_r_hand(bowl), "reader holds ledger and bowl")
		H.hand = TRUE
		B.nodrop = TRUE
		shelf.attackby(B, H)
		bookcase_storage_probe_check(B.loc == H && H.l_hand == B && H.r_hand == bowl, "failed transfer leaves both hands intact")
		bookcase_storage_probe_check(!shelf.contents.len && shelf.icon_state == empty_state, "failed transfer leaves the shelf empty")

		B.nodrop = FALSE
		H.hand = FALSE
		shelf.attackby(B, H)
		bookcase_storage_probe_check(B.loc == shelf && !H.l_hand && H.r_hand == bowl, "storing the ledger clears its own slot and leaves the other item in hand")
		bookcase_storage_probe_check(shelf.contents.len == 1 && shelf.icon_state != empty_state && B.author == "A. Reader" && B.name == "a signed ledger", "shelf changes appearance and contains the original ledger")
	catch(var/exception/e)
		bookcase_storage_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = bookcase_storage_probe_checks, "failures" = bookcase_storage_probe_failures, "runtime_error" = bookcase_storage_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
