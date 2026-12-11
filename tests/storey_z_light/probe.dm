// Native probe: storey lighting (storey_lumcount in code/modules/lighting/lighting_turf.dm):
// light needed for reading counts only sources on a connected storey.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_light/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/lzt_probe/New()
	return
/mob/living/human/lzt_fixture/New()
	return
/mob/living/human/lzt_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/lzt_fixture/update_icons()
	return
/mob/living/human/lzt_fixture/regenerate_icons()
	return
var/lzt_failures = 0
var/lzt_runtime_error = FALSE
/proc/lzt_check(condition, label)
	if (!condition)
		lzt_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	lzt_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/lzt_probe
		lzt_checks()
	catch(var/exception/e)
		lzt_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lzt_failures, "runtime_error" = lzt_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lzt_human(x, y)
	var/mob/living/human/lzt_fixture/H = new
	H.loc = locate(x, y, 1)
	return H

/proc/lzt_piece(x, y, storey, type = /obj/structure/loft)
	var/obj/structure/loft/L = new type(locate(x, y, 1))
	L.storey = storey
	if (!(L in loft_pieces))
		L.loft_register()
	return L

/datum/light_source/lzt_fixture/New()
	effect_str = list()
	affecting_turfs = list()
/datum/lighting_corner/lzt_fixture/New()
	return

// Gives turf T four corners lit only by a lamp L carried by holder.
/proc/lzt_light(turf/T, atom/holder, power = 1)
	var/datum/light_source/lzt_fixture/S = new
	S.top_atom = holder
	S.source_atom = holder
	S.applied_lum_r = 1
	S.applied_lum_g = 1
	S.applied_lum_b = 1
	T.lighting_overlay = new /atom/movable/lighting_overlay(null)
	T.window_coeff = 0
	T.affecting_lights = list(S)
	var/list/cs = list()
	for (var/i = 1 to 4)
		var/datum/lighting_corner/lzt_fixture/C = new
		C.lum_r = power
		C.lum_g = power
		C.lum_b = power
		S.effect_str[C] = power
		cs += C
	T.corner_ne = cs[1]
	T.corner_se = cs[2]
	T.corner_sw = cs[3]
	T.corner_nw = cs[4]
	return S

/proc/lzt_checks()
	// Solid loft boards at (5,5) storey 1, open loft floor at (6,5) (no piece).
	var/obj/structure/loft/F = lzt_piece(5, 5, 1)
	var/mob/living/human/up = lzt_human(5, 5)
	up.loft_floor = F
	var/mob/living/human/down = lzt_human(5, 5)
	var/turf/T = locate(5, 5, 1)
	lzt_light(T, up)
	lzt_check(!up.reading_light_problem(), "loft_lamp_lights_own_storey")
	lzt_check(down.reading_light_problem(), "boards_stop_loft_lamp_below")
	lzt_check(T.get_lumcount() > 0.5, "glow_kept_on_shared_tile")
	// A lamp on the ground below the boards does not light the loft either.
	lzt_light(T, down)
	lzt_check(up.reading_light_problem(), "boards_stop_ground_lamp_above")
	lzt_check(!down.reading_light_problem(), "ground_lamp_lights_ground")
	// Connector: open loft floor at (6,5) lets the loft lamp through.
	var/obj/structure/loft/G = lzt_piece(7, 5, 1)
	var/mob/living/human/up2 = lzt_human(6, 5)
	up2.loft_floor = G
	var/mob/living/human/down2 = lzt_human(6, 5)
	lzt_light(locate(6, 5, 1), up2)
	lzt_check(!down2.reading_light_problem(), "open_loft_floor_lets_light_through")
	// Connector: loft stairs as the light holder belong to both storeys.
	var/obj/structure/loft_stairs/St = new(locate(9, 5, 1))
	lzt_piece(9, 5, 1)
	var/mob/living/human/down3 = lzt_human(9, 5)
	lzt_light(locate(9, 5, 1), St)
	lzt_check(!down3.reading_light_problem(), "stairs_lamp_lights_both")
	// No lofts in the world: nothing changes.
	var/list/saved = loft_pieces
	loft_pieces = null
	lzt_check(!down.reading_light_problem(), "no_lofts_unchanged")
	loft_pieces = saved
