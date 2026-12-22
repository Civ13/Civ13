// Lazy references (core/core/datums/lazy_ref.dm) across a whole-world save/load on
// a synthetic 6x4x2 world: same-level, mutual and cross-level links, a gone
// target, an animal leash and a ladder pair, then the unloaded-store routing.
/obj/map_metadata/lazy_ref_fixture/New()
	return

// A holder with one link field, saved as a lazy reference and bound after load.
/obj/structure/lazy_ref_fixture
	name = "link holder"
	var/obj/partner = null
	var/datum/lazy_ref/partner_ref = null
	var/label = ""

/obj/structure/lazy_ref_fixture/persistence_runtime_var(key)
	return key == "partner" || ..()

/obj/structure/lazy_ref_fixture/after_load()
	. = ..()
	if (partner_ref)
		partner_ref.bind(src, "partner")

/obj/structure/lazy_ref_fixture/proc/link_to(obj/O)
	partner = O
	partner_ref = lazy_ref(O)

/obj/structure/lazy_ref_fixture/proc/fixture_ping(amount)
	return "ping [label] [amount]"

// A holder whose field points straight at an object (no lazy reference): the save guard
// saves it as one when the object sits on another level.
/obj/structure/lazy_ref_fixture/raw
	var/obj/raw_partner = null

// A holder with a lazy field (LAZY_VAR), bound again by lazy_ref_note_restored().
/obj/structure/lazy_ref_fixture/declared
	LAZY_VAR(/obj, lazy_partner)

// The same holder saved as it was before its field became a lazy field: the field itself, no lazy_partner_ref.
var/global/lazy_ref_fixture_old_save = FALSE
/obj/structure/lazy_ref_fixture/declared/converted/persistence_runtime_var(key)
	if (lazy_ref_fixture_old_save && key == "lazy_partner")
		return FALSE
	if (lazy_ref_fixture_old_save && key == "lazy_partner_ref")
		return TRUE
	return ..()

// Its New() links something of its own first, as a turret makes its seats: the saved target must win.
/obj/structure/lazy_ref_fixture/declared/converted/New()
	..()
	if (x != 3) // the one that is saved empty
		SET_LAZY(lazy_partner, src)

/proc/lazy_ref_converted(x, y, z, obj/target)
	var/obj/structure/lazy_ref_fixture/declared/converted/H = new(locate(x, y, z))
	SET_LAZY_ON(H, lazy_partner, target)
	return H

/proc/lazy_ref_converted_ok(x, y, z, obj/target)
	var/obj/structure/lazy_ref_fixture/declared/converted/H = locate(/obj/structure/lazy_ref_fixture/declared/converted) in locate(x, y, z)
	return target && H && H.lazy_partner == target && H.lazy_partner_ref && H.lazy_partner_ref.resolve() == target

// A store holding one unloaded object, as unloading parts of a world will.
/datum/unloaded_store/lazy_ref_fixture
	var/kept_id = null
	var/list/saved_copy = null
	var/list/simulated = null

/datum/unloaded_store/lazy_ref_fixture/has(id)
	return id == kept_id

/datum/unloaded_store/lazy_ref_fixture/read(id, field)
	return id == kept_id ? saved_copy[field] : null

/datum/unloaded_store/lazy_ref_fixture/write(id, field, value)
	if (id != kept_id)
		return FALSE
	saved_copy[field] = value
	return TRUE

/datum/unloaded_store/lazy_ref_fixture/simulate(id, proc_name, list/arguments)
	if (id != kept_id)
		return null
	LAZYADD(simulated, proc_name)
	return "simulated [saved_copy["label"]] [arguments[1]]"

/proc/lazy_ref_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "lazy_ref_result.txt")
		del(world)
		sleep(1)

/proc/lazy_ref_holder(label, x, y, z)
	for (var/obj/structure/lazy_ref_fixture/H in locate(x, y, z))
		if (H.label == label)
			return H
	return null

/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 2
	fps = 20
	turf = /turf
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Lazy reference fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "lazy_ref_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	if(!GLOB.event_sources_count) GLOB.event_sources_count = list()
	if(!GLOB.event_listen_count) GLOB.event_listen_count = list()
	if(!GLOB.global_listen_count) GLOB.global_listen_count = list()
	if(!GLOB.destroyed_event) GLOB.destroyed_event = new /decl/observ/destroyed
	map = new /obj/map_metadata/lazy_ref_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Same level, mutual: A <-> B. Cross level: C (z2) -> A (z1) and A's
	// item D on z1 <- E (z2). Gone: F -> an item deleted before the save.
	var/obj/structure/lazy_ref_fixture/A = new(locate(2,2,1))
	A.label = "A"
	var/obj/structure/lazy_ref_fixture/B = new(locate(4,2,1))
	B.label = "B"
	var/obj/structure/lazy_ref_fixture/C = new(locate(2,2,2))
	C.label = "C"
	var/obj/structure/lazy_ref_fixture/E = new(locate(5,3,2))
	E.label = "E"
	var/obj/structure/lazy_ref_fixture/F = new(locate(6,4,1))
	F.label = "F"
	var/obj/item/weapon/hammer/D = new(locate(3,3,1))
	var/obj/item/weapon/hammer/doomed = new(locate(6,3,1))
	A.link_to(B)
	B.link_to(A)
	C.link_to(A)
	E.link_to(D)
	F.link_to(doomed)
	lazy_ref_check(A.partner_ref.state() == LAZY_REF_LOADED && A.partner_ref.resolve() == B, "a fresh reference resolves to its live target")
	lazy_ref_check(E.partner_ref.last_x == 3 && E.partner_ref.last_y == 3 && E.partner_ref.last_z == 1, "a reference records where its target was seen")
	qdel(doomed)
	sleep(1)
	lazy_ref_check(F.partner_ref.state() == LAZY_REF_GONE && !F.partner_ref.resolve(), "a deleted target reads as gone")

	// Animal leash: the follower keeps its leader through the save.
	var/mob/living/simple_animal/cattle/cow/leader = new(locate(1,1,1))
	var/mob/living/simple_animal/cattle/cow/follower = new(locate(1,2,1))
	follower.npc_set_following(leader)
	lazy_ref_check(follower.following_ref && follower.following_ref.resolve() == leader, "a leash is kept as a lazy reference")

	// Ladder pair across the two levels.
	var/obj/structure/multiz/ladder/up/bottom = new(locate(4,4,1))
	var/obj/structure/multiz/ladder/top = new(locate(4,4,2))
	bottom.set_target(top)
	top.set_target(bottom)
	lazy_ref_check(bottom.target_ref.resolve() == top && top.target_ref.resolve() == bottom, "a ladder pair is kept as lazy references")

	// A pair saved before lazy references: no target_ref, found again after load.
	var/obj/structure/multiz/ladder/up/placed/old_bottom = new(locate(6,1,1))
	var/obj/structure/multiz/ladder/placed/old_top = new(locate(6,1,2))
	old_bottom.target_ref = null
	old_top.target_ref = null

	// Raw fields: G2 (z1) -> K on z2, saved after it; G (z2) -> D2 on z1, saved before
	// D2 has an id; G3 (z1) -> A on its own level. H holds a lazy field to C on z2.
	var/obj/structure/lazy_ref_fixture/raw/G = new(locate(3,1,2))
	G.label = "G"
	var/obj/item/weapon/hammer/D2 = new(locate(1,4,1))
	G.raw_partner = D2
	var/obj/structure/lazy_ref_fixture/raw/G2 = new(locate(1,3,1))
	G2.label = "G2"
	var/obj/item/weapon/hammer/K = new(locate(2,3,2))
	G2.raw_partner = K
	var/obj/structure/lazy_ref_fixture/raw/G3 = new(locate(5,2,1))
	G3.label = "G3"
	G3.raw_partner = A
	var/obj/structure/lazy_ref_fixture/declared/H = new(locate(5,1,1))
	H.label = "H"
	SET_LAZY_ON(H, lazy_partner, C)
	lazy_ref_check(H.lazy_partner == C && H.lazy_partner_ref && !issaved(H.lazy_partner) && !D2.persistent_id && !K.persistent_id, "a lazy field reads as its target and raw targets start without ids")

	// Fields converted since the save: V1 -> A (has an id), V2 -> N (its id was never saved),
	// V3 (z1) -> K on z2, V4 (z2) -> N2 on z1, written before it had an id. V5 lost its target.
	var/obj/item/weapon/hammer/N = new(locate(4,3,1))
	var/obj/item/weapon/hammer/N2 = new(locate(6,2,1))
	lazy_ref_converted(1, 1, 1, A)
	lazy_ref_converted(2, 1, 1, N)
	lazy_ref_converted(2, 4, 1, K)
	lazy_ref_converted(4, 1, 2, N2)
	lazy_ref_converted(3, 4, 1, null)
	N.persistent_id = null
	N2.persistent_id = null
	K.persistent_id = null

	var/id_a = A.persistent_id
	var/id_leader = leader.persistent_id
	lazy_ref_check(id_a && id_leader && id_a != id_leader, "linked objects get distinct persistent ids")

	lazy_ref_fixture_old_save = TRUE
	lazy_ref_check(map_storage.Save_World(), "production whole-world export succeeds: [map_storage.last_error]")
	lazy_ref_check(map_storage.validate_world_save(), "production preflight accepts the save: [map_storage.last_error]")
	lazy_ref_fixture_old_save = FALSE
	persistence_runtime_var_cache.Cut()
	map_storage.ClearMap()
	sleep(1)
	lazy_ref_check(!lazy_ref_live_object(id_a), "cleared objects leave the registry")
	lazy_ref_check(map_storage.Load_World(), "production whole-world import succeeds: [map_storage.last_error]")
	sleep(10)

	A = lazy_ref_holder("A", 2, 2, 1)
	B = lazy_ref_holder("B", 4, 2, 1)
	C = lazy_ref_holder("C", 2, 2, 2)
	E = lazy_ref_holder("E", 5, 3, 2)
	F = lazy_ref_holder("F", 6, 4, 1)
	D = locate(/obj/item/weapon/hammer) in locate(3,3,1)
	lazy_ref_check(A && B && C && E && F && D, "every holder and target is restored")
	lazy_ref_check(A.persistent_id == id_a, "a restored object keeps its persistent id")
	lazy_ref_check(A.partner == B && B.partner == A, "a mutual same-level pair binds both ways after load")
	lazy_ref_check(C.partner == A, "a link from the upper level binds to the lower level after load")
	lazy_ref_check(E.partner == D, "a link to an item on the other level binds after load")
	lazy_ref_check(!F.partner && F.partner_ref && F.partner_ref.state() == LAZY_REF_GONE, "a link to a deleted target stays empty and reads as gone")
	lazy_ref_check(!length(lazy_ref_waiting) || !lazy_ref_waiting[F.partner_ref.target_id], "a gone target leaves nothing waiting after load")

	follower = locate(/mob/living/simple_animal/cattle/cow) in locate(1,2,1)
	leader = locate(/mob/living/simple_animal/cattle/cow) in locate(1,1,1)
	lazy_ref_check(follower && leader && leader.persistent_id == id_leader, "both animals are restored")
	lazy_ref_check(follower.following_mob == leader, "the leash binds to the restored leader")

	bottom = locate(/obj/structure/multiz/ladder/up) in locate(4,4,1)
	top = locate(/obj/structure/multiz/ladder) in locate(4,4,2)
	lazy_ref_check(bottom && top && bottom.target == top && top.target == bottom, "the ladder pair binds to the restored partner on the other level")

	old_bottom = locate(/obj/structure/multiz/ladder/up/placed) in locate(6,1,1)
	old_top = locate(/obj/structure/multiz/ladder/placed) in locate(6,1,2)
	lazy_ref_check(old_bottom && old_top && old_bottom.target == old_top && old_top.target == old_bottom && old_bottom.target_ref && old_top.target_ref, "a ladder pair saved before lazy references finds its partner after load")

	G = lazy_ref_holder("G", 3, 1, 2)
	G2 = lazy_ref_holder("G2", 1, 3, 1)
	G3 = lazy_ref_holder("G3", 5, 2, 1)
	H = lazy_ref_holder("H", 5, 1, 1)
	D2 = locate(/obj/item/weapon/hammer) in locate(1,4,1)
	K = locate(/obj/item/weapon/hammer) in locate(2,3,2)
	lazy_ref_check(G && G2 && G3 && H && D2 && K, "the raw and lazy field holders and their targets are restored")
	lazy_ref_check(G2.raw_partner == K, "a raw field to an object on another level comes back after load")
	lazy_ref_check(G.raw_partner == D2, "a raw field to an object saved before it had an id comes back after load")
	lazy_ref_check(G3.raw_partner == A, "a raw field to an object on its own level still saves as before")
	lazy_ref_check(H.lazy_partner == C, "a lazy field binds after load on its own")
	N = locate(/obj/item/weapon/hammer) in locate(4,3,1)
	N2 = locate(/obj/item/weapon/hammer) in locate(6,2,1)
	lazy_ref_check(lazy_ref_converted_ok(1, 1, 1, A), "a field converted since the save keeps its link")
	lazy_ref_check(lazy_ref_converted_ok(2, 1, 1, N), "a converted field keeps its link to an object saved without an id")
	lazy_ref_check(lazy_ref_converted_ok(2, 4, 1, K), "a converted field keeps its link to another level")
	lazy_ref_check(lazy_ref_converted_ok(4, 1, 2, N2), "a converted field keeps its link to an object on another level saved before it had an id")
	var/obj/structure/lazy_ref_fixture/declared/converted/empty = locate(/obj/structure/lazy_ref_fixture/declared/converted) in locate(3,4,1)
	lazy_ref_check(empty && !empty.lazy_partner && !empty.lazy_partner_ref && !lazy_fields_to_adopt, "a converted field that was empty stays empty")
	var/datum/lazy_ref_report/raw_report = lazy_ref_report()
	var/list/raw_entry = raw_report.entries ? raw_report.entries["/obj/structure/lazy_ref_fixture/raw|raw_partner"] : null
	lazy_ref_check(raw_entry && raw_entry["count"] == 2 && raw_report.entries.len == 2 && findtext(file2text("data/logs/raw_refs.json"), "raw_partner"), "the save guard reports the raw field once, with a count, in data/logs/raw_refs.json")
	qdel(D2)
	qdel(C)
	sleep(1)
	lazy_ref_check(!G.raw_partner && !H.lazy_partner, "guarded and lazy fields clear when their target is destroyed")

	// Replacing a link stops the old one from binding later.
	var/datum/lazy_ref/old_ref = bottom.target_ref
	old_ref.bind(bottom, "target")
	bottom.set_target(old_top)
	lazy_ref_check(!old_ref.bound_owner && bottom.target == old_top, "set_target drops the old binding")
	bottom.set_target(top)

	// Unloaded store: the target leaves the live world but the store keeps it.
	var/datum/unloaded_store/lazy_ref_fixture/store = new
	lazy_ref_store = store
	var/datum/lazy_ref/to_b = A.partner_ref
	var/id_b = B.persistent_id
	store.kept_id = id_b
	store.saved_copy = list("label" = "B", "name" = B.name)
	qdel(B)
	sleep(1)
	lazy_ref_check(to_b.state() == LAZY_REF_UNLOADED && to_b.exists() && !to_b.resolve(), "a target in the store reads as unloaded and still exists")
	lazy_ref_check(to_b.read("label") == "B", "reading an unloaded target uses its saved copy")
	lazy_ref_check(to_b.write("label", "B2") && store.saved_copy["label"] == "B2", "writing an unloaded target updates its saved copy")
	lazy_ref_check(to_b.simulate("fixture_ping", list(3)) == "simulated B2 3" && ("fixture_ping" in store.simulated), "a proc call on an unloaded target runs through the store")
	to_b.bind(A, "partner")
	lazy_ref_check(!A.partner && lazy_ref_waiting && (to_b in lazy_ref_waiting[id_b]), "binding to an unloaded target waits for it")
	var/obj/structure/lazy_ref_fixture/reloaded = new(locate(4,2,1))
	reloaded.label = store.saved_copy["label"]
	reloaded.persistent_id = id_b
	lazy_ref_note_restored(reloaded)
	lazy_ref_check(A.partner == reloaded && to_b.state() == LAZY_REF_LOADED, "loading the target back binds the waiting link")
	lazy_ref_check(to_b.read("label") == "B2" && to_b.simulate("fixture_ping", list(4)) == "ping B2 4", "a loaded target is read and called directly")
	lazy_ref_check(to_b.write("label", "B3") && reloaded.label == "B3", "writing a loaded target sets the live object")
	store.kept_id = null
	qdel(reloaded)
	sleep(1)
	lazy_ref_check(to_b.state() == LAZY_REF_GONE && to_b.read("label") == null && !to_b.write("label", "x"), "a target in neither the world nor the store is gone")
	lazy_ref_store = null
	text2file("PASS: lazy references survive save/load and route unloaded targets through the store", "lazy_ref_result.txt")
	del(world)
