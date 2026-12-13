// Native probe for seasonal crop watering (code/modules/1713/crop_watering.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/crop_watering/probe.dm
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 16
	maxy = 8
	maxz = 1
	turf = /turf/floor/plating

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/client/New()
	del(src)

/obj/map_metadata/crop_watering_probe/New()
	return

var/cw_failures = 0
var/cw_runtime_error = FALSE

/world/Error(exception/e)
	cw_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/cw_check(condition, label)
	if (!condition)
		cw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new /decl/observ/moved
		GLOB.dir_set_event = new /decl/observ/dir_set
		GLOB.name_set_event = new /decl/observ/name_set
		map = new /obj/map_metadata/crop_watering_probe
		map.season_duration_minutes = 90
		season = SEASON_SUMMER
		cw_checks()
	catch (var/exception/e)
		cw_check(FALSE, "[e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cw_failures, "runtime_error" = cw_runtime_error, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cw_near(a, b)
	return abs(a - b) < 0.01

/proc/cw_checks()
	var/turf/floor/dirt/ploughed/field = new(locate(2, 2, 1))
	var/area/zone = get_area(field)
	zone.location = AREA_OUTSIDE
	zone.climate = "temperate"
	zone.icon_state = ""
	var/obj/structure/farming/plant/wheat/crop = new(field)
	crop.max_water = 60
	crop.water = 60
	crop.blight_proof = TRUE // random blight is tested in tests/crop_genetics

	// One growth minute in a mild land uses a ninetieth of a 90-minute season's watering.
	cw_check(crop.crop_waterings_per_season("temperate") == 1, "a mild land needs one watering a season")
	crop.water_proc()
	cw_check(cw_near(crop.water, 60 - 60 / 90), "one minute uses 1/90 of a full watering ([crop.water])")
	for (var/i = 1 to 88)
		crop.water_proc()
	cw_check(crop.water > 0 && !crop.crop_wilted(), "a full watering still lasts 89 minutes of a 90-minute season ([crop.water])")
	crop.water_proc()
	cw_check(crop.water == 0 && crop.crop_wilted(), "the crop wilts once the season's watering runs out")
	cw_check(crop.stage <= crop.readyStageMax && !findtext(crop.name, "dry"), "a dry crop wilts instead of dying")
	cw_check(crop.thirsty_minutes == 1, "a wilted minute is counted ([crop.thirsty_minutes])")
	for (var/i = 1 to 30)
		crop.water_proc()
	cw_check(crop.stage <= crop.readyStageMax && crop.thirsty_minutes == 10, "a long dry spell still never kills it, and the loss caps ([crop.thirsty_minutes])")
	var/list/lines = crop.crop_thirst_lines()
	cw_check(lines.len == 1 && findtext(lines[1], "wilting"), "examine tells anyone it is wilting")
	// Compare the skilled Examine text with the actual growth state.
	var/list/diagnostics = crop.farming_diagnostics(1.6)
	cw_check(!crop.water && crop.crop_wilted() && findtext(diagnostics[1], "wilted"), "zero water is described as wilted")
	crop.water = crop.max_water / 5
	diagnostics = crop.farming_diagnostics(1.6)
	cw_check(!crop.crop_wilted() && findtext(diagnostics[1], "dry") && !findtext(diagnostics[1], "wilted"), "a crop with some water is described as dry, not wilted")

	// Rain is a full watering.
	zone.icon_state = "rain"
	crop.water_proc()
	cw_check(crop.water == crop.max_water && !crop.crop_wilted(), "rain counts as a full watering")
	zone.icon_state = ""
	lines = crop.crop_thirst_lines()
	cw_check(lines.len == 1 && findtext(lines[1], "smaller harvest"), "a watered crop still tells of its lost harvest")

	// Dry lands and dry seasons need more waterings.
	cw_check(crop.crop_waterings_per_season("desert") == 2 && crop.crop_waterings_per_season("savanna") == 2 && crop.crop_waterings_per_season("semiarid") == 2, "dry lands need a second watering")
	season = SEASON_DRY
	cw_check(crop.crop_waterings_per_season("temperate") == 2 && crop.crop_waterings_per_season("desert") == 3, "a dry season needs one more")
	season = SEASON_SUMMER
	cw_check(cw_near(crop.crop_water_drain("desert"), 2 * crop.crop_water_drain("temperate")), "a desert crop dries twice as fast")
	map.season_duration_minutes = 30
	cw_check(cw_near(crop.crop_water_drain("temperate"), 2), "shorter seasons drain faster (one watering a 30-minute season)")
	map.season_duration_minutes = 90

	// Harvest lost while thirsty.
	crop.thirsty_minutes = 0
	cw_check(crop.crop_thirst_yield(3) == 3, "a crop that never went thirsty keeps its harvest")
	crop.thirsty_minutes = 4
	cw_check(crop.crop_thirst_yield(10) == 8, "four wilted minutes cost a fifth of the harvest")
	crop.thirsty_minutes = 10
	cw_check(crop.crop_thirst_yield(10) == 5 && crop.crop_thirst_yield(1) == 1 && crop.crop_thirst_yield(0) == 0, "at most half is lost and never the last crop")

	// A wilted crop grows at about a third of its pace.
	var/turf/floor/dirt/ploughed/plot2 = new(locate(2, 6, 1))
	var/obj/structure/farming/plant/wheat/grower = new(plot2)
	grower.max_water = 60
	var/watered_steps = 0
	var/wilted_steps = 0
	for (var/i = 1 to 300)
		grower.plant_nutrition = 100
		grower.water = 60
		grower.stage = 1
		grower.stageGrowth()
		if (grower.stage == 2)
			watered_steps++
		grower.water = 0
		grower.stage = 1
		grower.stageGrowth()
		if (grower.stage == 2)
			wilted_steps++
	cw_check(watered_steps == 300, "a watered, fed crop grows every step ([watered_steps])")
	cw_check(wilted_steps > 60 && wilted_steps < 140, "a wilted crop grows about a third of the steps ([wilted_steps]/300)")

	// A well holding water within three tiles waters the field.
	var/turf/floor/dirt/ploughed/well_plot = new(locate(10, 4, 1))
	cw_check(!farming_has_freshwater(well_plot), "no water source, no automatic watering")
	var/obj/structure/sink/well/W = new(locate(13, 4, 1))
	cw_check(farming_has_freshwater(well_plot), "a well three tiles away waters the field")
	W.volume = 0
	cw_check(!farming_has_freshwater(well_plot), "an empty well does not")
	W.volume = W.max_volume
	W.loc = locate(14, 4, 1)
	cw_check(!farming_has_freshwater(well_plot), "a well four tiles away does not")

	// The well waters the field out of the water it holds: 20 units a watering for each crop.
	W.loc = locate(13, 4, 1)
	var/obj/structure/farming/plant/wheat/drinker = new(well_plot)
	drinker.max_water = 60
	drinker.blight_proof = TRUE
	drinker.gene_hardiness = 0
	drinker.gene_flags = 0
	drinker.water = 10
	W.volume = 100
	cw_check(cw_near(drinker.crop_well_need("temperate"), 20 / 90) && cw_near(drinker.crop_well_need("desert"), 40 / 90), "a crop takes 20 units of well water a watering ([drinker.crop_well_need("temperate")])")
	drinker.water_proc()
	cw_check(drinker.water == 60 && cw_near(W.volume, 100 - 20 / 90), "a well in reach waters the crop and loses that water ([W.volume])")
	zone.climate = "desert"
	W.volume = 100
	drinker.water_proc()
	cw_check(drinker.water == 60 && cw_near(W.volume, 100 - 40 / 90), "a desert crop takes twice as much from the well ([W.volume])")
	zone.climate = "temperate"
	// A well that holds less than the crop needs waters nothing.
	W.volume = 0.1
	drinker.water = 60
	drinker.water_proc()
	cw_check(cw_near(drinker.water, 60 - 60 / 90) && cw_near(W.volume, 0.1), "a well run nearly dry stops watering the field ([drinker.water])")
	drinker.water = 0
	lines = drinker.crop_thirst_lines()
	cw_check(lines.len == 2 && findtext(lines[2], "well nearby holds too little"), "a crop wilting by a low well says why")
	// Rain and open water come first and cost the well nothing.
	W.volume = 100
	zone.icon_state = "rain"
	drinker.water = 10
	drinker.water_proc()
	cw_check(drinker.water == 60 && W.volume == 100, "rain waters the crop before the well is asked")
	zone.icon_state = ""
	var/turf/floor/channel = locate(10, 6, 1)
	channel.irrigation = TRUE
	channel.flooded = TRUE
	drinker.water = 10
	drinker.water_proc()
	cw_check(drinker.water == 60 && W.volume == 100, "a filled channel waters the crop before the well is asked")
	channel.irrigation = FALSE
	channel.flooded = FALSE
	// A wild plant only needs the well to hold water.
	drinker.wild = TRUE
	drinker.water = 10
	drinker.water_proc()
	cw_check(drinker.water == 60 && W.volume == 100, "a wild plant by a well takes nothing from it")
	drinker.wild = FALSE
	// Bred hardiness saves well water as it saves the crop's own.
	drinker.gene_hardiness = 5
	cw_check(drinker.crop_well_need("temperate") < 20 / 90 && drinker.crop_well_need("temperate") > 0, "a hardy crop takes less from the well ([drinker.crop_well_need("temperate")])")
	drinker.gene_hardiness = 0
	// Two wells: the first that holds enough gives the water.
	var/obj/structure/sink/well/second = new(locate(8, 4, 1))
	W.volume = 0
	second.volume = 50
	drinker.water = 10
	drinker.water_proc()
	cw_check(drinker.water == 60 && cw_near(second.volume, 50 - 20 / 90) && !W.volume, "an empty well leaves the watering to the next well in reach ([second.volume])")
