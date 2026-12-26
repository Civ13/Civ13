// How modular vehicles are drawn (vehicle_body_art.dm, vehicle_armour_art.dm,
// aircraft/aircraft_skin.dm, ships/hull_shape.dm).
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

/// Clears a vehicle and what stood in it away, all but keep.
/proc/looks_scrap(obj/structure/vehicleparts/axis/A, obj/keep)
	var/list/tiles = list()
	for (var/obj/O in A.components)
		tiles |= O.loc
	for (var/obj/O in A.components.Copy())
		qdel(O)
	qdel(A)
	// What stood in it, such as a bus's stairs.
	for (var/turf/T in tiles)
		for (var/obj/O in T)
			if (O != keep)
				qdel(O)

/proc/looks_cars()
	var/list/cars = list(/obj/effects/premadevehicles/asno/piccolino, /obj/effects/premadevehicles/asno/quattroporte, /obj/effects/premadevehicles/ubermacht/erstenklasse, /obj/effects/premadevehicles/smc/falcon, /obj/effects/premadevehicles/smc/wyoming, /obj/effects/premadevehicles/yamasaki/shinobu, /obj/effects/premadevehicles/yamasaki/kazoku, /obj/effects/premadevehicles/car/mercedes, /obj/effects/premadevehicles/car/tigr, /obj/effects/premadevehicles/car/toyota, /obj/effects/premadevehicles/truck/daf, /obj/effects/premadevehicles/truck/kamaz, /obj/effects/premadevehicles/isuzu/type94, /obj/effects/premadevehicles/kurogane/type95, /obj/effects/premadevehicles/rover/open, /obj/effects/premadevehicles/rover/sealed, /obj/effects/premadevehicles/traction_engine, /obj/effects/premadevehicles/bus/doubledecker, /obj/effects/premadevehicles/bus/doubledecker/covered)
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

/// Returns the vehicle a works builds from this path, heading d.
/proc/looks_works(path, d)
	var/obj/effects/premadevehicles/P = new path(null, TRUE)
	return looks_spawn(P.tocreate, P.axis, P.custom_color, locate(10, 10, 1), d)

/// Returns the states of sheet as a lookup list.
/proc/looks_states(sheet)
	. = list()
	for (var/state in icon_states(sheet))
		.[state] = TRUE

/mob/living/human/looks_probe/New(turf/T)
	loc = T

/mob/living/human/looks_probe/Destroy()
	return QDEL_HINT_LETMELIVE

// Buses, special trucks, rovers and the traction engine.
/proc/looks_specials()
	var/list/makes = list(/obj/effects/premadevehicles/isuzu/type94 = "isuzu", /obj/effects/premadevehicles/kurogane/type95 = "kurogane", /obj/effects/premadevehicles/rover/open = "rover", /obj/effects/premadevehicles/rover/sealed = "rover", /obj/effects/premadevehicles/rover/lodge = "lodge", /obj/effects/premadevehicles/smc/wyoming = "wyoming", /obj/effects/premadevehicles/traction_engine = "traction", /obj/effects/premadevehicles/bus/doubledecker = "bus")
	for (var/path in makes)
		var/obj/structure/vehicleparts/axis/A = looks_works(path, SOUTH)
		var/obj/structure/vehicleparts/frame/F = locate() in A.components
		var/list/look = F.body_look()
		looks_check(look && look[1] == makes[path], "[path] is drawn as [makes[path]]")
		looks_scrap(A)

	// A project in the workshop shows the same body.
	var/obj/effects/premadevehicles/plan = new /obj/effects/premadevehicles/traction_engine(null, TRUE)
	var/list/planned = vehicle_project_body_plan(plan.tocreate, "traction")
	var/list/first = planned ? planned[planned[1]] : null
	looks_check(planned && planned.len == 6 && first[1] == "traction" && length(vehicle_project_body_images(first, "#ffffff")) == 4, "a traction engine being built shows her own body")

	var/obj/structure/vehicleparts/axis/A = looks_works(/obj/effects/premadevehicles/traction_engine, WEST)
	var/list/sheet = looks_states('icons/obj/vehicles/car_bodies/traction_open.dmi')
	var/bad = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		var/list/look = F.body_look()
		for (var/part in list("fp", "ft", "p", "t"))
			if (!sheet["[look[2]]_[part]"] || !looks_state(F, "[look[2]]_[part]"))
				bad++
		if (F.icon_state != "")
			bad++
	looks_check(!bad, "a traction engine draws her own plates and wheels in place of the square frames")
	var/obj/structure/bed/chair/seat = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		seat = seat || locate(/obj/structure/bed/chair) in F.loc
	looks_check(seat.pixel_y > initial(seat.pixel_y), "her driver sits up over the back wheels")
	looks_scrap(A, seat)
	seat.fit_airframe()
	looks_check(seat.pixel_y == initial(seat.pixel_y), "a seat off her is back at its own height")
	qdel(seat)

	A = looks_works(/obj/effects/premadevehicles/bus/doubledecker/covered, EAST)
	bad = 0
	var/stairs = 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		var/image/cover = F.deck_cover_image()
		if (!cover || cover.icon != 'icons/obj/vehicles/car_bodies/bus_cover.dmi' || cover.layer <= F.roof.layer || cover.pixel_z <= 0)
			bad++
		var/list/look = F.body_look()
		if (copytext(look[2], 6) == "s" && (locate(/obj/structure/vehicle_stairs) in F.loc))
			stairs++
	looks_check(!bad, "a covered bus has her upper storey over her riders")
	looks_check(stairs == 1, "the stairs come up through the upper deck")
	// Someone up there sees the deck, someone below sees the seats, and neither sees the cover.
	var/obj/structure/vehicleparts/frame/under = locate() in A.components
	var/mob/living/human/looks_probe/H = new(under.loc)
	var/list/seen = list()
	H.sync_vehicle_roofs(seen, null, H.loc, 5)
	looks_check(!(under.roof in seen) && !(under.deck_cover_image() in seen), "a passenger below sees no roof")
	H.vehicle_deck = under
	seen = list()
	H.sync_vehicle_roofs(seen, null, H.loc, 5)
	looks_check((under.roof in seen) && !(under.deck_cover_image() in seen), "a rider upstairs sees the deck they stand on")
	H.vehicle_deck = null
	H.loc = null
	looks_scrap(A)

// Tanks, carriers and half-tracks.
/proc/looks_tanks()
	var/list/sheets = list()
	for (var/path in subtypesof(/obj/effects/premadevehicles/tank) + subtypesof(/obj/effects/premadevehicles/apc))
		var/bad = 0
		var/list/shapes = list()
		for (var/d in list(NORTH, SOUTH, EAST, WEST))
			var/obj/structure/vehicleparts/axis/A = looks_works(path, d)
			bad += looks_bare(A)
			var/shape = ""
			for (var/list/row in A.body_grid())
				for (var/obj/structure/vehicleparts/frame/F in row)
					var/list/look = F.body_look()
					if (!look)
						continue
					shape += "[look[1]]:[look[2]];"
					if (!sheets[look[1]])
						sheets[look[1]] = list(looks_states(vehicle_hull_sheet(look[1], FALSE)), looks_states(vehicle_hull_sheet(look[1], TRUE)))
					var/list/closed = sheets[look[1]][1]
					var/list/open = sheets[look[1]][2]
					var/place = "[copytext(look[2], 1, 5)]w"
					var/list/inside = list("p", "t", "f", "fx")
					if (copytext(look[2], 4, 5) != "m")
						inside += list("k", "km", "kx")
						if (!closed["[copytext(look[2], 1, 5)]o_p"])
							bad++
					for (var/part in inside)
						if (!open["[place]_[part]"])
							bad++
					if (!closed["[look[2]]_p"] || !closed["[look[2]]_t"])
						bad++
			shapes |= shape
			looks_scrap(A)
		looks_check(!bad, "[path] is drawn as one hull in every heading")
		looks_check(length(shapes) == 1, "[path] has the same hull whichever way it heads")

	var/obj/structure/vehicleparts/axis/A = looks_works(/obj/effects/premadevehicles/tank/t34, NORTH)
	A.hull_run(TRUE)
	looks_check(looks_ending(A, "_km"), "a moving tank's tracks run")
	A.hull_run(FALSE)
	looks_check(!looks_ending(A, "_km") && looks_ending(A, "_k"), "a stopped tank's tracks stand still")
	// The brakes and a driver who leaves the wheel only clear moving; the loop sees it.
	A.hull_run(TRUE)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		F.update_icon()
	A.moving = FALSE
	A.movementloop()
	looks_check(!looks_ending(A, "_km"), "a tank braked to a stop has still tracks")
	// A seat by the near wall is drawn higher, but a turret places its own crew.
	var/obj/structure/vehicleparts/frame/near = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (vehicle_body_seat_lift(F.body_look(), F.dir) > 0)
			near = F
			break
	if (near)
		var/obj/structure/turret/gun = new(near.loc)
		for (var/path in list(/obj/structure/bed/chair/gunner, /obj/structure/bed/chair/loader, /obj/structure/bed/chair/commander))
			var/obj/structure/bed/chair/gunner/seat = new path(near.loc)
			seat.fit_airframe()
			looks_check(seat.pixel_y > initial(seat.pixel_y), "a loose [seat] is drawn higher by the near wall")
			seat.setup(gun)
			var/at = "[seat.pixel_x],[seat.pixel_y]"
			seat.fit_airframe()
			looks_check("[seat.pixel_x],[seat.pixel_y]" == at, "the turret keeps its [seat] in place")
			qdel(seat)
		qdel(gun)
	else
		looks_check(FALSE, "a tank has a near wall")
	// Her driver goes up and down with the seat as she comes round, and shows neither feet nor head past her hull.
	var/obj/structure/bed/chair/drivers/tank/wheel_seat = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		wheel_seat = wheel_seat || locate(/obj/structure/bed/chair/drivers/tank) in F.loc
	var/mob/living/human/looks_probe/driver = new(wheel_seat.loc)
	SET_LAZY_ON(wheel_seat, buckled_mob, driver)
	SET_LAZY_ON(driver, buckled, wheel_seat)
	var/list/heights = list()
	var/together = TRUE
	for (var/k in 1 to 4)
		A.do_matrix(A.dir, turn(A.dir, 90), "left")
		var/obj/structure/vehicleparts/frame/under = locate() in wheel_seat.loc
		heights["[vehicle_body_seat_lift(under.body_look(), under.dir)]"] = TRUE
		if (driver.pixel_y != wheel_seat.pixel_y || wheel_seat.pixel_y != initial(wheel_seat.pixel_y) + vehicle_body_seat_lift(under.body_look(), under.dir))
			together = FALSE
	looks_check(together && heights["6"] && heights["-8"], "a driver stays in the seat, up by the near wall and down by the far one, as the tank comes round ([json_encode(heights)])")
	SET_LAZY_ON(wheel_seat, buckled_mob, null)
	SET_LAZY_ON(driver, buckled, null)
	wheel_seat.airframe_shifted = TRUE
	wheel_seat.airframe_unfit()
	driver.loc = null // or the next vehicle built here runs them over
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.mwheel)
			F.mwheel.broken = TRUE
			F.update_icon()
			looks_check(looks_ending(A, "_kx"), "a thrown track shows")
			break
	// Plates taken off leave the frames as they were.
	var/obj/structure/vehicleparts/frame/lost = locate() in A.components
	A.components -= lost
	A.body_refresh()
	var/obj/structure/vehicleparts/frame/left = locate() in A.components
	looks_check(!A.body_looks && left.icon_state != "", "a tank with a frame missing has her plain floor and walls")
	A.components += lost
	looks_scrap(A)

/// Returns TRUE when a frame of A draws a state ending so.
/proc/looks_ending(obj/structure/vehicleparts/axis/A, ending)
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/entry in F.overlays)
			var/image/I = entry
			if (copytext("[I.icon_state]", -length(ending)) == ending)
				return TRUE
	return FALSE

// Every plane of the hangar.
/proc/looks_planes()
	var/list/want = list("Glider" = "glider", "Twin-engine plane" = "twin", "Jet fighter" = "jet", "Heavy bomber" = "bomber", "Medium bomber" = "bomber", "Troop transport" = "", "Light plane" = "")
	for (var/model in aircraft_models())
		var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model(model, locate(10, 10, 1))
		if (!A)
			looks_check(FALSE, "[model] is built")
			continue
		var/list/missing = list()
		for (var/turn in 1 to 4)
			for (var/obj/structure/vehicleparts/frame/car/aircraft/F in A.components)
				F.update_icon()
				var/list/known = looks_states(F.icon)
				var/state = F.skin_state()
				if (!known[state])
					missing |= state
				if (F.roof && F.roof.icon_state != "" && F.roof.icon_state != state)
					missing |= "roof [F.roof.icon_state]"
			A.do_matrix(A.dir, turn(A.dir, 90), "left")
		looks_check(!missing.len, "every section of the [model] has a picture[missing.len ? ": [jointext(missing, ", ")]" : ""]")
		if (!isnull(want[model]))
			looks_check(A.airframe_look() == want[model], "the [model] is drawn as [want[model] || "a plain plane"]")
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
	looks_boat_turns()

/// The hull under F as text: every piece's picture, facing and place.
/proc/looks_hull_key(atom/movable/F)
	. = ""
	for (var/obj/effect/hull_shape/H in F.vis_contents)
		for (var/entry in H.overlays)
			var/image/I = entry
			var/matrix/M = I.transform
			. += "[I.icon_state]|[I.dir]|[M ? "[M.c],[M.f]" : "0,0"];"

// A boat is drawn turned while she steers and while a quarter turn swings round: her hull goes with her deck.
/proc/looks_boat_turns()
	var/obj/structure/vehicleparts/axis/A = looks_boat(3, 4, FALSE, NORTH)
	for (var/turf/W in block(locate(4, 4, 1), locate(18, 18, 1)))
		W.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	A.check_corners()
	A.check_matrix()
	A.do_matrix(NORTH, WEST, "left")
	looks_check(A.dir == WEST, "the boat makes a quarter turn")
	var/list/deck = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		deck["[F.x],[F.y]"] = F
	var/wrong = 0
	for (var/at in deck)
		var/obj/structure/vehicleparts/frame/F = deck[at]
		var/list/pieces = hull_shape_pieces(deck, F.x, F.y, WEST, "w")
		var/obj/effect/hull_shape/want = pieces.len ? hull_shape_effect(pieces) : null
		if (want ? !(want in F.vis_contents) : length(F.vis_contents))
			wrong++
	looks_check(!wrong, "her hull is drawn for the new heading before the turn starts to swing")
	var/list/drawn = A.body_looks
	A.body_looks = list("kept")
	A.body_count = -1
	A.body_refresh_due()
	looks_check(A.body_count == -1, "the wait that the turn overtook draws nothing more")
	A.body_looks = drawn
	A.body_count = A.components.len
	looks_scrap(A)
	for (var/turf/W in block(locate(4, 4, 1), locate(18, 18, 1)))
		W.ChangeTurf(/turf/floor/plating)

	// A hull the players build: her floors keep their facing, so the hull comes round by itself.
	var/list/T = list()
	for (var/x in 20 to 22)
		for (var/y in 10 to 13)
			T += locate(x, y, 1)
			new /obj/covers/wood(locate(x, y, 1))
	var/datum/craft_body/built/B = new
	B.adopt(T, locate(21, 11, 1), NORTH)
	B.hull_shape_refresh()
	var/obj/covers/C = locate(/obj/covers/wood) in locate(20, 13, 1)
	looks_check(findtext(looks_hull_key(C), "w_bow3_1"), "a built hull has a bow")
	B.dir = WEST
	B.hull_shape_turn(4)
	var/key = looks_hull_key(C)
	looks_check(!findtext(key, "w_bow3_1|1"), "a built hull is drawn for her new heading at once")
	turn_swing(C, 21, 11.5, 90, 3, TRUE, 4, FALSE, 0, TRUE)
	var/obj/effect/hull_shape/swinging/S = locate() in C.vis_contents
	looks_check(!!S && (S.appearance_flags & RESET_TRANSFORM), "her hull comes round by itself while the turn is drawn")
	looks_check(looks_hull_key(C) == key, "with the same pieces")
	B.hull_shape_refresh()
	looks_check(S in C.vis_contents, "nothing redraws the hull in the middle of a turn")
	sleep(8)
	B.hull_shape_refresh() // the timers stand still in this probe
	looks_check(!(locate(/obj/effect/hull_shape/swinging) in C.vis_contents) && looks_hull_key(C) == key, "it goes back on the floors once she is round")
	for (var/turf/at in T)
		for (var/obj/covers/O in at)
			qdel(O)

// ---- In a view that is turned (naval/sea_view.dm, free_view/) and on a vehicle that leans ----

/// Adds to bad every picture in pieces that would leave its place: off is the pixel_w of what they lie on.
/proc/looks_loose(list/pieces, off, list/bad)
	for (var/entry in pieces)
		var/image/I = entry
		var/matrix/M = I.transform
		var/wide = 32
		if (I.icon)
			var/icon/sheet = icon(I.icon)
			wide = sheet.Width()
		// A pixel offset stays behind when the vehicle leans, one in a transform when the view turns.
		if ((M && (M.c || M.f)) || I.pixel_x || I.pixel_y || (I.icon && I.pixel_w + off != (32 - wide) / 2))
			bad |= "[I.icon] [I.icon_state] [I.pixel_x] [I.pixel_w]+[off] [wide]"

/proc/looks_holds(obj/structure/vehicleparts/axis/A, label)
	var/list/bad = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.pixel_x || F.pixel_y)
			bad |= "[F.type]"
		looks_loose(F.overlays, F.pixel_w, bad)
		if (F.roof)
			looks_loose(list(F.roof), F.pixel_w, bad)
			looks_loose(F.roof.overlays, F.pixel_w + F.roof.pixel_w, bad)
		for (var/obj/effect/hull_shape/H in F.vis_contents)
			looks_loose(H.overlays, 0, bad)
		var/image/cover = F.deck_cover_image()
		if (cover)
			looks_check(cover.pixel_z > 0 && !cover.pixel_x && !cover.pixel_y, "an upper deck's roof stands up the screen")
		for (var/obj/structure/turret/T in F.loc)
			looks_loose(list(T.turret_image, T.turret_roof_image), 0, bad)
	looks_check(!bad.len, "nothing on [label] leaves its place in a turned view or a lean[bad.len ? ": [jointext(bad, ", ")]" : ""]")

/proc/looks_turned()
	for (var/path in list(/obj/effects/premadevehicles/smc/falcon, /obj/effects/premadevehicles/car/tigr, /obj/effects/premadevehicles/bus/doubledecker/covered, /obj/effects/premadevehicles/traction_engine, /obj/effects/premadevehicles/tank/t34, /obj/effects/premadevehicles/tank/t55, /obj/effects/premadevehicles/apc/halftrack, /obj/effects/premadevehicles/apc/m113))
		var/obj/structure/vehicleparts/axis/A = looks_works(path, EAST)
		looks_holds(A, "a [path]")
		looks_scrap(A)
	for (var/model in list("Light plane", "Twin-engine plane", "Heavy bomber", "Helicopter", "Early helicopter"))
		var/obj/structure/vehicleparts/axis/aircraft/A = build_aircraft_model(model, locate(10, 10, 1))
		looks_holds(A, "the [model]")
		looks_scrap(A)
	var/obj/structure/vehicleparts/axis/boat = looks_boat(3, 4, FALSE, WEST)
	looks_holds(boat, "a boat")
	looks_scrap(boat)

	// The wheels of a car, drawn by the client for a view turned any way.
	var/obj/structure/vehicleparts/axis/car = looks_works(/obj/effects/premadevehicles/smc/falcon, EAST)
	var/obj/structure/vehicleparts/frame/right = car.corners[1]
	var/obj/structure/vehicleparts/frame/left = car.corners[2]
	var/list/body = right.body_look()
	looks_check(right.running_gear_place(NORTH, body)[1] == 16 && left.running_gear_place(NORTH, body)[1] == -16, "a car's front wheels stand out on both sides")
	looks_check(right.running_gear_place(EAST, body)[2] < 0 && isnull(left.running_gear_place(EAST, body)), "from the side only the near wheel shows")
	var/shown = 0
	for (var/obj/structure/vehicleparts/frame/F in list(right, left))
		for (var/entry in F.overlays)
			var/image/I = entry
			if (I.icon && I.pixel_w == -32)
				shown++
	looks_check(shown == 2, "both carry their wheel's picture, whichever way the view is turned")
	looks_scrap(car)

	// A picture of one pixel at the lower left of its tile.
	var/icon/dot = icon('icons/obj/vehicles/vehicleparts.dmi', "license_plate_us")
	dot.DrawBox(null, 1, 1, 32, 32)
	dot.DrawBox("#ff0000", 1, 1)
	var/icon/sheet = placed_sheet(dot, "", list(list(0, 5), list(0, -5), list(5, 0), null))
	looks_check(sheet.Width() == 96 && sheet.Height() == 96, "a placed picture is a tile and one more on each side")
	looks_check(sheet.GetPixel(33, 38, "", NORTH) && sheet.GetPixel(33, 28, "", SOUTH) && sheet.GetPixel(38, 33, "", EAST), "each direction has the picture in its own place")
	var/west = 0
	for (var/x in 1 to 96)
		for (var/y in 1 to 96)
			if (sheet.GetPixel(x, y, "", WEST))
				west++
	looks_check(!west, "and nothing where it is out of sight")
	sheet = placed_sheet(dot, "", list(list(0, 5), list(0, -5), list(5, 0), list(-5, 0)), 180)
	looks_check(sheet.GetPixel(33, 38, "", SOUTH) && sheet.GetPixel(28, 33, "", EAST), "a wheel fitted the other way round stands in the same place")

	// Number plates.
	var/obj/structure/vehicleparts/license_plate/us/centered/P = new(locate(10, 10, 1))
	var/list/at = list()
	for (var/d in list(NORTH, SOUTH, EAST, WEST))
		P.dir = d
		P.update_icon()
		at += "[P.pixel_x],[P.pixel_y]"
	looks_check(jointext(at, " ") == "16,0 -16,0 0,-16 0,16" && P.icon_state == "license_plate_us", "a centred plate hangs to the right of its tile in every heading")
	P.front = TRUE
	P.update_icon()
	looks_check(P.icon_state == "license_plate_us_front" && (P.icon_state in icon_states(P.icon)), "a front plate has its own picture")
	var/obj/structure/vehicleparts/frame/deck = new(P.loc)
	deck.upper_deck = TRUE
	P.update_icon()
	looks_check(P.icon_state == "license_plate_us_front_tall" && (P.icon_state in icon_states(P.icon)), "and another under an upper deck, which hides the far end")
	qdel(deck)
	qdel(P)

/// Stands in for a player's client: what a turned view reads and writes of it for vehicles.
/datum/looks_client
	var/list/images = list()
	var/list/vehicle_roof_images_shown = null
	var/list/turret_images_shown = null
	var/view_squash = 1

/// Returns TRUE when icon I has anything drawn on it.
/proc/looks_drawn(icon/I)
	return !turned_ground_blank(I)

/// Vehicles in a view turned to any angle (free_view/vehicles.dm).
/proc/looks_free_view()
	// Which way a picture faces: one never given a direction goes with what it is on, though both read SOUTH.
	looks_check(picture_dir(image(icon = 'icons/obj/vehicles/vehicleparts.dmi', icon_state = "license_plate_us"), EAST) == EAST, "a picture with no direction of its own faces the way of what it is on")
	looks_check(picture_dir(image(icon = 'icons/obj/vehicles/vehicleparts.dmi', icon_state = "license_plate_us", dir = SOUTH), EAST) == SOUTH && picture_dir(image(icon = 'icons/obj/vehicles/vehicleparts.dmi', icon_state = "license_plate_us", dir = WEST), EAST) == WEST, "one given a direction keeps it")
	// The far end of an open truck's bed is drawn from the south only, a motorcycle's axis has one picture for every side.
	looks_check(looks_drawn(turned_ground_cut('icons/obj/vehicles/car_bodies/isuzu.dmi', "cdd_lp_p", SOUTH)) && !looks_drawn(turned_ground_cut('icons/obj/vehicles/car_bodies/isuzu.dmi', "cdd_lp_p", NORTH)), "a part out of sight from one side stays out of sight on a turned screen")
	looks_check(looks_drawn(turned_ground_cut('icons/obj/vehicles/vehicleparts.dmi', "axis_motorcycle", NORTH)), "a picture with one direction is drawn from every side")

	var/datum/free_view/civ13/V = new(null)
	var/datum/looks_client/C = new
	V.owner = C
	var/obj/structure/vehicleparts/axis/A = looks_works(/obj/effects/premadevehicles/tank/t34, EAST)
	var/obj/structure/turret/turret = null
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		for (var/obj/structure/turret/T in F.loc)
			turret = T
	turret.azimuth = 90
	turret.update_icon()
	C.vehicle_roof_images_shown = list()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.roof)
			C.vehicle_roof_images_shown[F.roof] = TRUE
	C.turret_images_shown = list()
	C.turret_images_shown[turret.turret_image] = TRUE
	var/list/sent = C.vehicle_roof_images_shown + C.turret_images_shown
	C.images = sent.Copy()
	for (var/quarter in list(90, 180, 270))
		V.quarter = quarter
		var/off = 0
		for (var/obj/structure/vehicleparts/frame/F in A.components)
			var/image/I = V.lying_picture(F)[1]
			if (I.pixel_w + F.pixel_w != -32 || I.pixel_z + F.pixel_z != -32)
				off++
		looks_check(!off, "a big tank's hull stays on its tiles with [quarter] at the top of the screen ([off] off)")
	V.quarter = 90
	// A frame that turned with her keeps its picture, painted for its new facing: a new one could miss the swing it starts in the same tick.
	var/obj/structure/vehicleparts/frame/turned = locate() in A.components
	var/turned_was = turned.dir
	V.shown[turned] = V.lying_picture(turned, TRUE)
	var/image/kept = V.shown[turned][1]
	C.images += kept
	turned.dir = NORTH
	V.swung(list(turned))
	var/image/fresh = V.lying_picture(turned, TRUE)[1]
	looks_check(V.shown[turned][1] == kept && (kept in C.images) && kept.override && kept.loc == turned && V.shown[turned][3] == NORTH && kept.icon == fresh.icon && kept.transform.b == fresh.transform.b, "a frame that turned has the picture the player holds painted anew")
	turned.dir = turned_was
	C.images -= kept
	V.shown = list()
	V.vehicle_tops_update()
	var/list/copy = V.tops[turret.turret_image]
	var/image/barrel = copy[1]
	looks_check(barrel.pixel_w == -112 && barrel.pixel_z == -112 && barrel.transform.b == -1, "its turret is turned with it about its own tile ([barrel.pixel_w], [barrel.transform.b])")
	var/icon/east = icon(turret.turret_image.icon, turret.turret_image.icon_state, EAST)
	var/icon/shown = icon(barrel.icon)
	var/unlike = 0
	for (var/x = 1, x <= 256, x += 5)
		if (east.GetPixel(x, 129) != shown.GetPixel(x, 129))
			unlike++
	looks_check(!unlike, "from the picture for the way it points")
	looks_check(V.tops.len == sent.len && C.images.len == sent.len && !length(C.images & sent), "every roof and turret has a turned copy in its place ([V.tops.len] of [sent.len])")
	var/image/lifted = sent[1]
	C.vehicle_roof_images_shown -= lifted
	V.vehicle_tops_update()
	looks_check(C.images.len == sent.len - 1 && !(lifted in C.images), "a roof taken off for someone who gets in goes, copy and all")
	V.vehicles_clear()
	looks_check(!V.tops.len && C.images.len == sent.len - 1 && length(C.images & sent) == sent.len - 1, "and a view turned back has the pictures it was sent")

	// Seats and crew under a roof on a tilted screen.
	V.vehicle_roofs_note()
	var/obj/item/weapon/inside = new(turret.loc)
	looks_check(V.under_vehicle_roof(inside), "what is in the tank is under its roof")
	inside.layer = 11.5
	looks_check(!V.under_vehicle_roof(inside), "someone on top of it is not")
	inside.layer = 4
	inside.loc = locate(1, 1, 1)
	looks_check(!V.under_vehicle_roof(inside), "nor is anything beside it")
	qdel(inside)
	looks_scrap(A)

	V.owner = null
	qdel(V)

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
		looks_specials()
		looks_tanks()
		looks_planes()
		looks_boats()
		looks_turned()
		looks_free_view()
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
