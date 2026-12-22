// Repositories and cache backends (core/core/datums/repository.dm) in a running
// world: memory backend time to live and size cap, weak backend release, a
// plain repository with a load() override, and the atom repository agreeing
// with lazy references and the unloaded-object store.
/obj/map_metadata/repository_fixture/New()
	return

/datum/repository_fixture_entry
	var/id = null
	var/colour = null

/datum/repository_fixture_entry/New(id, colour)
	..()
	src.id = id
	src.colour = colour

// Loads entries named "saved-*" as if from a save, and counts the hooks.
/datum/repository/repository_fixture
	var/loads = 0
	var/adds = 0
	var/removes = 0

/datum/repository/repository_fixture/load(id)
	if (findtext(id, "saved-") == 1)
		loads++
		return new /datum/repository_fixture_entry(id, "saved")
	return null

/datum/repository/repository_fixture/on_add(id, datum/D)
	adds++

/datum/repository/repository_fixture/on_remove(id, datum/D)
	removes++

/datum/unloaded_store/repository_fixture
	var/kept_id = null

/datum/unloaded_store/repository_fixture/has(id)
	return id == kept_id

/proc/repository_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "repository_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 4
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Repository fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "repository_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/repository_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if (!base)
		base = new /area/caribbean/nomads/semiarid
	for (var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Memory backend: values, time to live, least recently used cap.
	var/datum/cache_backend/memory/M = new(5)
	M.set_value("a", 1)
	repository_check(M.get("a") == 1 && M.has("a") && M.count() == 1, "a memory backend keeps a value")
	sleep(6)
	repository_check(!M.has("a") && isnull(M.get("a")) && M.count() == 0, "a memory entry expires after its time to live")
	var/datum/cache_backend/memory/capped = new(0, 2)
	capped.set_value("a", 1)
	capped.set_value("b", 2)
	capped.get("a")
	capped.set_value("c", 3)
	repository_check(capped.has("a") && !capped.has("b") && capped.has("c") && capped.count() == 2, "a capped memory backend drops the least recently used entry")
	capped.set_value("a", 9)
	repository_check(capped.get("a") == 9 && capped.count() == 2 && capped.remove("a") && !capped.remove("a"), "setting a kept key replaces it, and remove reports what it removed")

	// Weak backend: never keeps an object alive.
	var/datum/cache_backend/weak/W = new
	var/obj/item/weapon/hammer/hammer = new(locate(1, 1, 1))
	W.set_value("h", hammer)
	repository_check(W.get("h") == hammer && W.count() == 1, "a weak backend returns its live object")
	qdel(hammer)
	hammer = null
	sleep(1)
	repository_check(isnull(W.get("h")) && W.count() == 0, "a deleted object drops out of a weak backend")
	W.set_value("x", "not a datum")
	repository_check(!W.has("x"), "a weak backend refuses values that are not datums")

	// A plain repository with a load() override.
	var/datum/repository/repository_fixture/R = repository("fixture", /datum/repository/repository_fixture)
	repository_check(repository("fixture") == R && repository_registry["fixture"] == R, "repository() makes one repository per kind")
	var/datum/repository_fixture_entry/red = new("red-1", "red")
	var/datum/repository_fixture_entry/blue = new("blue-1", "blue")
	var/datum/repository_fixture_entry/red2 = new("red-2", "red")
	repository_check(R.add(red) == "red-1" && R.add(blue) && R.add(red2) && R.adds == 3, "add keeps entries by id and calls on_add")
	repository_check(R.get("red-1") == red && R.has("blue-1") && R.count() == 3, "get and has find kept entries")
	var/list/reds = R.where("colour", "red")
	repository_check(reds.len == 2 && (red in reds) && (red2 in reds), "where finds entries by a field")
	repository_check(isnull(R.get("saved-1")) && R.loads == 0, "get never loads")
	var/datum/repository_fixture_entry/saved = R.fetch("saved-1")
	repository_check(saved && saved.colour == "saved" && R.loads == 1 && R.get("saved-1") == saved, "fetch loads a missing entry and keeps it")
	repository_check(R.fetch("saved-1") == saved && R.loads == 1, "a second fetch uses the cache")
	repository_check(isnull(R.fetch("nowhere")), "fetch of an id nothing holds gives null")
	var/datum/repository_fixture_entry/impostor = new("red-1", "green")
	repository_check(!R.remove(impostor) && R.get("red-1") == red, "remove of a different object under the same id is refused")
	repository_check(R.remove("red-1") && !R.has("red-1") && R.removes == 1, "remove by id forgets the entry and calls on_remove")
	repository_check(R.remove(blue) && R.count() == 2, "remove by object forgets the entry")
	var/list/everything = R.all()
	repository_check(everything.len == 2 && (red2 in everything) && (saved in everything), "all lists every kept entry")

	// Atom repository: persistent ids shared with lazy references.
	var/datum/repository/atoms/atoms = atom_repository()
	var/obj/item/weapon/hammer/tool = new(locate(2, 2, 1))
	var/id = atoms.add(tool)
	repository_check(id && tool.persistent_id == id && atoms.get(id) == tool, "adding a world object gives it a persistent id")
	var/obj/item/weapon/hammer/linked = new(locate(3, 3, 1))
	var/datum/lazy_ref/link = lazy_ref(linked)
	repository_check(atoms.get(link.target_id) == linked && atoms.exists(link.target_id), "the atom repository finds an object a lazy reference named")
	repository_check(link.resolve() == atoms.fetch(link.target_id), "a lazy reference and the repository agree")
	var/datum/unloaded_store/repository_fixture/store = new
	lazy_ref_store = store
	var/linked_id = link.target_id
	store.kept_id = linked_id
	qdel(linked)
	sleep(1)
	repository_check(isnull(atoms.get(linked_id)) && atoms.exists(linked_id) && link.state() == LAZY_REF_UNLOADED, "an object kept by the unloaded store exists but is not held here")
	store.kept_id = null
	repository_check(!atoms.exists(linked_id), "an object in neither the world nor the store does not exist")
	lazy_ref_store = null
	qdel(tool)
	sleep(1)
	repository_check(isnull(atoms.get(id)) && !atoms.has(id), "a deleted world object leaves the atom repository")

	text2file("PASS: repositories keep, load and forget entries; backends expire, cap and release; atoms agree with lazy references", "repository_result.txt")
	del(world)
