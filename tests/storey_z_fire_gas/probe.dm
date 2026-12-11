// Native probe: fire smoke obeys storey floors like z-level floors
// (fire_smoke.dm fire_smoke_reaches): blocked by loft boards, open loft floor lets it rise.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_fire_gas/probe.dm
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

/obj/map_metadata/storey_z_fire_gas_probe/New()
	map = src

/mob/living/simple_animal/storey_z_fire_gas_probe
	health = 500
	maxHealth = 500
	var/burned = 0
/mob/living/simple_animal/storey_z_fire_gas_probe/Life()
	return
/mob/living/simple_animal/storey_z_fire_gas_probe/adjustBurnLoss(amount)
	burned += amount

/obj/item/storey_z_fire_gas_probe
	flammable = TRUE
	var/burnt = 0
/obj/item/storey_z_fire_gas_probe/fire_act()
	burnt++

var/list/storey_z_fire_gas_probe_log = list()

/proc/storey_z_fire_gas_probe_check(ok, label)
	storey_z_fire_gas_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_z_fire_gas_probe_run()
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
	map = new /obj/map_metadata/storey_z_fire_gas_probe

	var/turf/T = locate(5, 5, 1)
	var/obj/structure/loft/L = new(T)
	var/mob/living/simple_animal/storey_z_fire_gas_probe/down = new(T)
	var/mob/living/simple_animal/storey_z_fire_gas_probe/up = new(T)
	up.loft_floor = L
	up.invisibility = L.hide_level
	storey_z_fire_gas_probe_check(storey_of(up) == 1 && storey_of(down) == 0, "fixture_storeys")
	storey_z_fire_gas_probe_check(fire_smoke_reaches(down), "smoke_fills_room")
	storey_z_fire_gas_probe_check(!fire_smoke_reaches(up), "boards_block_smoke_into_loft")
	storey_z_fire_gas_probe_check(fire_reaches(down) && !fire_reaches(up), "boards_block_fire_into_loft")
	// Connector: the boards removed (open loft floor) lets the column through.
	qdel(L)
	storey_z_fire_gas_probe_check(fire_smoke_reaches(up), "open_floor_lets_smoke_rise")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_z_fire_gas_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("failures" = error ? 1 : 0, "runtime_error" = FALSE)), "result.json")
		text2file(json_encode(list("checks" = storey_z_fire_gas_probe_log.len, "log" = storey_z_fire_gas_probe_log, "error" = error)), "receipt.json")
		del(world)
