/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/fax_probe/New()
	return

/mob/living/human/fax_probe/update_icons()
	return

// Cable power has its own tests; the probe switches power directly.
/obj/structure/fax_machine/fax_probe
	var/probe_power = TRUE

/obj/structure/fax_machine/fax_probe/fax_powered()
	return probe_power && !QDELETED(src) && anchored && isturf(loc)

var/fax_probe_failures = 0
var/fax_probe_runtime = FALSE

/proc/fax_probe_check(condition, label)
	if (!condition)
		fax_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	fax_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		fax_probe_run()
	catch (var/exception/e)
		fax_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fax_probe_failures, "runtime_error" = fax_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/fax_probe_blank(turf/T)
	return new /obj/item/weapon/paper(T)

/proc/fax_probe_sheets(turf/T)
	var/list/sheets = list()
	for (var/obj/item/weapon/paper/P in T)
		sheets += P
	return sheets

/proc/fax_probe_run()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	for (var/x = 5, x <= 50, x += 3)
		new /obj/structure/phoneline(locate(x, 5, 1))
	var/obj/structure/fax_machine/fax_probe/A = new(locate(4, 6, 1))
	var/obj/structure/fax_machine/fax_probe/B = new(locate(51, 6, 1))
	var/obj/structure/fax_machine/fax_probe/far = new(locate(30, 11, 1))
	fax_probe_check(A.fax_number >= 1000 && A.fax_number <= 9999, "a new fax machine gets a four-digit number")
	A.fax_number = 1111
	B.fax_number = 2222
	far.fax_number = 3333
	fax_probe_check(A.line_machine(2222) == B && !A.line_machine(3333) && !A.line_machine(1111), "dialling finds machines on the same line only, never itself")

	var/mob/living/human/fax_probe/H = new(locate(4, 7, 1))
	fax_probe_check(B.load_paper(fax_probe_blank(B.loc), H) && B.paper_sheets == 1, "a blank sheet loads into the tray")
	var/obj/item/weapon/paper/original = new(locate(4, 7, 1))
	original.info = "Grain shipment arrives Monday."
	original.name = "shipping note"
	var/list/snapshot = paper_document_copy_snapshot(original)
	fax_probe_check(snapshot, "a plain written page can be scanned")
	fax_probe_check(B.receive_fax(snapshot, 1111) == "printed" && B.paper_sheets == 0, "a powered machine with paper prints and uses a sheet")
	var/list/printed = fax_probe_sheets(B.loc)
	var/obj/item/weapon/paper/copy = printed.len ? printed[1] : null
	fax_probe_check(copy && copy != original && findtext(copy.info, "Grain shipment arrives Monday") && copy.name == "fax: shipping note", "the copy carries the page text and a fax name")
	fax_probe_check(!QDELETED(original) && original.loc == locate(4, 7, 1), "the original stays with the sender")
	fax_probe_check(B.receive_fax(snapshot, 1111) == "no paper", "an empty tray reports out of paper")
	B.probe_power = FALSE
	B.paper_sheets = 1
	fax_probe_check(B.receive_fax(snapshot, 1111) == "no answer" && B.paper_sheets == 1, "an unpowered machine does not answer or use paper")
	B.probe_power = TRUE
	original.info = "Changed after scanning."
	fax_probe_check(B.receive_fax(snapshot, 1111) == "no answer" && B.paper_sheets == 1, "a page changed after scanning is not sent")

	var/turf/home = get_turf(B)
	var/savefile/F = new("fax-test.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = home.z
	B.busy = TRUE
	B.animate_fax("fax_receiving")
	fax_probe_check(B.icon_state == "fax_receiving", "the live fax is animated when it is saved")
	var/ref = map_storage.BuildVarDirectory(F, B, 1)
	fax_probe_check(ref, "the real exporter saves a fax machine")
	if (!ref)
		return
	F.Flush()
	qdel(B)
	map_storage.clear_bookkeeping()
	var/savefile/restored = new("fax-test.sav")
	var/obj/structure/fax_machine/fax_probe/R = map_storage.Load_Entry(restored, ref, starting_loc = home)
	R?.after_load()
	fax_probe_check(R && R.fax_number == 2222 && R.paper_sheets == 1 && !R.busy, "number and paper survive save and load; the busy flag does not")
	fax_probe_check(R?.icon_state == "fax_paper" && !R.animation_until, "a loaded fax with paper displays its idle tray, not an old animation")
	if (!R)
		return

	// Older saves can have the sending sprite and an empty paper tray.
	restored.cd = map_storage.entry_path(restored, ref)
	restored["icon_state"] << "fax_sending"
	restored["paper_sheets"] << 0
	map_storage.clear_bookkeeping()
	var/obj/structure/fax_machine/fax_probe/empty = map_storage.Load_Entry(restored, ref, starting_loc = locate(53, 6, 1))
	empty?.after_load()
	fax_probe_check(empty && empty.icon_state == "fax" && !empty.paper_sheets, "a loaded empty fax displays the empty idle sprite")
