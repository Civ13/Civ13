// Production wall, door, roof, lighting and sun code with an isolated world.
world
	hub = ""
	visibility = 0
	maxx = 18
	maxy = 14
	maxz = 2
	fps = 10
	turf = /turf/floor/grass
	area = /area/caribbean

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/wall_sun_probe/New()
	return

/obj/roof/wood/wall_sun_probe
	switch_area = FALSE

/obj/roof/wood/wall_sun_probe/collapse_check(slow = FALSE)
	return

/area/wall_sun_probe_inside
	location = AREA_INSIDE

/obj/wall_sun_probe_blocker
	density = TRUE
	opacity = TRUE

var/wall_sun_checks = 0
var/list/wall_sun_counts = list()
var/list/wall_sun_runtime_errors = list()

/world/Error(exception/E)
	wall_sun_runtime_errors += "[E] [E.file]:[E.line]"

/proc/wall_sun_assert(ok, label)
	wall_sun_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/wall_sun_has(x, y, z = 1)
	var/turf/T = locate(x, y, z)
	var/obj/effect/sun_wall_shadow/I = wall_sun.shown[T]
	return I && (I in T.vis_contents)

/proc/wall_sun_phase(tod)
	sun_shadows_phase(tod)
	return wall_sun.flush()

/proc/wall_sun_export(icon/I, path)
	wall_sun_assert(I && I.Width() == 32 && I.Height() == 32 && fcopy(I, path), "export [path]")

// What the client composes from a shadow's overlays, flattened for the checks.
/proc/wall_sun_picture(list/pieces)
	var/icon/I = icon('icons/turf/floors.dmi', "white")
	I.Blend("#00000000", ICON_MULTIPLY)
	for (var/image/piece as anything in pieces)
		I.Blend(icon(piece.icon, piece.icon_state), ICON_OVERLAY, 1, 1 + piece.pixel_y)
	return I

// The single generated icon the pieces replaced.
/proc/wall_sun_drawn_mask(list/rows)
	var/icon/I = icon('icons/turf/floors.dmi', "white")
	I.Blend("#00000000", ICON_MULTIPLY)
	for (var/y in 1 to 8)
		for (var/x in 1 to 8)
			if (rows[y] & (1 << (x - 1)))
				I.DrawBox("#00000055", (x - 1) * 4 + 1, (y - 1) * 4 + 1, x * 4, y * 4)
	return I

// Every shape looks the same as the drawn one, and none is a generated icon.
/proc/wall_sun_check_pieces()
	var/list/masks = list(list(255, 255, 255, 255, 255, 255, 255, 255), list(1, 0, 0, 0, 0, 0, 0, 128),
		list(170, 85, 170, 85, 170, 85, 170, 85), list(60, 60, 255, 255, 24, 24, 129, 129))
	for (var/i in 1 to 60)
		var/list/rows = list()
		for (var/y in 1 to 8)
			// Mostly runs, as real shadows are, with some noise.
			rows += i % 3 ? (255 >> rand(0, 7)) & (255 << rand(0, 5)) & 255 : rand(0, 255)
		masks += list(rows)
	var/list/sheet_states = icon_states('icons/effects/sun_wall_shadow.dmi')
	var/most = 0
	for (var/list/rows in masks)
		var/list/pieces = sun_wall_stamp(rows)
		most = max(most, pieces.len)
		for (var/image/piece as anything in pieces)
			wall_sun_assert("[piece.icon]" == "icons/effects/sun_wall_shadow.dmi" && (piece.icon_state in sheet_states), "piece [piece.icon_state] comes from the ready-made sheet")
		var/icon/made = wall_sun_picture(pieces)
		var/icon/drawn = wall_sun_drawn_mask(rows)
		// The centre of each cell and its four corners.
		for (var/y in 0 to 7)
			for (var/x in 0 to 7)
				for (var/list/at in list(list(1, 1), list(4, 1), list(1, 4), list(4, 4), list(2, 3)))
					if (made.GetPixel(x * 4 + at[1], y * 4 + at[2]) != drawn.GetPixel(x * 4 + at[1], y * 4 + at[2]))
						throw EXCEPTION("pieces differ from the drawn mask [json_encode(rows)] at [x],[y]")
	wall_sun_assert(TRUE, "pieces match the drawn masks")
	wall_sun_counts["mask_shapes"] = masks.len
	wall_sun_counts["most_pieces"] = most

/proc/wall_sun_export_art(prefix)
	var/list/art = list()
	for (var/x in 3 to 15)
		for (var/y in 3 to 12)
			var/turf/T = locate(x, y, 1)
			for (var/obj/O in T)
				var/icon/I
				var/height_order
				if (istype(O, /obj/covers) || istype(O, /obj/structure/simple_door))
					I = icon(O.icon, O.icon_state, O.dir)
					height_order = 1
				else if (istype(O, /obj/roof))
					var/obj/roof/R = O
					I = icon(R.roof_overlay.icon, R.roof_overlay.icon_state, R.roof_overlay.dir)
					height_order = 2
				else
					continue
				var/file = "[prefix]-sprite-[art.len + 1].png"
				wall_sun_export(I, file)
				art += list(list(x, y, file, height_order))
	return art

/proc/wall_sun_export_ground(prefix)
	var/list/ground = list()
	var/list/files = list()
	for (var/turf/target in wall_sun.shown)
		var/obj/effect/sun_wall_shadow/I = wall_sun.shown[target]
		var/file = files[I]
		if (!file)
			file = "[prefix]-[files.len + 1].png"
			wall_sun_export(wall_sun_picture(I.overlays), file)
			files[I] = file
		ground += list(list(target.x, target.y, file))
	return list("ground" = ground, "unique_masks" = files.len)

/proc/wall_sun_export_scene()
	var/list/art = wall_sun_export_art("room")
	var/turf/T = locate(3, 3, 1)
	wall_sun_export(icon(T.icon, T.icon_state, T.dir), "grass.png")

	var/list/phases = list()
	for (var/tod in list("Morning", "Midday", "Evening"))
		var/refreshed = wall_sun_phase(tod)
		var/list/export = wall_sun_export_ground(tod)
		var/list/ground = export["ground"]
		var/list/angles = sun_angles(tod)
		wall_sun_assert(angles && ground.len && refreshed, "preview phase [tod]")
		wall_sun_counts[tod] = list("tiles_checked" = refreshed, "shaded_tiles" = ground.len, "unique_masks" = export["unique_masks"])
		phases[tod] = list("sun" = angles, "ground" = ground)
	text2file(json_encode(list("art" = art, "phases" = phases)), "scene.json")

/proc/wall_sun_export_wall_run(label)
	var/list/masks = wall_sun_export_ground(label)
	text2file(json_encode(list("art" = wall_sun_export_art(label), "ground" = masks["ground"], "sun" = sun_angles("Evening"))), "[label].json")

/proc/wall_sun_sample(x, y, px = 16, py = 16)
	var/obj/effect/sun_wall_shadow/S = wall_sun.shown[locate(x, y, 1)]
	if (!S)
		return null
	var/icon/I = wall_sun_picture(S.overlays)
	return I.GetPixel(px, py)

/proc/wall_sun_check_continuity()
	wall_sun_phase("Night")
	for (var/obj/roof/R in world)
		qdel(R)
	for (var/obj/covers/C in world)
		qdel(C)
	for (var/obj/structure/simple_door/D in world)
		qdel(D)

	// A ten-tile straight run, with a door in the lower half and a roofed
	// return in the upper half. At dusk columns 8 and 9 are wholly inside
	// the straight wall's swept footprint away from its ends.
	for (var/y in 3 to 12)
		if (y != 6)
			new /obj/covers/wood_wall/adjustable(locate(7, y, 1))
	var/obj/structure/simple_door/door = new(locate(7, 6, 1), "wood")
	for (var/y in 9 to 12)
		new /obj/covers/wood_wall/adjustable(locate(4, y, 1))
	for (var/x in 5 to 6)
		new /obj/covers/wood_wall/adjustable(locate(x, 9, 1))
		new /obj/covers/wood_wall/adjustable(locate(x, 12, 1))
		for (var/y in 10 to 11)
			new /obj/roof/wood/wall_sun_probe(locate(x, y, 1))
	for (var/obj/covers/C in world)
		C.update_icon()
	var/phase_work = wall_sun_phase("Evening")
	wall_sun_export_wall_run("wall-closed")
	var/holes = 0
	var/tested = 0
	for (var/x in 8 to 9)
		for (var/y in 4 to 11)
			var/obj/effect/sun_wall_shadow/S = wall_sun.shown[locate(x, y, 1)]
			var/icon/I = S ? wall_sun_picture(S.overlays) : null
			for (var/py = 2, py <= 30, py += 4)
				for (var/px = 2, px <= 30, px += 4)
					tested++
					if (!I || !I.GetPixel(px, py))
						holes++
	wall_sun_counts["straight_wall"] = list("interior_samples" = tested, "unshaded_samples" = holes, "tiles_checked" = phase_work, "shaded_tiles" = wall_sun.shown.len, "unique_masks" = wall_sun.stamps.len)

	door.density = FALSE
	door.opacity = FALSE
	door.state = TRUE
	door.refresh_door_lighting(TRUE)
	door.update_icon()
	wall_sun_counts["door_refresh"] = wall_sun.flush()
	wall_sun_export_wall_run("wall-open")
	wall_sun_assert(!holes && tested == 1024, "joined run has no interior gaps at shallow diagonal sun")
	wall_sun_assert(!wall_sun_has(5, 10) && !wall_sun_has(6, 11) && wall_sun_has(8, 12), "roofed return clips interior and keeps exterior shade")
	wall_sun_assert(!wall_sun_sample(8, 6) && wall_sun_sample(8, 5) && wall_sun_sample(8, 7, 16, 28), "open doorway stays distinct from neighboring casts")

	door.density = TRUE
	door.opacity = TRUE
	door.state = FALSE
	door.refresh_door_lighting(FALSE)
	wall_sun.flush()
	wall_sun_assert(wall_sun_sample(8, 6, 2, 2), "reclosing the door reconciles joined casts again")
	var/obj/roof/wood/wall_sun_probe/roof = new(door.loc)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_sample(8, 6, 2, 2) && wall_sun_sample(8, 5), "roof over a joined wall still hard-clips rays through the tile")
	qdel(roof)
	wall_sun.flush()
	wall_sun_assert(wall_sun_sample(8, 6, 2, 2), "removing a joined tile's roof restores continuity")
	var/obj/wall_sun_probe_blocker/blocker = new(door.loc)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_sample(8, 6, 2, 2) && wall_sun_sample(8, 5), "an independent solid blocker on a joined tile still clips")
	qdel(blocker)
	wall_sun.flush()
	wall_sun_assert(wall_sun_sample(8, 6, 2, 2), "removing the independent blocker restores continuity")

/proc/wall_sun_run()
	practice_room_z = 2
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.name_set_event = new
	GLOB.stat_set_event = new
	movementMachine = new
	populate_material_list()
	map = new /obj/map_metadata/wall_sun_probe
	season = SEASON_SPRING
	map.sun_latitude = 45

	var/turf/site = locate(7, 7, 1)
	var/turf/east = locate(8, 7, 1)
	var/obj/covers/wood_wall/adjustable/W = new(site)
	wall_sun_assert(wall_sun && wall_sun.sources[site], "normal wall constructor registers")
	wall_sun_assert(wall_sun_phase("Midday") && wall_sun_has(7, 8) && !wall_sun_has(7, 6), "north latitude noon casts north")
	wall_sun_assert(!wall_sun_phase("Midday"), "same sun does no tile work")
	map.sun_latitude = -45
	wall_sun_assert(wall_sun_phase("Midday") && wall_sun_has(7, 6) && !wall_sun_has(7, 8), "south latitude noon casts south")
	map.sun_latitude = 45
	wall_sun.set_phase(list(270, 10))
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 7) && wall_sun_has(9, 7) && wall_sun_has(10, 7) && !wall_sun_has(11, 7), "low sun projects east with bounded reach")
	var/obj/effect/sun_wall_shadow/S = wall_sun.shown[east]
	wall_sun_assert(S && !S.loc && !S.mouse_opacity && !(S.vis_flags & VIS_INHERIT_ID) && (S.vis_flags & VIS_INHERIT_PLANE) && (S.appearance_flags & TILE_BOUND) && S.plane == FLOOR_PLANE && S.layer < /obj/covers::layer && !S.should_save, "tile-bounded ground effect has no hitbox")
	wall_sun_assert(S == wall_sun.shown[locate(9, 7, 1)], "identical tiles share one stamp")
	wall_sun_assert(!S.icon && S.overlays.len, "a shadow shows sheet pieces, not a generated icon")
	var/icon/mask = wall_sun_picture(S.overlays)
	var/painted = 0
	var/black_only = TRUE
	for (var/x in 1 to mask.Width())
		for (var/y in 1 to mask.Height())
			var/pixel = mask.GetPixel(x, y)
			if (pixel)
				if (lowertext(copytext(pixel, 1, 8)) != "#000000")
					black_only = FALSE
				painted++
	wall_sun_assert(black_only, "no colored pixels on black LOS")
	wall_sun_assert(painted && painted < 1024, "thin mask has both shade and transparency")
	wall_sun_counts["painted_pixels"] = painted

	var/obj/wall_sun_probe_blocker/B = new(east)
	wall_sun_assert(!wall_sun_has(8, 7) && !wall_sun_has(9, 7), "opaque blocker withdraws received shade")
	wall_sun_counts["local_refresh"] = wall_sun.flush()
	wall_sun_assert(wall_sun_counts["local_refresh"] <= 81 && !wall_sun_has(9, 7), "opaque blocker prevents spill behind and work is bounded")
	qdel(B)
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(9, 7), "removing blocker reopens sun cast")

	var/obj/roof/wood/wall_sun_probe/R = new(east)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 7) && !wall_sun_has(9, 7), "cosmetic roof blocks open area")
	R.forceMove(locate(8, 9, 1))
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 7) && !sun_wall_outdoor_ground(locate(8, 9, 1)), "moved roof clears old and marks new")
	R.forceMove(east)
	wall_sun.flush()
	qdel(R)
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 7), "destroyed roof reopens sun cast")
	var/area/courtyard = east.loc
	ChangeArea(east, new /area/wall_sun_probe_inside)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 7) && !wall_sun_has(9, 7), "indoor area and cells behind it receive no shade")
	ChangeArea(east, new /area/caribbean/dark)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 7), "dark area receives no shade")
	ChangeArea(east, courtyard)
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 7), "outdoor courtyard receives shade again")
	wall_sun.set_phase(list(225, 10))
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 8), "diagonal cast reaches a clear corner")
	var/open_corner = wall_sun.shown[locate(8, 8, 1)]:stamp_key
	B = new(east)
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 8) && wall_sun.shown[locate(8, 8, 1)]:stamp_key != open_corner, "diagonal ray clips the blocked part of a corner")
	var/obj/wall_sun_probe_blocker/other_side = new(locate(7, 8, 1))
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 8), "closed corner blocks all diagonal shade")
	qdel(B)
	qdel(other_side)
	wall_sun.set_phase(list(270, 10))
	wall_sun.flush()
	east.ChangeTurf(/turf/floor/beach/water)
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 7) && !wall_sun_has(9, 7), "replacing ground revokes a cast")
	east.ChangeTurf(/turf/floor/grass)
	wall_sun.flush()
	wall_sun_assert(wall_sun_has(8, 7) && wall_sun_has(9, 7), "replacing water with ground restores the cast")
	var/obj/covers/wood_wall/upper_wall = new(locate(7, 7, 2))
	wall_sun.flush()
	wall_sun_assert(!wall_sun_has(8, 7, 2), "wall shade stays on the surface level")
	qdel(upper_wall)

	var/solo = wall_sun.shown[east]:stamp_key
	new /obj/covers/wood_wall/adjustable(locate(7, 8, 1))
	wall_sun.flush()
	var/north_join = wall_sun.shown[east]:stamp_key
	wall_sun_assert(solo != north_join, "joined north wall changes silhouette")
	var/obj/structure/simple_door/D = new(locate(7, 6, 1), "wood")
	wall_sun.flush()
	wall_sun_assert(D && wall_sun.sources[D.loc] && wall_sun.shown[east]:stamp_key != north_join, "opaque closed door joins wall")
	var/door_join = wall_sun.shown[east]:stamp_key
	var/obj/structure/simple_door/fence/G = new(locate(12, 3, 1))
	wall_sun.flush()
	wall_sun_assert(!G.opacity && !wall_sun_has(13, 3), "transparent gate finishes construction without a cast")
	qdel(G)
	D.density = FALSE
	D.opacity = FALSE
	D.refresh_door_lighting(TRUE)
	wall_sun.flush()
	wall_sun_assert(!wall_sun.sources[D.loc] && wall_sun.shown[east]:stamp_key == north_join, "opened door drops its join")
	D.density = TRUE
	D.opacity = TRUE
	D.refresh_door_lighting(FALSE)
	wall_sun.flush()
	wall_sun_assert(wall_sun.sources[D.loc] && wall_sun.shown[east]:stamp_key == door_join, "reclosed door restores its join")

	// Cloud over the wall fades its shade without redrawing the mask, and clear sky brings the same stamp back.
	var/shaded_tiles = wall_sun.shown.len
	weather_air = new
	for (var/cover in list(1, 0))
		for (var/i in 1 to weather_air.cloud.len)
			weather_air.cloud[i] = cover
		wall_sun.cloud_changed(weather_air.shadow_cloud_take())
		wall_sun_assert(!weather_air.shadow_cloud_take(), "steady cloud asks for no work")
		var/obj/effect/sun_wall_shadow/under = wall_sun.shown[east]
		wall_sun_assert(wall_sun.shown.len == shaded_tiles, "cloud [cover] keeps every shaded tile")
		if (cover)
			wall_sun_assert(under.alpha > 0 && under.alpha < 40 && under.stamp_key != door_join && (under in east.vis_contents), "overcast fades the wall's shade")
		else
			wall_sun_assert(under.alpha == 255 && under.stamp_key == door_join, "clear sky sharpens the wall's shade")
	weather_air = null

	W.forceMove(locate(13, 10, 1))
	wall_sun.flush()
	wall_sun_assert(!wall_sun.sources[site] && wall_sun.sources[W.loc] && wall_sun_has(14, 10), "moved wall follows new site")
	qdel(W)
	wall_sun_assert(!wall_sun_has(14, 10), "removed wall withdraws visible mask immediately")
	wall_sun.flush()
	wall_sun_assert(!wall_sun.sources[locate(13, 10, 1)] && !wall_sun_has(14, 10), "removed wall leaves no cached ghost")
	wall_sun_phase("Night")
	wall_sun_assert(!wall_sun.shown.len && !wall_sun.stamps.len, "night clears masks and shared stamp cache")

	// The same room, attached wall, closed door and open courtyard in every view.
	for (var/x in 7 to 11)
		for (var/y in 6 to 9)
			if (x == 7 && (y == 6 || y == 8))
				continue
			if ((x == 7 || x == 11 || y == 6 || y == 9))
				new /obj/covers/wood_wall/adjustable(locate(x, y, 1))
	for (var/x in 8 to 10)
		for (var/y in 7 to 8)
			new /obj/roof/wood/wall_sun_probe(locate(x, y, 1))
	for (var/y in 4 to 5)
		new /obj/covers/wood_wall/adjustable(locate(7, y, 1))
	for (var/obj/covers/C in world)
		C.update_icon()
	wall_sun_export_scene()
	wall_sun_check_continuity()
	wall_sun_check_pieces()

/world/New()
	var/error
	try
		wall_sun_run()
	catch (var/exception/E)
		error = E.name
	text2file(json_encode(list("checks" = wall_sun_checks, "error" = error, "build" = byond_build, "runtime_errors" = wall_sun_runtime_errors, "counts" = wall_sun_counts)), "result.json")
	del(world)
