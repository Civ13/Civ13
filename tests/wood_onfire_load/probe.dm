/world
	hub = ""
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
var/global/w26_failed = null
/proc/w26(c, l)
	world.log << "[c ? "PASS" : "FAIL"]: [l]"
	if (!c && !w26_failed)
		w26_failed = l
/proc/w26saved(atom/A, k)
	var/list/L = A.get_saved_vars()
	return (k in L) && !A.persistence_runtime_var(k)
/world/New()
	OpenPort("none")
	spawn(1)
		var/turf/T = locate(2,2,1)
		persistence_saved_atom_construction = TRUE
		var/obj/item/stack/material/wood/W = new(T)
		var/obj/item/stack/material/woodplank/P = new(T)
		persistence_saved_atom_construction = FALSE
		// A burning stack is saved with onfire=TRUE if the field is saved at all.
		W.onfire = TRUE
		P.onfire = TRUE
		W.ash_production = TRUE
		P.ash_production = TRUE
		var/wsaved = w26saved(W, "onfire")
		var/psaved = w26saved(P, "onfire")
		var/asaved = w26saved(W, "ash_production") || w26saved(P, "ash_production")
		if (!wsaved)
			W.onfire = FALSE
		if (!psaved)
			P.onfire = FALSE
		W.after_load()
		P.after_load()
		sleep(50)
		w26(!QDELETED(W) && !W.onfire, "logs not stuck onfire after reload")
		w26(!QDELETED(P) && !P.onfire, "planks not stuck onfire after reload")
		w26(!asaved, "ash_production not saved")
		text2file(w26_failed ? "FAIL [w26_failed]" : "PASS", "result.txt")
		shutdown()
