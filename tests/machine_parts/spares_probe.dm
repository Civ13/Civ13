// Workshop spares (docs/workshop-spares.md, code/modules/materials/machine_slots.dm):
// combustion engines and oil wells wear standard machine parts and take
// player-made replacements.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/spares_research_done = FALSE
/obj/map_metadata/spares_probe/New()
	return
/obj/map_metadata/spares_probe/is_node_done(faction, node_id)
	return spares_research_done
/mob/living/human/spares_probe/New()
	return
var/spares_failures = 0
var/spares_runtime_error = FALSE
/proc/spares_check(condition, label)
	if (!condition)
		spares_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	spares_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/mob/living/human/spares_probe/incapacitated()
	return FALSE
/mob/living/human/spares_probe/restrained()
	return FALSE
/mob/living/human/spares_probe/remove_from_mob(var/obj/O)
	if (l_hand == O)
		l_hand = null
	if (r_hand == O)
		r_hand = null
	O.forceMove(loc)
	return TRUE
/mob/living/human/spares_probe/drop_from_inventory(var/obj/item/W, var/atom/target = null)
	return remove_from_mob(W)
/mob/living/human/spares_probe/update_icons()
	return

/proc/spares_wear_out(obj/structure/M, slot)
	machine_set_slot_wear(M, slot, MACHINE_PART_WORN_OUT)

/proc/spares_checks()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/dirt)
	var/mob/living/human/spares_probe/fitter = new(locate(5, 5, 1))
	fitter.real_name = "Ida"

	// ---- Engines ----
	var/obj/structure/engine/internal/gasoline/E = new(locate(6, 5, 1))
	var/list/slots = machine_slots(E)
	spares_check(slots && slots.len == 2 && slots["bearing"] && slots["spring"], "a combustion engine has a bearing and valve springs")
	spares_check(machine_needs_precision(E), "and needs precise replacements")
	spares_check(machine_performance(E) == 1 && !machine_broken_slot(E), "a new engine runs at its full rate")
	for (var/i = 1 to 20000)
		machine_engine_running_wear(E)
	var/worn = machine_slot_wear(E, "bearing") + machine_slot_wear(E, "spring")
	spares_check(worn > 0 && worn < MACHINE_PART_WORN_OUT, "running wears the set slowly ([worn] after 20000 seconds, about 5.5 hours)")
	spares_wear_out(E, "spring")
	spares_check(machine_engine_worn_out(E), "a worn-out spring stops the engine")
	E.turn_on(fitter)
	spares_check(!E.on, "and it will not start")
	var/obj/item/machine_part/spring/S = new(fitter, "steel")
	S.precise = TRUE
	S.apply_part_material()
	fitter.r_hand = S
	fitter.hand = 0
	spares_check(machine_install_part(E, S, fitter) && QDELETED(S) && !machine_broken_slot(E) && findtext(E.part_key, "spring=steel+"), "a precise steel spring fitted mends it")
	var/obj/item/machine_part/gear/G = new(fitter, "steel")
	fitter.r_hand = G
	machine_install_part(E, G, fitter)
	spares_check(!QDELETED(G), "an engine has no place for a gear")
	var/obj/item/machine_part/bearing/rough = new(fitter, "iron")
	fitter.r_hand = rough
	spares_check(machine_install_part(E, rough, fitter) && QDELETED(rough) && machine_slot_performance(E, "bearing") <= 0.6, "a rough iron bearing runs it, but slowly")

	// ---- Oil wells ----
	var/obj/structure/oilwell/W = new(locate(10, 10, 1))
	spares_check(machine_slots(W) && machine_slots(W)["shaft"] && machine_slots(W)["bearing"], "a wooden oil well has a pump shaft and bearing")
	var/before = W.part_wear
	spares_check(machine_pump_batch_allowed(W), "a sound pump strokes")
	for (var/i = 1 to 50)
		machine_pump_batch_allowed(W)
	spares_check(W.part_wear != before, "and each stroke wears it")
	spares_wear_out(W, "shaft")
	spares_check(!machine_pump_batch_allowed(W), "a worn-out shaft stops the pump")
	var/obj/item/machine_part/shaft/SH = new(fitter, "wood")
	fitter.r_hand = SH
	spares_check(machine_install_part(W, SH, fitter) && machine_pump_batch_allowed(W), "a new wooden shaft sets it pumping again")
	var/obj/structure/oilwell/offshore/rig = new(locate(14, 14, 1))
	spares_check(!machine_slots(rig), "an offshore rig keeps no pump parts")

/proc/spares_run()
	try
		spares_checks()
	catch(var/exception/e)
		spares_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = spares_failures, "runtime_error" = spares_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/spares_probe
		spares_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		spares_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		spares_run()
