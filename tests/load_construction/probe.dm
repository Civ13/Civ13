// Constructs every saveable type the way a world load does: atoms with
// new type(loc) under persistence_saved_atom_construction, datums with no
// arguments. A constructor that throws aborts a whole import; one that never
// yields stalls the server. run.py compares failures with known_failures.txt.
/obj/map_metadata/load_construction_fixture/New()
	return
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	fps = 20
	turf = /turf
var/load_construction_current = null
var/load_construction_errors = 0
var/load_construction_start = 0
var/load_construction_stop = 1e9
/world/Topic(T, addr, master, key)
	return "no"
/world/Error(exception/e, datum/e_src)
	load_construction_errors++
	if(load_construction_errors < 20000)
		text2file("ASYNC\t[load_construction_current]\t[e_src ? e_src.type : "-"]\t[e] on [e.file]:[e.line]\n", "construction_async.txt")
/proc/load_construction_skip(T)
	// A bare /atom is not movable: new /atom(loc) replaces the turf itself.
	if(T == /atom) return TRUE
	var/list/prefixes = list(/turf, /area, /client, /image, /mutable_appearance, /icon, /sound, /matrix, /regex, /database, /exception, /savefile, /list, /mob/new_player, /obj/screen, /datum/hud, /datum/action, /obj/item/weapon/grab, /obj/map_metadata, /datum/light_source, /datum/lighting_corner, /atom/movable/lighting_overlay, /atom/movable/lighting_fullbright, /datum/controller, /datum/global_init, /callee, /generator, /particles, /dm_filter, /alist, /vector, /pixloc)
	for(var/p in prefixes)
		if(ispath(T, p)) return TRUE
	return FALSE
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/load_construction_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
	if(fexists("construction_range.txt"))
		var/list/r = splittext(file2text("construction_range.txt"), " ")
		load_construction_start = text2num(r[1])
		load_construction_stop = text2num(r[2])
	spawn(10) sweep()
// The saver omits a field still at its compiled default, so a load keeps
// whatever the constructor left there. A scalar that a restore constructor
// sets to a different value each time (random looks, offsets, counters)
// therefore changes on every load of an object that held its default.
// Allowlisted types already restore omitted fields to their defaults.
/proc/load_construction_drift_fields(datum/D)
	. = list()
	if(QDELETED(D) || D.persistence_uses_field_allowlist())
		return
	for(var/key in D.vars)
		switch(key)
			if("type", "parent_type", "vars", "loc", "locs", "pixloc", "contents", "x", "y", "z", "vis_locs", "client", "key", "ckey", "verbs", "group", "name", "tag", "override", "animate_movement")
				continue
		if(D.persistence_runtime_var(key))
			continue
		var/value = D.vars[key]
		var/default_value = initial(D.vars[key])
		if(value != default_value && persistence_default_scalar(value) && persistence_default_scalar(default_value))
			. += key
// Each type's builds start from seeds derived from its path, so the reviewed
// drift list does not shift when another constructor's random calls change.
/proc/load_construction_seed(T)
	var/text = "[T]"
	. = 7
	for(var/i = 1, i <= length(text), i++)
		. = (. * 31 + text2ascii(text, i)) % 1000003
/proc/load_construction_restore(T, turf/loc)
	persistence_saved_atom_construction++
	try
		. = new T(loc)
	catch(var/exception/inner)
		persistence_saved_atom_construction--
		throw inner
	persistence_saved_atom_construction--
	// A load with no saved fields applies the same omitted-field rules.
	if(.)
		var/datum/built = .
		built.persistence_reset_omitted_fields(list())
// Builds the type LOAD_CONSTRUCTION_BUILDS - 1 more times, each from its own
// seed, and reports a field whose value differs between builds. A field that
// any build moved off its default counts, so a coin flip (female = prob(50))
// that one build left at its default is still compared. Two builds missed
// such a field half the time.
// The extra copies stay: deleting them races the constructor's spawn callbacks.
#define LOAD_CONSTRUCTION_BUILDS 4
/proc/load_construction_record_drift(datum/D, T, turf/loc)
	var/list/builds = list(D)
	var/list/fields = load_construction_drift_fields(D)
	for(var/i = 1, i < LOAD_CONSTRUCTION_BUILDS, i++)
		rand_seed(load_construction_seed(T) + i)
		var/datum/again = load_construction_restore(T, loc)
		if(QDELETED(again))
			return
		builds += again
		fields |= load_construction_drift_fields(again)
	for(var/key in fields)
		for(var/datum/other in builds)
			if(other.vars[key] != D.vars[key])
				text2file("DRIFT\t[T]\t[key]", "construction_drift.txt")
				break
#undef LOAD_CONSTRUCTION_BUILDS
// Determine coverage before invoking constructors. Every independent daemon
// enumerates the compiled roster, even when it executes only one shard.
/proc/sweep()
	var/list/types = list()
	var/list/roster = list()
	for(var/T in typesof(/datum))
		if(load_construction_skip(T)) continue
		var/datum/proto = T
		if(!initial(proto.should_save)) continue
		types += T
		roster += "[T]"
	text2file(jointext(roster, "\n"), "construction_roster.txt")
	var/canary = null
	if(fexists("construction_focus.txt"))
		canary = text2path(file2text("construction_focus.txt"))
		load_construction_start = types.Find(canary)
		if(!load_construction_start)
			del(world)
			return
		load_construction_stop = load_construction_start + 1
	if(fexists("construction_shard.txt"))
		var/list/shard = splittext(file2text("construction_shard.txt"), " ")
		var/index = text2num(shard[1])
		var/count = text2num(shard[2])
		if(count < 2 || index < 0 || index >= count || length(types) < count)
			del(world)
			return
		load_construction_start = round(length(types) * index / count) + 1
		load_construction_stop = round(length(types) * (index + 1) / count) + 1
	var/fails = 0
	var/list/executed = list()
	var/completed = 0
	for(var/n = max(1, load_construction_start), n < load_construction_stop && n <= length(types), n++)
		var/T = types[n]
		load_construction_current = T
		if(T == canary)
			text2file("[T]", "construction_canary_entered.txt")
		var/turf/loc = locate((n % 38) + 2, (round(n / 38) % 38) + 2, 1)
		try
			var/datum/D
			if(ispath(T, /atom))
				rand_seed(load_construction_seed(T))
				D = load_construction_restore(T, loc)
			else
				D = new T()
			if(!D)
				fails++
				text2file("NULL\t[T]", "construction_failures.txt")
			else if(ispath(T, /atom))
				load_construction_record_drift(D, T, loc)
		catch(var/exception/e)
			fails++
			persistence_saved_atom_construction = 0
			text2file("THROW\t[T]\t[e] on [e.file]:[e.line]", "construction_failures.txt")
		executed += "[n]\t[T]"
		completed++
		if(n % 200 == 0)
			world.log << "swept [n] types, [fails] synchronous failures"
			sleep(1)
	load_construction_current = null
	sleep(50)
	text2file(jointext(executed, "\n"), "construction_executed.txt")
	text2file("PASS: swept [completed] types; [fails] synchronous failures; [load_construction_errors] async runtime errors", "construction_result.txt")
	del(world)
