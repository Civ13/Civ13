// Isolated airship-voyage probe. No world listener, remote peer or real save.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/voyage_probe_failures = 0
var/voyage_probe_runtime = FALSE

/world/Error(exception/e)
	voyage_probe_runtime = TRUE
	world.log << "Runtime: [e] [e.file]:[e.line]"

/obj/map_metadata/voyage_probe/New()
	return

/proc/voyage_probe_check(condition, label)
	if (!condition)
		voyage_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/voyage_probe_run()
	try
		voyage_probe_scenarios()
	catch(var/exception/e)
		voyage_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = voyage_probe_failures, "runtime_error" = voyage_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	movementMachine = new
	map = new /obj/map_metadata/voyage_probe
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	spawn(0)
		voyage_probe_run()


/proc/audit_ship(x0, z0, nm)
	for (var/x = x0 - 1 to x0 + 1)
		new /obj/covers/airship_deck(locate(x, 20, z0))
	var/obj/structure/airship_helm/h = new(locate(x0, 20, z0))
	var/why = h.commission(nm, WEST)
	voyage_probe_check(!why, "commission [nm]: [why]")
	return h

/proc/audit_try(obj/structure/airship_helm/h, atom/movable/A, label)
	var/r = h.airship_voyage_pack(list(), WEST, 0.5)
	voyage_probe_check(islist(r), "AUDIT [label] packs: [istext(r) ? r : "OK"]")
	qdel(A)

/proc/voyage_probe_scenarios()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/dirt(locate(x, y, 1))
			new /turf/sky/building(locate(x, y, 2))
	var/obj/structure/airship_helm/h = audit_ship(5, 2, "Probe")
	var/turf/E = locate(6, 20, 2)
	var/turf/W = locate(4, 20, 2)
	// Still refused, each with a reason (AS-3/AS-4 stay open).
	for (var/path in list(/obj/structure/bed/chair/wood, /obj/structure/vehicle/bicycle/airship, /mob/living/simple_animal/chicken))
		var/atom/movable/A = new path(E)
		var/r = h.airship_voyage_pack(list(), WEST, 0.5)
		voyage_probe_check(istext(r) && findtext(r, "cannot travel"), "still refused with reason: [path] ([r])")
		qdel(A)
	// AS-7: a mob hidden in a closet refuses with an actionable reason.
	var/obj/structure/closet/crate/hide = new(E)
	var/mob/living/simple_animal/chicken/stow = new(hide)
	var/rh = h.airship_voyage_pack(list(), WEST, 0.5)
	voyage_probe_check(istext(rh) && findtext(rh, "is inside"), "hidden mob refuses: [rh]")
	qdel(stow)
	qdel(hide)
	// AS-1: she may set out under way (not anchored).
	h.craft.set_speed(VESSEL_SPEED_HALF)
	h.craft.anchored = FALSE
	var/why = h.airship_voyage_refusal(null)
	voyage_probe_check(!findtext("[why]", "Hold position"), "under way is no longer refused for the anchor ([why])")
	h.craft.anchored = TRUE
	// AS-2: fuelled running engine, a dry running engine, speed and under way.
	var/obj/structure/engine/internal/gasoline/eng = new(locate(5, 20, 2))
	var/obj/item/weapon/reagent_containers/glass/barrel/tank = new(W)
	tank.reagents.add_reagent("gasoline", 200)
	eng.fueltank = tank
	eng.on = TRUE
	var/obj/structure/engine/internal/dry = new(E)
	dry.on = TRUE
	var/speed_before = h.craft.speed
	h.craft.anchored = FALSE
	var/list/p = h.airship_voyage_pack(list(), WEST, 0.5)
	voyage_probe_check(islist(p), "packs under way: [istext(p) ? p : "OK"]")
	if (!islist(p))
		return
	var/list/R = json_decode(json_encode(p["record"]))
	voyage_probe_check(R["v"] == 1 && R["speed"] == speed_before && R["under_way"] == 1 && length(R["running"]) == 2, "record keeps v1 with speed, under_way, running")
	R["id"] = md5("a")
	var/list/old = R.Copy()
	old -= "speed"
	old -= "under_way"
	old -= "running"
	voyage_probe_check(airship_voyage_record_ok(old), "old record without new fields still loads")
	var/list/bad = R.Copy()
	bad["running"] = list(list(999, 0))
	voyage_probe_check(!airship_voyage_record_ok(bad), "bad running offset refused")
	h.craft.set_anchor(TRUE)
	airship_voyage_remove(h, p["objects"])
	var/flight = md5("f1")
	airship_voyage_arrival(list("airship_flight" = flight, "airship" = R, "airship_seat" = list(0, 0), "owner" = "x"), TRUE, locate(10, 10, 1))
	var/obj/structure/airship_helm/n = airship_voyage_find(flight)
	voyage_probe_check(n, "arrived")
	if (!n)
		return
	var/obj/structure/engine/internal/gasoline/ne = locate() in n.loc
	voyage_probe_check(ne && ne.on, "fuelled engine running on arrival (on=[ne?.on] tank=[ne?.fueltank] [ne?.fuel_start_refusal()] fuels=[json_encode(ne?.fuels)])")
	var/dry_off = FALSE
	for (var/obj/structure/engine/internal/d in world)
		if (d != ne && d.loc && !d.fueltank)
			dry_off = !d.on
	voyage_probe_check(dry_off, "dry engine is not restarted")
	voyage_probe_check(n.craft.speed == speed_before, "speed kept ([n.craft.speed] vs [speed_before])")
	voyage_probe_check(!n.craft.anchored, "she keeps under way (anchored=[n.craft.anchored])")
	n.craft.set_anchor(TRUE)
	var/list/p2 = n.airship_voyage_pack(list(), WEST, 0.5)
	voyage_probe_check(islist(p2) && p2["record"]["under_way"] == 0, "re-pack after arrival, anchored recorded")
