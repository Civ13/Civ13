// Native probe: blasts across storeys behave like across z-levels (code/game/objects/explosion.dm, code/processes/explosion.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_explosions/probe.dm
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
/mob/living/human/sf_fixture/New()
	return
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
	var/hit = 0
/obj/structure/se_crate/ex_act(severity)
	hit = severity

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
	sf_check(loft_at(T, 1) == L, "a wooden loft is laid")
	// A small ground blast does not wreck the loft floor above.
	sf_check(storey_blast_severity(T, 0, 0, L, 1, 2, 3) == 0, "a small ground blast leaves the boards above")
	// Blocked: a small grenade on solid boards does not cross, as a small blast never crosses z-levels.
	var/obj/structure/se_crate/below = new(T)
	var/obj/item/I = new(T)
	I.loft_item = TRUE
	se_blast(T, I, 1, 0, 3)
	sf_check(below.hit == 0, "a small loft blast does not reach the room below through boards")
	// A big blast arrives below 2 tiles shorter, as a z-level transfer.
	below.hit = 0
	var/turf/F = locate(10, 4, 1)
	var/obj/structure/loft/L2 = new(F)
	L2.loft_register()
	var/obj/structure/se_crate/side = new(F)
	sf_check(loft_at(F, 1) == L2, "a second loft is laid")
	var/obj/item/I3 = new(T)
	I3.loft_item = TRUE
	se_blast(T, I3, 4, 0, 6)
	sf_check(below.hit == 1, "a big loft blast reaches below like a z-level transfer")
	sf_check(side.hit == 0, "the transferred blast is 2 tiles shorter below")
	// (heavy range 0 keeps the smoke system, which needs the scheduler, out of the probe.)
	// Connector: open loft floor (no boards here) lets it through in full.
	var/turf/O = locate(2, 4, 1)
	var/obj/structure/se_crate/ob = new(O)
	var/obj/item/I2 = new(O)
	I2.loft_item = TRUE
	se_blast(O, I2, 1, 0, 3)
	sf_check(ob.hit == 1, "open loft floor lets a loft blast down in full")
	// Connector: loft stairs belong to both storeys.
	sf_check(storey_blast_severity(T, 0, 1, new /obj/structure/loft_stairs(locate(8, 6, 1)), 1, 2, 3) == 1, "stairs take a loft blast in full")
