// Original active search. Persistence worlds have it on; other maps opt in.
// Design and phase notes: docs/foraging.md.
#define FORAGING_CELL_SIZE 8
#define FORAGING_CELL_STOCK 4
#define FORAGING_CONTENT_LIMIT 64
#define FORAGING_SEARCH_TIME 300
// One unit grows back per hour of active server time (phase 5).
#define FORAGING_RENEW_TIME (60 MINUTES)

/obj/map_metadata/var/foraging_enabled = FALSE

// Persistence worlds forage (Val, 2026-11-10); round maps opt in with foraging_enabled.
/// Returns TRUE when foraging is active on this map.
/obj/map_metadata/proc/foraging_active()
	return foraging_enabled || persistence

// Sparse, ordinary saved roots, not a global cache or mutable turf variable.
// Changing terrain or relogging cannot replenish a cell; only renewal can.
/obj/foraging_cell
	name = "foraging depletion record"
	invisibility = 101
	mouse_opacity = 0
	anchored = TRUE
	density = FALSE
	sinkable = FALSE
	var/remaining = FORAGING_CELL_STOCK
	// Renewal clock reading when the next unit started growing back; null at
	// full stock or for a record saved before renewal existed.
	var/renew_from = null

// Anchoring alone does not stop broken floors or forceMove callers. These
// records describe coordinates and must never travel with actors or vehicles.
/obj/foraging_cell/Move(NewLoc, Dir = 0, step_x = 0, step_y = 0)
	return FALSE

/obj/foraging_cell/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	if (isnull(destination))
		return ..()
	return FALSE

/obj/foraging_cell/persistence_set_loc(atom/destination)
	if (isnull(destination))
		return ..()
	return FALSE

/obj/foraging_cell/get_saved_vars()
	var/list/saved = ..()
	// /obj is a partial-save type; explicitly include even the initial value.
	saved |= "remaining"
	saved |= "renew_from"
	return saved

//////// Renewal (phase 5)
// Clock policy: the durable active-server clock, the same one that drives the
// round timer. It is saved with the world and restored on load, so downtime adds
// nothing and a world.time reset after a reboot changes nothing. No timer or
// worker per patch: stock is worked out lazily when someone looks or searches.
// A clock reading behind the stamp (a legacy save without its round clock, or a
// clock moved back) restamps without granting anything. Ground, focus or season
// changes never touch the stock; only time does, at one unit per period, capped.
/// Returns the clock used to time foraging patch renewal.
/proc/foraging_clock()
	return roundduration2text_in_ticks

/// Returns TRUE when the cell's renewal time is empty or a sensible number.
/obj/foraging_cell/proc/valid_renewal()
	return isnull(renew_from) || (isnum(renew_from) && renew_from >= 0 && renew_from <= 1e15)

// Stock at clock reading now, without changing anything.
/// Returns how many units the cell holds at time now, counting regrowth.
/obj/foraging_cell/proc/units_at(now)
	if (remaining >= FORAGING_CELL_STOCK || !isnum(renew_from) || now < renew_from)
		return remaining
	return min(FORAGING_CELL_STOCK, remaining + round((now - renew_from) / FORAGING_RENEW_TIME))

// Brings the stored stock and stamp up to now. Callers fence saves first.
/// Updates the cell's stock and renewal time to time now.
/obj/foraging_cell/proc/settle(now)
	if (remaining >= FORAGING_CELL_STOCK)
		renew_from = null
		return
	if (!isnum(renew_from) || now < renew_from)
		renew_from = now
		return
	var/grown = round((now - renew_from) / FORAGING_RENEW_TIME)
	if (grown <= 0)
		return
	remaining = min(FORAGING_CELL_STOCK, remaining + grown)
	renew_from = remaining >= FORAGING_CELL_STOCK ? null : renew_from + grown * FORAGING_RENEW_TIME

/// Returns the anchor turf of the foraging cell that contains T.
/proc/foraging_anchor(turf/T)
	if (!T)
		return null
	return locate(1 + FORAGING_CELL_SIZE * round((T.x - 1) / FORAGING_CELL_SIZE), 1 + FORAGING_CELL_SIZE * round((T.y - 1) / FORAGING_CELL_SIZE), T.z)

/// Returns TRUE when T is open outdoor ground where foraging is possible.
/proc/foraging_site(turf/T)
	if (!T || !ecology_outdoor_climate(T) || T.contents.len > FORAGING_CONTENT_LIMIT)
		return FALSE
	var/ground = ecology_ground(T)
	if (!(ground == ECO_GRASS || ground == ECO_DIRT || ground == ECO_BEACH || ground == ECO_SAND))
		return FALSE
	if (locate(/obj/roof) in T)
		return FALSE
	for (var/obj/O in T) // any storey: nothing wild grows under a building
		if (O.density || istype(O, /obj/structure) || istype(O, /obj/covers))
			return FALSE
	return TRUE

// Null means no previous search. FALSE means corrupt/overcrowded: fail closed.
/// Returns the foraging record stored at anchor, null when there is none, or FALSE when it is invalid.
/proc/foraging_record(turf/anchor)
	if (!anchor || anchor.contents.len > FORAGING_CONTENT_LIMIT)
		return FALSE
	var/obj/foraging_cell/found
	for (var/obj/foraging_cell/C in anchor) // any storey: the patch record is hidden from everyone
		if (found || !isnum(C.remaining) || C.remaining < 0 || C.remaining > FORAGING_CELL_STOCK || round(C.remaining) != C.remaining || !C.valid_renewal())
			return FALSE
		found = C
	return found

/// Returns how many forage units are left on the patch at T.
/proc/foraging_available(turf/T)
	var/record = foraging_record(foraging_anchor(T))
	if (isnull(record))
		return FORAGING_CELL_STOCK
	if (!record)
		return 0
	var/obj/foraging_cell/C = record
	var/now = foraging_clock()
	// Looking starts the clock on a record from before renewal, outside saves.
	if (!isnum(C.renew_from) && C.remaining < FORAGING_CELL_STOCK && foraging_persistence_ready(persistence_admission_identity))
		C.settle(now)
	return C.units_at(now)

/// Returns TRUE when the world is not saving or loading and expected_identity still matches.
/proc/foraging_persistence_ready(expected_identity)
	return !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required && expected_identity == persistence_admission_identity

//////// What the ground can give (phase 4)
// Every find is one item from an existing gathering path and costs one shared
// unit. Seeds come from wild crops that already grow in these biomes; the only
// food is the ordinary edible mushroom. Berries keep their own smell-based
// identification and are never a foraging find. No ores, research or recipes.

/// Returns the list of things a player can choose to forage for.
/proc/foraging_focuses()
	return list(FORAGE_ANY, FORAGE_STONE, FORAGE_WOOD, FORAGE_SEEDS, FORAGE_FOOD)

// Weight of each category when searching for anything.
/// Returns the weights of each forage category.
/proc/foraging_category_weights()
	return list(FORAGE_STONE = 3, FORAGE_WOOD = 3, FORAGE_SEEDS = 2, FORAGE_FOOD = 2)

// Wild seed finds: seed path -> climates. Biomes match each crop's own plant.
/// Returns the table of forageable seeds and the climates they grow in.
/proc/foraging_seed_table()
	return list(
		/obj/item/stack/farming/seeds/wheat = list("temperate", "tundra", "taiga", "sea", "desert", "semiarid"),
		/obj/item/stack/farming/seeds/oat = list("temperate", "tundra", "taiga", "sea"),
		/obj/item/stack/farming/seeds/barley = list("semiarid", "temperate", "taiga", "sea"),
		/obj/item/stack/farming/seeds/rice = list("jungle", "savanna", "sea"),
		/obj/item/stack/farming/seeds/turnip = list("temperate", "sea", "tundra", "taiga"),
		/obj/item/stack/farming/seeds/potato = list("temperate", "taiga", "semiarid"),
		/obj/item/stack/farming/seeds/beans = list("temperate", "savanna", "desert", "sea", "semiarid", "taiga"),
		/obj/item/stack/farming/seeds/flax = list("temperate", "taiga", "tundra"),
		/obj/item/stack/farming/seeds/tea = list("jungle", "savanna", "sea", "semiarid"),
		/obj/item/stack/farming/seeds/tree = list("tundra", "temperate", "sea", "desert", "jungle", "savanna", "taiga", "semiarid"),
		/obj/item/stack/farming/seeds/cotton = list("temperate", "desert", "sea", "semiarid"),
		/obj/item/stack/farming/seeds/parsley = list("temperate", "semiarid", "sea"),
		/obj/item/stack/farming/seeds/celery = list("temperate", "semiarid", "sea", "jungle"),
		/obj/item/stack/farming/seeds/chamomile = list("temperate", "semiarid", "sea", "taiga"),
		/obj/item/stack/farming/seeds/dandelion = list("temperate", "taiga", "tundra", "sea", "semiarid"),
		/obj/item/stack/farming/seeds/mint = list("temperate", "sea", "semiarid", "jungle"),
		/obj/item/stack/farming/seeds/sunflower = list("temperate", "semiarid", "savanna", "desert"),
		/obj/item/stack/farming/seeds/rose = list("temperate", "semiarid", "sea"),
		/obj/item/stack/farming/seeds/coffee = list("jungle", "savanna"),
		/obj/item/stack/farming/seeds/hemp = list("temperate", "taiga", "sea", "semiarid"),
		/obj/item/stack/farming/seeds/cannabis = list("temperate", "semiarid", "savanna"),
		/obj/item/stack/farming/seeds/tobacco = list("temperate", "semiarid", "savanna", "jungle"),
		/obj/item/stack/farming/seeds/poppy = list("temperate", "semiarid", "desert"),
		/obj/item/stack/farming/seeds/coca = list("jungle"),
		/obj/item/stack/farming/seeds/khat = list("semiarid", "savanna"),
	)

// Mushrooms grow where the mushroom crop does, outside the cold and dry seasons.
/// Returns the climates where mushrooms can be foraged.
/proc/foraging_mushroom_climates()
	return list("temperate", "sea", "tundra", "taiga", "jungle", "savanna")

// path -> weight for one category on T in the current season; empty if none.
/// Returns the list of things that can be found at T for a forage category.
/proc/foraging_finds(turf/T, category)
	. = list()
	var/climate = ecology_outdoor_climate(T)
	if (!climate)
		return
	var/ground = ecology_ground(T)
	var/soil = ground == ECO_GRASS || ground == ECO_DIRT
	switch (category)
		if (FORAGE_STONE)
			.[/obj/item/stack/material/stone] = 1
		if (FORAGE_WOOD)
			if (soil && climate != "desert")
				.[/obj/item/stack/material/wood_piece] = 1
		if (FORAGE_SEEDS)
			if (soil && season != SEASON_WINTER)
				var/list/table = foraging_seed_table()
				for (var/path in table)
					var/list/climates = table[path]
					if (climate in climates)
						.[path] = (path == /obj/item/stack/farming/seeds/flax || path == /obj/item/stack/farming/seeds/tea) ? 3 : 1
		if (FORAGE_FOOD)
			if (soil && season != SEASON_WINTER && season != SEASON_DRY && (climate in foraging_mushroom_climates()))
				.[/obj/item/weapon/reagent_containers/food/snacks/grown/mushroom] = 1

// Categories this tile can give, each with its weight for an open search.
/// Returns the forage categories that have finds at T, with their weights.
/proc/foraging_categories(turf/T)
	. = list()
	var/list/weights = foraging_category_weights()
	for (var/category in weights)
		var/list/finds = foraging_finds(T, category)
		if (finds.len)
			.[category] = weights[category]

/// Checks whether T offers a forage focus, or the specific seed when seed_type is provided.
/proc/foraging_offers(turf/T, focus, seed_type = null)
	if (!isnull(seed_type))
		if (focus != FORAGE_SEEDS || !ispath(seed_type, /obj/item/stack/farming/seeds))
			return FALSE
		var/list/seeds = foraging_finds(T, FORAGE_SEEDS)
		return seed_type in seeds
	var/list/categories = foraging_categories(T)
	if (focus == FORAGE_ANY)
		return categories.len > 0
	return (focus in categories)

// The item type one search turns up. Null when the tile offers nothing.
/// Rolls a find at T for the focus and returns it, or null when there is nothing.
/proc/foraging_roll(turf/T, focus)
	var/category = focus
	if (focus == FORAGE_ANY)
		var/list/categories = foraging_categories(T)
		if (!categories.len)
			return null
		category = pickweight(categories)
	var/list/finds = foraging_finds(T, category)
	if (!finds.len)
		return null
	return pickweight(finds)

//////// Search time (phase 4)
// Farming skill and daylight change the time only, never the amount: every
// find still costs one shared unit. Bounded between 20 and 45 seconds.
/// Returns how long this human takes to search turf T, shorter with farming skill and longer in the dark.
/mob/living/human/proc/foraging_search_time(turf/T)
	var/skill = clamp(getStatCoeff("farming"), 1, 1.5)
	var/time = FORAGING_SEARCH_TIME / skill
	if (T && T.storey_lumcount(src) < 0.2)
		time *= 1.5
	return round(clamp(time, 200, 450))

/// Returns a phrase for how much is left on a patch with the given units.
/proc/foraging_abundance_text(units)
	switch (units)
		if (4 to INFINITY)
			return "untouched"
		if (3)
			return "plenty left"
		if (2)
			return "some left"
		if (1)
			return "almost bare"
	return "picked clean"

/// Returns the word for the ground type at T, such as grass or dirt.
/proc/foraging_ground_text(turf/T)
	switch (ecology_ground(T))
		if (ECO_GRASS)
			return "grass"
		if (ECO_DIRT)
			return "dirt"
		if (ECO_BEACH)
			return "beach"
		if (ECO_SAND)
			return "sand"
	return "ground"

//////// Search panel (phase 3)
// One small window: where you are, how much the patch has left, and a button
// per focus. Nothing is created per tick and nothing shows other players.

/// Opens the foraging panel for the player.
/mob/living/human/verb/forage_nearby()
	set name = "Forage nearby"
	set category = "Crafting"
	foraging_show_panel()

// Classic fallback and macro target: "forage-for seeds" searches without the window,
// "forage-for wheat seeds" for one crop, by its name in the seed picker.
/// Forages for the chosen focus (any, stone, wood, seeds or food) or for one kind of seed that grows here.
/mob/living/human/verb/forage_for(focus as text)
	set name = "Forage For"
	set hidden = TRUE
	focus = lowertext(trim(focus))
	if (focus in foraging_focuses())
		forage(focus)
		return
	var/list/choices = foraging_focuses()
	if (map && map.foraging_active() && isturf(loc) && foraging_connected() && !incapacitated(INCAPACITATION_DEFAULT))
		for (var/list/row in foraging_seed_options(loc))
			var/seed_name = lowertext(row["name"])
			if (seed_name == focus)
				forage(FORAGE_SEEDS, row["value"])
				return
			choices += seed_name
	to_chat(src, SPAN_WARNING("Forage for one of: [english_list(choices, and_text = " or ")]."))

/// Returns the button text of each thing to forage for.
/proc/foraging_labels()
	return list(FORAGE_ANY = "Anything", FORAGE_STONE = "Stones", FORAGE_WOOD = "Sticks", FORAGE_SEEDS = "Wild seeds", FORAGE_FOOD = "Mushrooms")

// A full document: the 516 browser shows a bare fragment as plain text.
/// Returns the full HTML page of the foraging panel for T.
/mob/living/human/proc/foraging_panel_html(turf/T)
	return "<!DOCTYPE html><html><head><meta http-equiv='X-UA-Compatible' content='IE=edge'>[common_browser_style]<title>Foraging</title></head><body>[foraging_panel_body(T)]</body></html>"

/// Returns the HTML body of the foraging panel for T.
/mob/living/human/proc/foraging_panel_body(turf/T)
	var/list/rows = list("<h3>Foraging</h3>")
	rows += foraging_search_rows()
	if (!isturf(T) || !foraging_site(T))
		rows += "<p>Stand on open outdoor grass, dirt or sand, away from structures and roofs.</p>"
		return jointext(rows, "")
	var/units = foraging_available(T)
	rows += "<p>[capitalize(ecology_outdoor_climate(T))] [foraging_ground_text(T)], [lowertext(season)].<br>This patch: <b>[foraging_abundance_text(units)]</b>.</p>"
	rows += "<p><b>Search this spot.</b> It takes about [round(foraging_search_time(T) / 10)] seconds. Moving or changing your held item cancels it.</p>"
	var/list/labels = foraging_labels()
	for (var/focus in foraging_focuses())
		if (units && foraging_offers(T, focus))
			rows += "<a href='byond://?src=\ref[src];forage_focus=[focus]'>[labels[focus]]</a> "
		else
			rows += "<span style='color:#888'>[labels[focus]]</span> "
	return jointext(rows, "")

/// Shows the foraging panel. Returns FALSE when foraging is not available.
/mob/living/human/proc/foraging_show_panel()
	if (!map || !map.foraging_active())
		to_chat(src, SPAN_WARNING("Foraging is not available on this map."))
		return FALSE
	if (!window_viewer(src))
		return FALSE
	show_browse(src, foraging_panel_html(loc), "window=foraging;size=380x360")
	return TRUE

/// Returns picker rows for available local seeds, with each seed type in its row value.
/mob/living/human/proc/foraging_seed_options(turf/T)
	. = list()
	if (!foraging_site(T) || !foraging_available(T))
		return
	var/list/seeds = foraging_finds(T, FORAGE_SEEDS)
	for (var/obj/item/stack/farming/seeds/seed_type as anything in seeds)
		. += list(picker_option(capitalize(initial(seed_type.name)), "Find one seed of this crop. Uses one forage from this patch.", null, null, null, seed_type))

/// Opens the standard picker, then searches for the selected seed on the original tile.
/mob/living/human/proc/forage_pick_seed()
	if (!map || !map.foraging_active() || !isturf(loc) || !foraging_connected() || incapacitated(INCAPACITATION_DEFAULT))
		return
	var/turf/T = loc
	var/list/options = foraging_seed_options(T)
	if (!options.len)
		to_chat(src, SPAN_NOTICE("No seeds are available on this patch now. Try a fresh patch of outdoor grass or dirt in a suitable climate outside winter."))
		return
	var/seed_type = pick_option(src, "Choose a seed to look for in this patch.", "Search for Wild Seeds", options)
	if (seed_type && !QDELETED(src) && loc == T)
		forage(FORAGE_SEEDS, seed_type)

/mob/living/human/Topic(href, href_list)
	if (href_list["forage_walk"])
		if (usr != src)
			return
		var/focus = href_list["forage_walk"]
		if (focus == "stop")
			forage_stop()
		else if (focus in foraging_focuses())
			forage_start(focus)
		foraging_show_panel()
		return
	if (href_list["forage_focus"])
		if (usr != src)
			return
		var/focus = href_list["forage_focus"]
		if (!(focus in foraging_focuses()))
			return
		show_browse(src, null, "window=foraging")
		if (focus == FORAGE_SEEDS)
			forage_pick_seed()
		else
			forage(focus)
		return
	return ..()

// Seams for the native probe; production keeps the real client and do_after.
/// Returns TRUE when this human has a connected client.
/mob/living/human/proc/foraging_connected()
	return window_viewer(src) || agent_character_for(src) ? TRUE : FALSE

/// Waits delay while the human keeps still, returning whether the search was not interrupted.
/mob/living/human/proc/foraging_wait(delay, turf/T)
	// Existing do_after owns repeated-action, movement, hand and incapacity guards.
	return do_after(src, delay, T)

// One search of the tile underfoot. Returns TRUE only when a unit was found.
/// Searches the ground for the given focus and gives a find. Returns FALSE when it fails or is cancelled.
/mob/living/human/proc/forage(focus = FORAGE_ANY, seed_type = null)
	if (!map || !map.foraging_active())
		to_chat(src, SPAN_WARNING("Foraging is not available on this map."))
		return FALSE
	if (!(focus in foraging_focuses()))
		return FALSE
	var/turf/T = loc
	if (!isturf(loc) || !foraging_connected() || incapacitated(INCAPACITATION_DEFAULT) || !foraging_site(T))
		to_chat(src, SPAN_WARNING("Search on open outdoor grass, dirt or sand, away from structures and roofs."))
		return FALSE
	if (!foraging_available(T))
		to_chat(src, SPAN_NOTICE("This patch has already been picked clean."))
		return FALSE
	var/obj/item/stack/farming/seeds/requested = ispath(seed_type, /obj/item/stack/farming/seeds) ? seed_type : null
	var/search_for = requested ? initial(requested.name) : focus
	if (!foraging_offers(T, focus, seed_type))
		to_chat(src, SPAN_NOTICE("You will not find [search_for] on this ground [season == SEASON_WINTER ? "in winter" : "here"]."))
		return FALSE
	if (!T.sifting_identity)
		T.sifting_identity = new /datum
	var/datum/terrain_identity = T.sifting_identity
	var/epoch = persistence_admission_identity
	if (!foraging_persistence_ready(epoch))
		return FALSE
	to_chat(src, SPAN_NOTICE("You begin searching the ground[focus == FORAGE_ANY ? "" : " for [search_for]"]. Moving or changing your held item cancels the search."))
	if (!foraging_wait(foraging_search_time(T), T))
		return FALSE
	if (QDELETED(src) || !foraging_connected() || !map || !map.foraging_active() || loc != T || T.sifting_identity != terrain_identity || incapacitated(INCAPACITATION_DEFAULT) || !foraging_site(T) || !foraging_persistence_ready(epoch))
		return FALSE
	var/obj/item/found = foraging_commit(T, epoch, focus, seed_type)
	if (!found)
		to_chat(src, SPAN_NOTICE("Nothing remains to collect here."))
		return FALSE
	to_chat(src, SPAN_NOTICE("You find something at your feet: [initial(found.name)]."))
	foraging_learn(src, found, T)
	return TRUE

/// Takes one unit from the patch at T. Returns FALSE when it has none left. Callers fence saves first.
/proc/foraging_debit(turf/T)
	var/turf/anchor = foraging_anchor(T)
	var/record = foraging_record(anchor)
	if (!isnull(record) && !record)
		return FALSE
	var/obj/foraging_cell/C = record
	var/now = foraging_clock()
	if (C)
		C.settle(now)
		if (C.remaining <= 0)
			return FALSE
	else
		C = new(anchor)
	if (C.remaining >= FORAGING_CELL_STOCK)
		C.renew_from = now
	C.remaining--
	return TRUE

/// Notes that user found something of type found at T, and what it taught them.
/proc/foraging_learn(mob/living/human/user, obj/item/found, turf/T)
	user.note_field_find("Foraged [initial(found.name)].", T) // context_travel.dm
	user.adaptStat("farming", 1)
	note_field_work(user, "forage")

// No input, sleeps or result previews between validation and debit. Every result
// costs one shared unit. Concurrent completions recheck the current stock here.
// Returns the found type (stacks may merge into one already there), or null.
/// Takes a find from the patch at T for the focus and returns it, or null when nothing can be taken.
/proc/foraging_commit(turf/T, expected_identity, focus = FORAGE_ANY, seed_type = null)
	if (!map || !map.foraging_active() || !foraging_site(T) || !foraging_persistence_ready(expected_identity))
		return null
	if (!foraging_offers(T, focus, seed_type))
		return null
	var/output = !isnull(seed_type) ? seed_type : foraging_roll(T, focus)
	if (!output || !foraging_debit(T))
		return null
	// Existing constructors receive an explicit single unit for stacks.
	if (ispath(output, /obj/item/stack))
		var/obj/item/stack/found = new output(T, 1)
		crop_land_landrace(found) // seed of this land's own strain (crop_genetics.dm)
	else
		new output(T)
	return output
