// The ready designs `/civ design` picks from (tests/design_catalogue/run.py). Every kind of
// design sheet but the house, drawn here with the game's own sheets, read back from its design
// code and kept only when the sheet's checks find neither an error nor a warning. Engines,
// tanks, masts, crew and rocket stages are sized by trying the smallest first. Each design is
// written as one JSON line to designs.txt, and one line per design that failed to rejects.txt.

/world
	maxx = 3
	maxy = 3
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/design_catalogue/New()
	return

var/global/catalogue_kept = 0

/world/New()
	spawn(0)
		var/failed
		design_any_age = TRUE
		try
			text2file(json_encode(vehicle_mfd_page()), "display.txt")
			catalogue_vehicles()
			catalogue_airships()
			catalogue_ships()
			catalogue_submarines()
			catalogue_trains()
			catalogue_railways()
			catalogue_orbit()
			catalogue_seabases()
			catalogue_rockets()
			catalogue_waterworks()
			catalogue_harbors()
			catalogue_contraptions()
		catch (var/exception/E)
			failed = "[E.name] at [E.file]:[E.line]"
		text2file(failed ? "FAIL: [failed]" : "PASS: design catalogue", "result.txt")
		world.log << "DESIGNS KEPT: [catalogue_kept]"
		shutdown()

/// Returns the texts of a design's findings of the given level: error, warning or note.
/proc/catalogue_findings(datum/D, level)
	var/datum/design_report/R = D:check_design()
	. = list()
	for (var/list/F in R.data())
		if (F["level"] == level)
			. += F["text"]
	qdel(R)

/// Returns how many errors and warnings a design has, an error counting as a hundred.
/proc/catalogue_faults(datum/D)
	return length(catalogue_findings(D, "error")) * 100 + length(catalogue_findings(D, "warning"))

/// Returns what stands on a design as list(letter on its sheet, name, how many), in the order drawn.
/proc/catalogue_parts(kind, datum/D)
	var/list/keys = list()
	var/list/table
	switch (kind)
		if ("CAR", "AIR")
			table = kind == "CAR" ? vehicle_draught_parts : air_draught_parts()
			for (var/key in D:cells)
				keys += D:cells[key][3]
		if ("SUB")
			table = sub_draught_fittings
			for (var/key in D:cells)
				keys += D:cells[key][2]
		if ("SHIP")
			table = ship_draught_pieces()
			for (var/key in D:cells)
				keys += D:cells[key][2]
			for (var/level in D:decks)
				for (var/key in D:decks[level])
					keys += D:decks[level][key][1]
		if ("ROCKET")
			table = rocket_plan_pieces()
			keys = D:stack
		if ("STATION", "SEABASE", "CRAFT")
			table = kind == "STATION" ? station_plan_pieces() : (kind == "SEABASE" ? seabase_plan_pieces() : spacecraft_plan_pieces())
			for (var/key in D:cells)
				keys += D:cells[key]
		if ("MECH")
			table = contraption_plan_parts()
			for (var/key in D:cells)
				keys += D:cells[key]
		if ("WATER")
			table = waterworks_parts()
			for (var/list/cell in D:route)
				keys += cell[3]
		if ("TRAIN")
			keys = D:cars
	var/list/counts = list()
	for (var/key in keys)
		if (key)
			counts["[key]"] = counts["[key]"] + 1
	. = list()
	for (var/key in counts)
		. += list(list(key, table ? table[key]["name"] : train_draught_car_name(key), counts[key]))

// tags: planner (the designer named on the command), role, size and whatever else words can choose.
/// Writes design D with its tags when its code reads back clean. Returns TRUE when it was kept.
/proc/catalogue_keep(kind, datum/D, list/tags)
	D:name = tags["name"]
	var/code = D:to_code()
	var/list/K = draught_kinds[kind]
	var/datum/back = length(code) <= K["max"] && design_code_kind(code) == kind ? call(K["read"])(code) : null
	var/list/wrong = back ? catalogue_findings(back, "error") + catalogue_findings(back, "warning") : list("its code cannot be read back ([length(code)] characters)")
	if (wrong.len)
		text2file("[tags["planner"]] [tags["role"]] [tags["size"]] [tags["power"]] [tags["made"]]: [jointext(wrong, " | ")]", "rejects.txt")
		return FALSE
	tags["kind"] = kind
	tags["code"] = code
	tags["notes"] = catalogue_findings(back, "note")
	tags["parts"] = catalogue_parts(kind, back)
	if (hascall(back, "figures"))
		var/list/figures = list()
		for (var/list/F in back:figures())
			figures += list(list(F[1], F[2]))
		tags["figures"] = figures
	if (hascall(back, "summary_text"))
		tags["summary"] = back:summary_text()
	tags["display"] = draught_display(back)
	text2file(json_encode(tags), "designs.txt")
	text2file(json_encode(discord_plan_answer(list("op" = "page", "kind" = kind, "code" = code))), "pages.txt")
	catalogue_kept++
	qdel(back)
	return TRUE

// ---- Cars, trucks, tanks and planes ----

/// Returns the engine sizes tried, smallest first.
/proc/catalogue_engine_sizes()
	return list(300, 500, 800, 1000, 1500, 2000, 3000, 4000, 5000, 6000, 8000, 10000, 12000, 15000, 20000, 25000, 30000)

/// Keeps one vehicle layout in every fuel and frame it can be built with.
/proc/catalogue_vehicle(planner, role, size, people, cargo, axis, list/rows, list/frames)
	for (var/frame in frames)
		var/list/drawn = list()
		for (var/row in rows)
			drawn += axis == "plane" ? row : replacetextEx(row, "s", frame)
		for (var/fuel in list("gasoline", "diesel", "ethanol", "biodiesel"))
			var/datum/vehicle_draught/best
			var/least = INFINITY
			for (var/cc in catalogue_engine_sizes())
				var/datum/vehicle_draught/D = vehicle_draught_from_rows(role, axis, fuel, cc, drawn)
				var/faults = D.engine == fuel && D.cc == cc ? catalogue_faults(D) : INFINITY
				if (faults < least)
					qdel(best)
					best = D
					least = faults
				else
					qdel(D)
				if (!least)
					break
			catalogue_keep("CAR", best, list("planner" = planner, "role" = role, "size" = size, "power" = fuel, "made" = axis == "plane" ? "steel" : frame == "w" ? "wood" : "steel", "people" = people, "cargo" = cargo, "name" = role))
			qdel(best)

/proc/catalogue_vehicles()
	var/list/both = list("s", "w")
	var/list/steel = list("s")
	catalogue_vehicle("car", "car", "small", 2, 0, "car", list("sWE sWT", "sWD sWC"), both)
	catalogue_vehicle("car", "car", "medium", 4, 0, "car", list("sWE sWT", "s.D s.C", "sWC sWC"), both)
	catalogue_vehicle("car", "car", "large", 6, 0, "car", list("sWE sWT", "s.D s.C", "s.C s.C", "sWC sWC"), both)
	catalogue_vehicle("car", "truck", "small", 2, 40, "car", list("sWE sWT", "s.D s.C", "sWH sWH"), both)
	catalogue_vehicle("car", "truck", "medium", 2, 80, "car", list("sWE sWT", "s.D s.C", "s.H s.H", "sWH sWH"), both)
	catalogue_vehicle("car", "truck", "large", 2, 120, "car", list("sWE sWT", "s.D s.C", "s.H s.H", "s.H s.H", "sWH sWH"), both)
	catalogue_vehicle("car", "bus", "medium", 8, 0, "heavy", list("sWE sWT", "s.D s.C", "s.C s.C", "s.C s.C", "sWC sWC"), both)
	catalogue_vehicle("car", "bus", "large", 11, 0, "heavy", list("sWE s.D sWT", "s.C s.C s.C", "s.C s.. s.C", "s.C s.. s.C", "sWC s.C sWC"), both)
	catalogue_vehicle("tank", "tank", "small", 5, 0, "heavy", list("sKE s.X sKC", "s.D s.U s.L", "sK. s.. sK."), steel)
	catalogue_vehicle("tank", "tank", "medium", 5, 20, "heavy", list("sKE s.X sKC", "s.D s.U s.L", "s.. s.. s..", "sKH s.. sK."), steel)
	catalogue_vehicle("tank", "tank", "large", 8, 20, "heavy", list("sKE s.X s.. sKC", "s.D s.U s.. s.L", "s.. s.. s.. s..", "s.L s.. s.U s..", "sK. s.H s.. sK."), steel)
	catalogue_vehicle("tank", "armoured car", "small", 4, 0, "heavy", list("sWE sWX", "s.D s.U", "sW. sWL"), steel)
	catalogue_vehicle("tank", "troop carrier", "medium", 8, 0, "heavy", list("sKE s.X sKD", "s.C s.. s.C", "s.C s.. s.C", "sKC s.C sKC"), steel)
	catalogue_vehicle("tank", "tracked truck", "medium", 2, 100, "heavy", list("sKE s.X sKD", "s.C s.. s.H", "s.H s.. s.H", "sKH s.. sKH"), steel)
	catalogue_vehicle("plane", "light plane", "small", 1, 0, "plane", list("aWE a.. aWT", "a.. a.D a..", "aW. a.. aW."), steel)
	catalogue_vehicle("plane", "light plane", "medium", 2, 0, "plane", list("aWE a.. aWT", "a.. a.D a..", "a.. a.C a..", "aW. a.. aW."), steel)
	catalogue_vehicle("plane", "passenger plane", "medium", 4, 0, "plane", list("aWE a.. aWT", "a.. a.D a..", "a.. a.C a..", "a.. a.C a..", "aW. a.C aW."), steel)
	catalogue_vehicle("plane", "passenger plane", "large", 7, 0, "plane", list("aW. a.E a.. a.E aW.", "a.Y a.C a.D a.C a.Y", "a.. a.C a.. a.C a..", "a.. a.C a.. a.C a..", "aW. a.. a.. a.. aW."), steel)
	catalogue_vehicle("plane", "cargo plane", "medium", 1, 60, "plane", list("aWE a.. aWT", "a.. a.D a..", "a.. a.H a..", "a.. a.H a..", "aW. a.H aW."), steel)
	catalogue_vehicle("plane", "cargo plane", "large", 1, 120, "plane", list("aW. a.E a.. a.E aW.", "a.Y a.. a.D a.. a.Y", "a.. a.H a.. a.H a..", "a.. a.H a.. a.H a..", "a.. a.H a.. a.H a..", "aW. a.. a.. a.. aW."), steel)
	catalogue_vehicle("plane", "crop duster", "medium", 1, 0, "plane", list("aWE a.. aWT", "a.P a.D a.P", "a.. a.. a..", "aW. a.. aW."), steel)
	catalogue_vehicle("plane", "fighter", "medium", 1, 0, "plane", list("aWE a.. aWT", "a.R a.D a.R", "a.. a.F a..", "aW. a.. aW."), steel)

// ---- Airships ----

/// Keeps one airship shape in each deck and gas cell pair, carrying as many people as she safely lifts.
/proc/catalogue_airship(role, size, width, length, engines, hatches)
	var/list/builds = list("wood" = "pc", "aluminium" = "ac", "steel" = "sr")
	for (var/made in builds)
		var/pair = builds[made]
		for (var/fuel in list("gasoline", "diesel"))
			var/datum/air_draught/best
			for (var/cc in list(100, 200, 300, 400, 500, 600, 800, 1000, 1500, 2000, 3000, 4000, 5000, 6000))
				var/datum/air_draught/D = catalogue_airship_draw(width, length, pair, fuel, cc, engines, hatches)
				if (D && D.engine == fuel && D.cc == cc && D.best_step() >= VESSEL_SPEED_HALF)
					for (var/crew = min(24, width * length), crew >= 2, crew--)
						D.set_crew(crew)
						if (!catalogue_faults(D))
							best = D
							break
				if (best)
					break
				qdel(D)
			if (!best)
				best = catalogue_airship_draw(width, length, pair, fuel, 1000, engines, hatches)
				best.set_crew(2)
			catalogue_keep("AIR", best, list("planner" = "airship", "role" = role, "size" = size, "power" = fuel, "made" = made, "people" = best.crew, "cargo" = 0, "name" = role))
			qdel(best)

/// Draws an airship: pointed ends, gas over every tile, the helm forward and each engine aft with its tank behind it.
/proc/catalogue_airship_draw(width, length, pair, fuel, cc, engines, hatches)
	var/middle = (width + 1) / 2
	var/list/rows = list()
	for (var/row = 1, row <= length, row++)
		var/list/tiles = list()
		for (var/col = 1, col <= width, col++)
			var/off = abs(col - middle)
			if ((row == 1 || row == length) && off > (width > 3 ? 1 : 0))
				tiles += "..."
				continue
			var/part = "."
			if (row == 1 && !off)
				part = "W"
			else if (row == length - 2 && (engines == 2 ? off == middle - 1 : !off))
				part = "E"
			else if (row == length - 1 && (engines == 2 ? off == middle - 1 : !off))
				part = cc > 1500 ? "X" : (cc > 500 ? "T" : "Y")
			else if (hatches && off == 1 && row > 1 && row < length - 2 && (row % 2) == 0)
				part = "B"
			tiles += "[pair][part]"
		rows += jointext(tiles, " ")
	return air_draught_from_rows("airship", fuel, cc, 2, rows)

/proc/catalogue_airships()
	for (var/role in list("airship", "airship bomber"))
		var/bombs = role == "airship bomber"
		catalogue_airship(role, "small", 3, 5, 1, bombs)
		catalogue_airship(role, "medium", 5, 7, 2, bombs)
		catalogue_airship(role, "large", 5, 12, 2, bombs)

// ---- Ships ----

/// Returns TRUE when a free tile of her main deck took the piece.
/proc/catalogue_ship_put(datum/ship_draught/D, x, y, piece, piece_dir = NORTH)
	var/list/C = D.cells["[x],[y]"]
	if (!C || C[2])
		return FALSE
	return D.set_piece(x, y, piece, piece_dir)

/// Draws a ship: helm at the stern, pointed bow, her drive down the middle and what the role carries.
/proc/catalogue_ship_draw(role, width, length, power, made, drives, anchors)
	var/datum/ship_draught/D = new
	var/middle = (width - 1) / 2
	var/steel = made == "steel"
	for (var/y = 0, y < length, y++)
		var/half = min(middle, length - 1 - y) // one tile at the bow, then wider
		for (var/x = middle - half, x <= middle + half, x++)
			D.set_floor(x, y, steel ? "s" : "w")
	var/straight = length - 1 - middle // rows of full width
	D.set_piece(middle, 0, "T")
	for (var/i = 0, i < anchors, i++)
		D.set_piece(middle, length - 1 - i, made == "wood" && width == 3 ? "K" : "A")
	var/list/engines = list("steam" = "E", "gasoline" = "EG", "diesel" = "ED", "biodiesel" = "EB", "ethanol" = "EA")
	switch (power)
		if ("sail")
			for (var/i = 1, i <= drives, i++)
				catalogue_ship_put(D, middle, round(length * (i - 0.4) / drives), "M")
		if ("oars")
			for (var/y = 1, y <= straight, y++)
				D.set_piece(0, y, "R", EAST)
				D.set_piece(width - 1, y, "R", WEST)
		else
			for (var/i = 1, i <= drives, i++)
				catalogue_ship_put(D, middle, i * 2 + 1, engines[power])
				if (power != "steam")
					catalogue_ship_put(D, middle + 1, i * 2 + 1, "FT")
	catalogue_ship_put(D, width == 3 ? middle : 1, 1, "P")
	if (role == "warship")
		if (steel && width > 3)
			catalogue_ship_put(D, middle, length - 1 - anchors - 1, "GT", NORTH)
			catalogue_ship_put(D, middle + 1, length - 1 - anchors - 1, "SR")
		for (var/y = 2, y <= straight, y += (width > 3 ? 2 : 3))
			catalogue_ship_put(D, 0, y, steel ? "Z" : "H", WEST)
			catalogue_ship_put(D, width - 1, y, steel ? "Z" : "H", EAST)
	if (width == 3)
		if (role == "cargo ship" || role == "boat")
			for (var/y = 2, y <= straight, y += 2)
				catalogue_ship_put(D, 0, y, "C")
				if (role == "cargo ship")
					catalogue_ship_put(D, 2, y, "C")
		return D
	// A hold under her middle, with a ladder down beside the drive line.
	if (power == "oars" && role == "boat")
		return D
	var/low = 3
	var/high = straight - 1
	for (var/x = 1, x < width - 1, x++)
		for (var/y = low, y <= high, y++)
			D.set_deck(-1, x, y, TRUE)
	for (var/y = low, y <= high, y++)
		if (!D.cells["1,[y]"][2])
			D.set_deck_piece(-1, 1, y, "X")
			break
	var/stowed = role == "passenger ship" ? "B" : "C"
	for (var/y = low, y <= high, y++)
		if (role == "warship" && y % 2)
			continue
		D.set_deck_piece(-1, width - 2, y, stowed)
		if (y > low + 1 && role != "warship")
			D.set_deck_piece(-1, 1, y, stowed)
	D.set_deck_piece(-1, middle, low, "P")
	return D

/// Keeps one ship role and size in every drive and hull, with as few drives as carry her at a fair speed.
/proc/catalogue_ship(role, size, width, length, list/drives, list/hulls)
	for (var/made in hulls)
		for (var/power in drives)
			var/datum/ship_draught/best
			var/least = INFINITY
			for (var/count = 1, count <= 8, count++)
				for (var/anchors = 1, anchors <= 3, anchors++)
					var/datum/ship_draught/D = catalogue_ship_draw(role, width, length, power, made, count, anchors)
					var/faults = catalogue_faults(D) + (D.best_step() >= VESSEL_SPEED_HALF ? 0 : 0.5)
					if (faults < least)
						qdel(best)
						best = D
						least = faults
					else
						qdel(D)
					if (!least)
						break
				if (!least || power == "oars")
					break
			catalogue_keep("SHIP", best, list("planner" = "ship", "role" = role, "size" = size, "power" = power, "made" = made, "people" = role == "passenger ship" ? best.piece_count("B") : 0, "cargo" = best.piece_count("C"), "name" = "[power == "sail" ? "sailing " : (power == "steam" ? "steam " : "")][role]"))
			qdel(best)

/proc/catalogue_ships()
	var/list/engines = list("steam", "gasoline", "diesel")
	var/list/both = list("wood", "steel")
	catalogue_ship("boat", "small", 3, 7, list("oars", "sail", "gasoline", "diesel"), both)
	catalogue_ship("boat", "medium", 3, 10, list("oars", "sail") + engines, both)
	catalogue_ship("boat", "large", 5, 14, list("oars", "sail") + engines, both)
	for (var/role in list("cargo ship", "passenger ship", "warship"))
		if (role != "passenger ship")
			catalogue_ship(role, "small", 3, 11, list("sail") + engines, both)
		catalogue_ship(role, "medium", 5, 14, list("sail") + engines, both)
		catalogue_ship(role, "large", 7, 20, list("sail") + engines, both)

// ---- Submarines ----

/proc/catalogue_submarine(role, size, list/fittings, list/hatch_rows, list/walls)
	var/length = 4
	for (var/spot in fittings)
		length = max(length, text2num(splittext(spot, ",")[2]) + 1)
	var/datum/sub_draught/D = new(length)
	for (var/row in hatch_rows)
		D.set_frame(1, row, "x")
		D.set_frame(3, row, "x")
	for (var/row in walls)
		D.set_wall(1, row, "b")
		D.set_wall(2, row, "d")
		D.set_wall(3, row, "b")
	var/berths = 0
	for (var/spot in fittings)
		var/list/xy = splittext(spot, ",")
		D.set_fitting(text2num(xy[1]), text2num(xy[2]), fittings[spot])
		berths += fittings[spot] == "B"
	catalogue_keep("SUB", D, list("planner" = "submarine", "role" = role, "size" = size, "power" = "diesel", "made" = "steel", "people" = berths, "cargo" = 0, "name" = role))
	qdel(D)

/proc/catalogue_submarines()
	catalogue_submarine("scout submarine", "small", list("2,1" = "W", "1,2" = "S", "3,2" = "E", "1,3" = "A", "3,3" = "L"), list(2), list(3))
	catalogue_submarine("scout submarine", "medium", list("2,1" = "W", "1,2" = "S", "3,2" = "L", "1,4" = "E", "3,4" = "A"), list(3), list(3, 4))
	catalogue_submarine("scout submarine", "large", list("2,1" = "W", "1,2" = "S", "3,2" = "L", "1,3" = "E", "3,3" = "A", "1,5" = "E", "3,5" = "A"), list(4), list(4, 5))
	catalogue_submarine("long range submarine", "medium", list("2,1" = "W", "1,2" = "S", "3,2" = "L", "1,3" = "B", "3,3" = "B", "1,5" = "E", "3,5" = "A"), list(4), list(3, 4, 5))
	catalogue_submarine("long range submarine", "large", list("2,1" = "W", "1,2" = "S", "3,2" = "L", "1,3" = "B", "3,3" = "B", "1,5" = "E", "3,5" = "E", "1,6" = "A", "3,6" = "A"), list(4), list(3, 4, 5))
	catalogue_submarine("torpedo submarine", "small", list("1,1" = "T", "3,1" = "T", "2,1" = "W", "1,2" = "S", "3,2" = "E", "1,3" = "A", "3,3" = "L"), list(2), list(3))
	catalogue_submarine("torpedo submarine", "medium", list("1,1" = "T", "3,1" = "T", "2,1" = "W", "1,2" = "S", "3,2" = "L", "1,4" = "E", "3,4" = "A"), list(3), list(3, 4))
	catalogue_submarine("torpedo submarine", "large", list("1,1" = "T", "3,1" = "T", "2,1" = "W", "1,2" = "S", "3,2" = "L", "1,3" = "B", "3,3" = "B", "1,5" = "E", "3,5" = "E", "1,6" = "A", "3,6" = "A"), list(4), list(3, 4, 5))

// ---- Trains and railways ----

/proc/catalogue_trains()
	var/list/sizes = list("small" = 1, "medium" = 3, "large" = 6)
	var/list/heads = list(
		"steam" = list(list("loco_steam"), list("loco_mainline", "tender"), list("loco_mainline", "tender")),
		"diesel" = list(list("loco_diesel"), list("loco_dieselmain"), list("loco_dieselmain")),
		"electric" = list(list("loco_electric"), list("loco_electric"), list("loco_electric")))
	// What each train pulls, in order. A brake van ends it.
	var/list/loads = list(
		"passenger train" = list("coach", "coach", "dining", "coach", "coach", "coach"),
		"night train" = list("sleeper", "dining", "sleeper", "sleeper", "coach", "sleeper"),
		"goods train" = list("boxcar", "open_wagon", "flatbed", "boxcar", "open_wagon", "boxcar"),
		"coal train" = list("hopper", "hopper", "hopper", "hopper", "hopper", "hopper"),
		"fuel train" = list("tank_car", "tank_car", "tank_car", "tank_car", "tank_car", "tank_car"),
		"livestock train" = list("stock_car", "stock_car", "stock_car", "stock_car", "stock_car", "stock_car"),
		"cold food train" = list("ice_car", "ice_car", "ice_car", "ice_car", "ice_car", "ice_car"),
		"mail train" = list("mail_van", "mail_van", "coach", "mail_van", "mail_van", "coach"))
	for (var/role in loads)
		for (var/power in heads)
			for (var/size in sizes)
				var/count = sizes[size]
				var/list/head = heads[power][count == 1 ? 1 : (count == 3 ? 2 : 3)]
				var/list/load = loads[role]
				var/list/cars = head + load.Copy(1, count + 1) + "brake_van"
				catalogue_train(role, size, power, cars)
	// Long trains on bogie coaches and sleepers, twelve places a car. The longest take a second engine.
	var/list/pullers = list("steam" = list("loco_mainline", "tender"), "diesel" = list("loco_dieselmain"))
	for (var/power in pullers)
		for (var/count in list(1, 2, 3, 4, 5, 6, 8))
			var/list/head = pullers[power] + (count > 5 ? pullers[power] : list())
			if (count > 2)
				catalogue_train("passenger train", count < 5 ? "medium" : "large", power, head + catalogue_cars("bogie_coach", count) + "brake_van")
			if (!(count % 2))
				catalogue_train("night train", count < 5 ? "medium" : "large", power, head + catalogue_cars("bogie_sleeper", count) + "brake_van")
			// Coaches for the soldiers and a boxcar for their gear, between armour and flak.
			catalogue_train("troop train", count < 3 ? "small" : (count < 5 ? "medium" : "large"), power, list("flak") + head + "armored" + catalogue_cars("bogie_coach", count) + list("boxcar", "flak"))
	catalogue_train("tram", "small", "electric", list("loco_tram"))
	catalogue_train("tram", "medium", "electric", list("loco_tram", "coach"))
	catalogue_train("tram", "large", "electric", list("loco_tram", "coach", "coach"))
	catalogue_train("armoured train", "small", "steam", list("loco_armored", "armored"))
	catalogue_train("armoured train", "medium", "steam", list("flak", "loco_armored", "armored", "armored"))
	catalogue_train("armoured train", "large", "steam", list("flak", "armored", "loco_armored", "armored", "railgun", "flak"))

/// Returns count cars of one kind.
/proc/catalogue_cars(kind, count)
	. = list()
	for (var/i in 1 to count)
		. += kind

/proc/catalogue_train(role, size, power, list/cars)
	var/datum/train_draught/D = train_draught_example(role, cars)
	if (D.cars.len == cars.len)
		var/list/room = D.room()
		catalogue_keep("TRAIN", D, list("planner" = "train", "role" = role, "size" = size, "power" = power, "made" = "", "people" = room[role == "night train" ? 2 : 1], "cargo" = 0, "cars" = cars.len, "name" = "[power] [role]"))
	else
		text2file("train [role] [size] [power]: a car was refused ([D.cars.len] of [cars.len])", "rejects.txt")
	qdel(D)

/// Lays track from one tile to another in a straight line.
/proc/catalogue_track(datum/rail_plan/D, x1, y1, x2, y2)
	for (var/x = min(x1, x2), x <= max(x1, x2), x++)
		for (var/y = min(y1, y2), y <= max(y1, y2), y++)
			D.set_track(x, y, TRUE)

/proc/catalogue_railway(role, size, datum/rail_plan/D)
	catalogue_keep("RAIL", D, list("planner" = "railway", "role" = role, "size" = size, "power" = "", "made" = "", "people" = 0, "cargo" = 0, "tiles" = D.tile_count(), "name" = role))
	qdel(D)

/proc/catalogue_railways()
	var/list/spans = list("small" = 14, "medium" = 24, "large" = 38)
	for (var/size in spans)
		var/n = spans[size]
		var/datum/rail_plan/line = new
		catalogue_track(line, 2, 20, n + 1, 20)
		catalogue_railway("straight line", size, line)
		var/radius = n > 20 ? 8 : 4
		var/datum/rail_plan/bend = new
		catalogue_track(bend, 2, n + 1, n + 1, n + 1)
		catalogue_track(bend, n + 1, 2, n + 1, n + 1)
		bend.set_curve(n + 1, n + 1, radius)
		catalogue_railway("line with a bend", size, bend)
		// A loop with room for its four wide curves.
		var/datum/rail_plan/loop = new
		var/deep = max(2 * radius + 3, round(n * 0.6))
		catalogue_track(loop, 2, 2, n + 1, 2)
		catalogue_track(loop, 2, deep + 1, n + 1, deep + 1)
		catalogue_track(loop, 2, 2, 2, deep + 1)
		catalogue_track(loop, n + 1, 2, n + 1, deep + 1)
		for (var/x in list(2, n + 1))
			for (var/y in list(2, deep + 1))
				loop.set_curve(x, y, radius)
		catalogue_railway("loop", size, loop)
		// Out, round the end and back beside itself.
		var/datum/rail_plan/turn = new
		var/across = 2 * radius + 3
		catalogue_track(turn, 2, 2, n + 1, 2)
		catalogue_track(turn, 2, across + 1, n + 1, across + 1)
		catalogue_track(turn, n + 1, 2, n + 1, across + 1)
		turn.set_curve(n + 1, 2, radius)
		turn.set_curve(n + 1, across + 1, radius)
		catalogue_railway("line that turns back", size, turn)

// ---- In orbit and under the sea ----

/proc/catalogue_modules(planner, kind, role, size, datum/D, list/rows, made = "")
	var/modules = 0
	var/people = 0
	for (var/row in rows)
		for (var/i = 1, i <= length(row), i++)
			var/key = copytext(row, i, i + 1)
			modules += key != "."
			people += key == "Q"
	catalogue_keep(kind, D, list("planner" = planner, "role" = role, "size" = size, "power" = "", "made" = made, "people" = 0, "quarters" = people, "cargo" = 0, "modules" = modules, "name" = role))
	qdel(D)

/proc/catalogue_station(role, size, list/rows)
	catalogue_modules("station", "STATION", role, size, station_plan_from_rows(role, rows), rows)

/proc/catalogue_spacecraft(role, size, list/decks)
	var/list/rows = list()
	for (var/list/deck in decks)
		rows += deck
	catalogue_modules("spacecraft", "CRAFT", role, size, spacecraft_plan_from_decks(role, decks), rows)

/proc/catalogue_orbit()
	catalogue_station("space station", "small", list(".CQP", ".K.."))
	catalogue_station("space station", "medium", list(".Q..", "GNCP", ".K.."))
	catalogue_station("space station", "large", list(".QGS.", "ANCWP", ".Q.K."))
	catalogue_station("research station", "small", list("QCWP", ".K.."))
	catalogue_station("research station", "medium", list(".QG..", "ANCWP", "..K.."))
	catalogue_station("research station", "large", list(".QWG.", "ANCWP", ".Q.K."))
	catalogue_station("farming station", "small", list("QCGP", ".K.."))
	catalogue_station("farming station", "medium", list(".GG..", "ANCQP", "..K.."))
	catalogue_station("farming station", "large", list(".GGG.", "ANCQP", ".G.K."))
	catalogue_station("storage station", "small", list("QCSP", ".K.."))
	catalogue_station("storage station", "medium", list(".SS..", "ANCQP", "..K.."))
	catalogue_station("storage station", "large", list(".SSS.", "ANCQP", ".S.K."))
	catalogue_station("crew station", "small", list("QCQP", ".K.."))
	catalogue_station("crew station", "medium", list(".QQ..", "ANCQP", "..K.."))
	catalogue_station("crew station", "large", list(".QQQ.", "ANCGP", ".Q.K."))
	catalogue_spacecraft("shuttle", "small", list(list("HA")))
	catalogue_spacecraft("shuttle", "medium", list(list(".Q.", "SHA")))
	catalogue_spacecraft("shuttle", "large", list(list("SNS", "...", "..."), list("QNG", ".H.", ".A.")))
	catalogue_spacecraft("cargo spacecraft", "small", list(list("SHA")))
	catalogue_spacecraft("cargo spacecraft", "medium", list(list(".S.", "SHA", ".Q.")))
	catalogue_spacecraft("cargo spacecraft", "large", list(list("SNS", ".S.", "..."), list("QNS", ".H.", ".A.")))
	catalogue_spacecraft("passenger spacecraft", "small", list(list("QHA")))
	catalogue_spacecraft("passenger spacecraft", "medium", list(list(".Q.", "QHA", ".Q.")))
	catalogue_spacecraft("passenger spacecraft", "large", list(list("QNQ", ".Q.", "..."), list("QNG", ".H.", ".A.")))
	catalogue_spacecraft("research spacecraft", "small", list(list("WHA")))
	catalogue_spacecraft("research spacecraft", "medium", list(list(".W.", "QHA", ".G.")))
	catalogue_spacecraft("research spacecraft", "large", list(list("WNW", ".S.", "..."), list("QNG", ".H.", ".A.")))

/proc/catalogue_seabases()
	var/list/zones = list("shelf" = SEA_ZONE_SHELF, "open water" = SEA_ZONE_OPEN, "deep" = SEA_ZONE_DEEP, "abyss" = SEA_ZONE_ABYSS)
	var/list/plans = list(
		"underwater base" = list(list("QCM"), list(".Q.", "WCM", ".S.", ".A."), list("QQG", "WCS", ".M.", ".A.")),
		"underwater research base" = list(list("QCW", ".M."), list(".W.", "QCW", ".M."), list("QWG", "WCQ", ".M.", ".A.")),
		"underwater farm" = list(list("QCG", ".M."), list(".G.", "QCG", ".M."), list("GGG", "QCQ", ".M.", ".A.")),
		"underwater store" = list(list("QCS", ".M."), list(".S.", "QCS", ".M."), list("SSS", "QCQ", ".M.", ".A.")))
	for (var/role in plans)
		var/list/shapes = plans[role]
		for (var/i = 1, i <= 3, i++)
			for (var/zone in zones)
				catalogue_modules("underwater base", "SEABASE", role, list("small", "medium", "large")[i], seabase_plan_from_rows(role, zones[zone], shapes[i]), shapes[i], zone)

// ---- Rockets ----

// The fewest pieces that fly the mission: tanks and boosters are added until the leg can be flown.
/// Keeps the smallest rocket of each frame that carries the payload through the leg.
/proc/catalogue_rocket(role, size, leg, payload, people, cargo, upper = "V")
	var/list/frames = list("s" = "steel", "a" = "aluminium", "t" = "titanium", "c" = "composite")
	for (var/frame in frames)
		var/datum/rocket_plan/best
		var/least = INFINITY
		for (var/first = 1, first <= 8, first++)
			for (var/second = 1, second <= 5, second++)
				for (var/third = 0, third <= 3, third++)
					for (var/lift = 1, lift <= 3, lift++)
						for (var/boosters = 0, boosters <= 6, boosters += 2)
							var/pieces = first + second + third + lift + boosters * 2 + (third ? 2 : 0)
							if (pieces >= least || first + second + third + lift + length(payload) > ROCKET_PLAN_MAX_PIECES)
								continue
							var/stack = ""
							for (var/i in 1 to lift)
								stack += "E"
							for (var/i in 1 to first)
								stack += "T"
							stack += "DV"
							for (var/i in 1 to second)
								stack += "T"
							if (third)
								stack += "D[upper]"
								for (var/i in 1 to third)
									stack += "T"
							var/datum/rocket_plan/D = rocket_plan_make(role, frame, boosters, stack + payload)
							if (D.supports(ROCKET_LEG_LIFTOFF) && D.supports(ROCKET_LEG_ORBIT) && D.supports(leg) && !catalogue_faults(D))
								qdel(best)
								best = D
								least = pieces
							else
								qdel(D)
		if (!best)
			text2file("rocket [role] [size] [frames[frame]]: nothing flies it", "rejects.txt")
			continue
		catalogue_keep("ROCKET", best, list("planner" = "rocket", "role" = role, "size" = size, "power" = "", "made" = frames[frame], "people" = people, "cargo" = cargo, "name" = role))
		qdel(best)

/proc/catalogue_rockets()
	catalogue_rocket("satellite launcher", "small", ROCKET_LEG_ORBIT, "Q", 0, 0)
	catalogue_rocket("cargo rocket", "small", ROCKET_LEG_ORBIT, "K", 0, 1)
	catalogue_rocket("cargo rocket", "medium", ROCKET_LEG_ORBIT, "KK", 0, 2)
	catalogue_rocket("cargo rocket", "large", ROCKET_LEG_ORBIT, "KKK", 0, 3)
	catalogue_rocket("crew rocket", "small", ROCKET_LEG_RETURN, "XCR", 3, 0)
	catalogue_rocket("crew rocket", "medium", ROCKET_LEG_RETURN, "MLXCR", 3, 0)
	catalogue_rocket("crew rocket", "large", ROCKET_LEG_RETURN, "MKLXCR", 3, 1)
	catalogue_rocket("moon probe", "small", ROCKET_LEG_LANDING, "GQ", 0, 0)
	catalogue_rocket("moon lander", "large", ROCKET_LEG_LUNAR_RETURN, "GMYCR", 3, 0, "N")

// ---- Waterworks, harbors and contraptions ----

/// Returns the plan cells of a route that never runs beside itself: straight, bent or winding.
/proc/catalogue_route(shape)
	. = list()
	switch (shape)
		if ("small")
			for (var/y in 2 to 6)
				. += list(list(4, y))
		if ("medium")
			for (var/y in 1 to 6)
				. += list(list(2, y))
			for (var/x in 3 to 6)
				. += list(list(x, 6))
		if ("large")
			for (var/y in 1 to 7)
				. += list(list(1, y))
			. += list(list(2, 7), list(3, 7))
			for (var/y = 6, y >= 1, y--)
				. += list(list(3, y))
			. += list(list(4, 1), list(5, 1))
			for (var/y in 2 to 7)
				. += list(list(5, y))

/proc/catalogue_waterwork(role, size, made, mode, start, run, end)
	var/datum/waterworks_plan/D = new
	D.mode = mode
	var/list/route = catalogue_route(size)
	for (var/i = 1, i <= route.len, i++)
		var/list/at = route[i]
		D.route += list(list(at[1], at[2], i == 1 ? start : (i == route.len ? end : run)))
	catalogue_keep("WATER", D, list("planner" = "waterworks", "role" = role, "size" = size, "power" = "", "made" = made, "people" = 0, "cargo" = 0, "tiles" = route.len, "name" = role))
	qdel(D)

/proc/catalogue_waterworks()
	for (var/size in list("small", "medium", "large"))
		var/list/runs = list("stone" = "C", "stone arches" = "A", "wood" = "F", "clay" = "P")
		for (var/made in runs)
			catalogue_waterwork("aqueduct to a fountain", size, made, "A", "I", runs[made], "U")
			catalogue_waterwork("aqueduct to a cistern", size, made, "A", "I", runs[made], "V")
		catalogue_waterwork("sewer", size, "stone", "S", "D", "S", "O")
		catalogue_waterwork("sewer", size, "brick", "S", "D", "B", "O")

/proc/catalogue_harbor(role, size, made, code)
	var/datum/harbor_plan/D = harbor_plan_from_code(code)
	if (!D)
		text2file("harbor [role] [size]: [code] cannot be read", "rejects.txt")
		return
	catalogue_keep("HARBOR", D, list("planner" = "harbor", "role" = role, "size" = size, "power" = "", "made" = made, "people" = 0, "cargo" = 0, "tiles" = D.length, "name" = role))
	qdel(D)

/proc/catalogue_harbors()
	var/list/piers = list("small" = 4, "medium" = 8, "large" = 12)
	for (var/size in piers)
		catalogue_harbor("pier", size, "wood", "C13HARBOR/1/timber/[piers[size]]/1/schooner")
		catalogue_harbor("pier", size, "steel", "C13HARBOR/1/steel/[piers[size]]/1/schooner")
	catalogue_harbor("drydock", "small", "", "C13HARBOR/1/dock/16/7/schooner")
	catalogue_harbor("drydock", "medium", "", "C13HARBOR/1/dock/20/9/schooner")
	catalogue_harbor("drydock", "large", "", "C13HARBOR/1/dock/24/11/schooner")
	catalogue_harbor("boathouse", "small", "", "C13HARBOR/1/boathouse/7/7/schooner")
	for (var/hull in list("schooner", "freighter"))
		var/datum/harbor_plan/D = new
		D.part = "slip"
		D.use_hull(hull)
		catalogue_harbor("[hull] slipway", hull == "schooner" ? "medium" : "large", "", D.to_code())
		qdel(D)

// parts: "x,y" = part key; ties: list(trigger cell, actuator cell, ...).
/proc/catalogue_contraption(role, size, list/parts, list/ties)
	var/datum/contraption_plan/D = new
	for (var/cell in parts)
		D.place(cell, parts[cell])
	for (var/i = 1, i < ties.len, i += 2)
		if (!D.tie(ties[i], ties[i + 1]))
			throw EXCEPTION("[role] [size]: a cord was refused")
	catalogue_keep("MECH", D, list("planner" = "contraption", "role" = role, "size" = size, "power" = "", "made" = "", "people" = 0, "cargo" = 0, "name" = role))
	qdel(D)

/proc/catalogue_contraptions()
	catalogue_contraption("doorbell", "small", list("6,8" = "C", "6,5" = "B"), list("6,8", "6,5"))
	catalogue_contraption("doorbell", "medium", list("4,8" = "C", "8,8" = "C", "6,5" = "B"), list("4,8", "6,5", "8,8", "6,5"))
	catalogue_contraption("intruder alarm", "small", list("6,8" = "P", "6,5" = "B"), list("6,8", "6,5"))
	catalogue_contraption("intruder alarm", "medium", list("5,9" = "P", "6,9" = "P", "7,9" = "P", "6,5" = "B"), list("5,9", "6,5", "6,9", "6,5", "7,9", "6,5"))
	catalogue_contraption("intruder alarm", "large", list("5,9" = "P", "6,9" = "P", "7,9" = "P", "3,5" = "B", "9,5" = "B"), list("5,9", "3,5", "5,9", "9,5", "6,9", "3,5", "6,9", "9,5", "7,9", "3,5", "7,9", "9,5"))
	catalogue_contraption("castle gate", "small", list("9,5" = "L", "7,6" = "W", "6,7" = "G"), list("9,5", "7,6"))
	catalogue_contraption("castle gate", "medium", list("9,4" = "L", "9,8" = "L", "8,6" = "W", "6,6" = "G"), list("9,4", "8,6", "9,8", "8,6"))
	catalogue_contraption("castle gate", "large", list("10,6" = "L", "8,4" = "W", "6,4" = "G", "8,8" = "W", "6,8" = "G", "10,3" = "B"), list("10,6", "8,4", "10,6", "8,8", "10,6", "10,3"))
	catalogue_contraption("gate that opens by itself", "small", list("6,9" = "P", "8,6" = "W", "6,6" = "G"), list("6,9", "8,6"))
	catalogue_contraption("gate that opens by itself", "medium", list("6,9" = "P", "6,3" = "P", "8,6" = "W", "6,6" = "G"), list("6,9", "8,6", "6,3", "8,6"))
	catalogue_contraption("sluice gate", "small", list("9,6" = "L", "5,6" = "S"), list("9,6", "5,6"))
	catalogue_contraption("sluice gate", "medium", list("9,6" = "L", "5,5" = "S", "5,6" = "S", "5,7" = "S"), list("9,6", "5,5", "9,6", "5,6", "9,6", "5,7"))
