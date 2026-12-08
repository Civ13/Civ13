// Native probe of code/modules/1713/garden_design.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/garden_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/obj/roof/garden_probe/New()
	return // Model a canopy without changing the weather area.
/area/garden_probe
	climate = "temperate"
	location = AREA_OUTSIDE
var/garden_failures = 0
var/garden_runtime_error = FALSE
/proc/garden_check(condition, label)
	if (!condition)
		garden_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	garden_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	try
		var/turf/T = locate(5, 5, 1)
		garden_check(garden_soil(T) && garden_clear(T), "grass takes a hedge")
		var/obj/structure/topiary/H = new(T)
		garden_check(H.icon_state == "hedge_untrimmed" && H.name == "hedge" && !mood_is_art(H), "a new hedge is shaggy and not art")
		garden_check(!garden_clear(T), "one garden piece to a tile")
		H.shape = "bird"
		H.clipped_at = world.realtime
		H.update_icon()
		garden_check(H.icon_state == "topiary_bird" && H.name == "bird topiary" && mood_is_art(H), "a clipped hedge keeps its shape and is art ([H.icon_state])")
		var/obj/structure/topiary/loaded_hedge = new(locate(6, 5, 1))
		loaded_hedge.shape = "cone"
		loaded_hedge.clipped_at = world.realtime - 9 * 864000
		loaded_hedge.after_load()
		weather_systems_step()
		garden_check(loaded_hedge.icon_state == "topiary_cone" && mood_is_art(loaded_hedge), "a loaded hedge stays shaped before its clipping expires")
		var/expired_clip = world.realtime - 11 * 864000
		H.clipped_at = expired_clip
		loaded_hedge.clipped_at = expired_clip
		weather_systems_step()
		garden_check(H.icon_state == "hedge_untrimmed" && H.name == "hedge" && !mood_is_art(H), "a hedge visibly grows out without being examined")
		garden_check(loaded_hedge.icon_state == "hedge_untrimmed" && loaded_hedge.name == "hedge" && loaded_hedge.shape == "cone", "a loaded hedge visibly grows out and remembers its last clipping")
		H.clipped_at = world.realtime
		H.update_icon()
		weather_systems_step()
		garden_check(H.icon_state == "topiary_bird" && mood_is_art(H), "a fresh clipping stays shaped")
		H.clipped_at = expired_clip
		weather_systems_step()
		garden_check(H.icon_state == "hedge_untrimmed", "a second clipping grows out too")
		loaded_hedge.clipped_at = world.realtime
		loaded_hedge.update_icon()
		qdel(loaded_hedge)
		weather_systems_step()
		garden_check(!(locate(/obj/structure/topiary) in locate(6, 5, 1)), "removing a clipped hedge leaves its tile clear on the next tick")
		H.shape = "dragon"
		H.clipped_at = world.realtime
		H.update_icon()
		garden_check(H.icon_state == "hedge_untrimmed", "an unknown shape from a damaged save is shaggy")
		for (var/shape in topiary_shape_table())
			garden_check(("topiary_[shape]" in icon_states('icons/obj/topiary.dmi')), "shape [shape] has its art")
		var/area/A = get_area(T)
		A.weather = WEATHER_NONE
		var/obj/structure/flower_bed/B = new(locate(7, 5, 1))
		garden_check(B.name == "flower bed" && !mood_is_art(B), "an empty bed is not art")
		B.flower = "rose"
		B.bloom = "pink"
		B.watered_at = world.realtime
		B.update_icon()
		garden_check(B.blooming() && B.name == "bed of pink roses" && B.overlays.len == 2 && mood_is_art(B), "a watered bed blooms ([B.name])")
		B.watered_at = world.realtime - 4 * 864000
		B.update_icon()
		garden_check(!B.blooming() && B.name == "wilted rose bed" && !mood_is_art(B), "dry for three days it wilts")
		var/turf/sheltered_site = locate(8, 5, 1)
		var/obj/roof/garden_probe/R = new(sheltered_site)
		var/obj/structure/flower_bed/sheltered_bed = new(sheltered_site)
		sheltered_bed.flower = "sunflower"
		sheltered_bed.bloom = "yellow"
		sheltered_bed.watered_at = B.watered_at
		sheltered_bed.after_load()
		var/dry_stamp = B.watered_at
		A.weather = WEATHER_WET
		A.icon_state = "snow1"
		weather_systems_step()
		garden_check(B.watered_at == dry_stamp && B.name == "wilted rose bed", "snow leaves the dry bed wilted")
		A.icon_state = "rain2"
		weather_systems_step()
		garden_check(B.watered_at > dry_stamp && B.name == "bed of pink roses" && B.overlays.len == 2, "rain revives and redraws the open bed without a player nearby")
		garden_check(R.loc == sheltered_site && sheltered_bed.watered_at == dry_stamp && !sheltered_bed.blooming() && sheltered_bed.name == "wilted sunflower bed", "roof keeps the sheltered bed dry even when its area reports rain")
		R.loc = null
		weather_systems_step()
		garden_check(sheltered_bed.watered_at > dry_stamp && sheltered_bed.name == "bed of yellow sunflowers", "rain reaches a loaded bed after removing the roof")
		A.weather = WEATHER_NONE
		A.icon_state = ""
		garden_check(B.blooming() && sheltered_bed.blooming(), "both exposed beds keep their watering after the rain ends")
		B.watered_at = dry_stamp
		weather_systems_step()
		garden_check(B.name == "wilted rose bed" && B.overlays.len == 1, "the open bed redraws when it dries out without an examine")
		B.bloom = "blue"
		garden_check(!B.bloom_hex() && !B.blooming(), "a colour the flower cannot have does not bloom")
		for (var/kind in flower_bed_species())
			var/list/S = flower_bed_species()[kind]
			garden_check(ispath(S[1], /obj/item/stack/farming/seeds), "[kind] has seeds")
	catch(var/exception/e)
		garden_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = garden_failures, "runtime_error" = garden_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
