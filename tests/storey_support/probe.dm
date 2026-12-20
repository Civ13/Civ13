// Full-source probe: what holds a loft storey up (storey_support.dm). Building
// a loft floor and stairs in a house, support reach and tiers, load adding up
// storey by storey, the hillside holding a loft, sagging and collapse, and the
// pillar on a loft carrying the storey above it.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_support_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_support_probe/New()
	map = src

/turf/floor/plating/storey_support_probe

/obj/machinery/storey_support_probe_machine
	name = "probe washing machine"
	anchored = TRUE
	density = TRUE

/mob/living/human/storey_support_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_support_probe_checks = 0

/proc/storey_support_probe_assert(ok, label)
	storey_support_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_support_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_support_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_support_probe_refusal(x, y, path)
	return storey_land_build_refusal(locate(x, y, 1), path)

/proc/storey_support_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_support_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	// No timers run here: queued collapse steps are driven by hand.
	building_collapse_running = TRUE
	storey_support_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

	var/obj/structure/roof_support/pillar = new(locate(10, 10, 1))
	for (var/x = 11 to 16)
		new /obj/roof/wood(locate(x, 10, 1))
	new /obj/roof/wood(locate(20, 15, 1))
	storey_support_probe_assert(locate(/obj/roof) in locate(12, 10, 1), "roofed")

	// Building it: under a roof, from stairs or beside boards, within reach of a support.
	storey_support_probe_assert(findtext(storey_support_probe_refusal(12, 12, /obj/structure/loft/built), "roof"), "loft_needs_a_roof")
	storey_support_probe_assert(findtext(storey_support_probe_refusal(13, 10, /obj/structure/loft/built), "stairs lead up"), "loft_grows_from_stairs")
	storey_support_probe_assert(isnull(storey_support_probe_refusal(11, 10, /obj/structure/loft_stairs/built)), "stairs_may_be_built")
	storey_support_probe_assert(tile_build_refusal(locate(13, 10, 1), /obj/structure/loft/built) == storey_support_probe_refusal(13, 10, /obj/structure/loft/built), "tile_refusal_asks_the_loft_rules")
	var/obj/structure/loft_stairs/built/S = new(locate(11, 10, 1))
	S.dir = EAST
	storey_support_probe_assert(S.top_turf() == locate(12, 10, 1), "stairs_climb_east")
	storey_support_probe_assert(isnull(storey_support_probe_refusal(12, 10, /obj/structure/loft/built)), "loft_where_the_stairs_lead")
	var/list/info = storey_support_info(locate(12, 10, 1), 1)
	storey_support_probe_assert(info && info[1] == 1 && info[2] == BUILDING_TIER_WOOD, "wooden_beam_carries_what_timber_does")
	var/obj/structure/loft/built/F1 = new(locate(12, 10, 1))
	storey_support_probe_assert(findtext(storey_support_probe_refusal(12, 10, /obj/structure/loft/built), "already"), "one_loft_floor_per_tile")
	storey_support_probe_assert(findtext(storey_support_probe_refusal(11, 10, /obj/structure/loft/built), "stairs"), "no_boards_over_the_stairs")
	storey_support_probe_assert(isnull(storey_support_probe_refusal(13, 10, /obj/structure/loft/built)), "beside_boards_laid")
	var/obj/structure/loft/built/F2 = new(locate(13, 10, 1))
	storey_support_probe_assert(findtext(storey_support_probe_refusal(14, 10, /obj/structure/loft/built), "Nothing would hold"), "beam_reaches_three_tiles")
	storey_support_probe_assert(isnull(storey_support_probe_refusal(13, 11, /obj/structure/loft_stairs/built)), "stairs_beside_the_loft")
	storey_support_probe_assert(findtext(storey_support_probe_refusal(13, 10, /obj/structure/loft_stairs/built), "headroom"), "no_stairs_under_the_loft")
	storey_support_probe_assert(F1.structural && F1.storey_supported() && F2.storey_supported(), "laid_floors_are_held")
	storey_support_probe_assert(atom_height(F1) == 3 && atom_height(pillar) == 0, "a_storey_is_three_levels")

	// Load adds up: a pillar on the loft holds the storey above, as strong as the chain under it.
	var/obj/structure/roof_support/upper_beam = new(locate(13, 10, 1))
	upper_beam.storey_fitting_put(1)
	storey_support_probe_assert(storey_of(upper_beam) == 1, "beam_built_on_the_loft")
	var/list/base = building_support_base(upper_beam, list())
	storey_support_probe_assert(base && base[1] == 1 && base[2] == BUILDING_TIER_WOOD, "beam_on_the_loft_stands_on_the_loft")
	info = storey_support_info(locate(14, 10, 1), 2)
	storey_support_probe_assert(info && info[1] == 2 && info[2] == BUILDING_TIER_WOOD, "second_storey_on_wood")
	var/obj/structure/loft/built/high = new(locate(14, 10, 1))
	high.storey = 2
	var/obj/structure/mine_support/stone/stone_pillar = new(locate(14, 10, 1))
	stone_pillar.storey_fitting_put(2)
	storey_support_probe_assert(stone_pillar.building_support_tier() == BUILDING_TIER_STONE, "stone_pillar_tier")
	info = storey_support_info(locate(15, 10, 1), 3)
	storey_support_probe_assert(info && info[1] == 3 && info[2] == BUILDING_TIER_WOOD, "chain_as_strong_as_its_weakest_support")
	storey_support_probe_assert(storey_held(locate(15, 10, 1), 3) && !storey_held(locate(15, 10, 1), BUILDING_TIER_WOOD + 1), "stone_on_timber_stops_where_timber_does")
	qdel(stone_pillar)
	qdel(high)

	// The hill beside a tile holds a loft floor at its height.
	map.terrain_height_file = "storey_support_probe"
	var/text = "civ13-terrain-heights 2\nsize 30 30\nz 1\n"
	for (var/y = 1 to 30)
		text += "000000000000000000003000000000\n"
	map.terrain_heights_cache = terrain_heights_parse(text, 30, 30, 1)
	storey_support_probe_assert(!map.terrain_heights_cache.error && terrain_height_at(locate(21, 15, 1)) == 3, "hill_read")
	info = storey_support_info(locate(20, 15, 1), 1)
	storey_support_probe_assert(info && info[1] == 1 && info[2] == BUILDING_GROUND_STRENGTH, "hillside_holds_the_loft")
	storey_support_probe_assert(!storey_support_info(locate(20, 15, 1), 2), "hill_too_low_for_the_second_storey")
	storey_support_probe_assert(!storey_hillside_beside(locate(18, 15, 1), 1), "no_hill_two_tiles_off")
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	storey_support_probe_assert(!storey_support_info(locate(20, 15, 1), 1), "flat_map_no_hill")

	// Not structural: a ship's deck or an admin's loft stays as laid.
	var/obj/structure/loft/laid = new(locate(5, 5, 1))
	storey_support_probe_assert(!laid.structural && laid.storey_supported(), "laid_loft_held_as_laid")
	storey_support_probe_assert(!storey_recheck_around(locate(5, 5, 1), 3, 0), "laid_loft_never_queued")
	var/obj/structure/roof_support/deck_beam = new(locate(5, 5, 1))
	deck_beam.storey_fitting_put(1)
	base = building_support_base(deck_beam, list())
	storey_support_probe_assert(base && base[1] == 1 && base[2] == BUILDING_GROUND_STRENGTH, "beam_on_a_laid_deck_is_carried")

	// Someone up on the loft, someone under it.
	var/mob/living/human/storey_support_probe/ann = storey_support_probe_actor(11, 10, "Ann")
	var/mob/living/human/storey_support_probe/bob = storey_support_probe_actor(13, 10, "Bob")
	storey_support_probe_assert(ann.loft_climb(S) && ann.loft_floor == F1 && ann.loc == F1.loc, "ann_up_on_the_loft")
	storey_support_probe_assert(atom_height(ann) == 3 && atom_height(bob) == 0, "people_on_one_scale")

	// Collapse: the beam goes, the floors over it are checked again.
	building_collapse_fast.Cut()
	building_collapse_final.Cut()
	building_collapse_slow.Cut()
	qdel(pillar)
	storey_support_probe_assert(building_collapse_fast[F1] && building_collapse_fast[F2], "floors_over_the_beam_queued")
	storey_support_probe_assert(!F1.storey_supported(), "nothing_holds_it_now")
	F1.building_collapse_step("slow")
	storey_support_probe_assert(F1.storey_sagging() && !QDELETED(F1), "worn_support_sags_first")
	var/obj/structure/roof_support/prop = new(locate(10, 10, 1))
	F1.building_collapse_step("fast")
	storey_support_probe_assert(!F1.storey_sagging() && !QDELETED(F1) && ann.loft_floor == F1, "propped_up_in_time")
	qdel(prop)
	building_collapse_fast.Cut()
	F1.building_collapse_step("fast")
	storey_support_probe_assert(building_collapse_final[F1] && !QDELETED(F1), "creaks_before_it_falls")
	var/ann_before = ann.getBruteLoss()
	F1.building_collapse_step("final")
	storey_support_probe_assert(QDELETED(F1), "floor_gave_way")
	storey_support_probe_assert(!ann.loft_floor && ann.getBruteLoss() > ann_before, "ann_fell_and_was_hurt")
	storey_support_probe_assert(locate(/obj/item/stack/material/wood) in locate(12, 10, 1), "broken_board_to_salvage")
	storey_support_probe_assert(!storey_sagging_pieces || !storey_sagging_pieces.len, "no_sag_left_behind")
	var/bob_before = bob.getBruteLoss()
	F2.building_collapse_step("final")
	storey_support_probe_assert(QDELETED(F2) && bob.getBruteLoss() > bob_before, "falls_on_whoever_is_under_it")
	storey_support_probe_assert(!QDELETED(upper_beam) && upper_beam.storey_fitting == 0, "beam_on_it_came_down")

	// Machines stand on storeys too, and a heavy one falls through a broken floor
	// onto whoever is under it.
	storey_support_probe_assert(storey_fitting_type(/obj/machinery/washing_machine), "machines_are_fittings")
	var/turf/MT = locate(20, 20, 1)
	var/obj/structure/loft/ML1 = new(MT)
	var/obj/structure/loft/ML2 = new(MT)
	ML2.storey = 2
	ML2.hide_level = storey_hide_level(2)
	var/obj/machinery/storey_support_probe_machine/washer = new(MT)
	washer.storey_fitting_put(2)
	storey_support_probe_assert(storey_of(washer) == 2 && washer.invisibility == storey_hide_level(2), "machine_on_storey_two")
	var/obj/structure/bed/chair/stool = new(MT)
	stool.storey_fitting_put(2)
	var/mob/living/human/storey_support_probe/upstairs = storey_support_probe_actor(20, 20, "Cy")
	upstairs.loft_wake_on(1)
	var/mob/living/human/storey_support_probe/ground = storey_support_probe_actor(20, 20, "Di")
	storey_support_probe_assert(storey_of(upstairs) == 1 && storey_of(ground) == 0, "one_on_each_storey_under_it")
	storey_support_probe_assert(storey_fall_landing(MT, 2) == 1 && storey_fall_landing(MT, 1) == 0, "lands_on_the_next_floor_down")
	ML2.storey_fall()
	storey_support_probe_assert(washer.storey_fitting == 1 && stool.storey_fitting == 1 && washer.invisibility == storey_hide_level(1), "machine_and_stool_fell_one_storey")
	storey_support_probe_assert((QDELETED(upstairs) || upstairs.stat == DEAD) && !QDELETED(ground) && ground.stat != DEAD, "machine_crushed_whoever_it_landed_on")
	ML1.storey_fall()
	storey_support_probe_assert(washer.storey_fitting == 0 && washer.invisibility == initial(washer.invisibility) && washer.layer == initial(washer.layer), "machine_down_on_the_ground")
	storey_support_probe_assert(QDELETED(ground) || ground.stat == DEAD, "crushed_on_the_ground_too")
	var/turf/LT = locate(22, 20, 1)
	var/obj/structure/loft/LL = new(LT)
	var/obj/structure/bed/chair/light = new(LT)
	light.storey_fitting_put(1)
	var/mob/living/human/storey_support_probe/sitter = storey_support_probe_actor(22, 20, "Ed")
	LL.storey_fall()
	storey_support_probe_assert(light.storey_fitting == 0 && !QDELETED(sitter) && sitter.stat != DEAD, "light_furniture_only_falls")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_support_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_support_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
