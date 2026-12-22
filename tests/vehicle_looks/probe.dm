// How modular cars and boats are drawn (vehicle_body_art.dm, ships/hull_shape.dm).
// Timers do not run here, so the checks call the refresh a timer would.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_looks_probe/New()
	return
var/looks_failures = 0
var/looks_runtime_error = FALSE
/proc/looks_check(condition, label)
	if (!condition)
		looks_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	looks_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/// Builds a vehicle from a layout heading d, its corner at "at".
/proc/looks_spawn(list/layout, axis_type, tint, turf/at, d)
	var/mx = 1
	var/my = 1
	for (var/c in layout)
		var/list/L = layout[c]
		if (!L || !L.len)
			continue
		var/list/C = splittext(c, ",")
		mx = max(mx, text2num(C[1]))
		my = max(my, text2num(C[2]))
	var/obj/structure/vehicleparts/axis/A = new axis_type(at)
	A.dir = d
	if (tint)
		A.color = tint
	var/list/moves = list()
	for (var/c in layout)
		var/list/L = layout[c]
		if (!L || !L.len)
			continue
		var/list/C = splittext(c, ",")
		var/cx = text2num(C[1]) - 1
		var/cy = text2num(C[2]) - 1
		var/tx = cx
		var/ty = cy
		switch (d)
			if (NORTH)
				tx = mx - 1 - cx
				ty = my - 1 - cy
			if (EAST)
				tx = my - 1 - cy
				ty = cx
			if (WEST)
				tx = cy
				ty = mx - 1 - cx
		var/turf/T = locate(at.x + tx, at.y + ty, 1)
		for (var/p in L)
			var/obj/O = new p(T)
			O.dir = d
			if (istype(O, /obj/structure/vehicleparts/license_plate))
				O.update_icon()
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				F.axis = A
				A.components |= F
				F.anchored = TRUE
			else if (istype(O, /obj/structure/vehicleparts/movement))
				moves += O
	A.check_corners()
	A.loc = get_turf(A.corners[2])
	for (var/obj/structure/vehicleparts/movement/M in moves)
		var/obj/structure/vehicleparts/frame/F = locate() in M.loc
		if (F)
			M.MouseDrop(F)
	A.check_matrix()
	A.invisibility = 101
	for (var/obj/F in A.components)
		F.update_icon()
	A.body_refresh()
	return A

/// Returns the frames of a vehicle that draw no body.
/proc/looks_bare(obj/structure/vehicleparts/axis/A)
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (!F.body_look())
			.++

/proc/looks_scrap(obj/structure/vehicleparts/axis/A)
	for (var/obj/O in A.components.Copy())
		qdel(O)
	qdel(A)

/proc/looks_cars()
	var/list/cars = list(/obj/effects/premadevehicles/asno/piccolino, /obj/effects/premadevehicles/asno/quattroporte, /obj/effects/premadevehicles/ubermacht/erstenklasse, /obj/effects/premadevehicles/smc/falcon, /obj/effects/premadevehicles/smc/wyoming, /obj/effects/premadevehicles/yamasaki/shinobu, /obj/effects/premadevehicles/yamasaki/kazoku, /obj/effects/premadevehicles/car/mercedes, /obj/effects/premadevehicles/car/tigr, /obj/effects/premadevehicles/car/toyota, /obj/effects/premadevehicles/truck/daf, /obj/effects/premadevehicles/truck/kamaz)
	for (var/path in cars)
		var/bad = 0
		var/shapes = list()
		for (var/d in list(NORTH, SOUTH, EAST, WEST))
			var/obj/effects/premadevehicles/P = new path(null, TRUE)
			var/obj/structure/vehicleparts/axis/A = looks_spawn(P.tocreate, P.axis, P.custom_color, locate(10, 10, 1), d)
			bad += looks_bare(A)
			var/list/rows = A.body_grid()
			var/shape = ""
			if (rows)
				for (var/list/row in rows)
					for (var/obj/structure/vehicleparts/frame/F in row)
						var/list/look = F.body_look()
						if (look)
							shape += "[look[1]]:[look[2]];"
							if (!vehicle_body_has(look[1], look[2]))
								bad++
			shapes |= shape
			looks_scrap(A)
		looks_check(!bad, "[path] is drawn as one body in every heading")
		looks_check(length(shapes) == 1, "[path] has the same body whichever way it heads")

	// A car that loses a frame is no longer one body, and gets it back.
	var/obj/effects/premadevehicles/P = new /obj/effects/premadevehicles/smc/falcon(null, TRUE)
	var/obj/structure/vehicleparts/axis/A = looks_spawn(P.tocreate, P.axis, P.custom_color, locate(10, 10, 1), NORTH)
	var/obj/structure/vehicleparts/frame/lost = locate() in A.components
	A.components -= lost
	A.body_refresh()
	looks_check(!A.body_looks, "a car with a frame missing keeps the plain walls")
	A.components += lost
	A.body_refresh()
	looks_check(!looks_bare(A), "a mended car has its body back")
	looks_scrap(A)

/proc/looks_boat(n, l, steel, d)
	var/list/layout = list()
	for (var/x in 1 to n)
		for (var/y in 1 to l)
			layout["[x],[y]"] = list(steel ? /obj/structure/vehicleparts/frame/ship/steel : /obj/structure/vehicleparts/frame/ship)
	return looks_spawn(layout, /obj/structure/vehicleparts/axis/ship, null, locate(10, 10, 1), d)

/proc/looks_hulled(obj/structure/vehicleparts/axis/A)
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (locate(/obj/effect/hull_shape) in F.vis_contents)
			.++

/proc/looks_boats()
	var/list/known = icon_states('icons/obj/vehicles/boat_hulls.dmi')
	// Every deck shape a player can lay asks only for pictures there are.
	var/list/missing = list()
	var/bows = 0
	for (var/n in 1 to 9)
		for (var/step in 0 to min(4, round((n - 1) / 2)))
			for (var/heading in list(NORTH, SOUTH, EAST, WEST))
				var/list/deck = list()
				for (var/x in 1 to n)
					for (var/y in 1 to 5)
						if (y == 5 && (x <= step || x > n - step))
							continue
						switch (heading)
							if (NORTH)
								deck["[x],[y]"] = TRUE
							if (SOUTH)
								deck["[-x],[-y]"] = TRUE
							if (EAST)
								deck["[y],[-x]"] = TRUE
							if (WEST)
								deck["[-y],[x]"] = TRUE
				for (var/at in deck)
					var/list/C = splittext(at, ",")
					for (var/look in list("w", "m"))
						for (var/piece in hull_shape_pieces(deck, text2num(C[1]), text2num(C[2]), heading, look))
							var/state = splittext(piece, "|")[1]
							if (!(state in known))
								missing |= state
							if (findtext(state, "bow") || findtext(state, "blunt"))
								bows++
	looks_check(!missing.len, "every hull piece asked for is in the sheet[missing.len ? ": [jointext(missing, ", ")]" : ""]")
	looks_check(bows > 0, "a deck has a bow")

	var/obj/structure/vehicleparts/axis/A = looks_boat(3, 4, FALSE, NORTH)
	looks_check(looks_hulled(A) == 10, "the tiles round a 3 by 4 deck carry the hull, the two inside do not")
	var/obj/structure/vehicleparts/frame/ship/F = locate() in A.components
	var/list/turfs = list()
	for (var/obj/structure/vehicleparts/frame/ship/S in A.components)
		turfs += S.loc
	for (var/turf/T in turfs)
		looks_check(!(locate(/obj/effect/hull_shape) in T), "no hull object lies on the water") // it must never be clicked or saved
		break
	F.w_left = list("boat_port0", TRUE, TRUE, 20, 30, FALSE, FALSE)
	F.update_icon()
	looks_check(looks_state(F, "boat_port0"), "a boat's side shows whole")
	F.w_left[5] = 0
	F.update_icon()
	looks_check(looks_state(F, "boat_broken"), "a side shot through shows the hole")
	F.axis = null
	A.components -= F
	F.update_icon()
	looks_check(!(locate(/obj/effect/hull_shape) in F.vis_contents), "a frame taken off a boat leaves the hull behind")
	qdel(F)
	looks_scrap(A)

	A = looks_boat(1, 2, TRUE, EAST)
	looks_check(looks_hulled(A) == 2, "a steel boat one tile wide has a hull")
	looks_scrap(A)

/proc/looks_state(atom/A, state)
	for (var/entry in A.overlays)
		var/image/I = entry
		if (I.icon_state == state)
			return TRUE
	return FALSE

/proc/looks_run()
	try
		for (var/turf/T in world)
			T.ChangeTurf(/turf/floor/plating)
		looks_cars()
		looks_boats()
	catch(var/exception/e)
		looks_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = looks_failures, "runtime_error" = looks_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/vehicle_looks_probe
	catch(var/exception/e)
		looks_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		looks_run()
