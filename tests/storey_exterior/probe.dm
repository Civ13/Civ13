// Full-source probe: storeys seen from outside (storey_exterior.dm). The
// shadow a house of storeys casts south of its roof, refreshed as storeys and
// roofs change; the storey count on examine; looking into a storey from a hill
// level with it.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_exterior_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_exterior_probe/New()
	map = src

/turf/floor/plating/storey_exterior_probe

/mob/living/human/storey_exterior_probe/human_subtile_authority(client/owner)
	return TRUE

var/storey_exterior_probe_checks = 0

/proc/storey_exterior_probe_assert(ok, label)
	storey_exterior_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_exterior_probe_actor(tx, ty, char_name)
	var/mob/living/human/storey_exterior_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/storey_exterior_probe_shadows(x, y)
	. = list()
	for (var/obj/effect/storey_shadow/S in locate(x, y, 1))
		. += S

/proc/storey_exterior_probe_loft(x, y, storey)
	var/obj/structure/loft/built/L = new(locate(x, y, 1))
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	L.invisibility = L.hide_level
	L.loft_register()
	return L

/proc/storey_exterior_probe_run()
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
	map = new /obj/map_metadata/storey_exterior_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	storey_exterior_probe_assert(world.byond_version == 516 && world.byond_build == 1689, "pinned_native_engine")

	// A house roofed over x 10-11, y 10-12.
	for (var/x = 10 to 11)
		for (var/y = 10 to 12)
			new /obj/roof/wood(locate(x, y, 1))
	storey_exterior_probe_assert(storey_count_at(locate(10, 10, 1)) == 1 && !length(storey_exterior_probe_shadows(10, 9)), "one_storey_no_shadow")
	var/obj/structure/loft/built/L1 = storey_exterior_probe_loft(10, 10, 1)
	var/list/shade = storey_exterior_probe_shadows(10, 9)
	storey_exterior_probe_assert(shade.len == 1 && !length(storey_exterior_probe_shadows(10, 8)), "two_storeys_one_tile")
	var/obj/effect/storey_shadow/S = shade[1]
	storey_exterior_probe_assert(S.alpha == 60 && S.color == "#101428" && !S.should_save && !S.mouse_opacity, "shadow_look")
	storey_exterior_probe_assert(!length(storey_exterior_probe_shadows(11, 9)), "only_under_the_storeys")
	var/obj/structure/loft/built/L2 = storey_exterior_probe_loft(10, 10, 2)
	storey_exterior_probe_assert(length(storey_exterior_probe_shadows(10, 9)) == 1 && length(storey_exterior_probe_shadows(10, 8)) == 1, "three_storeys_two_tiles")
	var/obj/effect/storey_shadow/far = storey_exterior_probe_shadows(10, 8)[1]
	storey_exterior_probe_assert(far.alpha == 40, "fades_with_distance")
	storey_exterior_probe_assert(storey_count_at(locate(10, 10, 1)) == 3, "three_storeys_counted")

	// Inner tiles cast nothing: the roof south of them covers the shadow.
	storey_exterior_probe_loft(10, 11, 1)
	storey_exterior_probe_assert(!length(storey_exterior_probe_shadows(10, 10)), "no_shadow_under_the_roof")

	// A roof built in its path cuts it short; taken away, the shadow comes back.
	var/obj/roof/porch = new /obj/roof/wood(locate(10, 8, 1))
	storey_exterior_probe_assert(length(storey_exterior_probe_shadows(10, 9)) == 1 && !length(storey_exterior_probe_shadows(10, 8)), "roof_cuts_the_shadow")
	qdel(porch)
	storey_exterior_probe_assert(length(storey_exterior_probe_shadows(10, 8)) == 1, "shadow_back")

	// Storeys taken down: shorter shadow, then none.
	qdel(L2)
	storey_exterior_probe_assert(length(storey_exterior_probe_shadows(10, 9)) == 1 && !length(storey_exterior_probe_shadows(10, 8)), "storey_down_shorter")
	qdel(L1)
	storey_exterior_probe_assert(!length(storey_exterior_probe_shadows(10, 9)), "no_storeys_no_shadow")

	// Looking into a storey from a hill level with it.
	storey_exterior_probe_loft(11, 10, 1)
	storey_exterior_probe_loft(11, 11, 2)
	var/mob/living/human/storey_exterior_probe/ann = storey_exterior_probe_actor(12, 10, "Ann")
	storey_exterior_probe_assert(!storey_hill_peek(ann), "flat_map_no_peek")
	map.terrain_height_file = "storey_exterior_probe"
	var/text = "civ13-terrain-heights 2\nsize 30 30\nz 1\n"
	for (var/y = 30 to 1 step -1)
		var/row = ""
		for (var/x = 1 to 30)
			row += (x == 12 && y == 10) ? "3" : ((x == 12 && y == 11) ? "6" : "0")
		text += row + "\n"
	map.terrain_heights_cache = terrain_heights_parse(text, 30, 30, 1)
	storey_exterior_probe_assert(terrain_height_at(locate(12, 10, 1)) == 3 && terrain_height_at(locate(12, 11, 1)) == 6, "hill_read")
	var/obj/structure/loft/peek = storey_hill_peek(ann)
	storey_exterior_probe_assert(peek && peek.storey == 1 && peek.loc == locate(11, 10, 1), "level_with_the_loft")
	storey_exterior_probe_assert(ann.storey_hill_peek_update() == peek && ann.storey_hill_peek_storey == 1, "peek_noted")
	storey_exterior_probe_assert(ann.see_invisible >= storey_hide_level(1) && ann.see_invisible < storey_hide_level(-1), "sees_the_loft_not_the_crawlspace")
	ann.forceMove(locate(12, 11, 1))
	peek = ann.storey_hill_peek_update()
	storey_exterior_probe_assert(peek && peek.storey == 2 && ann.storey_hill_peek_storey == 2 && ann.see_invisible >= storey_hide_level(2), "higher_hill_sees_storey_two")
	ann.forceMove(locate(14, 14, 1))
	storey_exterior_probe_assert(!ann.storey_hill_peek_update() && !ann.storey_hill_peek_storey && ann.see_invisible < storey_hide_level(1), "walked_away")
	var/mob/living/human/storey_exterior_probe/bob = storey_exterior_probe_actor(12, 9, "Bob")
	storey_exterior_probe_assert(!storey_hill_peek(bob), "low_ground_no_peek")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_exterior_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_exterior_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
