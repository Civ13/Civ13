// ============================================================
// A drawn vehicle on the displays (docs/vehicle-mfd.md, "Design sheets")
// ------------------------------------------------------------
// A train, land vehicle or airship sheet opens the display page that draws
// the built one: the TRAIN page in a cab, HULL at a driver's station and GAS
// at an airship's helm. The page is theirs; only its reading is made here,
// from the drawing, as the vehicle stands when new with its tanks and gas
// cells full and nobody aboard. A designer window opens it with
// ?<kind>=display, which saves the drawing first, and the open display
// follows every later save.
// ============================================================

/// Returns the reading of the display page that draws this design, or null for a kind no page draws.
/proc/draught_display(datum/D)
	if (istype(D, /datum/train_draught))
		var/datum/train_draught/T = D
		return list("kind" = "train", "page" = "TRAIN", "title" = T.name, "d" = T.display_reading())
	if (istype(D, /datum/vehicle_draught))
		var/datum/vehicle_draught/V = D
		return V.plane() ? null : list("kind" = "vehicle", "page" = "HULL", "title" = V.name, "d" = V.display_reading())
	if (istype(D, /datum/air_draught))
		var/datum/air_draught/A = D
		return list("kind" = "airship", "page" = "GAS", "title" = A.name, "d" = A.display_reading())

// The same rows as mfd_consist() (1713/train_mfd.dm).
/// Returns the TRAIN page reading of the drawn train.
/datum/train_draught/proc/display_reading()
	var/list/rows = list()
	var/tiles = 0
	for (var/i in 1 to cars.len)
		var/kind = cars[i]
		var/car_length = train_car_length(kind)
		tiles += car_length
		var/list/row = list("n" = i, "name" = train_draught_car_name(kind), "weight" = round(train_draught_car_weight(kind), 0.1), "brake" = FALSE, "axle" = "oiled", "wrecked" = FALSE, "locked" = 0, "tiles" = car_length)
		if (train_draught_engine(kind))
			row["engine"] = "stopped"
		rows[++rows.len] = row
	var/heavy = weight()
	var/hauled = pull()
	return list("cars" = rows, "vehicles" = cars.len, "tiles" = tiles, "weight" = round(heavy, 0.1), "pull" = round(hauled, 0.1), "overloaded" = hauled > 0 && heavy > hauled, "braked" = 0, "tail" = "No tail lamp on the last vehicle.", "tail_lit" = FALSE)

// The same figures as mfd_hull() (modular_vehicles/vehicle_mfd.dm). A sheet
// draws no body plates, so no side has a reading.
/// Returns the HULL page reading of the drawn land vehicle.
/datum/vehicle_draught/proc/display_reading()
	var/list/wheels = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2])
			continue
		var/list/at = splittext(key, ",")
		var/across = text2num(at[1]) - (width + 1) / 2
		wheels += list(list(
			"name" = vehicle_draught_movers[C[2]]["name"],
			"side" = across < 0 ? "left" : (across > 0 ? "right" : "centre"),
			"along" = (length + 1) / 2 - text2num(at[2]),
			"condition" = 1,
			"band" = "good"))
	return list("sides" = list(), "engine" = count_parts("E") ? "off" : "none", "wheels" = wheels, "frames" = frame_count(), "leaking" = FALSE, "warn" = list())

// The same figures as mfd_gas() (air_hull_mfd.dm).
/// Returns the GAS page reading of the drawn airship, her cells full of hydrogen as lift() reckons them.
/datum/air_draught/proc/display_reading()
	var/list/helm = part_cells("W")
	var/list/from = helm.len ? splittext(helm[1], ",") : list("[(width + 1) / 2]", "1")
	var/list/bags = list()
	for (var/key in gas_cells())
		var/list/C = cells[key]
		var/list/G = air_draught_cells()[C[2]]
		var/obj/structure/airship_gas_cell/P = G["path"]
		var/list/at = splittext(key, ",")
		bags += list(list("name" = G["name"], "gas" = "hydrogen", "fill" = 1, "holes" = 0, "burnt" = FALSE, "lift" = initial(P.max_lift), "max_lift" = initial(P.max_lift),
			"across" = text2num(at[1]) - text2num(from[1]), "along" = text2num(from[2]) - text2num(at[2])))
	var/list/deck = deck_cells()
	return list("lift" = lift(), "load" = crewed_weight(), "tiles" = deck.len, "landed" = TRUE, "sinking" = FALSE, "falling" = FALSE, "cells" = bags, "hydrogen" = bags.len)

// ---- The sheet as a source of displays ----

/obj/item/ship_draught
	var/tmp/shown_code = null // the drawing shown is of this design code
	var/tmp/list/shown = null

/// Returns the display reading of what is drawn on this sheet, or null.
/obj/item/ship_draught/proc/display()
	if (shown_code != draught_code)
		shown_code = draught_code
		shown = null
		var/list/K = draught_kind_row()
		var/datum/D = K ? call(K["read"])(draught_code) : null
		if (D)
			shown = draught_display(D)
			qdel(D)
	return shown

/obj/item/ship_draught/mfd_pages(mob/user)
	var/list/S = display()
	return S ? list(S["page"]) : null

/obj/item/ship_draught/mfd_kind()
	var/list/S = display()
	return S ? S["kind"] : ""

/obj/item/ship_draught/mfd_title(mob/user)
	var/list/S = display()
	return S ? "[S["title"]]" : "[name]"

/obj/item/ship_draught/mfd_usable(mob/user)
	return ship_designer_can_draw(user, src) && !!display()

/obj/item/ship_draught/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	var/list/S = display()
	return S ? S["d"] : list()

// Opens the display over any this sheet already has open. Returns a line for
// the designer window.
/// Opens the display page that draws this sheet for H and returns what to say about it.
/obj/item/ship_draught/proc/open_display(mob/living/human/H)
	if (!display())
		return "No instrument display draws this one."
	vehicle_mfd_close_all(H, src)
	var/refused = vehicle_mfd_open(H, src)
	return refused ? refused : "Saved on the sheet. The display follows every later save."
