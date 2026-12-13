// Native probe: two things that reached through a storey floor, or failed to
// reach along one (loft_storeys.dm).
//   - Filling a grave took everyone and everything on its tile, so it buried
//     whoever stood in the cellar under it or on the floor over it
//     (religious.dm, cover_grave).
//   - Plague and a flu sneeze ask who is in sight, and a plain view sees
//     nobody on a storey: two people on one upper floor or in one cellar never
//     gave it to each other, and a sneeze upstairs reached the room below
//     (severe_disease.dm, storey_dview).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_reach/grave_plague_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean/reach_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/area/caribbean/reach_probe
	location = AREA_OUTSIDE
	climate = "temperate"
/obj/map_metadata/reach_probe/New()
	return
var/reach_failures = 0
var/reach_runtime_error = FALSE
/proc/reach_check(condition, label)
	if (!condition)
		reach_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	reach_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/reach_probe
		reach_grave_checks()
		reach_disease_checks()
	catch(var/exception/e)
		reach_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = reach_failures, "runtime_error" = reach_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Stands a new person on piece (or on the ground of T when piece is null), drawn as the game draws them there.
/proc/reach_person(turf/T, obj/structure/loft/piece = null)
	var/mob/living/human/H = new /mob/living/human(T)
	if (piece)
		H.loft_floor = piece
		H.invisibility = storey_hide_level(piece.storey)
	return H

/proc/reach_floor(turf/T, storey)
	var/obj/structure/loft/L = storey < 0 ? new /obj/structure/loft/cellar(T) : new /obj/structure/loft(T)
	L.storey = storey
	L.hide_level = storey_hide_level(storey)
	L.invisibility = L.hide_level
	return L

/proc/reach_grave_checks()
	// A grave on the ground, a cellar under it and a floor over it.
	var/turf/T = locate(4, 4, 1)
	var/obj/structure/loft/cellar = reach_floor(T, -1)
	var/obj/structure/loft/upstairs = reach_floor(T, 1)
	var/obj/structure/religious/grave/G = new(T)
	var/mob/living/human/in_grave = reach_person(T)
	var/mob/living/human/below = reach_person(T, cellar)
	var/mob/living/human/above = reach_person(T, upstairs)
	var/obj/item/weapon/material/shard/on_ground = new(T)
	var/obj/item/weapon/material/shard/in_cellar = new(T)
	in_cellar.loft_item_put_up(-1)
	var/obj/structure/closet/coffin/cellar_coffin = new(T)
	cellar_coffin.storey_fitting_put(-1)
	reach_check(storey_of(G) == 0 && storey_of(below) == -1 && storey_of(above) == 1 && storey_of(in_cellar) == -1 && storey_of(cellar_coffin) == -1, "the fixture stands on three storeys of one tile")
	// Someone tied to a chair in the cellar is not in the grave's way.
	below.buckled = cellar_coffin
	reach_check(G.cover_grave(), "a seat in the cellar under the grave does not stop it being filled")
	below.buckled = null
	reach_check(in_grave.loc == G && in_grave.buriedalive, "filling the grave buries whoever lies in it")
	reach_check(below.loc == T && !below.buriedalive, "not whoever stands in the cellar under it")
	reach_check(above.loc == T && !above.buriedalive, "nor whoever stands on the floor over it")
	reach_check(on_ground.loc == G, "what lies in the grave goes in")
	reach_check(in_cellar.loc == T && cellar_coffin.loc == T, "what is stored in the cellar stays there")
	G.uncover_grave()
	reach_check(in_grave.loc == T && !in_grave.buriedalive, "digging it up frees them")

	// A grave dug in the cellar floor.
	var/turf/T2 = locate(8, 4, 1)
	var/obj/structure/loft/cellar2 = reach_floor(T2, -1)
	var/obj/structure/religious/grave/G2 = new(T2)
	G2.storey_fitting_put(-1)
	var/mob/living/human/walker = reach_person(T2)
	var/mob/living/human/buried = reach_person(T2, cellar2)
	G2.cover_grave()
	reach_check(buried.loc == G2 && buried.buriedalive, "a grave in the cellar takes whoever lies in the cellar")
	reach_check(walker.loc == T2 && !walker.buriedalive, "and not whoever walks over it on the ground")

/proc/reach_plague(mob/living/human/well, tries = 6000)
	for (var/i in 1 to tries)
		well.acquire_nearby_disease()
		if (well.disease)
			return TRUE
	return FALSE

/proc/reach_sneeze(mob/living/human/sneezer, mob/living/human/listener, tries = 400)
	for (var/i in 1 to tries)
		sneezer.last_flu_sneeze = -100000
		sneezer.sneeze_flu()
		if (listener.disease)
			return TRUE
	return FALSE

/proc/reach_disease_checks()
	// Plague on the ground, as before.
	var/mob/living/human/sick = reach_person(locate(4, 9, 1))
	sick.catch_disease("plague")
	var/mob/living/human/near = reach_person(locate(5, 9, 1))
	reach_check(near.infection_chance_scale("plague") > 0, "the fixture can catch plague at all")
	reach_check(reach_plague(near), "plague passes between two people on the ground")

	// Two people on one upper floor, one in the room under them.
	var/turf/A = locate(12, 4, 1)
	var/turf/B = locate(13, 4, 1)
	var/obj/structure/loft/floor_a = reach_floor(A, 1)
	var/obj/structure/loft/floor_b = reach_floor(B, 1)
	var/mob/living/human/sick_up = reach_person(A, floor_a)
	sick_up.catch_disease("plague")
	var/mob/living/human/well_up = reach_person(B, floor_b)
	var/mob/living/human/well_under = reach_person(B)
	reach_check(reach_plague(well_up), "plague passes between two people on one upper floor")
	reach_check(!reach_plague(well_under, 3000), "and not through the floor to the room under them")

	// Two people in one cellar, one on the ground over them.
	var/turf/C = locate(16, 4, 1)
	var/turf/D = locate(17, 4, 1)
	var/obj/structure/loft/cellar_c = reach_floor(C, -1)
	var/obj/structure/loft/cellar_d = reach_floor(D, -1)
	var/mob/living/human/sick_down = reach_person(C, cellar_c)
	sick_down.catch_disease("plague")
	var/mob/living/human/well_down = reach_person(D, cellar_d)
	var/mob/living/human/well_over = reach_person(D)
	reach_check(reach_plague(well_down), "plague passes between two people in one cellar")
	reach_check(!reach_plague(well_over, 3000), "and not up through the ground")

	// A flu sneeze upstairs.
	var/turf/E = locate(12, 9, 1)
	var/turf/F = locate(13, 9, 1)
	var/obj/structure/loft/floor_e = reach_floor(E, 1)
	var/obj/structure/loft/floor_f = reach_floor(F, 1)
	var/mob/living/human/sneezer = reach_person(E, floor_e)
	sneezer.catch_disease("flu")
	var/mob/living/human/hears_up = reach_person(F, floor_f)
	var/mob/living/human/hears_under = reach_person(F)
	reach_check(reach_sneeze(sneezer, hears_up), "a sneeze reaches someone on the same upper floor")
	reach_check(!reach_sneeze(sneezer, hears_under), "and not the room under it")
	// A sneeze on the ground still does not climb through the boards.
	var/mob/living/human/ground_sneezer = reach_person(E)
	ground_sneezer.catch_disease("flu")
	var/mob/living/human/hears_up2 = reach_person(F, floor_f)
	var/mob/living/human/hears_ground = reach_person(F)
	reach_check(reach_sneeze(ground_sneezer, hears_ground), "a sneeze on the ground reaches someone on the ground")
	reach_check(!hears_up2.disease && !reach_sneeze(ground_sneezer, hears_up2, 200), "and not the floor over it")
