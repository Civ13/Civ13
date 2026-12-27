// ============================================================
// Repair outlines (Space Engineers-style vehicle plan, wave 4: the projector
// used for repairs)
// ------------------------------------------------------------
// A vehicle remembers the sheet it was built from (vehicle_sheet_code,
// craft/vehicle_draught.dm). One built by hand or spawned whole draws its own
// lines the first time someone opens its Inspect window, as "Draw its lines"
// does on paper. The window then lists what the vehicle lacks against that
// sheet, and "Show what's missing" outlines the tiles that need work for the
// one who pressed it, for VEHICLE_OUTLINE_TIME: red where a part is missing,
// broken or gone, amber where one is worn below half. Outlines reuse the jig
// grid of sheet projects. Nothing here is saved but the sheet code.
// ============================================================

#define VEHICLE_OUTLINE_TIME (30 SECONDS)
#define VEHICLE_OUTLINE_LINES 8
#define VEHICLE_OUTLINE_MISSING "#ff4040"
#define VEHICLE_OUTLINE_WORN "#ffb040"

/mob/living/human
	var/tmp/list/vehicle_outline_images = null

/// Draws this vehicle's lines into its sheet memory when it has none. Returns TRUE when it has a sheet now.
/obj/structure/vehicleparts/axis/proc/remember_sheet()
	if (vehicle_sheet_code)
		return TRUE
	var/survey = vehicle_draught_survey(src)
	if (istext(survey) || !survey)
		return FALSE
	var/datum/vehicle_draught/D = survey
	vehicle_sheet_code = D.to_code()
	qdel(D)
	return !!vehicle_sheet_code

/// Returns what this vehicle lacks against its sheet, as an associative list of turf = list of words, laid the way it best fits. Null when it has no sheet or its frames no longer lie the sheet's size.
/obj/structure/vehicleparts/axis/proc/sheet_lacks_by_turf()
	var/datum/vehicle_draught/D = clipped_sheet()
	if (!D)
		return null
	var/datum/vehicle_survey/S = new(src)
	var/list/best = null
	if (!S.refusal && S.width && S.height)
		for (var/facing in list(dir, NORTH, EAST, SOUTH, WEST))
			if (!S.sheet_turf(D, 1, 1, facing))
				continue
			var/list/lacks = list()
			for (var/row = 1, row <= D.length, row++)
				for (var/col = 1, col <= D.width, col++)
					var/list/C = D.cell(col, row)
					if (!C[1])
						continue
					var/turf/T = S.sheet_turf(D, col, row, facing)
					var/list/L = S.sheet_tile_lacks(D, C, T)
					if (L.len && T)
						lacks[T] = L
			if (!best || lacks.len < best.len)
				best = lacks
	qdel(S)
	qdel(D)
	return best

/// Returns the tiles of this vehicle with parts that need work: turf = "missing" (broken or gone) or "worn" (below half).
/obj/structure/vehicleparts/axis/proc/repair_outline_tiles()
	. = list()
	var/list/lacks = sheet_lacks_by_turf()
	for (var/turf/T in lacks)
		.[T] = "missing"
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T || .[T] == "missing")
			continue
		var/state = null
		for (var/side in list("front", "back", "left", "right"))
			var/list/wall = F.wall_list(side)
			if (!wall || !wall[1] || wall[1] == "none" || wall[7])
				continue
			var/full = F.wall_full_health(side)
			if (wall[5] <= 0)
				state = "missing"
				break
			if (full > 0 && wall[5] < full / 2)
				state = "worn"
		if (state != "missing" && F.mwheel)
			if (F.mwheel.broken)
				state = "missing"
			else if (F.mwheel.part_share() < 0.5)
				state = "worn"
		if (state)
			.[T] = state
	if (engine && engine.broken)
		var/turf/T = get_turf(engine)
		if (T)
			.[T] = "missing"

/// Returns the Inspect window's section comparing this vehicle with its sheet, with the outline button.
/obj/structure/vehicleparts/axis/proc/sheet_section(mob/user)
	var/datum/vehicle_draught/D = clipped_sheet()
	if (!D)
		return panel_section("Against its sheet", notes = list("Its lines could not be drawn, so there is nothing to compare it with."), buttons = non_dismantlable ? null : list(panel_button("Strip it down", "strip")))
	var/sheet_name = D.name
	qdel(D)
	var/list/lacks = sheet_lacks_by_turf()
	var/list/rows = list()
	if (isnull(lacks))
		rows += list(panel_row("Sheet", "Its frames no longer lie as the [sheet_name] is drawn", "warn"))
	else if (!lacks.len)
		rows += list(panel_row("Sheet", "Everything on the [sheet_name] is in place", "good"))
	else
		var/shown = 0
		for (var/turf/T in lacks)
			if (++shown > VEHICLE_OUTLINE_LINES)
				break
			var/list/L = lacks[T]
			rows += list(panel_row(vehicle_outline_place(T), english_list(L), "warn"))
		if (lacks.len > VEHICLE_OUTLINE_LINES)
			rows += list(panel_row("And", "[lacks.len - VEHICLE_OUTLINE_LINES] more tile\s", "warn"))
	var/list/notes = list("Compared with the [sheet_name]. Show what's missing outlines the tiles that need work for you alone: red for missing or broken parts, amber for worn ones.")
	var/list/buttons = list(panel_button("Show what's missing", "outline"))
	if (!non_dismantlable)
		buttons += list(panel_button("Strip it down", "strip")) // vehicle_field_strip.dm
	return panel_section("Against its sheet", notes = notes, rows = rows, buttons = buttons)

/// Returns where turf T lies on this vehicle, in words from its front.
/obj/structure/vehicleparts/axis/proc/vehicle_outline_place(turf/T)
	var/turf/at = get_turf(src)
	if (!T || !at)
		return "A tile"
	var/dx = T.x - at.x
	var/dy = T.y - at.y
	var/ahead = 0
	var/right = 0
	switch (dir)
		if (NORTH)
			ahead = dy
			right = dx
		if (SOUTH)
			ahead = -dy
			right = -dx
		if (EAST)
			ahead = dx
			right = -dy
		if (WEST)
			ahead = -dx
			right = dy
	var/list/words = list()
	if (ahead)
		words += "[abs(ahead)] [ahead > 0 ? "ahead" : "back"]"
	if (right)
		words += "[abs(right)] [right > 0 ? "right" : "left"]"
	return words.len ? "[capitalize(jointext(words, ", "))] of the axis" : "At the axis"

/// Shows H outlines over this vehicle's tiles that need work, for VEHICLE_OUTLINE_TIME. Returns how many tiles were outlined.
/obj/structure/vehicleparts/axis/proc/show_repair_outlines(mob/living/human/H)
	if (!istype(H))
		return 0
	clear_repair_outlines(H)
	var/list/tiles = repair_outline_tiles()
	if (!tiles.len)
		to_chat(H, SPAN_NOTICE("Nothing on \the [src] is missing or badly worn."))
		return 0
	H.vehicle_outline_images = list()
	for (var/turf/T in tiles)
		var/image/I = image('icons/obj/vehicles/vehicleparts_boats.dmi', T, "grid", VEHICLE_EDGE_OVERLAY_LAYER)
		I.color = tiles[T] == "missing" ? VEHICLE_OUTLINE_MISSING : VEHICLE_OUTLINE_WORN
		I.alpha = 150
		I.appearance_flags = RESET_COLOR | RESET_ALPHA
		H.vehicle_outline_images += I
	if (H.client)
		H.client.images |= H.vehicle_outline_images
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(clear_repair_outlines), H), VEHICLE_OUTLINE_TIME)
	to_chat(H, SPAN_NOTICE("You look \the [src] over against its sheet: [tiles.len] tile\s need work."))
	return tiles.len

/// Takes away the repair outlines H is being shown.
/proc/clear_repair_outlines(mob/living/human/H)
	if (!istype(H) || !H.vehicle_outline_images)
		return
	if (H.client)
		H.client.images -= H.vehicle_outline_images
	H.vehicle_outline_images = null

#undef VEHICLE_OUTLINE_TIME
#undef VEHICLE_OUTLINE_LINES
#undef VEHICLE_OUTLINE_MISSING
#undef VEHICLE_OUTLINE_WORN
