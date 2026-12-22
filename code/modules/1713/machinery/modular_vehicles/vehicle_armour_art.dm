// The hulls of tanks, carriers and half-tracks.
//
// Tracked and armoured vehicles are drawn as one hull, the way cars are
// (vehicle_body_art.dm): tracks down both sides, a glacis, a deck with hatches and
// an engine deck. The pictures are cut into tiles by
// tests/sprites/create_armour_bodies.py; a frame's tile depends only on whether it
// is in the front row, the back row or between them, and on its column, so tanks
// the players weld up come out whole at any size. The crew see the hull cut open.

/obj/structure/vehicleparts/axis
	/// TRUE while the hull's tracks are drawn running.
	var/tmp/hull_running = FALSE

/obj/structure/vehicleparts/frame
	/// The floor this frame showed before its hull drew one, or null.
	var/tmp/hull_floor_state = null
	/// What a project's plan puts on this frame, before any wheel is mounted: "track", "wheel" or null.
	var/tmp/planned_gear = null

/// Returns the sheet with a hull style, cut open for the crew or closed.
/proc/vehicle_hull_sheet(style, open)
	switch (style)
		if ("panzer")
			return open ? 'icons/obj/vehicles/armour_bodies/panzer_open.dmi' : 'icons/obj/vehicles/armour_bodies/panzer.dmi'
		if ("sherman")
			return open ? 'icons/obj/vehicles/armour_bodies/sherman_open.dmi' : 'icons/obj/vehicles/armour_bodies/sherman.dmi'
		if ("riveted")
			return open ? 'icons/obj/vehicles/armour_bodies/riveted_open.dmi' : 'icons/obj/vehicles/armour_bodies/riveted.dmi'
		if ("light")
			return open ? 'icons/obj/vehicles/armour_bodies/light_open.dmi' : 'icons/obj/vehicles/armour_bodies/light.dmi'
		if ("sloped")
			return open ? 'icons/obj/vehicles/armour_bodies/sloped_open.dmi' : 'icons/obj/vehicles/armour_bodies/sloped.dmi'
		if ("heavy")
			return open ? 'icons/obj/vehicles/armour_bodies/heavy_open.dmi' : 'icons/obj/vehicles/armour_bodies/heavy.dmi'
		if ("soviet")
			return open ? 'icons/obj/vehicles/armour_bodies/soviet_open.dmi' : 'icons/obj/vehicles/armour_bodies/soviet.dmi'
		if ("modern")
			return open ? 'icons/obj/vehicles/armour_bodies/modern_open.dmi' : 'icons/obj/vehicles/armour_bodies/modern.dmi'
		if ("abrams")
			return open ? 'icons/obj/vehicles/armour_bodies/abrams_open.dmi' : 'icons/obj/vehicles/armour_bodies/abrams.dmi'
		if ("carrier")
			return open ? 'icons/obj/vehicles/armour_bodies/carrier_open.dmi' : 'icons/obj/vehicles/armour_bodies/carrier.dmi'
		if ("amphibian")
			return open ? 'icons/obj/vehicles/armour_bodies/amphibian_open.dmi' : 'icons/obj/vehicles/armour_bodies/amphibian.dmi'
		if ("ifv")
			return open ? 'icons/obj/vehicles/armour_bodies/ifv_open.dmi' : 'icons/obj/vehicles/armour_bodies/ifv.dmi'
		if ("wheeled")
			return open ? 'icons/obj/vehicles/armour_bodies/wheeled_open.dmi' : 'icons/obj/vehicles/armour_bodies/wheeled.dmi'
		if ("scout")
			return open ? 'icons/obj/vehicles/armour_bodies/scout_open.dmi' : 'icons/obj/vehicles/armour_bodies/scout.dmi'
		if ("halftrack")
			return open ? 'icons/obj/vehicles/armour_bodies/halftrack_open.dmi' : 'icons/obj/vehicles/armour_bodies/halftrack.dmi'
	return null

/// Returns the hull style of a works-made frame, from its type, or null for frames without a make.
/proc/vehicle_hull_make(obj/structure/vehicleparts/frame/F)
	var/static/list/makes = list(
		"panzeriv" = "panzer", "panzervi" = "panzer", "unattr" = "panzer",
		"m4" = "sherman", "m41" = "sherman",
		"chi_ha" = "riveted", "m13" = "riveted", "char1" = "riveted", "hago" = "riveted", "bmv1" = "riveted",
		"l3" = "light", "bt7" = "light", "t20" = "light",
		"t34" = "sloped", "su100" = "sloped", "su85" = "sloped", "smf1" = "sloped",
		"kv1" = "heavy", "is2" = "heavy", "is3" = "heavy",
		"t55" = "soviet", "t72" = "soviet", "t90a" = "soviet",
		"leopard" = "modern", "omw22_2" = "modern", "baf1_a" = "abrams",
		"mtlb" = "carrier", "m113" = "carrier", "bmd2" = "amphibian",
		"cv90" = "ifv", "bradley" = "ifv", "adrian" = "ifv",
		"btr80" = "wheeled")
	var/list/path = splittext("[F.type]", "/")
	var/at = path.Find("frame")
	return (at && at < path.len) ? makes[path[at + 1]] : null

/// Returns "track", "wheel" or null, from what is mounted on this frame.
/obj/structure/vehicleparts/frame/proc/hull_gear()
	if (!mwheel)
		return planned_gear
	return mwheel.is_track() ? "track" : "wheel"

/// Returns the hull style for a vehicle laid out as grid (rows front to back), or null when it is a car.
/proc/vehicle_hull_style(list/grid)
	var/list/front = grid[1]
	var/list/back = grid[grid.len]
	var/obj/structure/vehicleparts/frame/F = front[1]
	var/obj/structure/vehicleparts/frame/B = back[1]
	var/tracked = B.hull_gear() == "track"
	var/make = vehicle_hull_make(F)
	if (tracked && F.hull_gear() == "wheel")
		return "halftrack"
	if (make)
		// The same plates on wheels are a scout car.
		return (F.hull_gear() == "wheel" && make != "wheeled") ? "scout" : make
	if (!tracked)
		return null
	// Tracks under plates of the players' own: by how thick the front is, in millimetres.
	var/thick = 0
	for (F as anything in front)
		thick = max(thick, F.w_front[4])
	return thick >= 300 ? "modern" : thick >= 25 ? "panzer" : "riveted"

/// Returns frame = what it draws for a tank or carrier laid out as grid (rows front to back, each left to right), or null when its sides are still open.
/proc/vehicle_hull_plan(list/grid, style)
	var/list/front = grid[1]
	var/wide = front.len
	. = list()
	for (var/i in 1 to grid.len)
		var/list/row = grid[i]
		for (var/j in 1 to wide)
			var/obj/structure/vehicleparts/frame/F = row[j]
			var/made = vehicle_hull_make(F)
			var/list/outer = list()
			var/column = "m"
			var/code = "w"
			if (j == 1 || j == wide)
				var/side = j == 1 ? "left" : "right"
				column = j == 1 ? "l" : "r"
				outer += side
				var/list/wall = F.wall_list(side)
				if (wall[1] == "" && !made)
					return null
				if (wall[6] || findtext(wall[1], "door"))
					code = "d"
			if (i == 1)
				outer += "front"
				if (F.w_front[1] == "" && !made)
					return null
			if (i == grid.len)
				outer += "back"
				if (F.w_back[1] == "" && !made)
					return null
			// What stands on the end rows leans over the tile behind it.
			var/place = "m"
			if (i == 1)
				place = "f"
			else if (i == grid.len)
				place = "b"
			else if (grid.len == 3)
				place = "o"
			else if (i == 2)
				place = "a"
			else if (i == grid.len - 1)
				place = "z"
			.[F] = list(style, "[place][wide == 2 ? 2 : 3]_[column][code]", null, outer, FALSE)

/// Returns TRUE when look, what a frame draws, is part of a tank or carrier.
/proc/vehicle_hull_look(list/look)
	return look && vehicle_hull_sheet(look[1], FALSE) != null

/// Sets whether the hull's tracks run, redrawing the frames between the ends when that changes.
/obj/structure/vehicleparts/axis/proc/hull_run(running)
	if (hull_running == running)
		return
	hull_running = running
	for (var/obj/structure/vehicleparts/frame/F in body_looks)
		// The ends are redrawn with what is mounted on them.
		if (!F.mwheel && vehicle_hull_look(body_looks[F]))
			F.update_icon()

/// Hides the frame's own floor picture while its hull draws one, or puts it back.
/obj/structure/vehicleparts/frame/proc/hull_floor(hull)
	if (hull)
		if (hull_floor_state == null)
			hull_floor_state = icon_state == "" ? initial(icon_state) : icon_state
		icon_state = ""
	else if (hull_floor_state != null)
		icon_state = hull_floor_state
		hull_floor_state = null
	else if (icon_state == "" && axis)
		// Saved while its hull was drawn.
		icon_state = initial(icon_state)
