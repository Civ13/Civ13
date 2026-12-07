// Native gameplay check with real stone and ore stacks.
/world
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf/floor/dirt
	area = /area/caribbean/void/caves
	hub = ""
	hub_password = ""
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/mountain_pile_probe
	ID = "MOUNTAIN_PILE_PROBE"
	mountain_seams = TRUE
	ordinal_age = 0

/obj/map_metadata/mountain_pile_probe/New()
	return

var/global/seam_pile_failures = 0
var/global/seam_pile_runtime = FALSE

/world/Error(exception/e)
	seam_pile_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/seam_pile_check(condition, label)
	if (!condition)
		seam_pile_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/seam_pile_total(turf/T, kind)
	. = 0
	for (var/obj/item/stack/S in T)
		if (S.type != kind || QDELETED(S))
			continue
		seam_pile_check(S.amount > 0 && S.amount <= S.max_amount, "legal output stack ([S.amount])")
		. += S.amount

/world/New()
	OpenPort("none")
	try
		map = new /obj/map_metadata/mountain_pile_probe
		var/turf/bedrock
		var/turf/copper
		for (var/turf/T in world)
			if (!bedrock && !mountain_seam_is_seam(T.x, T.y))
				bedrock = T
			if (!copper && mountain_seam_is_seam(T.x, T.y) && mountain_seam_live_ore(T.x, T.y) == /obj/item/stack/ore/copper)
				copper = T
			if (bedrock && copper)
				break
		seam_pile_check(bedrock && copper, "fixture finds bedrock and a copper seam")
		if (bedrock && copper)
			new /obj/item/stack/material/stone(bedrock, 7, FALSE)
			new /obj/item/stack/material/stone(copper, 49, FALSE)
			new /obj/item/stack/ore/copper(copper, 49, FALSE)
			seam_pile_check(isnull(mountain_seam_yield(bedrock)), "bedrock yields only stone")
			var/bedrock_count = seam_pile_total(bedrock, /obj/item/stack/material/stone)
			seam_pile_check(bedrock_count >= 13 && bedrock_count <= 17, "bedrock adds 6 to 10 stones to the 7 already there ([bedrock_count])")
			seam_pile_check(mountain_seam_yield(copper) == /obj/item/stack/ore/copper, "copper vein yields copper")
			var/seam_count = seam_pile_total(copper, /obj/item/stack/material/stone)
			seam_pile_check(seam_count >= 53 && seam_count <= 55, "copper vein adds 4 to 6 stones to the 49 already there ([seam_count])")
			var/copper_count = seam_pile_total(copper, /obj/item/stack/ore/copper)
			seam_pile_check(copper_count >= 53 && copper_count <= 57, "copper vein adds 4 to 8 copper ore to the 49 already there ([copper_count])")
	catch(var/exception/caught)
		seam_pile_runtime = TRUE
		world.log << "exception [caught] [caught.file]:[caught.line]"
	text2file(json_encode(list("failures" = seam_pile_failures, "runtime_error" = seam_pile_runtime)), "result.json")
	del(world)
