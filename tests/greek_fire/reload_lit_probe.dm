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
/world/Error(exception/e)
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	spawn(1)
		var/obj/item/weapon/greek_fire_pot/filled/P0 = new(locate(2,2,1))
		P0.light(null)
		var/list/sv = P0.get_saved_vars()
		world.log << "pot saved: [sv.Join(",")]"
		persistence_saved_atom_construction = TRUE
		var/obj/item/weapon/greek_fire_pot/filled/P = new(locate(2,2,1))
		persistence_saved_atom_construction = FALSE
		P.icon_state = "fire_pot_lit"
		P.after_load()
		var/verdict = P.icon_state == "fire_pot_lit" && !P.lit ? "FAIL" : "PASS"
		world.log << "[verdict]: pot after load icon=[P.icon_state] lit=[P.lit]"
		text2file(verdict == "PASS" ? "PASS" : "FAIL pot after load icon=[P.icon_state] lit=[P.lit]", "result.txt")
		shutdown()
