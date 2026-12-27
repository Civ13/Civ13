// Space settlement phase 1: unmanned survey probes.
//
// A probe never visits a real level (decision D1): the mission console shows a
// coarse survey map of the barren world, generated offline by
// `python3 -m tools.procedural_maps survey` into config/space/survey/<region>.json.
// Each file is keyed by the destination region and records the ir_sha256 of
// the bundle it came from, so a later crewed launch can check that the
// surveyed sites match the real region (survey_map_matches_bundle).
// The player drives the probe across that map, photographs sites and takes
// samples; the ascent stage brings the samples home as real items.
// Every shipped survey map is a destination: the launch rail picks one
// (Mars is region "barren", the Moon is "moon"), and a console keeps a
// separate survey record for each world it has flown to.
//
// Saves: the mission lives in the console's ordinary vars (position, battery,
// revealed cells, carried samples). The only clock is a tmp var, so a restart
// never replays recharge for the time the server was down.

#define SURVEY_MAP_DIR "config/space/survey/"
#define SURVEY_DEFAULT_REGION "barren"
#define SURVEY_MAP_SCHEMA "civ13-survey-map/1"
#define SURVEY_PLAIN "."
#define SURVEY_CRATER "o"
#define SURVEY_CHANNEL "~"
#define SURVEY_ICE "*"
#define SURVEY_RIDGE "^"
#define SURVEY_FUEL_UNITS 60
#define SURVEY_RAIL_CONSOLE_RANGE 7
// One battery point comes back every this many seconds while a mission flies.
#define SURVEY_RECHARGE_SECONDS 3
#define SURVEY_PHOTO_COST 2
#define SURVEY_SAMPLE_COST 5
#define SURVEY_ANALYSIS_TIME 50
#define SURVEY_NOTES_NODE "planetary_survey"
// A probe aimed at a cell lands on a plain within this many cells of it.
#define SURVEY_LANDING_SCATTER 2

/// Returns the movement cost of crossing a survey map cell of the given type.
/proc/survey_move_cost(cell)
	switch (cell)
		if (SURVEY_PLAIN)
			return 1
		if (SURVEY_CRATER, SURVEY_CHANNEL)
			return 2
		if (SURVEY_ICE)
			return 3
	return 0 // ridges and off-map cells are impassable

// Moon regions have ids starting "moon" (the Moon itself is "moon"; later
// colonies get their own ids, see docs/connected-regions-plan.md).
/// Returns TRUE when region names a lunar survey region.
/proc/survey_region_lunar(region)
	return istext(region) && copytext(region, 1, 5) == "moon"

/// Returns the display name of a survey map cell type, with wording suited to lunar regions.
/proc/survey_cell_name(cell, region = null)
	var/lunar = survey_region_lunar(region)
	switch (cell)
		if (SURVEY_PLAIN)
			return "plain"
		if (SURVEY_CRATER)
			return "crater floor"
		if (SURVEY_CHANNEL)
			return lunar ? "rille" : "dry channel"
		if (SURVEY_ICE)
			return lunar ? "shadowed ice" : "ice sheet"
		if (SURVEY_RIDGE)
			return "ridge"
	return "unknown"

// The name players see for a survey destination.
/// Returns the display name of the world a survey region covers.
/proc/survey_world_name(region)
	if (region == SURVEY_DEFAULT_REGION)
		return "Mars"
	if (region == "moon")
		return "the Moon"
	if (survey_region_lunar(region))
		return "the Moon ([region])"
	return capitalize(region)

// ---------------------------------------------------------------- survey map

/datum/survey_map
	var/width = 0
	var/height = 0
	var/cell_tiles = 5 // tiles of the real world one cell covers each way
	var/seed = ""
	var/region = ""
	var/ir_sha256 = "" // the source bundle's IR hash, for survey_map_matches_bundle
	var/list/rows = list() // rows[1] is the southern edge
	var/rows_digest = null
	var/error = null

/// Loads the survey map from JSON text. Records a failure when the text is not valid.
/datum/survey_map/proc/load_text(text)
	var/list/data = null
	try
		data = json_decode(text)
	catch
		data = null
	if (!islist(data) || data["schema"] != SURVEY_MAP_SCHEMA)
		error = "schema"
		return FALSE
	var/list/R = data["rows"]
	if (!islist(R) || R.len < 8 || R.len > 64)
		error = "height"
		return FALSE
	var/w = istext(R[1]) ? length(R[1]) : 0
	if (w < 8 || w > 64)
		error = "width"
		return FALSE
	var/has_plain = FALSE
	for (var/row in R)
		if (!istext(row) || length(row) != w)
			error = "row"
			return FALSE
		for (var/i = 1 to w)
			var/c = copytext(row, i, i + 1)
			if (c == SURVEY_PLAIN)
				has_plain = TRUE
			else if (c != SURVEY_CRATER && c != SURVEY_CHANNEL && c != SURVEY_ICE && c != SURVEY_RIDGE)
				error = "cell"
				return FALSE
	if (!has_plain)
		error = "plains"
		return FALSE
	width = w
	height = R.len
	if (isnum(data["cell_tiles"]))
		cell_tiles = clamp(round(data["cell_tiles"]), 1, 16)
	rows = R.Copy()
	seed = "[data["seed"]]"
	ir_sha256 = istext(data["ir_sha256"]) ? lowertext(data["ir_sha256"]) : ""
	error = null
	return TRUE

// Identifies the terrain itself; cached because rows never change after load.
/// Returns the cached digest of the map rows.
/datum/survey_map/proc/digest()
	if (!rows_digest)
		rows_digest = md5(jointext(rows, ""))
	return rows_digest

/// Returns the cell character at x and y, or null outside the map.
/datum/survey_map/proc/cell(x, y)
	if (!isnum(x) || !isnum(y) || x < 1 || y < 1 || x > width || y > height)
		return null
	return copytext(rows[y], x, x + 1)

/// Returns the list of plain terrain cells of the map.
/datum/survey_map/proc/plain_cells()
	. = list()
	for (var/y = 1 to height)
		for (var/x = 1 to width)
			if (cell(x, y) == SURVEY_PLAIN)
				. += list(list(x, y))

// Loaded survey maps by region id.
var/global/list/space_survey_maps = list()

// Region ids name files, so only lowercase letters and digits pass.
/// Returns TRUE when region is a valid survey region name.
/proc/survey_region_ok(region)
	return istext(region) && length(region) >= 1 && length(region) <= 32 && ckey(region) == region

// The epoch (map.ordinal_age) a world opens in (Val, 2026-11-06): the Moon
// from 1969 (Cold War, 7), Mars from 2026 (Digital Age, 9).
/// Returns the earliest map era in which the survey region opens.
/proc/survey_region_min_age(region)
	if (region == SURVEY_DEFAULT_REGION)
		return 9
	if (survey_region_lunar(region))
		return 7
	return 0

// TRUE when this world's epoch has reached region's opening year.
/// Returns TRUE when the current map era has reached the survey region.
/proc/survey_region_open(region)
	return map && map.ordinal_age >= survey_region_min_age(region)

// Why region cannot be reached yet, or null.
/// Returns the text explaining why a survey region is closed, or null when it is open.
/proc/survey_region_closed_reason(region)
	if (survey_region_open(region))
		return null
	return "[capitalize(survey_world_name(region))] is out of reach until [ordinal_age_year(survey_region_min_age(region))]."

// Region ids of every survey map that ships with the game and loads.
/// Returns the list of survey regions that have a map file.
/proc/space_survey_regions()
	. = list()
	for (var/name in flist(SURVEY_MAP_DIR))
		if (length(name) <= 5 || copytext(name, -5) != ".json")
			continue
		var/region = copytext(name, 1, -5)
		if (get_space_survey_map(region))
			. += region

/// Returns the loaded survey map of region, loading and caching it on first use. Returns null for an invalid region.
/proc/get_space_survey_map(region = SURVEY_DEFAULT_REGION)
	if (!survey_region_ok(region))
		return null
	if (space_survey_maps[region])
		return space_survey_maps[region]
	var/path = "[SURVEY_MAP_DIR][region].json"
	if (!fexists(path))
		return null
	var/datum/survey_map/M = new
	if (!M.load_text(file2text(path)))
		log_debug("space survey: [path] rejected ([M.error])")
		return null
	M.region = region
	space_survey_maps[region] = M
	return M

// TRUE when a bundle manifest (seed.manifest.json text) is the bundle the
// survey map was drawn from. Phase 2 refuses a crewed launch otherwise.
/// Returns TRUE when survey map M matches the hash recorded in manifest_text.
/proc/survey_map_matches_manifest(datum/survey_map/M, manifest_text)
	if (!M || !length(M.ir_sha256) || !istext(manifest_text))
		return FALSE
	var/list/data = null
	try
		data = json_decode(manifest_text)
	catch
		return FALSE
	if (!islist(data) || !islist(data["generation_result"]))
		return FALSE
	var/list/result = data["generation_result"]
	return istext(result["ir_sha256"]) && lowertext(result["ir_sha256"]) == M.ir_sha256

/// Returns TRUE when the survey map of region matches the manifest in bundle_dir.
/proc/survey_map_matches_bundle(region, bundle_dir)
	var/datum/survey_map/M = get_space_survey_map(region)
	var/path = "[bundle_dir]/seed.manifest.json"
	if (!M || !fexists(path))
		return FALSE
	return survey_map_matches_manifest(M, file2text(path))

// ---------------------------------------------------------------- items

/obj/item/space_probe
	name = "survey probe"
	desc = "A small lander with a camera mast, a sample drill and a tiny ascent stage. Load it on a launch rail."
	icon = 'icons/obj/space_payloads.dmi' // tests/sprites/create_space_payloads.py
	icon_state = "probe"
	w_class = ITEM_SIZE_LARGE
	var/battery_max = 100
	var/comms_range = 12
	var/sample_capacity = 3
	var/sight_range = 1
	var/dropout_chance = 8 // percent per move that the relay drops a command
	var/dust_chance = 3 // percent per move that dust halves recharge for the sortie

/obj/item/space_probe/after_load()
	..()
	icon = initial(icon) // one saved before it had its own picture carries an ammunition casing's
	icon_state = initial(icon_state)
	color = initial(color)

/obj/item/space_probe/advanced
	name = "advanced survey probe"
	desc = "A survey lander with a bigger battery, a stronger relay, a wide camera and room for five samples. Load it on a launch rail."
	icon_state = "probe_advanced"
	battery_max = 160
	comms_range = 18
	sample_capacity = 5
	sight_range = 2
	dropout_chance = 0 // the hardened relay never drops a command

/obj/item/space_sample
	name = "regolith sample"
	desc = "A sealed canister of dust from another world. A mission console can analyse it into research notes on Planetary Survey."
	icon = 'icons/obj/mining.dmi'
	icon_state = "ore_glass"
	color = "#c98a62"
	w_class = ITEM_SIZE_SMALL
	var/kind = "regolith"
	var/site = ""

/obj/item/space_sample/rock
	name = "rock sample"
	color = "#8f5c45"
	kind = "rock"

/obj/item/space_sample/sediment
	name = "sediment core"
	color = "#a77c5a"
	kind = "sediment"

/obj/item/space_sample/ice
	name = "ice core"
	color = "#d8f0ff"
	kind = "ice"

/// Returns the sample item type for the given kind of survey sample.
/proc/survey_sample_type(kind)
	switch (kind)
		if ("rock")
			return /obj/item/space_sample/rock
		if ("sediment")
			return /obj/item/space_sample/sediment
		if ("ice")
			return /obj/item/space_sample/ice
	return /obj/item/space_sample

// ---------------------------------------------------------------- launch rail

/obj/structure/launch_rail
	name = "launch rail"
	desc = "A lattice tower that sends a survey probe on its way. Load a probe, fill it with 60 units of rocket propellant, and fly it from a mission console nearby."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "radio_powered"
	anchored = TRUE
	density = TRUE
	var/obj/item/space_probe/loaded = null // carried
	var/fuel = 0
	var/destination = "moon" // survey region id, chosen at the rail
	var/target_x = null // aimed landing cell, or null for anywhere flat
	var/target_y = null

/obj/structure/launch_rail/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Probe: [loaded ? loaded.name : "none"]. Fuel: [fuel]/[SURVEY_FUEL_UNITS]. Destination: [survey_world_name(destination)]. Target: [isnum(target_x) ? "[target_x],[target_y] (lands within [SURVEY_LANDING_SCATTER] cells)" : "anywhere flat"]."))

/obj/structure/launch_rail/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/space_probe))
		if (loaded)
			to_chat(user, SPAN_WARNING("A probe is already loaded."))
			return
		user.remove_from_mob(W)
		W.forceMove(src)
		loaded = W
		to_chat(user, SPAN_NOTICE("You load \the [W] onto \the [src]."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/took = add_fuel(W.reagents)
		if (took > 0)
			to_chat(user, SPAN_NOTICE("You fuel \the [src] ([fuel]/[SURVEY_FUEL_UNITS])."))
		else if (fuel >= SURVEY_FUEL_UNITS)
			to_chat(user, SPAN_WARNING("\The [src] is already fuelled."))
		else
			to_chat(user, SPAN_WARNING("\The [src] burns only rocket propellant."))
		return
	return ..()

/// Adds rocket propellant from reagents R to the rail, up to its capacity. Returns the amount added.
/obj/structure/launch_rail/proc/add_fuel(datum/reagents/R)
	var/amount = min(SURVEY_FUEL_UNITS - fuel, R.get_reagent_amount("rocket_propellant"))
	if (amount <= 0)
		return 0
	R.remove_reagent("rocket_propellant", amount)
	fuel += amount
	return amount

/// Returns an idle survey console in range, preferring prefer, or null if none.
/obj/structure/launch_rail/proc/find_console(obj/structure/survey_console/prefer = null)
	if (prefer && !prefer.mission && !QDELETED(prefer) && get_dist(prefer, src) <= SURVEY_RAIL_CONSOLE_RANGE)
		return prefer
	for (var/obj/structure/survey_console/C in range(SURVEY_RAIL_CONSOLE_RANGE, src))
		if (!C.mission)
			return C
	return null

/obj/structure/launch_rail/attack_hand(mob/user as mob)
	if (!ishuman(user))
		return
	if (!loaded)
		to_chat(user, SPAN_WARNING("Load a survey probe first."))
		return
	if (fuel < SURVEY_FUEL_UNITS)
		to_chat(user, SPAN_WARNING("The probe needs [SURVEY_FUEL_UNITS] units of fuel ([fuel] loaded)."))
		return
	if (!find_console())
		to_chat(user, SPAN_WARNING("No idle mission console within [SURVEY_RAIL_CONSOLE_RANGE] tiles to fly the probe."))
		return
	var/choice = WWinput(user, "Launch \the [loaded] to [survey_world_name(destination)]?", "Launch rail", "Cancel", list("Launch", "Aim", "Destination", "Cancel"))
	if (!in_range(src, user) || user.incapacitated())
		return
	if (choice == "Aim")
		aim(user)
		return
	if (choice == "Destination")
		choose_destination(user)
		return
	if (choice != "Launch")
		return
	var/result = launch()
	if (result)
		to_chat(user, SPAN_WARNING(result))
		return
	visible_message(SPAN_DANGER("\The [src] roars as a probe climbs away on a column of smoke!"))

// Worlds a probe from here can fly to: every shipped survey map except the
// world the rail stands on.
/// Returns an assoc list of destination names to open survey regions the probe may fly to.
/obj/structure/launch_rail/proc/destination_choices()
	. = list()
	for (var/region in space_survey_regions())
		if ((istext(shard_group.region) && region == shard_group.region) || !survey_region_open(region))
			continue
		.[capitalize(survey_world_name(region))] = region

// `at` is where the player stands to work the rail: the rail itself, or the
// mission console that flies it.
/// Asks user which world the probe should fly to and sets it as the destination.
/obj/structure/launch_rail/proc/choose_destination(mob/user, atom/at = null)
	var/list/choices = destination_choices()
	if (!choices.len)
		to_chat(user, SPAN_WARNING("There is no other surveyed world within reach yet."))
		return
	var/label = player_input(user, "Which world should the probe fly to?", "Launch rail", null, "anything", choices, TRUE)
	if (!label || !in_range(at || src, user) || user.incapacitated() || QDELETED(src))
		return
	if (set_destination(choices[label]))
		to_chat(user, SPAN_NOTICE("The rail is set for [survey_world_name(destination)]. The probe will land anywhere flat until you aim it."))

// Points the rail at another surveyed world and clears the aim, which
// belonged to the old world's map.
/// Sets the rail's destination to region. Returns FALSE if the region is unavailable.
/obj/structure/launch_rail/proc/set_destination(region)
	if (!survey_region_ok(region) || !get_space_survey_map(region) || !survey_region_open(region))
		return FALSE
	if (region != destination)
		target_x = null
		target_y = null
	destination = region
	return TRUE

/// Asks user for landing cell coordinates on the destination map, or clears the aim.
/obj/structure/launch_rail/proc/aim(mob/user, atom/at = null)
	var/datum/survey_map/M = get_space_survey_map(destination)
	if (!M)
		to_chat(user, SPAN_WARNING("There is no survey map of the destination to aim at."))
		return
	var/x = player_input(user, "Landing cell, west to east (1-[M.width]). Cancel to clear the aim.", "Aim the probe", null, "num", null, TRUE)
	if (isnull(x))
		target_x = null
		target_y = null
		to_chat(user, SPAN_NOTICE("The probe will land anywhere flat."))
		return
	var/y = player_input(user, "Landing cell, south to north (1-[M.height]).", "Aim the probe", null, "num", null, TRUE)
	if (isnull(y) || !in_range(at || src, user) || QDELETED(src))
		return
	x = round(x)
	y = round(y)
	if (!M.cell(x, y))
		to_chat(user, SPAN_WARNING("That cell is off the survey map."))
		return
	target_x = x
	target_y = y
	to_chat(user, SPAN_NOTICE("Aimed at [x],[y]; the probe lands on flat ground within [SURVEY_LANDING_SCATTER] cells."))

// Returns null on success, or the reason the launch failed. With no cell given
// the rail's aim is used, scattered by up to `scatter` cells.
/// Launches the loaded probe at the destination. Returns a refusal text on failure.
/obj/structure/launch_rail/proc/launch(lx = null, ly = null, scatter = SURVEY_LANDING_SCATTER, obj/structure/survey_console/prefer = null)
	if (!loaded)
		return "Load a survey probe onto the rail first."
	if (fuel < SURVEY_FUEL_UNITS)
		return "The probe needs [SURVEY_FUEL_UNITS] units of rocket propellant ([fuel] loaded)."
	var/obj/structure/survey_console/C = find_console(prefer)
	if (!C)
		return "No idle mission console in range."
	var/closed = survey_region_closed_reason(destination)
	if (closed)
		return "[closed] Choose another destination."
	var/datum/survey_map/M = get_space_survey_map(destination)
	if (!M)
		return "The console has no survey map of the target world."
	if (isnull(lx) && isnum(target_x))
		lx = target_x
		ly = target_y
	var/obj/item/space_probe/P = loaded
	if (!C.begin_mission(P, M, lx, ly, scatter))
		return "There is no flat ground to land on near the aimed cell."
	loaded = null
	fuel = 0
	qdel(P)
	return null

/obj/structure/launch_rail/Destroy()
	if (loaded)
		loaded.forceMove(get_turf(src))
		loaded = null
	return ..()

// ---------------------------------------------------------------- mission console

/obj/structure/survey_console
	name = "mission console"
	desc = "Flies survey probes over another world and analyses the samples they bring back."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	var/mission = FALSE
	var/probe_name = ""
	var/map_seed = ""
	var/map_width = 0
	var/map_height = 0
	var/probe_x = 0
	var/probe_y = 0
	var/land_x = 0
	var/land_y = 0
	var/battery = 0
	var/battery_max = 0
	var/comms_range = 0
	var/sample_capacity = 0
	var/sight_range = 1
	// The survey record outlives each mission (later phases read it to pick
	// landing zones); it resets only when the survey map itself changes.
	var/revealed = "" // one character per cell, "1" once any probe saw it
	var/list/samples = list() // sample kinds aboard
	var/list/sampled = list() // "x,y" cells already drilled, on any mission
	var/list/photographed = list() // "x,y" cells already recorded, on any mission
	var/list/landing_sites = list() // "x,y" of every probe landing
	var/list/analysed_kinds = list() // sample kinds this console has analysed
	var/map_region = ""
	var/map_digest = "" // md5 of the rows the record was made from: a rebuilt map with the same seed still differs
	// The survey records of the other worlds this console has flown to, as
	// region id = JSON text, so flying to the Moon keeps the Mars record.
	var/list/survey_archive = list()
	var/dropout_chance = 0
	var/dust_chance = 0
	var/dusty = FALSE // dust on the panels halves recharge for this sortie
	// A probe flown on a modular rocket (rocket_missions.dm) has no ascent
	// stage: it maps until the mission is abandoned.
	var/one_way = FALSE
	var/tmp/last_recharge = null

// Picks the landing cell: anywhere flat with no aim, else a plain within
// `scatter` cells of the aim (the aim itself only when scatter is 0).
/// Returns the cell where a lander touches down on map M near lx and ly, scattered by scatter.
/proc/survey_landing_cell(datum/survey_map/M, lx, ly, scatter)
	if (isnull(lx) || isnull(ly))
		return pick(M.plain_cells())
	if (scatter <= 0)
		return M.cell(lx, ly) == SURVEY_PLAIN ? list(lx, ly) : null
	var/list/options = list()
	for (var/y = ly - scatter to ly + scatter)
		for (var/x = lx - scatter to lx + scatter)
			if (M.cell(x, y) == SURVEY_PLAIN)
				options += list(list(x, y))
	return options.len ? pick(options) : null

/// Starts a mission with probe P on survey map M. Returns FALSE if it cannot begin.
/obj/structure/survey_console/proc/begin_mission(obj/item/space_probe/P, datum/survey_map/M, lx = null, ly = null, scatter = 0)
	if (mission || !istype(P) || !M)
		return FALSE
	var/list/site = survey_landing_cell(M, lx, ly, scatter)
	if (!site)
		return FALSE
	lx = site[1]
	ly = site[2]
	switch_record(M.region)
	if (map_region != M.region || map_seed != M.seed || map_digest != M.digest() || map_width != M.width || map_height != M.height || length(revealed) != M.width * M.height)
		reset_survey(M)
	mission = TRUE
	probe_name = P.name
	land_x = lx
	land_y = ly
	probe_x = lx
	probe_y = ly
	battery_max = P.battery_max
	battery = battery_max
	comms_range = P.comms_range
	sample_capacity = P.sample_capacity
	sight_range = P.sight_range
	dropout_chance = P.dropout_chance
	dust_chance = P.dust_chance
	dusty = FALSE
	samples = list()
	landing_sites |= "[lx],[ly]"
	reveal_around(probe_x, probe_y)
	last_recharge = world.time
	return TRUE

// The active survey record as plain data.
/// Returns the console's survey record for the current region as a list.
/obj/structure/survey_console/proc/record_data()
	return list("seed" = map_seed, "digest" = map_digest, "width" = map_width, "height" = map_height, "revealed" = revealed, "sampled" = sampled.Copy(), "photographed" = photographed.Copy(), "landing_sites" = landing_sites.Copy())

// An archived record for region, or null.
/// Returns the archived survey record for region as a list, or null.
/obj/structure/survey_console/proc/archived_record(region)
	if (!islist(survey_archive) || !istext(survey_archive[region]))
		return null
	var/list/data = null
	try
		data = json_decode(survey_archive[region])
	catch
		data = null
	return islist(data) ? data : null

/// Returns a clean list of the text entries in L.
/proc/survey_text_list(list/L)
	. = list()
	if (islist(L))
		for (var/entry in L)
			if (istext(entry))
				. += entry

// Makes region's record the active one, archiving the current world's.
/// Archives the current region's record and loads the one for region.
/obj/structure/survey_console/proc/switch_record(region)
	if (region == map_region)
		return
	if (!islist(survey_archive))
		survey_archive = list()
	if (length(map_region))
		survey_archive[map_region] = json_encode(record_data())
	var/list/data = archived_record(region)
	survey_archive -= region
	map_region = region
	map_seed = data && istext(data["seed"]) ? data["seed"] : ""
	map_digest = data && istext(data["digest"]) ? data["digest"] : ""
	map_width = data && isnum(data["width"]) ? data["width"] : 0
	map_height = data && isnum(data["height"]) ? data["height"] : 0
	revealed = data && istext(data["revealed"]) ? data["revealed"] : ""
	sampled = survey_text_list(data ? data["sampled"] : null)
	photographed = survey_text_list(data ? data["photographed"] : null)
	landing_sites = survey_text_list(data ? data["landing_sites"] : null)

// Landing sites this console has recorded on region, active or archived.
/// Returns the landing sites known for region.
/obj/structure/survey_console/proc/landing_sites_for(region)
	if (region == map_region)
		return landing_sites.Copy()
	var/list/data = archived_record(region)
	return survey_text_list(data ? data["landing_sites"] : null)

// Forgets the survey record: only when the survey map was replaced.
/// Resets the console's survey record to a blank one for map M.
/obj/structure/survey_console/proc/reset_survey(datum/survey_map/M)
	map_region = M.region
	map_digest = M.digest()
	map_seed = M.seed
	map_width = M.width
	map_height = M.height
	var/list/zeros = list()
	for (var/i = 1 to map_width * map_height)
		zeros += "0"
	revealed = jointext(zeros, "")
	sampled = list()
	photographed = list()
	landing_sites = list()

// Ends a flight. The survey record (revealed, sampled, photographed and
// landing_sites) stays for the next probe.
/// Ends the current mission and clears the probe state.
/obj/structure/survey_console/proc/end_mission()
	mission = FALSE
	one_way = FALSE
	probe_name = ""
	samples = list()
	battery = 0
	dusty = FALSE
	last_recharge = null

// The map the mission flies over; null (and the mission is lost) when the
// survey map was replaced since launch.
/// Returns the current mission's survey map, or null if the stored record no longer matches it.
/obj/structure/survey_console/proc/mission_map()
	var/datum/survey_map/M = get_space_survey_map(map_region)
	if (!M || M.seed != map_seed || M.digest() != map_digest || M.width != map_width || M.height != map_height || length(revealed) != map_width * map_height)
		return null
	return M

/// Returns TRUE when the cell at x, y has been revealed.
/obj/structure/survey_console/proc/is_revealed(x, y)
	if (x < 1 || y < 1 || x > map_width || y > map_height)
		return FALSE
	var/i = (y - 1) * map_width + x
	return copytext(revealed, i, i + 1) == "1"

/// Marks the map cells within sight range of cx, cy as revealed.
/obj/structure/survey_console/proc/reveal_around(cx, cy)
	for (var/y = cy - sight_range to cy + sight_range)
		for (var/x = cx - sight_range to cx + sight_range)
			if (x < 1 || y < 1 || x > map_width || y > map_height || is_revealed(x, y))
				continue
			var/i = (y - 1) * map_width + x
			revealed = copytext(revealed, 1, i) + "1" + copytext(revealed, i + 1)

/// Returns how many map cells have been revealed.
/obj/structure/survey_console/proc/revealed_count()
	. = 0
	for (var/i = 1 to length(revealed))
		if (copytext(revealed, i, i + 1) == "1")
			.++

// Solar panels top the battery up while the probe sits on the surface. The
// clock is tmp: after a restart the first use starts counting afresh.
/// Recharges the probe battery for the time passed since the last recharge.
/obj/structure/survey_console/proc/recharge()
	if (!mission)
		return
	if (!isnum(last_recharge) || last_recharge > world.time)
		last_recharge = world.time
		return
	var/step = SURVEY_RECHARGE_SECONDS * 10 * (dusty ? 2 : 1)
	var/gained = round((world.time - last_recharge) / step)
	if (gained <= 0)
		return
	battery = min(battery_max, battery + gained)
	last_recharge = battery >= battery_max ? world.time : last_recharge + gained * step

// Each action returns a line for the operator.
/// Moves the probe one step in dir, using battery. Returns a status message.
/obj/structure/survey_console/proc/try_move(dir)
	var/datum/survey_map/M = mission_map()
	if (!M)
		return "No signal from the probe."
	recharge()
	var/nx = probe_x
	var/ny = probe_y
	switch (dir)
		if (NORTH)
			ny++
		if (SOUTH)
			ny--
		if (EAST)
			nx++
		if (WEST)
			nx--
		else
			return "Unknown heading."
	var/cell = M.cell(nx, ny)
	if (!cell)
		return "That is past the edge of the survey."
	var/cost = survey_move_cost(cell)
	if (!cost)
		return "The [survey_cell_name(cell, map_region)] is too steep to drive."
	if (max(abs(nx - land_x), abs(ny - land_y)) > comms_range)
		return "The relay at the landing site would lose the probe out there."
	if (battery < cost)
		return "The battery is too low; wait for the panels to charge it."
	if (prob(dropout_chance))
		battery -= 1
		return "Static: the relay dropped the command. Try again."
	battery -= cost
	probe_x = nx
	probe_y = ny
	reveal_around(nx, ny)
	. = "The probe crosses onto [survey_cell_name(cell, map_region)]."
	if (!dusty && !survey_region_lunar(map_region) && prob(dust_chance)) // no wind on the Moon
		dusty = TRUE
		. += " A dust gust coats the solar panels: recharge is halved for the rest of this sortie."

/// Returns the kind of sample the probe's current cell yields, such as ice or regolith.
/obj/structure/survey_console/proc/sample_kind_here(datum/survey_map/M)
	var/cell = M.cell(probe_x, probe_y)
	if (cell == SURVEY_CHANNEL)
		return "sediment"
	if (cell == SURVEY_ICE)
		return "ice"
	for (var/d in cardinal)
		var/turn_x = probe_x + (d == EAST ? 1 : d == WEST ? -1 : 0)
		var/turn_y = probe_y + (d == NORTH ? 1 : d == SOUTH ? -1 : 0)
		if (M.cell(turn_x, turn_y) == SURVEY_RIDGE)
			return "rock"
	return "regolith"

/// Drills a sample at the probe's cell, using battery. Returns a status message.
/obj/structure/survey_console/proc/take_sample()
	var/datum/survey_map/M = mission_map()
	if (!M)
		return "No signal from the probe."
	recharge()
	if (samples.len >= sample_capacity)
		return "The sample bay is full."
	var/key = "[probe_x],[probe_y]"
	if (key in sampled)
		return "The drill has already cored this site."
	if (battery < SURVEY_SAMPLE_COST)
		return "The drill needs [SURVEY_SAMPLE_COST] battery."
	battery -= SURVEY_SAMPLE_COST
	var/kind = sample_kind_here(M)
	samples += kind
	sampled += key
	return "The drill seals a [kind] sample into the bay."

/// Photographs the probe's surroundings, using battery. Returns a status message.
/obj/structure/survey_console/proc/photograph()
	var/datum/survey_map/M = mission_map()
	if (!M)
		return "No signal from the probe."
	recharge()
	var/key = "[probe_x],[probe_y]"
	if (key in photographed)
		return "This site is already on record."
	if (battery < SURVEY_PHOTO_COST)
		return "The camera needs [SURVEY_PHOTO_COST] battery."
	battery -= SURVEY_PHOTO_COST
	photographed += key
	var/list/lines = list()
	for (var/y = probe_y + 1 to probe_y - 1 step -1)
		var/line = ""
		for (var/x = probe_x - 1 to probe_x + 1)
			var/c = M.cell(x, y)
			line += (x == probe_x && y == probe_y) ? "P" : (c ? c : " ")
		lines += line
	var/obj/item/weapon/paper/record = new(get_turf(src))
	record.name = "survey record ([survey_world_name(map_region)], [probe_x],[probe_y])"
	record.info = "<b>Survey record: [survey_world_name(map_region)]</b><br>Probe: [probe_name]<br>Site: [probe_x],[probe_y] ([survey_cell_name(M.cell(probe_x, probe_y), map_region)])<br>Landing site: [land_x],[land_y]<br><tt>[jointext(lines, "<br>")]</tt><br>Key: . plain, o crater floor, ~ [survey_cell_name(SURVEY_CHANNEL, map_region)], * [survey_cell_name(SURVEY_ICE, map_region)], ^ ridge, P probe."
	return "The console prints a survey record."

// The ascent stage waits at the landing site and carries the samples home.
/// Launches the ascent stage if the probe is at the landing site, dropping its samples by the console. Returns a status message.
/obj/structure/survey_console/proc/ascend()
	if (!mission_map())
		return "No signal from the probe."
	if (one_way)
		return "This probe has no ascent stage. It keeps mapping until you abandon the mission."
	if (probe_x != land_x || probe_y != land_y)
		return "Drive back to the landing site ([land_x],[land_y]) where the ascent stage waits."
	var/count = samples.len
	for (var/kind in samples)
		var/path = survey_sample_type(kind)
		var/obj/item/space_sample/S = new path(get_turf(src))
		S.site = "[land_x],[land_y]"
	end_mission()
	return count ? "The return capsule drops [count] sample[count == 1 ? "" : "s"] beside the console." : "The ascent stage burns up empty; the mission is over."

/// Abandons the mission and returns a status message.
/obj/structure/survey_console/proc/abandon()
	end_mission()
	return "The probe is left to the dust. The mission is over."

// How much a sample is worth as notes (a multiple of ordinary notes): ice
// tells most about the world, loose regolith least, and the first sample of
// each kind a console analyses counts half again, so players explore.
/// Returns the value of a survey sample of the given kind, higher for the first of its kind.
/proc/survey_sample_value(kind, first)
	var/value = 1
	switch (kind)
		if ("ice")
			value = 1.5
		if ("rock")
			value = 1.25
		if ("regolith")
			value = 0.75
	return round(value * (first ? 1.5 : 1), 0.01)

// Turns a sample into research notes on Planetary Survey.
/// Turns sample S into a research notes book, credited to H. Returns the book, or null.
/obj/structure/survey_console/proc/analyse(obj/item/space_sample/S, mob/living/human/H)
	var/datum/research_node/N = get_research_node(SURVEY_NOTES_NODE)
	if (!N)
		return null
	var/obj/item/weapon/book/research/tree_book/book = new(get_turf(src))
	book.subject = SURVEY_NOTES_NODE
	book.written_by_faction = H ? H.civilization : null
	book.written_by = H ? H.real_name : "a mission console"
	book.transfer_type = "notes"
	var/first = !(S.kind in analysed_kinds)
	analysed_kinds |= S.kind
	book.boost_scale = survey_sample_value(S.kind, first)
	note_field_work(H, "samples")
	book.name = "research notes: [N.name]"
	book.title = "Notes on a [S.kind] sample"
	book.desc = "Console analysis of a [first ? "first " : ""][S.kind] sample from another world, worth [book.boost_scale]x ordinary notes. A research bench studying [N.name] can use them to speed up its work."
	qdel(S)
	return book

/obj/structure/survey_console/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/meteorite) && ishuman(user)) // antarctic_meteorite_working.dm
		var/obj/item/meteorite/M = W
		var/obj/item/space_sample/sample = M.as_space_sample()
		if (!sample)
			to_chat(user, SPAN_WARNING("\The [W] fell from no other world the console knows."))
			return
		to_chat(user, SPAN_NOTICE("You feed a chip of \the [W] into the analyser..."))
		if (!do_after(user, SURVEY_ANALYSIS_TIME, src) || QDELETED(W) || W.loc != user)
			qdel(sample)
			return
		user.remove_from_mob(W)
		qdel(W)
		note_field_work(user, "meteorite_analysis")
		if (analyse(sample, user))
			to_chat(user, SPAN_NOTICE("The console prints research notes on the meteorite."))
		return
	if (istype(W, /obj/item/space_sample) && ishuman(user))
		to_chat(user, SPAN_NOTICE("You feed \the [W] into the analyser..."))
		if (!do_after(user, SURVEY_ANALYSIS_TIME, src))
			return
		if (QDELETED(W) || W.loc != user)
			return
		user.remove_from_mob(W)
		if (analyse(W, user))
			to_chat(user, SPAN_NOTICE("The console prints research notes on the sample."))
		return
	return ..()

/obj/structure/survey_console/attack_hand(mob/user as mob)
	if (!ishuman(user))
		return
	show_ui(user)

// Launch rails this console can fly a probe from.
/// Returns the launch rails within range of the console.
/obj/structure/survey_console/proc/nearby_rails()
	. = list()
	if (!isturf(loc))
		return
	for (var/obj/structure/launch_rail/R in range(SURVEY_RAIL_CONSOLE_RANGE, src))
		. += R

// The idle screen: every rail in reach, ready to aim and launch from here.
/// Returns the HTML describing the nearby launch rails and their state.
/obj/structure/survey_console/proc/rails_html()
	var/list/rails = nearby_rails()
	if (!rails.len)
		return "<p>No probe in flight. Build a launch rail within [SURVEY_RAIL_CONSOLE_RANGE] tiles, load a survey probe and [SURVEY_FUEL_UNITS] units of rocket propellant onto it, then fly the mission from here.</p>"
	var/list/out = list("<p>No probe in flight. Prepare a mission from a launch rail in reach:</p>")
	var/n = 0
	for (var/obj/structure/launch_rail/R in rails)
		n++
		var/target = isnum(R.target_x) ? "aimed at [R.target_x],[R.target_y]" : "anywhere flat"
		var/list/sites = landing_sites_for(R.destination)
		out += "<p>Rail [n]: [R.loaded ? R.loaded.name : "no probe"], fuel [R.fuel]/[SURVEY_FUEL_UNITS], bound for [survey_world_name(R.destination)] ([target])[sites.len ? ", [sites.len] landing site\s known there" : ""].<br><a href='?src=\ref[src];rail=\ref[R];survey=rail_dest'>Destination</a> <a href='?src=\ref[src];rail=\ref[R];survey=rail_aim'>Aim</a> <a href='?src=\ref[src];rail=\ref[R];survey=rail_launch'>Launch</a></p>"
	return jointext(out, "")

// A rail action from the console. Returns the message to show.
/// Handles a launch rail action from H on rail R. Returns a message, or null.
/obj/structure/survey_console/proc/rail_action(mob/living/human/H, action, obj/structure/launch_rail/R)
	if (!istype(R) || QDELETED(R) || !(R in nearby_rails()))
		return "That launch rail is out of reach."
	switch (action)
		if ("rail_dest")
			R.choose_destination(H, src)
			return null
		if ("rail_aim")
			R.aim(H, src)
			return null
		if ("rail_launch")
			if (mission)
				return "A probe is already in flight from this console."
			var/result = R.launch(null, null, SURVEY_LANDING_SCATTER, src)
			if (result)
				return result
			R.visible_message(SPAN_DANGER("\The [R] roars as a probe climbs away on a column of smoke!"))
			return "The probe is away. It lands on [survey_world_name(map_region)] at [probe_x],[probe_y]."
	return null

/// Returns the HTML map of the survey for M, showing the probe, landing site and revealed cells.
/obj/structure/survey_console/proc/map_html(datum/survey_map/M)
	var/list/out = list("<pre style='font-size:12px;line-height:12px;background:#111;padding:4px;display:inline-block'>")
	for (var/y = map_height to 1 step -1)
		var/list/line = list()
		for (var/x = 1 to map_width)
			if (x == probe_x && y == probe_y)
				line += "<span style='color:#ffffff;background:#a03030'>P</span>"
			else if (x == land_x && y == land_y)
				line += "<span style='color:#ffe070'>L</span>"
			else if (!is_revealed(x, y))
				line += "<span style='color:#333'>?</span>"
			else
				var/c = M.cell(x, y)
				var/colour = c == SURVEY_RIDGE ? "#d0a080" : c == SURVEY_ICE ? "#c0e8ff" : c == SURVEY_CHANNEL ? "#9a7050" : c == SURVEY_CRATER ? "#a87858" : "#c98a62"
				line += "<span style='color:[colour]'>[c]</span>"
		out += jointext(line, "")
	out += "</pre>"
	return jointext(out, "\n")

/// Shows the console window to user with an optional message.
/obj/structure/survey_console/proc/show_ui(mob/user, message = null)
	show_browse(user, ui_html(message), "window=survey_console;size=560x680")

/// Returns the HTML for the console window, with an optional message.
/obj/structure/survey_console/proc/ui_html(message = null)
	var/list/html = list("<html><head><title>Mission console</title><style>a{color:#8cc8ff;margin-right:4px}a:hover{color:#fff}</style></head><body style='background:#1b1b1b;color:#ddd;font-family:monospace'>")
	if (message)
		html += "<p><b>[message]</b></p>"
	var/datum/survey_map/M = null
	if (!mission)
		html += rails_html()
		html += "<p>Hand the console a sample to analyse it into research notes.</p>"
	else
		M = mission_map()
		if (!M)
			html += "<p>Contact with [probe_name] is lost: the survey map changed.</p><p><a href='?src=\ref[src];survey=abandon'>Close the mission</a></p>"
		else
			recharge()
			html += "<p>[probe_name] on [survey_world_name(map_region)] at [probe_x],[probe_y] ([survey_cell_name(M.cell(probe_x, probe_y), map_region)]). Battery [battery]/[battery_max][dusty ? " (dusty panels)" : ""]. Samples [samples.len]/[sample_capacity]. Relay range [comms_range] cells from L.</p>"
			html += "<p><a href='?src=\ref[src];survey=north'>North</a> <a href='?src=\ref[src];survey=south'>South</a> <a href='?src=\ref[src];survey=west'>West</a> <a href='?src=\ref[src];survey=east'>East</a> | <a href='?src=\ref[src];survey=photo'>Photograph</a> <a href='?src=\ref[src];survey=sample'>Sample</a> | <a href='?src=\ref[src];survey=ascend'>Ascend</a> <a href='?src=\ref[src];survey=abandon'>Abandon</a></p>"
			html += map_html(M)
			html += "<p>Moves cost 1 on plains, 2 on crater floors and in [survey_cell_name(SURVEY_CHANNEL, map_region)]s and 3 on [survey_cell_name(SURVEY_ICE, map_region)]; ridges block. P probe, L landing site.</p>"
	html += "</body></html>"
	return jointext(html, "")

/obj/structure/survey_console/Topic(href, href_list)
	if (!ishuman(usr))
		return
	var/mob/living/human/H = usr
	if (H.stat || !in_range(src, H))
		return
	var/action = href_list["survey"]
	if (!action)
		return
	var/message = null
	if (href_list["rail"])
		message = rail_action(H, action, locate(href_list["rail"]))
	else if (!mission)
		message = "No probe in flight."
	else
		switch (action)
			if ("north")
				message = try_move(NORTH)
			if ("south")
				message = try_move(SOUTH)
			if ("east")
				message = try_move(EAST)
			if ("west")
				message = try_move(WEST)
			if ("photo")
				message = photograph()
			if ("sample")
				message = take_sample()
			if ("ascend")
				message = ascend()
			if ("abandon")
				message = abandon()
	show_ui(H, message)
