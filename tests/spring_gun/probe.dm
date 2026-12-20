// Gun rests and unattended fire (spring_gun.dm, unattended_fire.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/spring_gun_probe/New()
	return
/obj/map_metadata/spring_gun_probe/game_really_started()
	return TRUE
var/panel_failures = 0
var/panel_runtime_error = FALSE
/proc/panel_check(condition, label)
	if (!condition)
		panel_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	panel_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/live_rounds(obj/item/weapon/gun/projectile/G)
	. = 0
	for (var/obj/item/ammo_casing/C in G.loaded)
		if (C.BB)
			.++

/proc/load_up(obj/item/weapon/gun/projectile/revolver/G)
	G.chamber_offset = 0
	G.loaded = list()
	for (var/i in 1 to 7)
		G.loaded += new /obj/item/ammo_casing/a45(G)

/proc/panel_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(/turf/floor/plating)

	// The gun rest on a cord.
	var/obj/structure/spring_gun/S = new(locate(4, 4, 1))
	S.dir = EAST
	panel_check(mechanism_actuatable(S), "a cord can be tied to a gun rest")
	panel_check(!S.spring(), "an empty rest fires nothing")
	var/obj/item/weapon/gun/projectile/revolver/nagant_revolver/G = new(S)
	load_up(G)
	S.held_gun = G
	S.setter = "probe"
	var/before = live_rounds(G)
	panel_check(before > 0, "the revolver starts loaded")
	var/shots = projectile_list.len
	panel_check(mechanism_actuate(S, null), "a cord pull fires the rest")
	panel_check(live_rounds(G) == before - 1, "one round is used")
	panel_check(projectile_list.len == shots + 1, "a bullet is in flight")
	var/obj/item/projectile/P = projectile_list[projectile_list.len]
	panel_check(P && isnull(P.firer) && P.firedfrom == G && P.loc == get_turf(S), "it leaves the rest's tile with no firer")
	panel_check(P && P.xo == 7 && P.yo == 0, "it flies down the rest's line, east")
	panel_check(!mechanism_actuate(S, null), "the gun is not ready again at once")
	G.next_fire_time = 0
	panel_check(!mechanism_actuate(S, FALSE), "a lever thrown back fires nothing")
	panel_check(S.vehicle_group_functions()["work"], "on a vehicle the rest is a part a lever can work")
	S.dir = NORTH
	G.next_fire_time = 0
	panel_check(S.spring(), "turned north, it fires again")
	P = projectile_list[projectile_list.len]
	panel_check(P && P.xo == 0 && P.yo == 7, "and the bullet flies north")

	// Protected ground.
	var/area/caribbean/barracks/B = new
	B.contents += locate(12, 12, 1)
	var/obj/structure/spring_gun/safe = new(locate(12, 12, 1))
	var/obj/item/weapon/gun/projectile/revolver/nagant_revolver/G2 = new(safe)
	load_up(G2)
	safe.held_gun = G2
	before = live_rounds(G2)
	panel_check(unattended_fire_refusal(locate(12, 12, 1)), "barracks ground is protected")
	panel_check(!safe.spring() && live_rounds(G2) == before, "a rest on protected ground never fires")

	// Running dry.
	G.next_fire_time = 0
	for (var/obj/item/ammo_casing/C in G.loaded.Copy())
		if (C.BB)
			G.loaded -= C
			qdel(C)
	panel_check(!S.spring(), "an empty gun clicks and fires nothing")

	// A turret worked as a part.
	var/obj/structure/turret/T = new(locate(8, 4, 1))
	T.dir = NORTH
	T.azimuth = 0
	T.distance = 5
	panel_check(!length(T.vehicle_group_functions()), "a turret with no gun offers nothing")
	var/obj/item/weapon/gun/projectile/revolver/nagant_revolver/TG = new(T)
	load_up(TG)
	T.weapons = list(TG)
	T.selected_weapon = 1
	panel_check(T.vehicle_group_functions()["fire"], "a turret with a gun can be put in a group to fire")
	shots = projectile_list.len
	panel_check(T.vehicle_group_apply("fire", TRUE) && projectile_list.len == shots + 1, "worked by a lever, it fires with nobody seated")
	P = projectile_list[projectile_list.len]
	panel_check(P && P.xo == 0 && P.yo == 5, "along its bearing and range")
	TG.next_fire_time = 0
	panel_check(!T.vehicle_group_apply("fire", FALSE), "setting the group off fires nothing")

/proc/panel_run()
	try
		panel_checks()
	catch(var/exception/e)
		panel_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = panel_failures, "runtime_error" = panel_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/spring_gun_probe
	catch(var/exception/e)
		panel_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		panel_run()
