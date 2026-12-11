// Native probe for blasts across storeys (storey_blast_severity, code/game/objects/explosion.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_explosions/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 2
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sf_probe/New()
	return
/mob/living/human/sf_fixture
	m_intent = "stealth"
	var/mood_gain = 0
	var/fragment_hits = 0
/mob/living/human/sf_fixture/New()
	return
/mob/living/human/sf_fixture/bullet_act(obj/item/projectile/P, def_zone)
	fragment_hits++
	return FALSE
/mob/living/human/sf_fixture/adaptStat(stat, amount)
	return
/mob/living/human/sf_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/sf_fixture/update_icons()
	return
/mob/living/human/sf_fixture/regenerate_icons()
	return
/mob/living/human/sf_fixture/adjust_mood(amount, reason)
	mood_gain += amount
var/sf_failures = 0
var/sf_runtime_error = FALSE
/proc/sf_check(condition, label)
	if (!condition)
		sf_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sf_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/sf_probe
		sf_checks()
	catch(var/exception/e)
		sf_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sf_failures, "runtime_error" = sf_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/obj/structure/se_crate
	name = "crate"

/proc/se_blast(turf/T, atom/source, dev, heavy, light)
	// What explosion() records before queueing (the callproc queue is not running here).
	var/datum/explosiondata/D = new
	D.storey = isturf(source) ? 0 : storey_of(source)
	D.epicenter = T
	D.devastation_range = dev
	D.heavy_impact_range = heavy
	D.light_impact_range = light
	D.flash_range = 0
	D.adminlog = FALSE
	D.z_transfer = 0
	D.sound = "explosion"
	D.create_smoke = FALSE
	var/process/explosion/P = new
	P.explosion(D)

/proc/sf_checks()
	var/turf/T = locate(5, 4, 1)
	var/obj/structure/loft/L = new(T)
	L.loft_register()
	sf_check(length(loft_pieces) && loft_at(T, 1) == L, "a wooden loft is laid")
	var/obj/structure/se_crate/below = new(T)
	var/obj/structure/se_crate/above = new(T)
	above.storey_fitting = 1
	sf_check(storey_blast_severity(T, 0, 1, below, 1, 2, 3) == 0, "boards stop a small loft blast before the room below")
	sf_check(storey_blast_severity(T, 2, 1, below, 0, 0, 3) == 0, "a light loft blast does not reach the room below")
	sf_check(storey_blast_severity(T, 0, 1, above, 1, 2, 3) == 1, "a loft blast hits its own storey in full")
	sf_check(storey_blast_severity(T, 0, 0, L, 1, 2, 3) == 0 && storey_blast_severity(T, 0, 1, L, 1, 2, 3) == 1, "small blasts reach boards only on the boards’ own floor")
	// A grenade on the loft: the room below keeps its crate under a light blast.
	var/obj/item/I = new(T)
	I.loft_item = TRUE
	I.invisibility = 30
	se_blast(T, I, 0, 0, 2)
	sf_check(!QDELETED(below), "a light blast on the loft leaves the room below standing")
	// Stone stops it outright.
	L.wooden = FALSE
	sf_check(storey_blast_severity(T, 0, 1, below, 1, 2, 3) == 0, "a stone floor stops a blast from above")
	var/obj/structure/se_crate/b2 = new(T)
	var/obj/item/I2 = new(T)
	I2.loft_item = TRUE
	I2.invisibility = 30
	se_blast(T, I2, 2, 0, 2)
	sf_check(!QDELETED(b2), "a small high-severity blast on a stone loft leaves the room below standing")
	var/obj/structure/se_crate/b3 = new(T)
	se_blast(T, T, 2, 0, 2)
	sf_check(QDELETED(b3), "a ground blast still destroys the room")

	// Exercise the actual fragment launch and immediate hit path. People sharing
	// map coordinates must only be hit by fragments on their own storey.
	var/turf/origin = locate(3, 3, 1)
	var/turf/gap = locate(4, 3, 1)
	var/obj/structure/loft/upper_floor = new(origin)
	upper_floor.loft_register()
	var/mob/living/human/sf_fixture/upper_person = new(origin)
	upper_person.loft_floor = upper_floor
	var/mob/living/human/sf_fixture/ground_person = new(origin)
	fragment_burst(origin, /obj/item/projectile/bullet/pellet/fragment, 1, 10, 1, 2, "fixture", TRUE, storey_of(upper_person))
	sf_check(upper_person.fragment_hits > 0 && ground_person.fragment_hits == 0, "loft fragments hit the loft occupant, not the ground occupant on the same tile")
	var/upper_hits = upper_person.fragment_hits
	var/obj/item/projectile/bullet/pellet/fragment/fragment = new(origin)
	fragment.launch_fragment(gap, storey_of(upper_person))
	fragment.loft_shot_enter(gap)
	sf_check(fragment.loft_storey == 1 && !fragment.loft_shot_reaches(ground_person), "fragments keep their storey over an open loft edge")
	fragment_burst(origin, /obj/item/projectile/bullet/pellet/fragment, 1, 10, 1, 2, "fixture", TRUE)
	sf_check(upper_person.fragment_hits == upper_hits && ground_person.fragment_hits > 0, "ground fragments hit the ground occupant, not the loft occupant")
