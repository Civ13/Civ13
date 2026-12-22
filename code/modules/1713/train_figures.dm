// ============================================================
// What a drawn train will do (docs/train-sheets.md, "Figures")
// ------------------------------------------------------------
// A train sheet (train_draught.dm) says how the train built from it performs:
// what it weighs empty, what its engines pull, how fast that lets it run, and
// how far a full firebox or tank and a full boiler take its leading engine,
// with and without the tenders next to it.
//
// Nothing here is a second set of sums. The weights, pull, fuel and water are
// the built engines' own figures read from their types, and the sums are the
// procs a running engine calls: train_top_speed(), train_engine_work(),
// train_fuel_per_tile() and train_water_per_tile() (trains.dm), with the
// tender's bunker and tank from train_water.dm. tests/train_draught/probe.dm
// builds a sheet at a rail works and compares.
// ============================================================

/// Returns the engine type a car kind builds, or null when it is no engine.
/proc/train_draught_engine(kind)
	var/list/L = train_car_layout(kind)
	return L ? L["engine"] : null

// A car is a row of sections, each a platform; an engine stands in place of
// one of them with its own weight. What is built into the car weighs on its
// deck like anything else standing there (car_load_weight(), train_platforms.dm).
/// Returns the empty weight of a car of the given kind, in loaded-wagon units.
/proc/train_draught_car_weight(kind)
	var/obj/structure/trains/platform/P = /obj/structure/trains/platform
	var/obj/structure/trains/locomotive/E = train_draught_engine(kind)
	var/list/L = train_car_layout(kind)
	var/sections = train_car_length(kind)
	. = E ? initial(E.train_weight) + max(0, sections - 1) * initial(P.train_weight) : sections * (L && L["weight"] || initial(P.train_weight))
	if (L)
		for (var/list/seg in L["segments"])
			for (var/path in seg["fit"])
				if (path)
					. += TRAIN_DECK_THING

/// Returns the empty weight of the whole train.
/datum/train_draught/proc/weight()
	. = 0
	for (var/kind in cars)
		. += train_draught_car_weight(kind)

/// Returns what all its engines pull at full speed, themselves included.
/datum/train_draught/proc/pull()
	. = 0
	for (var/i in engines())
		var/obj/structure/trains/locomotive/E = train_draught_engine(cars[i])
		. += initial(E.haul)

/// Returns the position of the engine nearest the front, or 0 with none.
/datum/train_draught/proc/lead_engine()
	var/list/E = engines()
	return E.len ? E[1] : 0

// As cruise_speed() finds it at full throttle: the leading engine's top
// speed, less in proportion when the train outweighs what its engines pull.
/// Returns the tiles a second the empty train makes at full throttle, or 0 with no engine.
/datum/train_draught/proc/top_speed()
	var/lead = lead_engine()
	if (!lead)
		return 0
	var/obj/structure/trains/locomotive/E = train_draught_engine(cars[lead])
	return train_top_speed(initial(E.max_train_speed)) * min(1, pull() / max(1, weight()))

/// Returns how many tenders stand right next to the car at position i.
/datum/train_draught/proc/tenders_beside(i)
	. = 0
	for (var/n in list(i - 1, i + 1))
		if (n >= 1 && n <= cars.len && cars[n] == "tender")
			.++

// At full throttle on the empty train. An engine burns by its own rating.
/// Returns the fuel the engine at position i burns a tile at full throttle.
/datum/train_draught/proc/engine_fuel_per_tile(i)
	var/obj/structure/trains/locomotive/E = train_draught_engine(cars[i])
	return train_fuel_per_tile(train_full_notch(), weight(), initial(E.haul))

/// Returns the fuel units the engine at position i holds, or 0 when it burns none.
/datum/train_draught/proc/engine_fuel(i)
	var/obj/structure/trains/locomotive/E = train_draught_engine(cars[i])
	return initial(E.max_fuel)

/// Returns the tiles a full firebox or tank takes the engine at position i, with or without the tenders beside it.
/datum/train_draught/proc/fuel_tiles(i, with_tenders = FALSE)
	var/fuel = engine_fuel(i)
	if (!fuel)
		return 0
	if (with_tenders && train_draught_is_steam(cars[i]))
		fuel += tenders_beside(i) * train_tender_fuel_max()
	return round(fuel / engine_fuel_per_tile(i))

/// Returns the water the steam engine at position i carries in its tank and boiler, or 0 when it is not steam.
/datum/train_draught/proc/engine_water(i)
	var/obj/structure/trains/locomotive/coal/E = train_draught_engine(cars[i])
	if (!ispath(E, /obj/structure/trains/locomotive/coal))
		return 0
	return initial(E.max_water) + initial(E.max_boiler)

/// Returns the tiles its water takes the steam engine at position i at full throttle, with or without the tenders beside it.
/datum/train_draught/proc/water_tiles(i, with_tenders = FALSE)
	var/water = engine_water(i)
	if (!water)
		return 0
	if (with_tenders)
		water += tenders_beside(i) * train_tender_water_max()
	var/obj/structure/trains/locomotive/E = train_draught_engine(cars[i])
	return round(water / train_water_per_tile(train_engine_work(train_full_notch(), weight(), initial(E.haul))))

/// Returns list(seats, beds) of a car of the given kind.
/proc/train_draught_car_room(kind)
	. = list(0, 0)
	var/list/L = train_car_layout(kind)
	for (var/list/seg in L["segments"])
		for (var/path in seg["fit"])
			if (ispath(path, /obj/structure/bed))
				.[ispath(path, /obj/structure/bed/chair) ? 1 : 2]++

/// Returns list(seats, beds) of the whole train.
/datum/train_draught/proc/room()
	. = list(0, 0)
	for (var/kind in cars)
		var/list/R = train_draught_car_room(kind)
		.[1] += R[1]
		.[2] += R[2]

// The window's figures and the sheet's own summary both read this. Each row
// is list("label", "value", "hint").
/// Returns the sheet's performance figures as rows of label, value and hint.
/datum/train_draught/proc/figures()
	. = list()
	if (!cars.len)
		return
	var/heavy = weight()
	var/hauled = pull()
	var/list/E = engines()
	. += list(list("Weight", "[heavy] empty", "In loaded-wagon units, with its engines and fittings. Each crate or machine put on a deck adds [TRAIN_DECK_THING] and everyone aboard 0.1."))
	var/list/R = room()
	. += list(list("Room", R[1] || R[2] ? jointext((R[1] ? list("[R[1]] seat\s") : list()) + (R[2] ? list("[R[2]] bed\s") : list()), ", ") : "no seats or beds", "What its cars are built with. People can also stand on any open floor."))
	if (!E.len)
		. += list(list("Pull", "no engine", "It must be hauled by an engine coupled to it, or by a horse or ox harnessed to its front car."))
		return
	var/spare = hauled - heavy
	. += list(list("Pull", "[hauled] from [E.len] engine\s", spare >= 0 ? "Its engines pull [hauled] at full speed, so it can load [round(spare, 0.1)] more before it slows." : "Its engines pull [hauled] at full speed and it weighs [heavy] empty: it runs slower in proportion, and its wheels slip sooner from a stand."))
	. += list(list("Top speed", "[round(top_speed(), 0.1)] tiles a second", "Empty at full throttle on level, dry track, the engine at the front leading. Cars pushed ahead of it, snow, a low fire and a load past its pull all slow it."))
	var/lead = E[1]
	var/lead_name = train_draught_car_name(cars[lead])
	var/fuel = engine_fuel(lead)
	if (!fuel)
		. += list(list("Fuel", "none: it runs from the overhead line", "The [lead_name] carries no fuel and runs only under a live overhead line."))
	else
		var/own = fuel_tiles(lead, FALSE)
		var/tended = fuel_tiles(lead, TRUE)
		var/steam = train_draught_is_steam(cars[lead])
		. += list(list("Fuel", "[fuel] units: [own] tiles[tended > own ? ", [tended] with its tender" : ""]", "The [lead_name]'s [steam ? "firebox" : "fuel tank"] at full throttle on the empty train: it burns [round(engine_fuel_per_tile(lead) * 1000, 0.1)] a kilometre (1,000 tiles). A heavier train burns more, an easier throttle less.[steam ? " A tender holds [train_tender_fuel_max()] more, shovelled across by the fireman." : ""]"))
	var/water = engine_water(lead)
	if (water)
		var/own_water = water_tiles(lead, FALSE)
		var/tended_water = water_tiles(lead, TRUE)
		. += list(list("Water", "[water] units: [own_water] tiles[tended_water > own_water ? ", [tended_water] with its tender" : ""]", "The [lead_name]'s tank and boiler at full throttle. A tender's [train_tender_water_max()] runs to the engine by itself; water towers and cranes refill both. A boiler that runs dry drops its plug."))
	if (E.len > 1)
		. += list(list("Helpers", "[E.len - 1] more engine\s", "Every engine burns its own fuel by its own rating; the fuel and water above are the leading engine's."))

/// Returns the performance figures as lines of plain text for the sheet's summary.
/datum/train_draught/proc/figure_lines()
	. = list()
	for (var/list/F in figures())
		. += "[F[1]]: [F[2]]."
