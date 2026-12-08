// Native probe: showers, braziers, visas, grenades, toilets and bush seeds survive a reload.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/reload_misc_load/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/rm_failures = 0
var/rm_runtime_error = FALSE
/proc/rm_check(condition, label)
	if (!condition)
		rm_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	rm_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/rm_build(type)
	persistence_saved_atom_construction = TRUE
	var/atom/A = new type(locate(2, 2, 1))
	persistence_saved_atom_construction = FALSE
	return A
/world/New()
	OpenPort("none")
	spawn(1)
		try
			var/obj/structure/shower/bathtub/T = rm_build(/obj/structure/shower/bathtub)
			T.on = TRUE
			T.ismist = TRUE
			T.after_load()
			rm_check(T.overlays.len > 0 && !T.ismist, "a running bathtub rebuilds its water and mist")
			rm_check(!("is_washing" in T.get_saved_vars()), "is_washing is not saved")
			var/obj/structure/brazier/loaded/L = rm_build(/obj/structure/brazier/loaded)
			rm_check(L.fuel == 0 && !L.on, "a loading brazier/loaded is not refuelled or relit")
			var/obj/structure/brazier/loaded/L2 = new(locate(2, 2, 1))
			rm_check(L2.fuel > 4000 && L2.on, "a fresh brazier/loaded still starts lit")
			var/obj/structure/brazier/B = rm_build(/obj/structure/brazier)
			B.on = TRUE
			B.fuel = 300
			B.icon_state = "brazier1"
			B.after_load()
			rm_check(B.light_range == 5, "a lit brazier relights")
			var/obj/item/weapon/visa/V = rm_build(/obj/item/weapon/visa)
			V.duration = 1
			V.after_load()
			rm_check(V.expiry_started, "an issued visa restarts its expiry")
			rm_check(!("owner" in V.get_saved_vars()), "visa owner is not saved")
			var/obj/item/weapon/grenade/G = rm_build(/obj/item/weapon/grenade)
			G.active = TRUE
			G.icon_state = "grenade_old_active"
			G.after_load()
			rm_check(!G.active && G.icon_state == "grenade_old", "a grenade saved mid-fuse is a primable dud")
			var/ok = TRUE
			for (var/i in 1 to 20)
				var/obj/structure/toilet/W = rm_build(/obj/structure/toilet)
				if (W.open)
					ok = FALSE
			rm_check(ok, "a loaded closed toilet stays closed")
			var/obj/structure/wild/smallbush/S = rm_build(/obj/structure/wild/smallbush)
			rm_check(!("seedtimer" in S.get_saved_vars()), "bush seed cooldown is not saved")
		catch(var/exception/e)
			rm_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = rm_failures, "runtime_error" = rm_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
