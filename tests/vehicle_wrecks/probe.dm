// Wrecks (vehicle_wrecks.dm): a land vehicle cut in two keeps the half on its
// axis, and the half cut off becomes a wreck - a vehicle of its own when its
// frames still fill a rectangle, loose frames when they don't.
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_wrecks_probe/New()
	return
var/wreck_failures = 0
var/wreck_runtime_error = FALSE
/proc/wreck_check(condition, label)
	if (!condition)
		wreck_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wreck_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Lays loose frames over x0..x0+w-1, y0..y0+h-1 and assembles them facing north. Returns the axis.
/proc/wreck_build(x0, y0, w, h)
	for (var/x = x0, x < x0 + w, x++)
		for (var/y = y0, y < y0 + h, y++)
			new /obj/structure/vehicleparts/frame(locate(x, y, 1))
	var/obj/structure/vehicleparts/axis/car/A = new(locate(x0, y0 + h - 1, 1))
	A.name = "test car"
	var/why = A.assemble(NORTH)
	wreck_check(!why, "a [w] by [h] car assembles ([why])")
	return A

/proc/wreck_frame_at(x, y)
	return locate(/obj/structure/vehicleparts/frame) in locate(x, y, 1)

// Destroys the frame at x, y outright, as a second wreck of a broken frame does.
/proc/wreck_destroy(x, y)
	var/obj/structure/vehicleparts/frame/F = wreck_frame_at(x, y)
	var/obj/structure/vehicleparts/axis/A = F.axis
	F.broken = TRUE
	F.Destroy()
	// The probe runs no timer subsystem: run the check frame_lost() queued.
	wreck_check(A.split_pending, "destroying the frame at [x],[y] queues a split check")
	A.split_check()

/proc/wreck_frames_of(obj/structure/vehicleparts/axis/A)
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.axis == A && isturf(F.loc))
			. += F

/proc/wreck_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// A 2 by 5 car, front row at y 7, its axis on the front-left frame (4,7).
	var/obj/structure/vehicleparts/axis/A = wreck_build(4, 3, 2, 5)
	wreck_check(length(wreck_frames_of(A)) == 10 && get_turf(A) == locate(4, 7, 1), "it has ten frames and the axis sits front left")
	var/obj/structure/vehicleparts/movement/W = new /obj/structure/vehicleparts/movement(locate(5, 3, 1))
	W.MouseDrop(wreck_frame_at(5, 3))
	wreck_check((W in A.wheels) && W.axis == A, "a wheel is fitted on the rear right corner")
	var/mob/living/rider = new /mob/living(locate(4, 3, 1))

	// One frame of the middle row gone: the rest still holds together.
	wreck_destroy(5, 5)
	wreck_check(length(wreck_frames_of(A)) == 9, "losing one frame of a row leaves the car whole (frames [length(wreck_frames_of(A))])")
	var/obj/structure/vehicleparts/frame/rear = wreck_frame_at(4, 3)
	wreck_check(rear.axis == A && !rear.wreck_since, "the rear still belongs to the car")

	// The other frame of that row gone: the rear two rows break off.
	wreck_destroy(4, 5)
	wreck_check(length(wreck_frames_of(A)) == 4, "the car keeps its front two rows ([length(wreck_frames_of(A))] frames)")
	var/obj/structure/vehicleparts/axis/wreck = rear.axis
	wreck_check(istype(wreck) && wreck != A && wreck.wreck && wreck.hand_built && length(wreck_frames_of(wreck)) == 4, "the rear 2 by 2 becomes a wrecked vehicle of its own")
	wreck_check(rear.wreck_since > 0 && findtext(rear.wreck_words(), "broke off"), "its frames remember breaking off and say so")
	if (istype(wreck))
		wreck_check(findtext(wreck.name, "wrecked") && get_turf(wreck) == locate(4, 4, 1), "the wreck is named for it and its axis sits on its own front left ([wreck.name])")
		wreck_check(!(W in A.wheels) && W.axis == wreck && (W in wreck.wheels), "the rear wheel goes with the wreck ([W.axis])")
	wreck_check(rider.loc == locate(4, 3, 1), "a rider on the broken-off half stays on it")
	var/clean = TRUE
	for (var/i in 1 to 4)
		var/obj/O = A.corners[i]
		if (!O || !(O in A.components))
			clean = FALSE
	for (var/key in A.matrix)
		var/list/entry = A.matrix[key]
		if (islist(entry) && entry[1] && istype(entry[1], /obj/structure/vehicleparts/frame) && !(entry[1] in A.components))
			clean = FALSE
	wreck_check(clean, "the car's corners and layout only hold its own frames")
	A.add_transporting(FALSE)
	var/carries_wreck = FALSE
	for (var/obj/structure/vehicleparts/frame/F in A.transporting)
		if (F.axis != A)
			carries_wreck = TRUE
	wreck_check(!carries_wreck && !(rider in A.transporting), "the car no longer carries the wreck or its rider")
	qdel(rider)

	// A 2 by 3 car losing its middle row leaves two loose frames.
	var/obj/structure/vehicleparts/axis/B = wreck_build(8, 3, 2, 3)
	wreck_destroy(8, 4)
	wreck_destroy(9, 4)
	var/obj/structure/vehicleparts/frame/L1 = wreck_frame_at(8, 3)
	var/obj/structure/vehicleparts/frame/L2 = wreck_frame_at(9, 3)
	wreck_check(!L1.axis && !L2.axis && L1.wreck_since && L2.wreck_since && length(wreck_frames_of(B)) == 2, "a broken-off row too small for a vehicle stays as loose frames")
	wreck_check(findtext(L1.wreck_words(), "Set an axis"), "a loose wrecked frame says it can be built into a vehicle again")

	// Decay: a wreck past its week off any registered plot falls to scrap.
	var/week = 6048000
	// world.realtime is a float near 2^33, so its steps are about 100 seconds: stamp an hour past the week.
	wreck_check(!L1.wreck_decay_check() && !QDELETED(L1), "a fresh wreck does not decay")
	var/list/plots = map.land_state()
	plots["Probe Faction"] = list("1" = list("Probe yard", 9, 3, 9, 3, 1, 1, 0, 0, "probe"))
	L1.wreck_since = world.realtime - week - 36000
	L2.wreck_since = world.realtime - week - 36000
	var/l1_decayed = L1.wreck_decay_check()
	wreck_check(l1_decayed && QDELETED(L1) && (locate(/obj/item/stack/material/steel) in locate(8, 3, 1)), "a loose wreck left a week off any plot rusts to steel scrap ([l1_decayed] [QDELETED(L1)] [L1.loc])")
	wreck_check(!L2.wreck_decay_check() && isturf(L2.loc) && findtext(L2.wreck_words(), "Set an axis") && !findtext(L2.wreck_words(), "rusts"), "a wreck on a registered plot stays")
	if (istype(wreck))
		for (var/obj/structure/vehicleparts/frame/F in wreck_frames_of(wreck))
			F.wreck_since = world.realtime - week - 36000
		wreck_check(findtext(rear.wreck_words(), "rusts away"), "a wreck off any plot warns it will rust away")
		var/due = rear.wreck_decay_due()
		var/rear_decayed = rear.wreck_decay_check()
		wreck_check(rear_decayed && QDELETED(wreck) && QDELETED(rear), "a wrecked vehicle past its week falls to scrap whole ([due] [rear_decayed] [QDELETED(wreck)] [QDELETED(rear)])")
		wreck_check(isturf(W.loc) && !W.axis, "its wheel is left loose ([W.loc] [W.axis])")
	var/obj/structure/vehicleparts/frame/kept = wreck_frame_at(4, 7)
	kept.wreck_since = world.realtime - week - 36000
	wreck_check(!kept.wreck_decay_check() && kept.axis == A, "a frame of a working vehicle never decays")

	// A boat of ship frames splits the same way, and the cut-off part floats as a wrecked boat.
	for (var/x = 12, x <= 13, x++)
		for (var/y = 2, y <= 6, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
			new /obj/structure/vehicleparts/frame/ship(locate(x, y, 1))
	var/obj/structure/vehicleparts/axis/ship/S = new(locate(12, 6, 1))
	var/boat_why = S.assemble(NORTH)
	wreck_check(!boat_why && length(wreck_frames_of(S)) == 10, "a 2 by 5 boat assembles on the water ([boat_why])")
	wreck_check(S.can_split(), "a boat of ship frames can break into wrecks")
	wreck_destroy(12, 4)
	wreck_destroy(13, 4)
	var/obj/structure/vehicleparts/frame/stern = wreck_frame_at(12, 2)
	var/obj/structure/vehicleparts/axis/boat_wreck = stern.axis
	wreck_check(length(wreck_frames_of(S)) == 4 && istype(boat_wreck, /obj/structure/vehicleparts/axis/ship) && boat_wreck != S && boat_wreck.wreck, "the cut-off stern floats as a wrecked boat of its own ([boat_wreck])")

	// Submarines keep their own damage rules.
	var/obj/structure/vehicleparts/axis/ship/submarine/sub = new(locate(1, 1, 1))
	wreck_check(!sub.can_split(), "submarines do not break into wrecks")
	qdel(sub)

/proc/wreck_run()
	try
		wreck_checks()
	catch(var/exception/e)
		wreck_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wreck_failures, "runtime_error" = wreck_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_wrecks_probe
	catch(var/exception/e)
		wreck_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		wreck_run()
