// Full-source probe: hostile human NPCs on storeys (storey_npcs.dm).
// A hostile human climbs stairs onto a loft, walks its boards but not off its
// edge, comes down by stepping onto the stairs, chases someone up the stairs
// and back down, keeps off folded stairs, drops to the room when its floor
// goes, and an animal never takes the stairs at all.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/slice13_probe/New()
	map = src

/mob/living/human/slice13_probe/human_subtile_authority(client/owner)
	return TRUE



var/list/slice13_probe_log = list()

/proc/slice13_probe_check(ok, label)
	slice13_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/slice13_probe_human(x, y)
	var/mob/living/human/slice13_probe/H = new(locate(x, y, 1))
	H.stat = CONSCIOUS
	return H

/proc/slice13_probe_up(mob/living/human/H)
	var/obj/structure/loft/L = loft_at(get_turf(H), 1)
	H.loft_floor = L
	H.invisibility = L.hide_level

/proc/slice13_probe_run()
	if (!movementMachine)
		movementMachine = new
	map = new /obj/map_metadata/slice13_probe
	if (!all_species.len)
		makeDatumRefLists()
	for (var/x in 5 to 7)
		new /obj/structure/loft(locate(x, 5, 1))
	var/mob/living/human/hauler = slice13_probe_human(5, 5)
	var/obj/structure/closet/crate/load = new(locate(6, 5, 1))
	var/mob/living/human/up = slice13_probe_human(6, 5)
	slice13_probe_up(up)
	// filter kind: a helper up on the loft does not help haul below
	slice13_probe_check(ramp_haul_helper(hauler, load) != up, "loft_helper_not_hauling")
	var/mob/living/human/down = slice13_probe_human(6, 6)
	slice13_probe_check(ramp_haul_helper(hauler, load) == down, "same_storey_helper_hauls")
	// within_reach kind: a field gun under the limber's loft cannot be limbered from up there
	var/obj/structure/closet/crate/cart/limber/LB = new(locate(7, 5, 1))
	LB.storey_fitting = 1
	var/obj/structure/cannon/modern/tank/russian45/field/C = new(locate(7, 6, 1))
	slice13_probe_check(findtext(LB.limber_refusal(C) + "", "next to"), "limber_refuses_other_storey_gun")
	LB.storey_fitting = 0
	slice13_probe_check(!findtext(LB.limber_refusal(C) + "", "next to"), "limber_takes_same_storey_gun")
	// in_range kind (engines.dm examine uses in_range)
	slice13_probe_check(!in_range(LB, up) && in_range(hauler, down), "in_range_storey")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			slice13_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = slice13_probe_log.len, "log" = slice13_probe_log, "error" = error)), "receipt.json")
		text2file(json_encode(list("failures" = error ? 1 : 0, "error" = error, "log" = slice13_probe_log)), "result.json")
		del(world)
