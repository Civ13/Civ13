// Farmer's almanac: a farming-skill book that reads the local climate.
// Crop advice is derived at runtime from the planted types' biome and season
// lists, using the same climate rule as crop growth in farming.dm. The
// seasonal weather table mirrors climate_weather_state() in
// code/modules/1713/weather.dm, and its temperatures are the climate normals
// (climate_normals.dm); tests/farmers_almanac checks it stays aligned.

// climate = list(season = list(wet-weather icon, storm icon))
var/global/list/farmers_almanac_climates = farmers_almanac_climates_table()
/// Builds the table of climates and the weather expected in each season.
/proc/farmers_almanac_climates_table()
	return list(
	"tundra" = list(
		"WINTER" = list("snow2", "snow_storm"),
		"SPRING" = list("snow2", "snow_storm"),
		"SUMMER" = list("snow2", "snow1"),
		"FALL" = list("snow2", "snow_storm"),
		"Wet Season" = list("snow2", "snow_storm"),
		"Dry Season" = list("snow2", "snow1")),
	"taiga" = list(
		"WINTER" = list("snow2", "snow_storm"),
		"SPRING" = list("snow2", "snow2"),
		"SUMMER" = list("rain2", "rain3"),
		"FALL" = list("snow2", "snow_storm"),
		"Wet Season" = list("snow2", "snow_storm"),
		"Dry Season" = list("", "snow1")),
	"temperate" = list(
		"WINTER" = list("snow2", "snow_storm"),
		"SPRING" = list("rain2", "rain2"),
		"SUMMER" = list("rain2", "rain2"),
		"FALL" = list("rain2", "rain2"),
		"Wet Season" = list("snow2", "snow_storm"),
		"Dry Season" = list("rain2", "rain2")),
	"sea" = list(
		"WINTER" = list("rain1", "monsoon"),
		"SPRING" = list("rain2", "rain2"),
		"SUMMER" = list("rain2", "rain2"),
		"FALL" = list("rain1", "monsoon"),
		"Wet Season" = list("rain1", "monsoon"),
		"Dry Season" = list("rain2", "rain2")),
	"semiarid" = list(
		"WINTER" = list("rain1", "rain3"),
		"SPRING" = list("rain1", ""),
		"SUMMER" = list("rain1", ""),
		"FALL" = list("rain1", "rain3"),
		"Wet Season" = list("rain1", "rain3"),
		"Dry Season" = list("rain1", "")),
	"desert" = list(
		"WINTER" = list("rain1", ""),
		"SPRING" = list("rain1", ""),
		"SUMMER" = list("", "sandstorm"),
		"FALL" = list("", "sandstorm"),
		"Wet Season" = list("rain1", ""),
		"Dry Season" = list("", "sandstorm")),
	"savanna" = list(
		"WINTER" = list("", ""),
		"SPRING" = list("", ""),
		"SUMMER" = list("rain2", "rain3"),
		"FALL" = list("rain2", "rain3"),
		"Wet Season" = list("rain2", "rain3"),
		"Dry Season" = list("", "")),
	"jungle" = list(
		"WINTER" = list("rain1", "rain2"),
		"SPRING" = list("rain1", "rain2"),
		"SUMMER" = list("rain3", "monsoon"),
		"FALL" = list("rain3", "monsoon"),
		"Wet Season" = list("rain3", "monsoon"),
		"Dry Season" = list("rain1", "rain2")))

// Seed types discover plantable crops. Growth reads the plant type's own fields,
// which need not match the seed's forage catalogue (see wheat).
var/global/list/farmers_almanac_seed_cache = null
var/global/list/farmers_almanac_harvest_cache = null

/// Returns the cached list of seed entries shown in the almanac, building it on first use.
/proc/farmers_almanac_seeds()
	if (farmers_almanac_seed_cache)
		return farmers_almanac_seed_cache
	var/list/entries = list()
	for (var/seed_type in typesof(/obj/item/stack/farming/seeds) - /obj/item/stack/farming/seeds - /obj/item/stack/farming/seeds/herbs)
		var/plant_name = initial(seed_type:plant)
		var/plant_path = text2path("/obj/structure/farming/plant/[plant_name]")
		if (!ispath(plant_path, /obj/structure/farming/plant))
			continue
		// BYOND's initial() cannot read these runtime-initialized lists on a
		// type path. A nullspace crop never enters the growth loop.
		var/obj/structure/farming/plant/sample = new plant_path(null)
		entries += list(list(
			"name" = initial(seed_type:name),
			"biomes" = sample.biomes?.Copy(),
			"seasons" = sample.seasons?.Copy(),
			"plant" = plant_path))
		qdel(sample)
	farmers_almanac_seed_cache = entries
	return entries

/// Returns TRUE when the current map is one where climate matters for the almanac.
/proc/farmers_almanac_climate_matters()
	return map && field_crops_check_climate(map.ID)

// Same eligibility as crop growth: the climate must suit the crop, and the
// season must too unless the climate is tropical. Saplings always need both.
/// Returns TRUE when the almanac entry grows in the climate and season, or indoors for mushrooms.
/proc/farmers_almanac_grows(list/entry, climate, season_name, inside)
	var/plant_path = entry["plant"]
	if (inside && (ispath(plant_path, /obj/structure/farming/plant/mushroom) || ispath(plant_path, /obj/structure/farming/plant/mushroompsy)))
		return TRUE
	var/list/biomes = entry["biomes"]
	var/list/seasons = entry["seasons"]
	if (!(climate in biomes))
		return FALSE
	if (!ispath(plant_path, /obj/structure/farming/plant/tree) && field_crop_climate_waives_season(climate))
		return TRUE
	return (season_name in seasons)

// The base harvest type follows spawn_produce(). The herb harvest overrides
// and tree maturation, and sunflower's serving after shelling, are named here.
/proc/farmers_almanac_harvest(plant_path)
	var/product
	var/serving
	var/list/uses = list()
	switch (plant_path)
		if (/obj/structure/farming/plant/tree)
			return list("kind" = "material", "product" = "Timber", "uses" = list("Saplings mature into trees for timber."))
		if (/obj/structure/farming/plant/rose)
			product = /obj/item/weapon/reagent_containers/food/snacks/grown/rosehips
			uses += "Rose hips and petals"
		if (/obj/structure/farming/plant/dandelion)
			product = /obj/item/weapon/reagent_containers/food/snacks/grown/dandelion
			uses += "Roast the root for a coffee substitute"
		if (/obj/structure/farming/plant/sunflower)
			product = /obj/item/weapon/reagent_containers/food/snacks/grown/sunflower
			serving = /obj/item/weapon/reagent_containers/food/snacks/grown/sunflower_seeds
			uses += "Shell the head for seeds"
		if (/obj/structure/farming/plant/coffee)
			uses += "Roast, grind and brew the beans"
		if (/obj/structure/farming/plant/hemp)
			uses += "Tie fibre into rope"
		if (/obj/structure/farming/plant/flax)
			uses += "Ret fibre for linen"
	if (!product)
		var/stack = initial(plant_path:stack)
		var/condiment = initial(plant_path:condiment)
		var/plant = initial(plant_path:plant)
		if (stack != "product_name")
			product = text2path("/obj/item/stack/[stack]")
		else if (condiment != "product_name")
			product = text2path("/obj/item/weapon/reagent_containers/food/condiment/[condiment]")
		else
			product = text2path("/obj/item/weapon/reagent_containers/food/snacks/grown/[plant]")
	if (!ispath(product, /obj/item))
		return list("kind" = "unknown")
	var/list/result = list("product" = strip_improper(initial(product:name)), "uses" = uses)
	if (!ispath(product, /obj/item/weapon/reagent_containers/food/snacks))
		result["kind"] = ispath(product, /obj/item/weapon/reagent_containers/food/condiment) ? "ingredient" : "material"
		return result
	var/list/mill_recipe = millstone_grains[initial(plant_path:plant)]
	if (mill_recipe?[1] == product)
		var/milled_product = mill_recipe[2]
		uses += "Mill into [lowertext(strip_improper(initial(milled_product:name)))]"
	var/serving_type = serving ? serving : product
	var/obj/item/weapon/reagent_containers/food/snacks/sample = new serving_type(null)
	if (sample.slice_path)
		uses += "Can be sliced"
	var/obj/item/weapon/reagent_containers/food/snacks/grown/grown = sample
	if (istype(grown) && grown.steep_reagent)
		uses += "Can be steeped"
	if (sample.dried_type)
		uses += "Can be dried or roasted on a dehydrator"
	if (sample.is_contraband)
		uses += "Contraband"
	var/points = 0
	var/list/groups = list()
	for (var/datum/reagent/reagent in sample.reagents?.reagent_list)
		var/amount = diet_reagent_points(reagent, reagent.volume)
		if (amount <= 0)
			continue
		points += amount
		var/list/profile = diet_profile_for(reagent)
		for (var/group in profile)
			if (profile[group] > 0)
				groups |= group
	result["kind"] = points > 0 ? "food" : "no_nutrition"
	result["points"] = points
	result["serving"] = strip_improper(sample.name)
	result["groups"] = groups
	// These nullspace samples are read and retired in the same tick. Do not
	// keep a live item in the cache or let its scheduled decay advance.
	sample.decay = 0
	sample.food_decay()
	qdel(sample)
	return result

// Material and food facts stay the same between readers. Climate compatibility
// is evaluated separately for the area the reader is actually standing in.
/proc/farmers_almanac_rows(climate, map_known, restricted)
	if (!farmers_almanac_harvest_cache)
		farmers_almanac_harvest_cache = list()
		for (var/list/entry in farmers_almanac_seeds())
			var/plant_path = entry["plant"]
			farmers_almanac_harvest_cache[plant_path] = farmers_almanac_harvest(plant_path)
	var/list/rows = list()
	for (var/list/entry in farmers_almanac_seeds())
		var/plant_path = entry["plant"]
		var/tree = ispath(plant_path, /obj/structure/farming/plant/tree)
		var/list/biomes = entry["biomes"]
		var/outdoors = "unknown"
		if (map_known && !restricted && !tree)
			outdoors = "unrestricted"
		else if (islist(biomes) && farmers_almanac_climates[climate] && (map_known || tree))
			outdoors = (climate in biomes) ? "suitable" : "unsuitable"
		rows += list(list(
			"id" = "[plant_path]", "name" = entry["name"], "seasons" = entry["seasons"],
			"outdoors" = outdoors, "year_round" = outdoors == "unrestricted" || (!tree && outdoors == "suitable" && field_crop_climate_waives_season(climate)),
			"hardy" = initial(plant_path:winter_hardy), "tree" = tree,
			"indoors" = ispath(plant_path, /obj/structure/farming/plant/mushroom) || ispath(plant_path, /obj/structure/farming/plant/mushroompsy),
			"harvest" = farmers_almanac_harvest_cache[plant_path]))
	return rows

/// Returns a short description of the weather for a weather icon state.
/proc/farmers_almanac_weather_phrase(icon)
	switch (icon)
		if ("snow1") return "light snow"
		if ("snow2") return "snow"
		if ("snow_storm") return "blizzards"
		if ("rain1") return "light rain"
		if ("rain2") return "rain"
		if ("rain3") return "heavy rain"
		if ("monsoon") return "monsoons"
		if ("sandstorm") return "sandstorms"
	return "clear skies"

/// Returns the season name formatted for display.
/proc/farmers_almanac_season_name(season_name)
	if (season_name in list("WINTER", "SPRING", "SUMMER", "FALL"))
		return capitalize(lowertext(season_name))
	return season_name

/// Returns the climate name formatted for display.
/proc/farmers_almanac_climate_name(climate)
	switch (climate)
		if ("sea") return "Coastal"
		if ("semiarid") return "Semi-arid"
	return capitalize(climate)

/obj/item/weapon/farmers_almanac
	name = "farmer's almanac"
	desc = "A well-thumbed book of planting tables and weather lore. Read it to learn what the local climate brings and which crops will thrive here."
	icon = 'icons/obj/library.dmi'
	icon_state = "book5"
	item_state = "bible"
	slot_flags = SLOT_BELT | SLOT_POCKET
	force = TRUE
	throwforce = TRUE
	w_class = ITEM_SIZE_SMALL
	throw_speed = 5
	throw_range = 10
	attack_verb = list("slapped", "whacked")
	flammable = TRUE
	flags = FALSE

/obj/item/weapon/farmers_almanac/attack_self(mob/user)
	var/turf/T = get_turf(user)
	var/area/A = T ? get_area(T) : null
	if (!A)
		to_chat(user, SPAN_WARNING("You can't make out where you are to consult \the [src]."))
		return
	if (!nano_viewer_present(user))
		return
	user.visible_message("<span class='notice'>[user] leafs through [src].</span>", "<span class='notice'>You leaf through [src].</span>")
	var/local_temp = get_temp(user)
	var/ui_key = "farmers_almanac"
	var/datum/nanoui/tgui/snapshot/farmers_almanac/ui = open_reader_ui(user, src, ui_key, /datum/nanoui/tgui/snapshot/farmers_almanac, /datum/topic_state/reader/farmers_almanac)
	if (!ui)
		var/datum/topic_state/reader/farmers_almanac/reader_state = new(src, user)
		ui = new /datum/nanoui/tgui/snapshot/farmers_almanac(user, src, ui_key, "farmers_almanac.tmpl", "Farmer's Almanac", 620, 640, _state = reader_state)
		ui.use_on_close_logic(FALSE)
	ui.legacy_snapshot = almanac_text(A, local_temp, user)
	ui.plain_page = ui.plain_page || user.client?.modern_ui_failed
	ui.set_initial_data(ui.plain_page ? list() : almanac_data(A, local_temp, user))
	ui.open()

/datum/nanoui/tgui/snapshot/farmers_almanac
	fixed_classic_page = TRUE

/datum/topic_state/reader/farmers_almanac
	var/reader_client

/datum/topic_state/reader/farmers_almanac/New(datum/new_subject, mob/new_reader)
	..()
	reader_client = control_session(new_reader)

/datum/topic_state/reader/farmers_almanac/reader_allowed(mob/user)
	return control_session(user) == reader_client

/datum/topic_state/reader/farmers_almanac/bound_to(datum/expected_subject, mob/expected_reader)
	return ..() && expected_reader && control_session(expected_reader) == reader_client

/obj/item/weapon/farmers_almanac/proc/almanac_data(area/A, local_temp, atom/sky_at)
	var/climate = A.climate
	var/sheltered = A.location == AREA_INSIDE || (sky_at && !weather_instrument_open(sky_at))
	var/list/season_ids = list(SEASON_SPRING, SEASON_SUMMER, SEASON_FALL, SEASON_WINTER, SEASON_WET, SEASON_DRY)
	var/list/tropical_seasons = list(SEASON_WET, SEASON_DRY)
	var/current_season = map && (season in season_ids) ? season : null
	var/list/season_options = list()
	var/list/weather = list()
	var/list/table = farmers_almanac_climates[climate]
	for (var/season_name in season_ids)
		var/label = farmers_almanac_season_name(season_name)
		season_options += list(list("id" = season_name, "label" = label))
		if (current_season && ((season_name in tropical_seasons) != (current_season in tropical_seasons)))
			continue
		var/list/expected = table?[season_name]
		if (!expected)
			continue
		weather += list(list("label" = label, "temperature" = climate_season_mean(climate, season_name),
			"wet" = farmers_almanac_weather_phrase(expected[1]), "storm" = farmers_almanac_weather_phrase(expected[2])))
	var/region_name = shard_group.enabled ? shard_group.name : map?.title
	return list(
		"region" = region_name, "climate" = table ? farmers_almanac_climate_name(climate) : null,
		"season_id" = current_season, "seasons" = season_options, "temperature" = local_temp,
		"sky" = sheltered ? "Sheltered" : farmers_almanac_weather_phrase(weather_look_at(sky_at)),
		"outlook" = sheltered ? null : weather_forecast_line(sky_at), "weather" = weather,
		"crops" = farmers_almanac_rows(climate, !!map, farmers_almanac_climate_matters()))

/// Builds the almanac page text for area A, local temperature and sky conditions at sky_at.
/obj/item/weapon/farmers_almanac/proc/almanac_text(area/A, local_temp, atom/sky_at)
	var/climate = A.climate
	var/inside = (A.location == AREA_INSIDE)
	var/sheltered = inside || (sky_at && !weather_instrument_open(sky_at))
	var/list/four_seasons = list("SPRING", "SUMMER", "FALL", "WINTER")
	var/list/shown_seasons = (season in four_seasons) ? four_seasons : list("Wet Season", "Dry Season")
	var/list/table = farmers_almanac_climates[climate]

	var/dat = "<html><head><title>Farmer's Almanac</title></head><body>"
	dat += "<h2>Farmer's Almanac</h2>"
	dat += "<p>Region: <b>[table ? farmers_almanac_climate_name(climate) : "Unrecorded lands"]</b>[sheltered ? " (sheltered)" : ""]<br>"
	dat += "Season: <b>[farmers_almanac_season_name(season)]</b><br>"
	// Read the sky from the reader's position, including their storey.
	var/sky = sky_at ? weather_look_at(sky_at) : replacetext(A.icon_state, "rad_", "")
	dat += "Sky: <b>[sheltered ? "sheltered" : farmers_almanac_weather_phrase(sky)]</b><br>"
	if (sky_at && !sheltered)
		dat += "Outlook: <b>[weather_forecast_line(sky_at)]</b><br>"
	dat += "Temperature here: <b>[local_temp]&deg;C</b></p>"

	dat += "<h3>Weather through the year</h3>"
	if (!table)
		dat += "<p>The almanac has no tables for this land.</p>"
	else
		dat += "<table border='1' cellpadding='3' cellspacing='0'><tr><th>Season</th><th>Typical temp.</th><th>Wet spells</th><th>Storms</th></tr>"
		for (var/season_name in shown_seasons)
			var/list/row = table[season_name]
			var/current = (season_name == season)
			dat += "<tr><td>[current ? "<b>" : ""][farmers_almanac_season_name(season_name)][current ? " (now)</b>" : ""]</td><td>[climate_season_mean(climate, season_name)]&deg;C</td><td>[farmers_almanac_weather_phrase(row[1])]</td><td>[farmers_almanac_weather_phrase(row[2])]</td></tr>"
		dat += "</table>"
		dat += "<p><i>Rain and monsoons water open fields. Blizzards kill crops that are not winter-hardy, and sandstorms destroy crops. Under a roof, crops are sheltered from storms but must be watered by hand. Under a glass roof, crops suited to this land keep growing out of season, at half speed.</i></p>"

	dat += "<h3>Crops for this land</h3><p>These are the natural growing conditions. Use a grow light in caves, and a greenhouse climate controller to grow crops out of season or outside their usual climate.</p>"
	if (!farmers_almanac_climate_matters())
		dat += "<p>This land is forgiving: any crop will grow in any season, as long as it is sown in ploughed soil and kept watered.</p>"
	else
		var/list/now = list()
		var/list/later = list()
		var/unsuited = 0
		for (var/list/entry in farmers_almanac_seeds())
			if (farmers_almanac_grows(entry, climate, season, inside))
				now += entry["name"]
				continue
			var/list/good_seasons = list()
			for (var/season_name in shown_seasons)
				if (farmers_almanac_grows(entry, climate, season_name, inside))
					good_seasons += lowertext(farmers_almanac_season_name(season_name))
			if (good_seasons.len)
				later += "[entry["name"]] ([jointext(good_seasons, ", ")])"
			else
				unsuited++
		dat += "<p><b>Thriving this season:</b> [now.len ? jointext(sortList(now), ", ") : "nothing, sadly"].</p>"
		if (later.len)
			dat += "<p><b>Wait for a better season:</b> [jointext(sortList(later), "; ")].</p>"
		if (unsuited)
			dat += "<p>[unsuited] other kind[unsuited == 1 ? "" : "s"] of seed need a different climate or powered greenhouse equipment.</p>"
	dat += "</body></html>"
	return dat
