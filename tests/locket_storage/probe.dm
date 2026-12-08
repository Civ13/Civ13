// Run: python3 tests/ecology_spawning/run_linux.py . tests/locket_storage/probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 3
	maxy = 2
	maxz = 1
	turf = /turf
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/locket_storage_probe/New()
	icon_update = FALSE
	return

var/locket_storage_failures = 0
var/locket_storage_runtime_error = FALSE

/proc/locket_storage_check(condition, label)
	if (!condition)
		locket_storage_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	locket_storage_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		var/turf/spot = locate(1, 1, 1)
		var/mob/living/human/locket_storage_probe/H = new(spot)
		var/obj/item/clothing/accessory/locket/L = new(H)
		H.hand = TRUE
		H.l_hand = L
		L.attack_self(H)
		locket_storage_check(L.open, "the locket opens even without an alternate sprite")
		var/obj/item/weapon/paper/note = new(H)
		H.r_hand = note
		L.attackby(note, H)
		locket_storage_check(H.l_hand == L && L.loc == H, "inserting from the other hand does not drop the locket")
		locket_storage_check(!H.r_hand && note.loc == L && L.held == note, "insertion clears only the transferred paper's hand slot")
		L.attack_self(H)
		L.attack_self(H)
		locket_storage_check(note.loc == spot && !L.held, "reopening returns the same note and clears the locket")
		var/obj/item/weapon/paper/stuck = new(H)
		stuck.nodrop = TRUE
		H.hand = FALSE
		H.r_hand = stuck
		var/obj/item/clothing/accessory/locket/stuck_test = new(spot)
		stuck_test.attack_self(H)
		stuck_test.attackby(stuck, H)
		locket_storage_check(H.r_hand == stuck && stuck.loc == H && !stuck_test.held, "paper that cannot be dropped stays in the hand")

		var/mob/living/human/locket_storage_probe/other = new(spot)
		other.hand = FALSE
		var/obj/item/clothing/accessory/locket/other_locket = new(spot)
		other_locket.attack_self(other)
		var/obj/item/weapon/paper/written = new(other)
		other.r_hand = written
		other_locket.attackby(written, other)
		locket_storage_check(!other.r_hand && written.loc == other_locket && other_locket.held == written, "ordinary active-hand insertion stores exactly that note")
		var/obj/item/weapon/paper/second = new(other)
		other.r_hand = second
		other_locket.attackby(second, other)
		locket_storage_check(second.loc == other && other.r_hand == second && other_locket.held == written, "a second note leaves both items where they were")

		var/obj/item/weapon/paper/on_floor = new(spot)
		var/obj/item/clothing/accessory/locket/floor_test = new(spot)
		floor_test.attack_self(other)
		floor_test.attackby(on_floor, other)
		locket_storage_check(on_floor.loc == spot && other.r_hand == second && !floor_test.held, "a note not held by this character is not moved")
	catch(var/exception/e)
		locket_storage_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = locket_storage_failures, "runtime_error" = locket_storage_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
