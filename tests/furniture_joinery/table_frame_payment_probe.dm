// Native timed table-frame completion: the surface has to be paid for.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/table_frame_payment_probe/New()
	map = src

/mob/living/human/table_frame_payment_probe/New()
	icon_update = FALSE

var/table_frame_payment_failures = 0
var/table_frame_payment_runtime_error = FALSE

/proc/table_frame_payment_check(condition, label)
	if (!condition)
		table_frame_payment_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	table_frame_payment_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/table_frame_payment_probe
		populate_material_list()
		table_frame_payment_case(2, /obj/structure/table_frame, /obj/item/stack/material/iron, /obj/structure/table, "iron")
		table_frame_payment_case(5, /obj/structure/table_frame, /obj/item/stack/material/glass, /obj/structure/table/glass, "glass")
		table_frame_payment_case(8, /obj/structure/table_frame/wood, /obj/item/stack/material/wood, /obj/structure/table/wood, "wood")
	catch(var/exception/e)
		table_frame_payment_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = table_frame_payment_failures, "runtime_error" = table_frame_payment_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/table_frame_payment_case(x, frame_type, stock_type, table_type, label)
	var/turf/site = locate(x, 4, 1)
	var/mob/living/human/table_frame_payment_probe/H = new(locate(x, 3, 1))
	H.hand = TRUE
	var/obj/structure/table_frame/F = new frame_type(site)
	var/obj/item/stack/material/stock = new stock_type(H, 2, FALSE)
	H.l_hand = stock
	var/list/receipt = list()
	spawn(1)
		// Model the source stack no longer being able to cover the debit.
		// Leave it selected so the generic hand-change guard cannot mask the check.
		receipt["in_progress"] = !H.may_do_after
		stock.amount = 0
	F.attackby(stock, H)
	table_frame_payment_check(receipt["in_progress"], "[label] stock changes during the real timed action")
	table_frame_payment_check(!QDELETED(F) && F.loc == site && !(locate(table_type) in site), "[label] frame remains if its surface cannot be paid for")

	if (QDELETED(F))
		site = locate(x, 2, 1)
		F = new frame_type(site)
	stock.amount = 2
	F.attackby(stock, H)
	table_frame_payment_check(QDELETED(F) && stock.amount == 1 && (locate(table_type) in site), "one paid [label] sheet or log finishes exactly one frame")
