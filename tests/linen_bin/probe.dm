// Run: python3 tests/ecology_spawning/run_linux.py . tests/linen_bin/probe.dm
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

/mob/living/human/linen_bin_probe/New()
	icon_update = FALSE
	return

var/linen_bin_failures = 0
var/linen_bin_runtime_error = FALSE

/proc/linen_bin_check(condition, label)
	if (!condition)
		linen_bin_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	linen_bin_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		populate_material_list()
		var/turf/spot = locate(1, 1, 1)
		var/mob/living/human/linen_bin_probe/H = new(spot)
		var/obj/structure/bedsheetbin/B = new(locate(2, 1, 1))
		H.hand = TRUE
		var/obj/item/weapon/bedsheet/stuck_sheet = new(H)
		H.l_hand = stuck_sheet
		stuck_sheet.nodrop = TRUE
		B.attackby(stuck_sheet, H)
		linen_bin_check(stuck_sheet.loc == H && H.l_hand == stuck_sheet && B.amount == 20 && !B.sheets.len, "a sheet the character cannot drop stays in their hand without changing the count")

		var/obj/structure/bedsheetbin/second_bin = new(locate(2, 2, 1))
		var/obj/item/stuck_item = new(H)
		H.l_hand = stuck_item
		stuck_item.w_class = ITEM_SIZE_SMALL
		stuck_item.nodrop = TRUE
		second_bin.attackby(stuck_item, H)
		linen_bin_check(stuck_item.loc == H && H.l_hand == stuck_item && !second_bin.hidden, "an item the character cannot drop is not hidden among sheets")

		var/obj/item/weapon/bedsheet/blue/clean_sheet = new(H)
		H.l_hand = clean_sheet
		second_bin.attackby(clean_sheet, H)
		linen_bin_check(clean_sheet.loc == second_bin && !H.l_hand && second_bin.sheets.len == 1 && second_bin.amount == 21, "a normal sheet is stored and counted once")
		second_bin.attack_hand(H)
		linen_bin_check(clean_sheet.loc != second_bin && second_bin.amount == 20 && !second_bin.sheets.len, "taking the sheet returns the same object")
	catch(var/exception/e)
		linen_bin_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("failures" = linen_bin_failures, "runtime_error" = linen_bin_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
