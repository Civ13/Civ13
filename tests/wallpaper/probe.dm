// Native probe: wallpaper and glazed wall tiles (code/modules/1713/wallpaper.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/wallpaper/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/wp_probe/New()
	return
/mob/living/human/wp_probe/New()
	return
/mob/living/human/wp_probe/update_icons()
	return
/obj/covers/wood_wall/wp_wall/New()
	return
var/wp_failures = 0
var/wp_runtime_error = FALSE
/proc/wp_check(condition, label)
	if (!condition)
		wp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wp_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		map = new /obj/map_metadata/wp_probe
		map.nomads = TRUE
		map.civilizations = TRUE
		wp_checks()
	catch(var/exception/e)
		wp_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wp_failures, "runtime_error" = wp_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/wp_checks()
	var/mob/living/human/wp_probe/H = new(locate(10, 10, 1))
	H.stat = CONSCIOUS

	// Patterns by era, each with a sprite.
	build_research_tree()
	var/list/table = wallpaper_patterns_table()
	var/list/states = icon_states('icons/obj/wallpaper.dmi')
	wp_check(table.len == 12, "twelve wallpaper patterns ([table.len])")
	var/missing = 0
	for (var/name in table)
		var/list/entry = table[name]
		if (!(entry[1] in states) || !get_research_node(entry[2]))
			missing++
	for (var/name in wallpaper_tiles_table())
		if (!(wallpaper_tiles_table()[name] in states))
			missing++
	wp_check(!missing, "every pattern and tile has a sprite and a real research node ([missing] missing)")
	wp_check(("wallpaper_peel1" in states) && ("wallpaper_gone2" in states) && ("wallpaper_roll" in states), "peel, gone and roll sprites exist")
	wp_check(table["painted cloth"][2] == "tailoring" && table["vinyl"][2] == "synthetics", "painted cloth comes first, vinyl last")
	wp_check(!wallpaper_known_patterns(H).len, "a new character knows no patterns")

	// Paste and pasting a roll.
	var/datum/chemical_reaction/wallpaper_paste/PR = new
	wp_check(PR.required_reagents["flour"] && PR.required_reagents["water"] && PR.result == "wallpaper_paste", "paste mixes from flour and water")
	wp_check(PR.inhibitors["enzyme"], "paste does not form in a wheat beer brew (flour, water and enzyme)")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(locate(10, 10, 1))
	var/obj/item/wallpaper_roll/R = new(locate(10, 10, 1))
	R.pattern = "damask"
	R.color = "#806040"
	R.afterattack(B, H, TRUE)
	wp_check(!R.pasted, "an empty bucket pastes nothing")
	B.reagents.add_reagent("wallpaper_paste", 6)
	R.afterattack(B, H, TRUE)
	wp_check(R.pasted && B.reagents.get_reagent_amount("wallpaper_paste") == 1 && findtext(R.name, "pasted"), "a roll takes 5 paste ([R.name])")

	// Which walls take paper and tiles.
	var/obj/covers/wood_wall/wp_wall/W = new(locate(5, 5, 1))
	var/obj/covers/cob_wall/C = new(locate(7, 5, 1))
	wp_check(W.wall_takes_paper() && !C.wall_takes_paper(), "timber takes paper, bare cob does not")
	C.wall_plaster = "lime"
	wp_check(C.wall_takes_paper(), "plastered cob takes paper")
	C.wall_plaster = null
	wp_check(C.wall_takes_tiles() && !W.wall_takes_tiles(), "masonry takes tiles, bare timber does not")

	// A papered wall.
	W.finish_color = "#ffffff"
	W.finish_applied = world.realtime
	W.wall_surface = "wallpaper"
	W.wall_surface_style = table["damask"][1]
	W.wall_surface_color = "#806040"
	W.wall_surface_name = "damask"
	W.wall_peel_checked = world.realtime
	W.finish_color = null
	W.update_icon()
	wp_check(W.home_finished(), "a papered wall counts as finished")
	wp_check(findtext(W.wall_surface_examine(), "damask wallpaper"), "examine names the pattern")
	var/list/O = W.wall_surface_overlays()
	wp_check(O && O.len == 1 && W.overlays.len >= 1, "the paper shows on the wall")
	var/image/P = O[1]
	wp_check(P.color == "#806040" && length(P.filters) == 1, "the paper is tinted and masked to the wall")

	// Peeling in the damp.
	W.wall_surface_weather(locate(5, 6, 1))
	wp_check(W.wall_peel == 0, "paper is not checked again within a few days")
	W.wall_peel_checked = world.realtime - (4 * 24 * 36000)
	W.wall_surface_weather(locate(5, 6, 1))
	wp_check(W.wall_peel == 1 && findtext(W.wall_surface_examine(), "starting to peel"), "paper open to the weather starts to peel")
	O = W.wall_surface_overlays()
	wp_check(O.len == 2, "peeling paper shows a curl")
	W.wall_peel_checked = world.realtime - (4 * 24 * 36000)
	W.wall_surface_weather(locate(5, 6, 1))
	wp_check(W.wall_peel == 2 && !W.home_finished(), "badly peeling paper no longer counts")
	var/datum/building_room/dry = new
	dry.heat = 0.5
	var/datum/building_room/draughty = new
	draughty.draughty = TRUE
	draughty.heat = 0.5
	wp_check(!wallpaper_room_damp(dry) && wallpaper_room_damp(draughty) && wallpaper_room_damp(null), "a heated, sealed room is dry; draughty or open rooms are damp")

	// Tiles.
	C.wall_surface = "tiles"
	C.wall_surface_style = "tiles_metro"
	C.wall_surface_color = "#ece9e2"
	C.wall_surface_name = "metro tiles"
	C.wall_peel_checked = 0
	C.wall_surface_weather(null)
	wp_check(C.wall_peel == 0 && C.home_finished(), "tiles never peel and count as finished")
	wp_check(findtext(C.wall_surface_examine(), "metro tiles"), "examine names the tiles")
	var/obj/item/pigment/ochre_red/G = new(H)
	var/uses = G.pigment_uses
	wp_check(C.wall_tint_tiles(G, H) && C.wall_surface_color == G.pigment_colors[1] && G.pigment_uses == uses - 1, "a pigment tints the glaze")
	wp_check(!W.wall_tint_tiles(G, H), "a pigment does not tint paper on the wall")
