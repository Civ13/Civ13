// Things drawn from every side for the 2.5D view.
//
// Flat faces (solid.dm) do for tables and lockers, but not for a barrel, a toilet or a drum kit. Those have 16, 32 or 64
// pictures all the way round in an icon of their own, more for what reaches farther, and the one that suits the bearing
// is shown. tilt_models() names the things that have them; a structure of another file sets tilt_icon and tilt_state.
// One that can look several ways names the pictures that suit it now in tilt_look(), as a chair does.
//
// The pictures of "toilet" are the states from "toilet-0" up: 0 shows it facing south from the south, and each next one is
// turned the same angle farther anticlockwise seen from above. The middle of the tile, at the height of the floor, is half
// way across the picture and MODEL_FOOT pixels up. The ground is drawn at TILT_SQUASH of its depth, heights in full.

#define MODEL_FOOT 16
#define MODEL_STEPS_MOST 8 // most pictures changed in one step of a turn
#define OVERHEAD_ROWS 125 // rows nearer than its tile what flies over everything is drawn, more than there are on a screen

/obj/structure/var/icon/tilt_icon = null // The icon with its pictures from every side for a tilted screen (models.dm),
/obj/structure/var/tilt_state = null // its name there,
/obj/structure/var/tilt_foot = MODEL_FOOT // and how many pixels up them the middle of its tile is.
/obj/structure/var/tilt_turns = FALSE // Whether its dir turns them. A 2D picture with four dirs says so by itself, unless its lower left tile is empty.
/obj/structure/var/tilt_glows = FALSE // Whether it gives its own light there, and keeps its colour in the dark.
/obj/structure/var/tilt_lower = 0 // How many pixels lower than a ceiling light it hangs there, so that a flat one meets its truss.
/obj/structure/var/tilt_reaches = null // The way it reaches out of its tile, in degrees anticlockwise from its front, so that it goes before or behind what shares the tile.
/obj/structure/var/tilt_doorway = FALSE // Whether whoever is on its tile is walking through it, and is seen in its opening.
/obj/structure/var/tilt_roof = FALSE // Whether it is a roof over the tiles round its own, and covers whoever is under it.
/obj/structure/var/tilt_ceiling = FALSE // Whether it hangs from the ceiling, and is only drawn there with a floor or roof over it.

/obj/structure/var/tilt_one_sided = FALSE // Whether it has a front and turns its back to the wall it stands at, whatever its dir says.

/// Returns an object to hang in each picture of it on a tilted screen, for a light whose colour keeps changing, or null.
/obj/structure/proc/tilt_shine()
	return null

/// Returns whether A keeps its own colour on a tilted screen, whatever the light on its tile.
/proc/tilt_own_light(atom/A)
	if (istype(A, /obj/effect))
		if (istype(A, /obj/effect/frontier))
			var/obj/effect/frontier/F = A
			return F.glows
		return istype(A, /obj/effect/sparks) || istype(A, /obj/effect/explosion) || istype(A, /obj/effect/expl_particles) || istype(A, /obj/effect/fire)
	var/obj/structure/S = A
	return istype(S) && S.tilt_glows

/// Returns type = list(its name in icons/effects/tilt_models.dmi, the icon_state it shows, or how those it shows begin and a *, another icon if its pictures are there).
/// The name "*" stands for the one its tilt_look() returns, and "=" for the icon_state it shows, where the icon has pictures of that name. A type below one with pictures has them too, unless it is listed as null.
/proc/tilt_models()
	return list(
		/obj/structure/bed/chair = list("*", null),
		/obj/structure/bed/chair/carseat = list("*", null),
		/obj/structure/bed/chair/commander = null,
		/obj/structure/bed/chair/drivers = list("*", null),
		/obj/structure/bed/chair/drivers/aircraft = null,
		/obj/structure/bed/chair/drivers/tank = null,
		/obj/structure/bed/chair/gunner = null,
		/obj/structure/bed/chair/loader = null,
		/obj/structure/bed/chair/mgunner = null,
		/obj/structure/anvil = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/component_workbench = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/gunbench = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/repair = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/filingcabinet = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/largecrate = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/oven/stove = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/props/stove = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/props/barrel = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/props/junk = list("*", null, 'icons/effects/tilt_junk.dmi'),
		/obj/structure/telecom/tv = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/TV = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/machinery/washing_machine = list("=", null, 'icons/effects/tilt_town.dmi'),
		/obj/structure/toilet = list("toilet", "toilet*"),
		/obj/structure/sink = list("sink", "sink"),
		/obj/structure/modular_computer/desktop = list("computer", "desktop_off"),
		/obj/item/weapon/barstool = list("bar_stool_red", "barstool_red"),
		/obj/item/weapon/barstool/green = list("bar_stool_green", "barstool_green"),
		/obj/item/weapon/barstool/blue = list("bar_stool_blue", "barstool_blue"),
		/obj/item/weapon/barstool/yellow = list("bar_stool_yellow", "barstool_yellow"),
		/obj/item/weapon/barstool/black = list("bar_stool_black", "barstool_black"),
		/obj/item/weapon/barstool/white = list("bar_stool_white", "barstool_white"),
		/obj/item/weapon/barstool/brown = list("bar_stool_brown", "barstool_brown"),
		/obj/item/weapon/barstool/grey = list("bar_stool_grey", "barstool_grey"),
		/obj/structure/civ_generator/portable_petrol = list("generator", "petrol*"),
		/obj/structure/reagent_dispensers/largebarrel = list("barrel", "beer_barrel"),
		/obj/structure/bedsheetbin = list("linen_bin", "linenbin*"),
		/obj/structure/closet/crate/bin = list("bin", "largebin"),
		/obj/structure/reagent_dispensers/fountain = list("water_cooler", "dispenser_water*"),
		/obj/structure/fluid_tank = list("water_tank", "tank"),
		/obj/structure/props/power_transformer = list("transformer", "powertransformer"),
		/obj/item/flashlight/lamp/littlelamp/desklamp = list("desk_lamp", "lampdesk"),
		/obj/item/satellite = list("sat_weather", "sat_weather"),
		/obj/item/satellite/comms = list("sat_comms", "sat_comms"),
		/obj/item/satellite/navigation = list("sat_nav", "sat_nav"),
		/obj/item/satellite/data_relay = list("sat_data", "sat_data"),
		/obj/item/satellite/survey = list("sat_survey", "sat_survey"),
		/obj/item/satellite/spy = list("sat_spy", "sat_spy"),
		/obj/item/space_probe = list("probe", "probe"),
		/obj/item/space_probe/advanced = list("probe_advanced", "probe_advanced"),
		/obj/item/orbital_shell = list("orbital_shell", "orbital_shell"),
		/obj/structure/closet/cabinet/first_aid = list("first_aid", "medical_wall"),
		/obj/structure/lamp/lamp_big = list("light_tube", "tube_on"),
		/obj/structure/shelf/palette = list("pallet", "palette"),
		/obj/structure/table/rack/shelf/store = list("bar_shelf", "storeshelf"),
		/obj/structure/vending/sales/market_stall = list("food_stall", "market_stall"),
		/obj/structure/props/slot_machine = list("slot_machine", "slotmachine0"),
		/obj/structure/piano = list("grand_piano", "piano"),
		/obj/structure/lamp/streetlight = list("street_light", "streetlight"),
		/obj/structure/vehicleparts/shipwheel = list("ship_wheel", "ship_wheel", 'icons/effects/tilt_ship_wheel.dmi'),
		/obj/structure/vessel_helm = list("ship_wheel", "ship_wheel", 'icons/effects/tilt_ship_wheel.dmi'),
		/obj/structure/hull_tiller = list("ship_wheel", "ship_wheel", 'icons/effects/tilt_ship_wheel.dmi'),
		/obj/structure/voyage = list("ship_wheel", "ship_wheel", 'icons/effects/tilt_ship_wheel.dmi'))

var/global/list/tilt_model_cache = null // lazy: type = list(icon, name, icon_state, how far up its foot is, whether it turns with its dir), or 0

/// Returns how A is drawn from every side as list(icon, name, icon_state it shows or null for any, how far up its foot is, whether its dir turns it), or null.
/proc/tilt_model(atom/A)
	LAZYINITLIST(tilt_model_cache)
	. = tilt_model_cache[A.type]
	if (isnull(.))
		. = 0
		var/nearest = null
		var/list/own = null
		var/list/kinds = tilt_models()
		for (var/kind in kinds)
			if (istype(A, kind) && (!nearest || ispath(kind, nearest)))
				nearest = kind
				var/list/named = kinds[kind]
				. = named ? list(named.len > 2 ? named[3] : 'icons/effects/tilt_models.dmi', named[1], named[2], MODEL_FOOT) : 0
		if (istype(A, /obj/structure))
			var/obj/structure/S = A
			if (S.tilt_icon && S.tilt_state)
				. = list(S.tilt_icon, S.tilt_state, null, S.tilt_foot)
		else
			own = A.tilt_own_model()
			if (own)
				. = own
		if (.)
			var/obj/structure/S = A
			. += !!own || (.[2] == "*" && !(istype(S) && S.tilt_one_sided)) || (istype(S) && S.tilt_turns) || !!tilt_art(A.icon, A.icon_state, EAST)
		tilt_model_cache[A.type] = .
	if (!.)
		return null
	if (.[2] == "*")
		var/obj/structure/S = A
		var/look = S.tilt_look()
		return look ? list(.[1], look, null, .[4], .[5]) : null
	if (.[2] == "=")
		return tilt_drawn_round(.[1], A.icon_state) ? list(.[1], A.icon_state, null, .[4], .[5]) : null
	var/state = .[3]
	if (state && state != A.icon_state && !(text2ascii(state, -1) == 42 && findtext(A.icon_state, copytext(state, 1, -1), 1, length(state))))
		return null // it is open, broken or alight, and drawn as its own picture is

/// Returns the pictures from every side of a thing that isn't a structure (those have tilt_icon), as list(icon, name, null, how far up its foot is), or null. Its dir and its transform turn them. The same for all of its type.
/atom/proc/tilt_own_model()
	return null

/// Returns the icon_state in the icon of its pictures from every side that is drawn over all of them, for a part that moves by itself, or null.
/atom/proc/tilt_over()
	return null

/// Returns the images that stand in it on a tilted screen and face the viewer, such as a crop, or null. Their lower left corner is that of the pictures from every side.
/obj/structure/proc/tilt_grown()
	return null

/// Returns the name of the pictures from every side that suit it as it looks now, or null when none do.
/obj/structure/proc/tilt_look()
	return null

var/global/list/tilt_chair_looks = null // lazy: state in bed_chair.dmi = TRUE, where a chair with that picture has them

/// A chair's pictures have the name of the one it shows, which update_icon() puts on it as an overlay for most kinds.
/obj/structure/bed/chair/tilt_look()
	if (modular_furniture_shape)
		return null
	if (!tilt_chair_looks)
		tilt_chair_looks = list()
		for (var/named in icon_states('icons/effects/tilt_models.dmi'))
			if (copytext(named, -2) == "-0")
				tilt_chair_looks[copytext(named, 1, -2)] = TRUE
	. = tilt_padded() ? "chair_padding" : icon_state || base_icon
	if (!tilt_chair_looks[.])
		return null

var/global/list/tilt_names_round = null // lazy: icon = list(name = TRUE) for the names it has pictures from every side of

/// Returns whether an icon has pictures from every side with this name.
/proc/tilt_drawn_round(icon, name)
	LAZYINITLIST(tilt_names_round)
	var/list/names = tilt_names_round["[icon]"]
	if (!names)
		names = list()
		for (var/named in icon_states(icon))
			if (copytext(named, -2) == "-0")
				names[copytext(named, 1, -2)] = TRUE
		tilt_names_round["[icon]"] = names
	return names[name]

// These have a front and nobody turns them, so they stand with their back to a wall.
/obj/structure/component_workbench
	tilt_one_sided = TRUE

/obj/structure/filingcabinet
	tilt_one_sided = TRUE

/obj/structure/gunbench
	tilt_one_sided = TRUE

/obj/structure/oven/stove
	tilt_one_sided = TRUE

/obj/structure/props/stove
	tilt_one_sided = TRUE

/obj/structure/repair
	tilt_one_sided = TRUE

/obj/structure/telecom/tv
	tilt_one_sided = TRUE

/obj/structure/TV
	tilt_one_sided = TRUE

// Some of the 14 pictures of junk are the same, and those share a heap.
/obj/structure/props/junk/tilt_look()
	switch (icon_state)
		if ("Junk_6", "Junk_13")
			return "Junk_2"
		if ("Junk_12")
			return "Junk_4"
		if ("Junk_14")
			return "Junk_1"
	return tilt_drawn_round('icons/effects/tilt_junk.dmi', icon_state) ? icon_state : null

// A car's seats stand up with the car (vehicles_raised.dm). Under any other roof, and out in the open, their flat pictures do.
/obj/structure/bed/chair/carseat/tilt_look()
	return tilt_car_over(loc) ? "car_seat" : null

/obj/structure/bed/chair/drivers/tilt_look()
	return tilt_car_over(loc) ? "driver_seat" : null

/// Returns whether cloth or leather covers the whole of its frame.
/obj/structure/bed/chair/proc/tilt_padded()
	return padding_material && !icon_state && base_icon == "chair"

/// Returns the colour A's pictures from every side take before the light on its tile does its part.
/proc/tilt_colour(atom/A)
	. = A.color
	var/obj/structure/bed/chair/C = A
	if (istype(C, /obj/structure/bed/chair/carseat) || istype(C, /obj/structure/bed/chair/drivers))
		return . || (findtext(C.icon_state, "type9") ? "#a8564a" : "#6a6a6e") // the 2D pictures of these have their own
	if (!istype(C) || C.icon_state) // with an icon_state of its own it isn't put together from coloured overlays
		return
	var/own = C.tilt_padded() ? C.padding_shade() : C.applies_material_colour && C.material ? C.material.icon_colour : null
	if (own)
		return tilt_lit(., own)

/// Returns the layer of the picture of standing thing A.
/datum/free_view/proc/standing_layer(atom/A)
	return tilt_layer(A, free_view_storey(A), TILT_THINGS) + (A.view_overhead() ? OVERHEAD_ROWS : order_in_tile(A, depth_bearing)) * TILT_ROW

/// Returns how many rows nearer than the middle of its tile A goes at bearing: a seat seen from behind goes over whoever sits in it, and what reaches out of its tile (tilt_reaches) goes by the way it does, a doorway (tilt_doorway) over whoever walks through it, and a roof (tilt_roof) over whoever is under it.
/datum/free_view/proc/order_in_tile(atom/A, bearing)
	var/obj/structure/S = A
	if (istype(S) && S.tilt_over_people())
		return 0.06 // over people
	if (istype(S) && S.tilt_roof)
		return 2.3 // over the walls it stands on, and under what stands at their corners
	if (!order_turns_in_tile(A))
		return 0
	if (!isnull(S.tilt_reaches))
		return 0.3 * cos(bearing + tilt_model_turned(A) + S.tilt_reaches)
	var/turned = orbit_heading_normal(bearing + tilt_model_turned(A))
	var/behind = turned > 101 && turned < 259
	if (tilt_car_over(A.loc))
		// Between whoever sits in it and the car's side and roof (vehicles_raised.dm), also where its own layer is over people's, as that of a seat facing north is.
		return ((behind ? 1.35 : 0.15) - clamp(A.layer - TURF_LAYER, 0, 5) * 0.15) / TILT_ROW_PARTS
	return behind ? 0.06 : 0

/// Returns whether that is another number from another side.
/proc/order_turns_in_tile(atom/A)
	var/obj/structure/S = A
	return istype(S) && (!isnull(S.tilt_reaches) || (istype(S, /obj/structure/bed/chair) && tilt_model(S)))

/// Returns how many degrees A is turned anticlockwise from facing south, with the course of the vehicle it stands on.
/proc/tilt_model_turned(atom/A)
	return 180 - dir2angle(A.dir) - tilt_lean(A)

var/global/list/tilt_side_counts = null // lazy: "\ref[icon]" = list(name = how many pictures it has there)

/// Returns how many pictures from every side "name" has in icon from.
/proc/tilt_model_sides(from, name)
	LAZYINITLIST(tilt_side_counts)
	var/key = "\ref[from]"
	var/list/counts = tilt_side_counts[key]
	if (!counts)
		counts = list()
		for (var/state in icon_states(from))
			var/dash = findlasttext(state, "-")
			if (dash)
				counts[copytext(state, 1, dash)]++
		tilt_side_counts[key] = counts
	return counts[name] || 1

/// Returns the pixel_x and pixel_y that its pictures from every side already hold.
/atom/proc/tilt_model_place()
	return list(pixel_x, pixel_y)

/// Returns the pixel_w and pixel_z that only centre a big flat picture on its tile, or null. Its pictures from every side are centred without them.
/atom/proc/tilt_model_hung()
	return null

/// Returns whether whoever is on its tile stands in it and is drawn behind its near side.
/obj/structure/proc/tilt_over_people()
	return tilt_doorway

/// Returns the record of a picture of A from every side.
/datum/free_view/proc/model_picture(atom/A, list/model)
	var/image/free_view_picture/I = new(model[1], A, "[model[2]]-0")
	I.override = TRUE
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA | PIXEL_SCALE
	I.alpha = model_alpha(A)
	var/list/size = free_view_icon_size(model[1])
	I.icon_dx = (size[1] - 32) * 0.5
	I.icon_dy = (size[2] - 32) * 0.5
	var/list/hung = wide_corner(A)
	I.pixel_w = 16 - size[1] / 2 - hung[1]
	I.pixel_z = 16 - model[4] - hung[2]
	var/list/centred = A.tilt_model_hung()
	if (centred)
		I.pixel_w -= centred[1]
		I.pixel_z -= centred[2]
	if (ismovable(A))
		// Where it stands in its tile is in the pictures.
		var/list/stands = A.tilt_model_place()
		I.pixel_x = -stands[1]
		I.pixel_y = -stands[2]
	I.plane = TILT_PLANE
	I.layer = standing_layer(A)
	var/over = A.tilt_over()
	if (over)
		I.overlays += image(model[1], over)
	if (istype(A, /obj/structure))
		var/obj/structure/holder = A
		var/list/grown = holder.tilt_grown()
		if (grown)
			I.overlays += grown
	if (tilt_own_light(A))
		var/obj/structure/S = A
		var/obj/shine = istype(S) ? S.tilt_shine() : null
		if (shine)
			I.vis_contents += shine
		else
			I.color = A.color
	else
		I.color = tilt_lit(tilt_colour(A), light_over(A, get_turf(A)))
	return list(I, A.appearance, A.dir, TRUE, size[2] / 2 - model[4], list(model[2], model[5] ? tilt_model_turned(A) : tilt_one_front(A) ? model_front(A) : 0, tilt_model_sides(model[1], model[2])))

/// Returns how many degrees anticlockwise from south A faces, which turns its back to the wall beside it.
/datum/free_view/proc/model_front(atom/A)
	return 180 - dir2angle(stand_way(A)) - tilt_lean(A)

/// Turns the picture in record pic of A, which has come to another tile, to the way it faces there, if a wall decides that.
/datum/free_view/proc/model_faces(atom/A, list/pic, list/angles)
	var/list/model = pic[FREE_PIC_MODEL]
	if (!model || !tilt_one_front(A))
		return
	var/now = model_front(A)
	if (now == model[2])
		return
	model[2] = now
	var/image/I = pic[FREE_PIC_IMAGE]
	I.icon_state = "[model[1]]-[tilt_model_side(quarter + angles[1], now, model[3])]"

/// Turns the picture in record pic of A, which has one for every side, through angles, each lasting each.
/datum/free_view/proc/run_model(atom/A, list/pic, list/angles, each, list/sets)
	var/list/model = pic[FREE_PIC_MODEL]
	var/image/I = pic[FREE_PIC_IMAGE]
	var/sides = model.len >= 3 ? model[3] : tilt_model_sides(I.icon, model[1])
	// A step of a turn can be wider than the angle between two pictures. Then it is cut in parts, so that none is skipped.
	var/parts = 1
	if (straight)
		var/widest = 0
		for (var/k = 2 to angles.len)
			widest = max(widest, abs(angles[k] - angles[k - 1]))
		parts = clamp(-round(-widest * sides / 360), 1, MODEL_STEPS_MOST)
	var/list/states = list("[model[1]]-[tilt_model_side(quarter + angles[1], model[2], sides)]")
	for (var/k = 2 to angles.len)
		for (var/part = 1 to parts)
			// Each is shown for the whole of its part, so it is the one for the middle of that; the last stays when the turn ends.
			var/done = k == angles.len && part == parts ? 1 : (part - 0.5) / parts
			states += "[model[1]]-[tilt_model_side(quarter + angles[k - 1] + (angles[k] - angles[k - 1]) * done, model[2], sides)]"
	run_upright(I, angles, each, pic[FREE_PIC_RISE], null, sets, lift_of(A) - TILT_FOOT, tips ? tip_shapes() : null, states)

/// Turns the picture of A, which has just turned by degrees clockwise, to how it points now, in time and through every picture between.
/datum/free_view/proc/turn_model(atom/A, degrees, time, flags = 0)
	var/list/pic = shown[A]
	var/list/model = pic ? pic[FREE_PIC_MODEL] : null
	if (!model)
		return // the next look draws it
	var/now = tilt_model_turned(A)
	model[2] = now
	pic[FREE_PIC_LOOK] = A.appearance
	var/list/angles = leg_angles()
	if (angles.len > 1)
		run_picture(A, pic, angles, leg_each(angles), list()) // the view itself is turning
		return
	var/image/I = pic[FREE_PIC_IMAGE]
	var/bearing = quarter + angles[1]
	var/parts = clamp(-round(-abs(degrees) * model[3] / 360), 1, MODEL_STEPS_MOST)
	for (var/part = 1 to parts)
		var/state = "[model[1]]-[tilt_model_side(bearing, now + degrees * (1 - part / parts), model[3])]"
		if (part == 1)
			animate(I, icon_state = state, time = time / parts, flags = flags)
		else
			animate(icon_state = state, time = time / parts)

/// Shows A in every turned or tilted view as it looks now, after a change of its icon_state or dir. Its picture stays the same one, so that a slide it is on or starts next runs on under it.
/proc/free_views_changed(atom/A)
	for (var/client/C in clients)
		C.free_view?.change_look(A)

/// Shows A in this view as it looks now, after a change of its icon_state or dir.
/datum/free_view/proc/change_look(atom/A)
	var/list/pic = shown[A]
	if (!pic || pic[FREE_PIC_LOOK] == FREE_PIC_NONE)
		return
	var/list/model = pic.len >= FREE_PIC_MODEL ? pic[FREE_PIC_MODEL] : null
	var/list/now = tilt_model(A)
	if (!model || !now)
		hide_thing(A)
		show_thing(A)
		return
	now = model_for(A, now)
	model[1] = now[2]
	model[2] = now[5] ? tilt_model_turned(A) : model[2]
	model[3] = tilt_model_sides(now[1], now[2])
	pic[FREE_PIC_LOOK] = A.appearance
	pic[FREE_PIC_DIR] = A.dir
	var/image/I = pic[FREE_PIC_IMAGE]
	I.layer = standing_layer(A) // it may have come down from over the roofs
	var/list/angles = leg_angles()
	if (angles.len > 1)
		run_picture(A, pic, angles, leg_each(angles), list()) // the view itself is turning
		return
	I.icon_state = "[model[1]]-[tilt_model_side(quarter + angles[1], model[2], model[3])]"

/// Returns which of its pictures, sides of them all round, a model that faces turned degrees anticlockwise from south shows at bearing.
/proc/tilt_model_side(bearing, turned, sides = 16)
	. = round((bearing + turned) / (360 / sides), 1) % sides
	if (. < 0)
		. += sides

#undef MODEL_FOOT
#undef MODEL_STEPS_MOST
#undef OVERHEAD_ROWS
