// How a plane is drawn (art: tests/sprites/create_aircraft_skins.py and
// create_airframe_fittings.py). Each section draws its piece of one shaped
// plane out of lightplane.dmi: the painted skin, tinted, and over it what paint
// does not colour (glass, seams, lamps). What reaches past the airframe's
// tiles, such as a wing tip or the end of the tail, is in lightplane_out.dmi,
// three tiles across with the section in the middle.
//
// The same section looks different on a glider, a twin, a jet and a bomber: its
// state there is "[look]_[hull_state]" where the sheet has one. Seats, cargo
// bays, engines and tanks are drawn slim enough to stand inside.

#define AIRFRAME_SHEET 'icons/obj/vehicles/lightplane.dmi'
#define AIRFRAME_OUT_SHEET 'icons/obj/vehicles/lightplane_out.dmi'
#define AIRFRAME_FITTINGS 'icons/obj/vehicles/airframe_fittings.dmi'

/obj/structure/vehicleparts/axis/aircraft
	// The colour the hangar turns this model out in, until someone paints it.
	var/skin_tint = null
	var/tmp/skin_look = ""
	var/tmp/skin_look_key = null

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return (key in list("skin_look", "skin_look_key")) || ..(key)

/obj/structure/vehicleparts/axis/aircraft/light_plane
	skin_tint = "#fff4dc"
/obj/structure/vehicleparts/axis/aircraft/trainer
	skin_tint = "#ffd45e"
/obj/structure/vehicleparts/axis/aircraft/cargo_plane
	skin_tint = "#d8c49c"
/obj/structure/vehicleparts/axis/aircraft/jet_fighter
	skin_tint = "#a9b8ac"
/obj/structure/vehicleparts/axis/aircraft/glider
	skin_tint = "#fff0cc"
/obj/structure/vehicleparts/axis/aircraft/glider/troop
	skin_tint = "#a2a87c"
/obj/structure/vehicleparts/axis/aircraft/large/troop_transport
	skin_tint = "#a2a87c"
/obj/structure/vehicleparts/axis/aircraft/large/medium_bomber
	skin_tint = "#a2a87c"
/obj/structure/vehicleparts/axis/aircraft/large/heavy_bomber
	skin_tint = "#8f9a80"

/// Returns the states of a plane sheet as a lookup list.
/proc/airframe_states(sheet)
	var/static/list/known = list()
	var/list/states = known["[sheet]"]
	if (!states)
		states = list()
		for (var/state in icon_states(sheet))
			states[state] = TRUE
		known["[sheet]"] = states
	return states

/// Returns the state to draw for a section, for a plane drawn as look.
/proc/airframe_state(hull_icon, look, hull_state)
	if (hull_icon != AIRFRAME_SHEET)
		return hull_state
	var/own = "[look]_[hull_state]"
	return airframe_states(AIRFRAME_SHEET)[own] ? own : hull_state

/// Returns what a plane with a section of this type is drawn as, or null where the section leaves it open.
/proc/airframe_look_of(path)
	if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft/twin_engine/jet))
		return "jet"
	if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft/twin_engine) && !ispath(path, /obj/structure/vehicleparts/frame/car/aircraft/twin_engine/big))
		return "twin"
	if (ispath(path, /obj/structure/vehicleparts/frame/car/aircraft/nose/center/glider))
		return "glider"
	return null

/// Returns which kind of plane this is drawn as: "glider", "twin", "jet", "bomber" or "" for the plain sections.
/obj/structure/vehicleparts/axis/aircraft/proc/airframe_look()
	// Every section asks when the plane is redrawn, so one count serves them all.
	var/key = "[world.time]:[components.len]"
	if (skin_look_key == key)
		return skin_look
	skin_look = ""
	skin_look_key = key
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in components)
		var/own = airframe_look_of(F.type)
		if (own)
			skin_look = own
			break
		if (F.bomb_bay_kit() && istype(F, /obj/structure/vehicleparts/frame/car/aircraft/fuselage) && findtext(F.hull_state, "big_") == 1)
			skin_look = "bomber"
			break
	return skin_look

/// Redraws the whole plane after a fitting changed what it is drawn as.
/obj/structure/vehicleparts/axis/aircraft/proc/refresh_skin()
	var/was = skin_look
	skin_look_key = null
	if (airframe_look() == was)
		return
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in components)
		F.update_icon()

/// Returns the state this section draws, for the plane it is part of.
/obj/structure/vehicleparts/frame/car/aircraft/proc/skin_state()
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	return istype(A) ? airframe_state(hull_icon, A.airframe_look(), hull_state) : hull_state

/// Returns the colour of this section's paint, or null for bare metal.
/obj/structure/vehicleparts/frame/car/aircraft/proc/skin_paint()
	if (override_color)
		return override_color
	var/obj/structure/vehicleparts/axis/aircraft/A = axis
	if (!A)
		return null
	if (A.color)
		return A.color
	return istype(A) && hull_icon == AIRFRAME_SHEET ? A.skin_tint : null

/// Returns the images of one state's part inside its tile and what reaches past it, at that layer.
/obj/structure/vehicleparts/frame/car/aircraft/proc/skin_images(state, at_layer = FLOAT_LAYER, tint = null, within = TRUE)
	. = list()
	if (within)
		var/image/I = image(icon = icon, icon_state = state, layer = at_layer, dir = dir)
		I.color = tint
		. += I
	// A loose section ends at its own edge.
	if (icon != AIRFRAME_SHEET || !axis || !airframe_states(AIRFRAME_OUT_SHEET)[state])
		return
	. += airframe_out_image(state, at_layer, dir, tint)

/// Returns the image of what reaches past the tile in one state, centred on the screen: it stays round the tile in a turned view (placed_pictures.dm).
/proc/airframe_out_image(state, at_layer, facing, tint = null)
	var/image/I = image(icon = AIRFRAME_OUT_SHEET, icon_state = state, layer = at_layer, dir = facing)
	I.pixel_w = -world.icon_size
	I.pixel_z = -world.icon_size
	I.color = tint
	return I

/// Adds the paint, trim and damage of this section to skin, an image of its bare state.
/obj/structure/vehicleparts/frame/car/aircraft/proc/coat_skin(image/skin, paint)
	if (paint)
		var/image/coat = image(icon = icon, icon_state = skin.icon_state, dir = dir)
		coat.color = paint
		skin.overlays += coat
	if (icon == AIRFRAME_SHEET && airframe_states(AIRFRAME_SHEET)["[skin.icon_state]_t"])
		skin.overlays += image(icon = icon, icon_state = "[skin.icon_state]_t", dir = dir)
	var/list/marks = airframe_marks() // aircraft_maintenance.dm
	if (marks.len)
		// Drawn as one, the marks end where the skin does.
		skin.appearance_flags |= KEEP_TOGETHER
		skin.overlays += marks

/// Draws this section's skin: its deck or wing, its roof and what reaches past its tile.
/obj/structure/vehicleparts/frame/car/aircraft/proc/draw_skin()
	var/state = skin_state()
	var/paint = skin_paint()
	var/plane = icon == AIRFRAME_SHEET
	if (noroof)
		// A wing is the same from inside and out.
		icon_state = state
		roof = image(icon = icon, loc = src, icon_state = "", layer = 1)
		var/image/skin = image(icon = icon, icon_state = state, dir = dir)
		coat_skin(skin, paint)
		overlays += skin
		if (plane)
			overlays += skin_images(state, FLOAT_LAYER, paint, FALSE)
			overlays += skin_images("[state]_t", FLOAT_LAYER, null, FALSE)
		return
	icon_state = "[state]_floor"
	if (plane && paint)
		var/image/rim = image(icon = icon, icon_state = "[state]_rim", dir = dir)
		rim.color = paint
		overlays += rim
	roof = image(icon = icon, loc = src, icon_state = state, layer = 11, dir = dir)
	coat_skin(roof, paint)
	if (!plane)
		return
	overlays += skin_images(state, 11, paint, FALSE)
	overlays += skin_images("[state]_t", 11, null, FALSE)

// ---- What stands inside ----

/// Draws this object to fit the airframe section it stands on, if it stands on one.
/obj/proc/fit_airframe()
	var/obj/structure/vehicleparts/frame/car/aircraft/F = isturf(loc) ? storey_locate(/obj/structure/vehicleparts/frame/car/aircraft, loc, src) : null
	if (F && F.axis)
		airframe_fit(F)
	else
		airframe_unfit()

/// Draws this object to fit inside airframe section F. Does nothing by default.
/obj/proc/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	return

/// Gives this object its own look back once it is off an airframe.
/obj/proc/airframe_unfit()
	if (icon != AIRFRAME_FITTINGS)
		return FALSE
	icon = initial(icon)
	icon_state = initial(icon_state)
	pixel_x = initial(pixel_x)
	pixel_y = initial(pixel_y)
	return TRUE

/obj/structure/vehicleparts/frame/car/aircraft
	// How far in toward the middle of the plane what stands on this section is
	// drawn: seen from ahead or behind, and from the side, where people are taller
	// than they are wide.
	var/fit_in = 17
	var/fit_in_side = 24

/obj/structure/vehicleparts/frame/car/aircraft/huey
	fit_in = 6
	fit_in_side = 6
/obj/structure/vehicleparts/frame/car/aircraft/r4
	fit_in = 17
	fit_in_side = 19

/// Returns list(pixel_x, pixel_y) toward the plane's centre line for what stands on a section of type F heading facing.
/proc/airframe_fit_shift(obj/structure/vehicleparts/frame/car/aircraft/F, facing, side_by_side = FALSE)
	var/path = "[F]"
	var/toward = findtext(path, "left") ? turn(facing, -90) : (findtext(path, "right") ? turn(facing, 90) : 0)
	if (!toward)
		return list(0, 0)
	var/much = (side_by_side || (facing & (NORTH | SOUTH))) ? initial(F.fit_in) : initial(F.fit_in_side)
	var/state = initial(F.hull_state)
	if (findtext(state, "big_") == 1)
		// Her hull narrows toward the tail.
		much = findtext(state, "aft") ? 14 : 10
	return list(toward == EAST ? much : (toward == WEST ? -much : 0), toward == NORTH ? much : (toward == SOUTH ? -much : 0))

/// Fits everything standing on this section inside the plane, or gives it its own look back once the plane is apart.
/obj/structure/vehicleparts/frame/car/aircraft/proc/fit_contents()
	if (!isturf(loc))
		return
	for (var/obj/O in storey_contents(loc, src))
		if (axis)
			O.airframe_fit(src)
		else
			O.airframe_unfit()

/obj/structure/engine/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	if (engineclass != "carengine")
		return
	icon = AIRFRAME_FITTINGS
	icon_state = "[airframe_engine]_[broken ? "broken" : (on ? "on" : "static")]"
	dir = F.dir
	pixel_x = 0
	pixel_y = 0

/obj/structure/engine/airframe_unfit()
	. = ..()
	if (.)
		// As installed anywhere else.
		icon = 'icons/obj/vehicles/vehicleparts.dmi'
		icon_state = "[engineclass]_[broken ? "broken" : (on ? "on" : "static")]"

/obj/structure/engine
	var/airframe_engine = "aero"
/obj/structure/engine/internal/diesel/premade/v6/turbojet
	airframe_engine = "turbo"
/obj/structure/engine/internal/diesel/premade/v6/turboshaft
	airframe_engine = "turbo"

/obj/item/weapon/reagent_containers/glass/barrel/fueltank/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	if (!anchored || !storey_locate(/obj/structure/engine, F.loc, src))
		airframe_unfit()
		return
	dir = F.dir
	if (icon == AIRFRAME_FITTINGS)
		return
	icon = AIRFRAME_FITTINGS
	icon_state = "tank"
	update_icon()

/obj/item/weapon/reagent_containers/glass/barrel/fueltank/airframe_unfit()
	. = ..()
	if (.)
		update_icon()

/obj/structure/bed/chair/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	var/list/shift = airframe_fit_shift(F.type, F.dir)
	airframe_shifted = TRUE
	pixel_x = shift[1]
	pixel_y = shift[2]
	if (buckled_mob)
		buckled_mob.pixel_x = pixel_x
		buckled_mob.pixel_y = pixel_y

/obj/structure/bed/chair
	// Moved in to fit an airframe section.
	var/tmp/airframe_shifted = FALSE

/obj/structure/bed/chair/airframe_unfit()
	. = ..()
	if (!airframe_shifted)
		return
	airframe_shifted = FALSE
	pixel_x = initial(pixel_x)
	pixel_y = initial(pixel_y)
	if (buckled_mob)
		buckled_mob.pixel_x = pixel_x
		buckled_mob.pixel_y = pixel_y

/obj/structure/bed/chair/carseat/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	icon = AIRFRAME_FITTINGS
	icon_state = "seat"
	dir = F.dir
	update_layer()
	..()

/obj/structure/table/carboot/airframe_fit(obj/structure/vehicleparts/frame/car/aircraft/F)
	var/list/shift = airframe_fit_shift(F.type, F.dir, TRUE)
	icon = AIRFRAME_FITTINGS
	icon_state = "bay"
	dir = F.dir
	pixel_x = shift[1]
	pixel_y = shift[2]

// ---- A plane being built in a hangar (vehicle_projects.dm) ----

/// Returns the images of one state at both sheets' sizes, facing SOUTH.
/proc/airframe_project_state(state, tint = null)
	. = list()
	var/image/I = image(icon = AIRFRAME_SHEET, icon_state = state, dir = SOUTH)
	I.color = tint
	. += I
	if (!airframe_states(AIRFRAME_OUT_SHEET)[state])
		return
	. += airframe_out_image(state, FLOAT_LAYER, SOUTH, tint)

/// Returns the images of a finished section of type F, for a plane drawn as look in tint.
/proc/airframe_project_skin(obj/structure/vehicleparts/frame/car/aircraft/F, look, tint)
	var/state = airframe_state(initial(F.hull_icon), look, initial(F.hull_state))
	if (initial(F.hull_icon) != AIRFRAME_SHEET)
		return list(image(icon = initial(F.hull_icon), icon_state = state, dir = SOUTH))
	. = airframe_project_state(state, tint)
	if (airframe_states(AIRFRAME_SHEET)["[state]_t"])
		. += airframe_project_state("[state]_t")
	if (initial(F.prop_state))
		. += airframe_project_state(initial(F.prop_state))

/// Returns the image of an engine, tank or seat of type path as it stands on a section of type F, or null for anything else.
/proc/airframe_project_fitting(obj/path, F)
	var/state = null
	if (ispath(path, /obj/structure/engine))
		var/obj/structure/engine/E = path
		if (initial(E.engineclass) == "carengine")
			state = "[initial(E.airframe_engine)]_static"
	else if (ispath(path, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
		state = "tank"
	else if (ispath(path, /obj/structure/bed/chair/carseat))
		state = "seat"
	if (!state)
		return null
	var/list/shift = state == "seat" ? airframe_fit_shift(F, SOUTH) : list(0, 0)
	return image(icon = AIRFRAME_FITTINGS, icon_state = state, dir = SOUTH, pixel_x = shift[1], pixel_y = shift[2])

#undef AIRFRAME_FITTINGS
#undef AIRFRAME_OUT_SHEET
#undef AIRFRAME_SHEET
