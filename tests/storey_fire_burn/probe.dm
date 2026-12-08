// Full-source probe: a ground fire and its smoke across storeys
// (oil_fires.dm fire_reaches, fire_smoke.dm fire_smoke_reaches).
// A fire on the ground burns the room, not the loft over it or a crawlspace
// under it; its smoke rises into the loft but not down into a crawlspace.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_fire_burn/probe.dm
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_fire_burn_probe/New()
	map = src

/mob/living/simple_animal/storey_fire_burn_probe
	health = 500
	maxHealth = 500
	var/burned = 0
/mob/living/simple_animal/storey_fire_burn_probe/Life()
	return
/mob/living/simple_animal/storey_fire_burn_probe/adjustBurnLoss(amount)
	burned += amount

/obj/item/storey_fire_burn_probe
	flammable = TRUE
	var/burnt = 0
/obj/item/storey_fire_burn_probe/fire_act()
	burnt++

var/list/storey_fire_burn_probe_log = list()

/proc/storey_fire_burn_probe_check(ok, label)
	storey_fire_burn_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_fire_burn_probe_run()
	config = new
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	map = new /obj/map_metadata/storey_fire_burn_probe

	var/turf/T = locate(5, 5, 1)
	var/obj/structure/loft/L = new(T)
	var/mob/living/simple_animal/storey_fire_burn_probe/down = new(T)
	var/mob/living/simple_animal/storey_fire_burn_probe/up = new(T)
	up.loft_floor = L
	up.invisibility = L.hide_level
	storey_fire_burn_probe_check(storey_of(up) == 1 && storey_of(down) == 0, "fixture_storeys")
	storey_fire_burn_probe_check(fire_reaches(down) && !fire_reaches(up), "fire_reaches_room_not_loft")
	storey_fire_burn_probe_check(fire_smoke_reaches(up) && fire_smoke_reaches(down), "smoke_rises_into_loft")

	// An item up on the loft is not set alight by the fire below.
	var/obj/item/storey_fire_burn_probe/I = new(T)
	I.loft_item = TRUE
	I.invisibility = L.hide_level
	storey_fire_burn_probe_check(!fire_reaches(I), "fire_spares_loft_item")

	// Through the fire's own burning pass.
	var/obj/effect/fire/F = new(T)
	F.burningproc_work()
	storey_fire_burn_probe_check(down.burned > 0, "fire_burns_room")
	storey_fire_burn_probe_check(up.burned == 0, "fire_spares_loft")
	storey_fire_burn_probe_check(I.burnt == 0, "burning_pass_spares_loft_item")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_fire_burn_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("failures" = error ? 1 : 0, "runtime_error" = FALSE)), "result.json")
		text2file(json_encode(list("checks" = storey_fire_burn_probe_log.len, "log" = storey_fire_burn_probe_log, "error" = error)), "receipt.json")
		del(world)
