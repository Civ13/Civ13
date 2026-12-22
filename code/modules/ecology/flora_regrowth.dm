// Natural flora regrowth on maps that opt in (every Nomads map by default).
//
// Wild plants: a few ripe crops (grains, vegetables, herbs, fibre plants)
// grow sparsely on suitable natural ground, following their biome and the
// current season, away from settlements and out of every player's view.
// They do not grow or need water; harvest them like a farmed crop for produce
// and seeds. Out of season they wither away a few at a time.
//
// Tree regrowth: a tree chopped down leaves a stump that remembers the tree.
// Once in a while (on average every few hours) the stump grows back into that
// tree, outside winter and while nobody is watching. Dig a stump out with a
// shovel, or chop it, to keep cleared land clear.
//
// Cost: one worker wakes once a minute. It visits each stump with one prob()
// call, tries at most FLORA_PLANT_BUDGET plant sites, and samples a few
// hundred turfs every half hour to size the wild plant target. Nothing here
// scans the world. Stumps and wild plants are ordinary saved objects; their
// registries are runtime lists rebuilt by New() and after_load().

#define FLORA_CYCLE (60 SECONDS)
#define FLORA_WARMUP (2 MINUTES)
#define FLORA_VIEW_MARGIN 12
#define FLORA_SETTLEMENT_RANGE 3
#define FLORA_PLANT_BUDGET 4
#define FLORA_PLANT_ATTEMPTS 12
#define FLORA_WITHER_BUDGET 8
#define FLORA_HABITAT_SAMPLES 600
#define FLORA_HABITAT_REFRESH (30 MINUTES)

var/global/datum/flora_regrowth/flora_regrowth = null
var/global/list/wild_plant_list = list()
var/global/list/regrowing_stump_list = list()

/obj/map_metadata
	var/flora_regrowth = FALSE // Wild plants and stump regrowth.
	var/wild_plant_density = 2.5 // Wild plants per 1000 tiles of natural outdoor ground.
	var/wild_plant_cap = 250
	var/stump_regrowth_minutes = 240 // Average minutes for a stump to grow back.

/obj/map_metadata/nomads
	flora_regrowth = TRUE

// Author policy: code changes take effect on load instead of a saved copy.
/obj/map_metadata/persistence_runtime_var(var/key)
	if (key == "flora_regrowth" || key == "wild_plant_density" || key == "wild_plant_cap" || key == "stump_regrowth_minutes")
		return TRUE
	return ..(key)

// Wild crops: picked by the plant's own biomes and seasons.
/// Returns the weighted list of wild plant types that can grow.
/proc/wild_plant_pool()
	return list(
		/obj/structure/farming/plant/herbs = 4,
		/obj/structure/farming/plant/mushroom = 3,
		/obj/structure/farming/plant/wheat = 2,
		/obj/structure/farming/plant/oat = 2,
		/obj/structure/farming/plant/barley = 2,
		/obj/structure/farming/plant/rice = 2,
		/obj/structure/farming/plant/potato = 2,
		/obj/structure/farming/plant/carrot = 2,
		/obj/structure/farming/plant/cabbage = 1,
		/obj/structure/farming/plant/turnip = 2,
		/obj/structure/farming/plant/parsnip = 1,
		/obj/structure/farming/plant/beans = 1,
		/obj/structure/farming/plant/tomato = 1,
		/obj/structure/farming/plant/corn = 1,
		/obj/structure/farming/plant/pumpkin = 1,
		/obj/structure/farming/plant/zucchini = 1,
		/obj/structure/farming/plant/redpepper = 1,
		/obj/structure/farming/plant/celery = 1,
		/obj/structure/farming/plant/parsley = 1,
		/obj/structure/farming/plant/grapes = 1,
		/obj/structure/farming/plant/watermelon = 1,
		/obj/structure/farming/plant/agave = 1,
		/obj/structure/farming/plant/juniper = 1,
		/obj/structure/farming/plant/flax = 3,
		/obj/structure/farming/plant/tea = 3,
		/obj/structure/farming/plant/cotton = 2,
		/obj/structure/farming/plant/chamomile = 1,
		/obj/structure/farming/plant/dandelion = 2,
		/obj/structure/farming/plant/mint = 1,
		/obj/structure/farming/plant/sunflower = 1,
		/obj/structure/farming/plant/rose = 1,
		/obj/structure/farming/plant/coffee = 1,
		/obj/structure/farming/plant/hemp = 1,
		/obj/structure/farming/plant/cannabis = 1,
		/obj/structure/farming/plant/tobacco = 1,
		/obj/structure/farming/plant/poppy = 1,
		/obj/structure/farming/plant/coca = 1,
		/obj/structure/farming/plant/khat = 1,
		/obj/structure/farming/plant/apple = 1,
		/obj/structure/farming/plant/apricot = 1,
		/obj/structure/farming/plant/bamboo = 1,
		/obj/structure/farming/plant/banana = 1,
		/obj/structure/farming/plant/cherry = 1,
		/obj/structure/farming/plant/cocoa = 1,
		/obj/structure/farming/plant/coconut = 1,
		/obj/structure/farming/plant/lemon = 1,
		/obj/structure/farming/plant/lime = 1,
		/obj/structure/farming/plant/liquorice = 1,
		/obj/structure/farming/plant/mushroompsy = 1,
		/obj/structure/farming/plant/olives = 1,
		/obj/structure/farming/plant/orange = 1,
		/obj/structure/farming/plant/papaya = 1,
		/obj/structure/farming/plant/peyote = 1,
		/obj/structure/farming/plant/sapodilla = 1,
		/obj/structure/farming/plant/sapote = 1,
		/obj/structure/farming/plant/sugarcane = 1,
	)

/////// Wild plants

/obj/structure/farming/plant
	var/wild = FALSE // grown by flora regrowth: ripe, static, not tended

// A wild plant neither grows nor dries out; it waits to be harvested.
/obj/structure/farming/plant/growth()
	if (wild)
		return
	return ..()

/// Turns the plant into a ready-to-harvest wild plant.
/obj/structure/farming/plant/proc/make_wild()
	wild = TRUE
	stage = readyStageMin
	plant_nutrition = 50 // an ordinary yield, not a fertilised field's
	water = max_water
	var/sprite_name = sprite_plant ? sprite_plant : plant
	icon_state = "[sprite_name]-harvest"
	name = "wild [plant] plant"
	desc = "A wild [plant] plant, ready to harvest with a knife, scythe or hatchet."
	wild_plant_list |= src
	crop_land_landrace(src) // this land's own strain (crop_genetics.dm)

/obj/structure/farming/plant/after_load()
	. = ..()
	if (wild)
		wild_plant_list |= src

/obj/structure/farming/plant/Destroy()
	wild_plant_list -= src
	return ..()

/obj/structure/farming/plant/Del()
	wild_plant_list -= src
	..()

/////// Stumps that grow back

/obj/structure/wild/tree_stump/regrowing
	desc = "What is left of a felled tree. Given time it may grow back; dig it out with a shovel to keep the land clear and get some wood from its roots."
	var/regrow_type = /obj/structure/wild/tree/live_tree

/obj/structure/wild/tree_stump/regrowing/New()
	..()
	icon_state = pick("tree_stump", "tree_stump2")
	regrowing_stump_list |= src

/obj/structure/wild/tree_stump/regrowing/get_saved_vars()
	. = ..()
	// Wild objects save an allowlist; the tree to regrow is part of the stump.
	. |= "regrow_type"

/obj/structure/wild/tree_stump/regrowing/after_load()
	. = ..()
	if (!ispath(regrow_type, /obj/structure/wild))
		regrow_type = /obj/structure/wild/tree/live_tree
	regrowing_stump_list |= src

/obj/structure/wild/tree_stump/regrowing/Destroy()
	regrowing_stump_list -= src
	return ..()

/obj/structure/wild/tree_stump/regrowing/Del()
	regrowing_stump_list -= src
	..()

// The tree a felled tree grows back as, or null when it should not regrow.
/// Returns the type a wild structure W regrows as, or null when it does not regrow.
/proc/flora_regrow_type(obj/structure/wild/W)
	if (istype(W, /obj/structure/wild/tree/live_tree))
		return W.type
	if (istype(W, /obj/structure/wild/palm))
		return /obj/structure/wild/palm
	if (istype(W, /obj/structure/wild/jungle))
		if (istype(W, /obj/structure/wild/jungle/acacia/dead) || istype(W, /obj/structure/wild/jungle/medpine/dead) || istype(W, /obj/structure/wild/jungle/cherry/dead) || istype(W, /obj/structure/wild/jungle/yucca))
			return null
		return W.type
	return null

// A tree cut down to zero health (chopping) leaves a stump. Fire, shells,
// admin deletes and world loads destroy trees at other health and leave none.
/obj/structure/wild/Destroy()
	if (health <= 0 && map && map.flora_regrowth && !persistence_active_operation && !persistence_save_in_progress)
		var/regrow = flora_regrow_type(src)
		var/turf/T = get_turf(src)
		if (regrow && T && !(locate(/obj/structure/wild/tree_stump) in T)) // any storey: stumps only stand on the ground
			var/obj/structure/wild/tree_stump/regrowing/S = new(T)
			S.regrow_type = regrow
	return ..()

/////// The worker

/datum/flora_regrowth
	should_save = FALSE
	var/tmp/enabled = FALSE
	var/tmp/loop_generation = 0
	var/tmp/started_at = 0
	var/tmp/habitat_tiles = 0
	var/tmp/habitat_at = -1
	var/tmp/plant_target = 0
	var/tmp/plants_grown = 0
	var/tmp/plants_withered = 0
	var/tmp/trees_regrown = 0
	var/tmp/undergrowth_grown = 0
	var/tmp/last_report = "not started"
	var/tmp/list/plant_fit = list() // path -> list(biomes, seasons), read from a real plant

/datum/flora_regrowth/persistence_runtime_var(key)
	if (key in list("enabled", "loop_generation", "started_at", "habitat_tiles", "habitat_at", "plant_target", "plants_grown", "plants_withered", "trees_regrown", "undergrowth_grown", "last_report", "plant_fit"))
		return TRUE
	return ..()

/// Turns flora regrowth on and starts its cycle. Returns FALSE when it is already on.
/datum/flora_regrowth/proc/start()
	if (enabled)
		return FALSE
	enabled = TRUE
	started_at = world.time
	habitat_at = -1
	loop_generation++
	var/generation = loop_generation
	spawn (0)
		while (enabled && generation == loop_generation)
			cycle()
			sleep(FLORA_CYCLE)
	return TRUE

/// Turns flora regrowth off. Returns FALSE when it is already off.
/datum/flora_regrowth/proc/stop()
	if (!enabled)
		return FALSE
	enabled = FALSE
	loop_generation++
	return TRUE

// Natural outdoor ground a wild plant may stand on.
/// Returns the ground flags of T that allow wild plants, or 0.
/proc/flora_ground(turf/T)
	return ecology_ground(T) & (ECO_GRASS | ECO_DIRT | ECO_SAND)

// The natural ground sample never visits added building levels.
/// Returns the z levels sampled for plant habitat.
/datum/flora_regrowth/proc/sample_levels()
	var/top = multiz_top_z()
	var/list/levels = list()
	for (var/z in multiz_column())
		if (z <= top)
			levels += z
	return levels

// Player construction, fields or crops close by: leave the land to its owner.
/// Returns TRUE when something built or ploughed lies within range of T.
/proc/flora_near_settlement(turf/T, range = FLORA_SETTLEMENT_RANGE)
	for (var/obj/O in range(range, T))
		if (istype(O, /obj/covers) || istype(O, /obj/roof))
			return TRUE
		if (istype(O, /obj/structure) && !istype(O, /obj/structure/wild))
			return TRUE
	for (var/turf/floor/dirt/ploughed/P in range(range, T))
		return TRUE
	return FALSE

// Estimates natural outdoor ground from random samples; never scans the world.
/// Samples the world and sets the target number of wild plants.
/datum/flora_regrowth/proc/size_plant_target()
	var/hits = 0
	// Ground levels only: added building levels are open air, and sampling
	// them would thin the samples each time a level is added.
	var/list/levels = sample_levels()
	for (var/i = 1, i <= FLORA_HABITAT_SAMPLES && levels.len, i++)
		var/turf/T = locate(rand(1, world.maxx), rand(1, world.maxy), pick(levels))
		if (flora_ground(T) && ecology_outdoor_climate(T))
			hits++
	habitat_tiles = round(world.maxx * world.maxy * levels.len * hits / FLORA_HABITAT_SAMPLES)
	var/density = map ? map.wild_plant_density : 2.5
	var/cap = map ? map.wild_plant_cap : 250
	plant_target = clamp(round(habitat_tiles * density / 1000), 0, cap)
	habitat_at = world.time

/// Returns the reason T is not a wild plant site, or null when it fits.
/datum/flora_regrowth/proc/plant_site_error(turf/T)
	if (!flora_ground(T))
		return "ground"
	if (!ecology_outdoor_climate(T))
		return "habitat"
	if (!istype(T, /turf/floor))
		return "ground"
	var/turf/floor/F = T
	if (!F.isemptyfloor() || (locate(/mob/living) in T) || (locate(/obj/item) in T)) // any storey: nothing wild grows under a building
		return "occupied"
	if (ecology_visible_to_players(T, FLORA_VIEW_MARGIN))
		return "seen"
	if (flora_near_settlement(T))
		return "settled"
	return null

// Biomes and seasons of a plant type, read once from a real instance.
/// Returns TRUE or FALSE for whether plant path fits climate, or null when unknown.
/datum/flora_regrowth/proc/plant_fits(path, climate, obj/structure/farming/plant/P = null)
	var/list/fit = plant_fit[path]
	if (!fit && P)
		fit = list(P.biomes.Copy(), P.seasons.Copy())
		plant_fit[path] = fit
	if (!fit)
		return null
	var/list/biomes = fit[1]
	var/list/seasons = fit[2]
	return (climate in biomes) && (season in seasons)

// Grows one wild plant suited to T, or returns null.
/// Grows a wild plant on T, favouring types that are scarce. Returns the plant or null.
/datum/flora_regrowth/proc/grow_plant(turf/T, list/counts)
	var/climate = ecology_outdoor_climate(T)
	if (!climate)
		return null
	var/list/pool = wild_plant_pool()
	var/list/missing = list()
	for (var/path in pool.Copy())
		if (plant_fits(path, climate) == FALSE)
			pool -= path
			continue
		if (counts && !counts[path])
			missing[path] = pool[path]
	// Refill absent species first when there is an appropriate vacant site.
	// Once every eligible crop has a representative, use the normal weights.
	while (pool.len)
		var/path = pickweight(missing.len ? missing : pool)
		pool -= path
		missing -= path
		var/obj/structure/farming/plant/P = new path(T)
		if (!plant_fits(path, climate, P))
			qdel(P)
			continue
		P.make_wild()
		if (counts)
			counts[path] = (counts[path] ? counts[path] : 0) + 1
		return P
	return null

// Out of season, unseen wild plants wither a few at a time.
/// Withers some wild plants that are out of season or unsuited. Returns how many withered.
/datum/flora_regrowth/proc/wither_plants()
	var/withered = 0
	var/remaining = min(wild_plant_list.len, FLORA_WITHER_BUDGET * 4)
	while (remaining > 0 && wild_plant_list.len && withered < FLORA_WITHER_BUDGET)
		var/obj/structure/farming/plant/P = wild_plant_list[1]
		wild_plant_list.Cut(1, 2)
		remaining--
		if (QDELETED(P) || !P.wild)
			continue
		if (season in P.seasons)
			wild_plant_list += P
			continue
		var/turf/T = get_turf(P)
		if (T && ecology_visible_to_players(T, FLORA_VIEW_MARGIN))
			wild_plant_list += P
			continue
		qdel(P)
		withered++
	plants_withered += withered
	return withered

/// Lets regrowing tree stumps grow back into trees by chance. Returns how many regrew.
/datum/flora_regrowth/proc/regrow_stumps()
	var/minutes = map ? map.stump_regrowth_minutes : 240
	if (minutes <= 0 || season == SEASON_WINTER)
		return 0
	var/chance = 100 / minutes
	var/grown = 0
	for (var/obj/structure/wild/tree_stump/regrowing/S in regrowing_stump_list.Copy())
		if (!prob(chance))
			continue
		if (QDELETED(S) || !isturf(S.loc))
			regrowing_stump_list -= S
			continue
		if (regrow_stump(S))
			grown++
	trees_regrown += grown
	return grown

// Grows the stump back into its tree when the tile is still open, outdoor
// and unwatched. Returns the new tree or null.
/// Regrows stump S into a tree if its site is clear and unseen. Returns the tree or null.
/datum/flora_regrowth/proc/regrow_stump(obj/structure/wild/tree_stump/regrowing/S)
	var/turf/T = S.loc
	if (!ecology_outdoor_climate(T) || (locate(/obj/roof) in T))
		return null
	if (ecology_site_blocked(T, S))
		return null
	if (ecology_visible_to_players(T, FLORA_VIEW_MARGIN))
		return null
	var/path = ispath(S.regrow_type, /obj/structure/wild) ? S.regrow_type : /obj/structure/wild/tree/live_tree
	// A stump next to rock or a door stays a stump: the tree would block the way.
	if (tree_clearance_type(path) && tree_site_crowded(T))
		return null
	qdel(S)
	var/obj/structure/wild/W = new path(T)
	if (istype(W, /obj/structure/wild/tree/live_tree))
		var/obj/structure/wild/tree/live_tree/L = W
		L.change_season()
	return W

/// Runs one regrowth cycle for wild plants and stumps.
/datum/flora_regrowth/proc/cycle()
	if (!enabled)
		return 0
	if (persistence_active_operation || persistence_save_in_progress)
		last_report = "paused for a world save"
		return 0
	if (world.time - started_at < FLORA_WARMUP)
		last_report = "warming up"
		return 0
	if (habitat_at < 0 || world.time - habitat_at > FLORA_HABITAT_REFRESH)
		size_plant_target()
	var/regrown = regrow_stumps() + grove_sites_cycle() // grove_sites.dm
	var/withered = wither_plants()
	var/grown = 0
	var/missing = plant_target - wild_plant_list.len
	var/list/counts = list()
	var/list/levels = sample_levels()
	if (missing > 0)
		for (var/obj/structure/farming/plant/P in wild_plant_list)
			if (!QDELETED(P) && P.wild)
				counts[P.type] = (counts[P.type] ? counts[P.type] : 0) + 1
	for (var/i = 1, i <= min(missing, FLORA_PLANT_BUDGET) && levels.len, i++)
		for (var/try_n = 1, try_n <= FLORA_PLANT_ATTEMPTS, try_n++)
			var/turf/T = locate(rand(1, world.maxx), rand(1, world.maxy), pick(levels))
			if (plant_site_error(T))
				continue
			if (grow_plant(T, counts))
				grown++
				break
	plants_grown += grown
	var/undergrowth = forest_floor_cycle(levels) // wild_forage.dm: forest floor + forage
	undergrowth_grown += undergrowth
	var/nests = wild_bee_cycle(src)
	kept_hive_cycle()
	last_report = "[wild_plant_list.len]/[plant_target] wild plants (+[grown], -[withered] withered), [regrowing_stump_list.len] stumps, +[regrown] trees regrown, [wild_bee_nests.len] bee nests (+[nests]), [kept_hives.len] kept hives, +[undergrowth] forest floor ([LAZYLEN(wild_forage_list)] forage patches); totals: [plants_grown] plants, [trees_regrown] trees, [undergrowth_grown] forest floor"
	return grown + regrown

// Started by the ticker once a round is playing, including after a world load.
/// Starts flora regrowth automatically once the round is playing, when the map allows it.
/proc/flora_autostart_check()
	if (!map || !map.flora_regrowth)
		return
	if (!ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	if (flora_regrowth && flora_regrowth.enabled)
		return
	if (!flora_regrowth)
		flora_regrowth = new
	flora_regrowth.start()
	log_game("Flora regrowth started on [map.title].")

#undef FLORA_CYCLE
#undef FLORA_WARMUP
#undef FLORA_VIEW_MARGIN
#undef FLORA_SETTLEMENT_RANGE
#undef FLORA_PLANT_BUDGET
#undef FLORA_PLANT_ATTEMPTS
#undef FLORA_WITHER_BUDGET
#undef FLORA_HABITAT_SAMPLES
#undef FLORA_HABITAT_REFRESH
