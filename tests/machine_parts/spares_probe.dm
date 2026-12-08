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
	spares_check(slots && slots.len == 4 && slots["bearing"] && slots["spring"] && slots["gears"] && slots["shaft"], "a combustion engine has a bearing, valve springs, a gear set and a crankshaft")
	spares_check(machine_needs_precision(E), "and needs precise replacements")
	spares_check(machine_performance(E) == 1 && !machine_broken_slot(E), "a new engine runs at its full rate")
	for (var/i = 1 to 20000)
		machine_engine_running_wear(E)
	var/worn = machine_slot_wear(E, "bearing") + machine_slot_wear(E, "spring")
	spares_check(worn > 0 && worn < MACHINE_PART_WORN_OUT, "running wears the set slowly ([worn] after 20000 seconds, about 5.5 hours)")
	spares_check(machine_slot_wear(E, "shaft") < machine_slot_wear(E, "bearing"), "the crankshaft wears slower than the bearing")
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
	var/obj/item/machine_part/wheel/WH = new(fitter, "steel")
	fitter.r_hand = WH
	machine_install_part(E, WH, fitter)
	spares_check(!QDELETED(WH), "an engine has no place for a wheel")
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

// Things built from machine parts by a recipe (config/craft_needs.json).
/proc/spares_recipe_checks(mob/living/human/spares_probe/fitter)
	var/obj/structure/tower_clock/C = new(locate(12, 5, 1))
	var/list/slots = machine_slots(C)
	spares_check(slots && slots.len == 2 && slots["gears"] && slots["shaft"] && machine_has_recipe_slots(C), "a tower clock has the gear set and shaft its recipe took")
	spares_check(machine_performance(C) == 1 && !C.part_key, "a new clock stores nothing and runs true")
	machine_record_built_parts(C, list(list(/obj/item/machine_part/gear, "bronze", FALSE, 5), list(/obj/item/machine_part/gear, "iron", FALSE, 9), list(/obj/item/machine_part/shaft, "iron", TRUE, 0)))
	spares_check(C.part_key == "gears=~bronze;shaft=~iron+" && machine_slot_wear(C, "gears") == 9, "the parts it was built with are recorded with the most worn wear ([C.part_key])")
	var/list/fill = machine_slot_fill(C, "gears")
	spares_check(fill[1] == "bronze" && !fill[3], "a built-in part counts as built, not fitted")
	machine_set_slot_wear(C, "gears", MACHINE_PART_WORN)
	spares_check(machine_performance(C) == 0.75, "a worn recipe part slows it by a quarter")
	machine_set_slot_wear(C, "gears", MACHINE_PART_WORN_OUT)
	spares_check(machine_broken_slot(C) == "gears" && machine_work_refusal(C, fitter), "a worn-out gear set stops it, and nothing else breaks")
	spares_check(!QDELETED(C), "the clock itself is still there")
	var/obj/item/machine_part/gear/G = new(fitter, "steel")
	fitter.r_hand = G
	spares_check(G.fit_recipe_slot(C, fitter) && QDELETED(G) && !machine_broken_slot(C), "a steel gear set used on it mends it")
	spares_check(C.part_key == "gears=steel;shaft=~iron+", "the fitted gear replaces the built one, the shaft stays built-in ([C.part_key])")
	var/turf/T = get_turf(C)
	spares_check(!(locate(/obj/item/machine_part/gear) in T), "the worn built-in gear set is scrap")
	// Compare the same slot on identical clocks. The repaired clock's treated
	// iron shaft is not a wood control; small samples also round randomly.
	var/obj/structure/tower_clock/stock_clock = new(locate(13, 5, 1))
	machine_wear(C, 180, "gears")
	machine_wear(stock_clock, 180, "gears")
	var/steel_wear = machine_slot_wear(C, "gears")
	var/wood_wear = machine_slot_wear(stock_clock, "gears")
	spares_check(steel_wear > 0 && steel_wear < wood_wear, "steel gears wear less than stock wood gears after identical work ([steel_wear] vs [wood_wear])")

	var/obj/item/clothing/gloves/watch/watch/W = new(locate(5, 6, 1))
	spares_check(machine_slots(W) && machine_slots(W)["gears"] && machine_slots(W)["spring"], "a pocket watch has a gear set and spring")
	machine_set_slot_wear(W, "spring", MACHINE_PART_WORN_OUT)
	var/obj/item/machine_part/spring/SP = new(fitter, "iron")
	fitter.r_hand = SP
	spares_check(SP.fit_recipe_slot(W, fitter) && machine_slot_wear(W, "spring") == 0, "a new spring fits a watch")

	var/obj/item/weapon/material/hatchet/chainsaw/saw = new(locate(6, 6, 1))
	var/list/saw_slots = machine_slots(saw)
	spares_check(saw_slots && saw_slots.len == 5, "a chainsaw has five part slots")
	machine_set_slot_wear(saw, "belt", 40)
	machine_set_slot_wear(saw, "gears", 3)
	spares_check(machine_slot_wear(saw, "belt") == 40 && machine_slot_wear(saw, "gears") == 3 && saw.part_wear_high > 0, "the fifth slot keeps its own wear")
	var/obj/item/machine_part/belt/strap = new(fitter, "leather")
	fitter.r_hand = strap
	spares_check(strap.fit_recipe_slot(saw, fitter) && !QDELETED(strap), "a chainsaw refuses a leather belt: it needs a metal chain")

	var/obj/structure/closet/crate/cart/wooden/cart = new(locate(8, 8, 1))
	spares_check(machine_slots(cart) && machine_slots(cart)["wheels"], "a cart has wheels")
	var/obj/item/machine_part/wheel/spare = new(fitter, "wood")
	fitter.r_hand = spare
	spares_check(!spare.fit_recipe_slot(cart, fitter) && !QDELETED(spare), "a sound cart takes a spare wheel as cargo, not as a fitting")
	machine_set_slot_wear(cart, "wheels", MACHINE_PART_WORN)
	spares_check(spare.fit_recipe_slot(cart, fitter) && QDELETED(spare) && !machine_slot_wear(cart, "wheels"), "a worn cart wheel is replaced")
	// Skill: a well-made part fitted by a skilled hand lasts longer.
	var/obj/structure/tower_clock/fine = new(locate(13, 7, 1))
	var/obj/structure/tower_clock/plain = new(locate(14, 7, 1))
	machine_record_built_parts(fine, list(list(/obj/item/machine_part/gear, "wood", FALSE, 0, 1.5), list(/obj/item/machine_part/shaft, "wood", FALSE, 0, 1)))
	spares_check(findtext(fine.part_key, "gears=~wood@1.5:1"), "a masterful gear set is recorded with its quality ([fine.part_key])")
	var/list/fine_fill = machine_slot_fill(fine, "gears")
	spares_check(fine_fill[4] == 1.5 && fine_fill[5] == 1, "and read back")
	for (var/i = 1 to 20)
		machine_wear(fine, 10)
		machine_wear(plain, 10)
	spares_check(machine_slot_wear(fine, "gears") < machine_slot_wear(plain, "gears"), "it wears slower than a plain one ([machine_slot_wear(fine, "gears")] vs [machine_slot_wear(plain, "gears")])")
	spares_check(machine_quality_clamp(5) == MACHINE_QUALITY_MAX && machine_quality_clamp(0.1) == MACHINE_QUALITY_MIN && machine_skill_quality(null) == 1, "quality stays inside its bounds")
	spares_check(!machine_slots(new /obj/structure/vehicle/carriage(locate(15, 15, 1))), "a carriage keeps its own vehicle upkeep")

// Upkeep: grease, drives and workshop machines (component wear PR 2).
/proc/spares_upkeep_checks(mob/living/human/spares_probe/fitter)
	var/obj/structure/tower_clock/C = new(locate(3, 12, 1))
	machine_set_slot_wear(C, "gears", 20)
	machine_set_slot_wear(C, "shaft", MACHINE_PART_WORN_OUT)
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/fat = new(fitter)
	fitter.r_hand = fat
	spares_check(machine_grease_source(fat) && machine_greasable_slots(C), "animal fat greases a clock's gears and shaft")
	spares_check(machine_click_maintain(fat, C, fitter) && QDELETED(fat), "greasing uses the fat up")
	spares_check(machine_slot_wear(C, "gears") == 16 && machine_slot_wear(C, "shaft") == MACHINE_PART_WORN_OUT, "grease takes wear off a sound part but cannot save a worn-out one ([machine_slot_wear(C, "gears")])")
	spares_check(C.part_greased == MACHINE_GREASE_JOBS, "and lasts a while")
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/fat2 = new(fitter)
	fitter.r_hand = fat2
	machine_click_maintain(fat2, C, fitter)
	spares_check(!QDELETED(fat2) && machine_slot_wear(C, "gears") == 16, "it cannot be greased again straight away")
	machine_wear(C, MACHINE_GREASE_JOBS)
	spares_check(!C.part_greased, "until it has done its work")
	var/obj/item/clothing/gloves/watch/watch/W = new(locate(4, 12, 1))
	fitter.r_hand = fat2
	spares_check(!machine_click_maintain(fat2, new /obj/item/weapon/beartrap(locate(4, 13, 1)), fitter), "a trap's spring takes no grease")
	spares_check(machine_greasable_slots(W) ~= list("gears"), "a watch greases only its gears")

	// Castor oil (castor_oil.dm) greases twice as long and marks the machine.
	var/obj/structure/tower_clock/CC = new(locate(3, 14, 1))
	machine_set_slot_wear(CC, "gears", 20)
	var/obj/item/weapon/reagent_containers/glass/beaker/castor = new(fitter)
	castor.reagents.add_reagent("castor_oil", 10)
	fitter.r_hand = castor
	spares_check(machine_grease_source(castor), "castor oil greases a machine")
	spares_check(machine_click_maintain(castor, CC, fitter) && castor.reagents.get_reagent_amount("castor_oil") == 10 - MACHINE_GREASE_UNITS, "greasing uses a dose of castor oil")
	spares_check(CC.grease_castor && CC.part_greased == MACHINE_GREASE_JOBS * MACHINE_CASTOR_GREASE_FACTOR, "castor oil stays on twice as long ([CC.part_greased])")
	spares_check(!C.grease_castor, "fat leaves no castor mark")
	var/obj/item/stack/medical/wild_herb/poison/castor/beans = new(fitter)
	spares_check(mortar_grind_result(beans) ~= list("castor_oil" = 3), "castor beans grind to castor oil")
	spares_check(!castor_spray_face_covered(fitter) || fitter.wear_mask, "a bare face is open to the engine's spray")
	if (!fitter.ingested)
		fitter.ingested = new /datum/reagents/metabolism(1000, fitter, CHEM_INGEST)
	var/before = fitter.ingested.get_reagent_amount("castor_oil")
	spares_check(castor_spray_reach(fitter) && fitter.ingested.get_reagent_amount("castor_oil") > before, "an uncovered pilot swallows the spray")

	var/obj/structure/workshop_machine/mover/treadwheel/wheel = new(locate(6, 12, 1))
	wheel.anchored = TRUE
	var/list/movers = list()
	var/list/parts = list()
	var/list/queue = list()
	mechanical_drive_join(wheel, movers, parts, queue)
	spares_check(movers.len == 1, "a sound treadwheel joins a drive")
	machine_set_slot_wear(wheel, "shaft", MACHINE_PART_WORN_OUT)
	movers = list()
	mechanical_drive_join(wheel, movers, parts, queue)
	spares_check(!movers.len && !wheel.turning(), "a worn-out treadwheel shaft stops it driving anything")
	var/obj/structure/workshop_machine/mover/treadwheel/other = new(locate(8, 12, 1))
	mechanical_drive_wear(list(other))
	for (var/i = 1 to 400)
		mechanical_drive_wear(list(other))
	spares_check(machine_slot_wear(other, "bearing") > 0, "turning wears a mover's bearings")

	var/obj/structure/workshop_machine/potters_wheel/pot = new(locate(10, 12, 1))
	pot.anchored = TRUE
	spares_check(pot.can_start_material_work(fitter), "a sound potter's wheel takes work")
	machine_set_slot_wear(pot, "shaft", MACHINE_PART_WORN_OUT)
	spares_check(!pot.can_start_material_work(fitter) && !QDELETED(pot), "a worn-out shaft stops it, and the wheel stays")

/proc/spares_use_checks(mob/living/human/spares_probe/fitter)
	// Carts: worn wheels drag, wheels wear as the cart rolls.
	var/obj/structure/closet/crate/cart/wooden/cart = new(locate(3, 16, 1))
	var/sound_drag = cart.drag_delay(fitter)
	spares_check(machine_wheel_drag(cart) == 1, "a cart on sound wheels drags normally")
	machine_set_slot_wear(cart, "wheels", MACHINE_PART_WORN_OUT)
	spares_check(machine_wheel_drag(cart) > 1 && cart.drag_delay(fitter) > sound_drag, "worn-out wheels make a cart hard work, but it still rolls")
	var/obj/structure/closet/crate/cart/wooden/cart2 = new(locate(4, 16, 1))
	for (var/i = 1 to 3000)
		machine_rolled(cart2)
	spares_check(machine_slot_wear(cart2, "wheels") > 0, "rolling wears a cart's wheels")
	var/obj/structure/table/T = new(locate(5, 16, 1))
	spares_check(machine_wheel_drag(T) == 1, "something without wheels never drags for them")

	// Locks: a worn-out spring will not lock, but still unlocks.
	var/datum/lock/L = new
	L.item_type = /obj/item/fitted_lock/padlock
	spares_check(lock_item_has_spring(L.item_type), "a padlock has a spring")
	spares_check(lock_spring_turn(L, null, null, TRUE), "a sound lock spring locks")
	L.spring_wear = MACHINE_PART_WORN_OUT
	spares_check(!lock_spring_turn(L, null, null, TRUE), "a worn-out lock spring will not lock")
	spares_check(lock_spring_turn(L, null, null, FALSE), "but the lock still opens")
	var/total = 0
	for (var/i = 1 to 2000)
		total = machine_spring_turned(total)
	spares_check(total > 0 && total <= MACHINE_PART_WORN_OUT, "turning a key wears its spring ([total])")

	// Door closers: a worn-out spring closer stops shutting the door; a new spring fixes it.
	var/obj/structure/simple_door/D = new(locate(6, 16, 1))
	D.door_closer = "spring"
	spares_check(D.door_closer_has_spring() && !D.door_closer_worn_out(), "a spring closer has a sound spring")
	D.door_closer_wear = MACHINE_PART_WORN_OUT
	spares_check(D.door_closer_worn_out(), "a worn-out closer spring no longer shuts the door")
	D.door_closer = "counterweight"
	spares_check(!D.door_closer_has_spring() && !D.door_closer_worn_out(), "a counterweight closer has no spring to wear")
	D.door_closer = "spring"
	var/obj/item/machine_part/spring/S = new(fitter)
	fitter.r_hand = S
	spares_check(machine_fit_host_spring(D, S, fitter), "a spring used on the door is taken for its closer")
	spares_check(D.door_closer_wear == 0 && QDELETED(S), "and replaces the worn-out one")

	// Timepieces stop when a part is worn out.
	var/obj/item/clothing/gloves/watch/watch/W = new(locate(7, 16, 1))
	spares_check(!machine_timepiece_stopped(W), "a sound watch runs")
	machine_set_slot_wear(W, "gears", MACHINE_PART_WORN_OUT)
	spares_check(machine_timepiece_stopped(W), "a watch with worn-out gears stops")
	var/obj/structure/tower_clock/C = new(locate(8, 16, 1))
	spares_check(machine_tower_clock_hour(C), "a sound tower clock strikes")
	machine_set_slot_wear(C, "gears", MACHINE_PART_WORN_OUT)
	spares_check(!machine_tower_clock_hour(C), "a tower clock with worn-out gears stops striking")

	// Traps with a worn-out spring will not set.
	var/obj/item/weapon/beartrap/B = new(locate(9, 16, 1))
	spares_check(machine_trap_settable(B, null), "a sound bear trap sets")
	machine_set_slot_wear(B, "spring", MACHINE_PART_WORN_OUT)
	spares_check(!machine_trap_settable(B, null), "a bear trap with a worn-out spring will not set")
	var/obj/item/weapon/beartrap/B2 = new(locate(10, 16, 1))
	for (var/i = 1 to 200)
		machine_trap_snapped(B2)
	spares_check(machine_slot_wear(B2, "spring") > 0, "springing a trap wears its spring")

	// Power tools grinding on a worn-out part wear themselves faster.
	var/obj/item/weapon/material/hatchet/chainsaw/saw = new(locate(11, 16, 1))
	spares_check(machine_item_work_wear(saw, 1, WEAR_WORK) == 1, "a sound chainsaw wears normally")
	machine_set_slot_wear(saw, "gears", MACHINE_PART_WORN_OUT)
	spares_check(machine_item_work_wear(saw, 1, WEAR_WORK) > 1, "a chainsaw on worn-out gears shakes itself apart faster")

/proc/spares_structure_checks(mob/living/human/spares_probe/fitter)
	var/obj/structure/fluid_pump/hand/pump = new(locate(3, 19, 1))
	spares_check(machine_hand_work(pump, null) && machine_slot_wear(pump, "shaft") >= 0, "a sound hand pump works")
	machine_set_slot_wear(pump, "shaft", MACHINE_PART_WORN_OUT)
	pump.pumped_until = world.time + 100
	spares_check(!pump.driven() && !machine_hand_work(pump, null), "a hand pump with a worn-out shaft will not pump")
	var/obj/structure/spinning/wheel = new(locate(4, 19, 1))
	spares_check(machine_hand_work(wheel, null), "a sound spinning wheel turns")
	machine_set_slot_wear(wheel, "belt", MACHINE_PART_WORN_OUT)
	spares_check(!machine_hand_work(wheel, null) && !QDELETED(wheel), "a worn-out drive band stops it, and the wheel stays")
	var/obj/structure/fire_pump/fire = new(locate(5, 19, 1))
	spares_check(isnull(machine_jet_refusal(fire)), "a sound fire pump throws a jet")
	machine_set_slot_wear(fire, "shaft", MACHINE_PART_WORN_OUT)
	spares_check(findtext(machine_jet_refusal(fire), "worn out"), "a fire pump with a worn-out shaft will not pump")
	var/obj/structure/water_lift/archimedes_screw/screw = new(locate(6, 19, 1))
	machine_set_slot_wear(screw, "shaft", MACHINE_PART_WORN_OUT)
	spares_check(screw.lift_once() == 0, "a screw with a worn-out shaft lifts nothing")
	var/obj/structure/lift_drive/steam/drive = new(locate(7, 19, 1))
	spares_check(!machine_parts_stopped(drive), "a sound lift drive can run")
	machine_set_slot_wear(drive, "gears", MACHINE_PART_WORN_OUT)
	spares_check(machine_parts_stopped(drive), "a lift drive with worn-out gears cannot")
	var/obj/item/weapon/turnspit/spit = new(locate(8, 19, 1))
	machine_set_slot_wear(spit, "spring", 30)
	var/obj/structure/turnspit/set_up = new(locate(9, 19, 1))
	spares_check(machine_has_recipe_slots(set_up), "a turnspit set over a fire wears the item's parts")
	machine_copy_parts(spit, set_up)
	spares_check(machine_slot_wear(set_up, "spring") == 30, "and keeps their wear when set up")
	var/obj/structure/table/T = new(locate(10, 19, 1))
	spares_check(machine_hand_work(T, null) && !machine_parts_stopped(T), "things without parts always work")

/proc/spares_tool_checks(mob/living/human/spares_probe/fitter)
	var/turf/T1 = locate(13, 3, 1)
	var/obj/item/weapon/material/pickaxe/pick = new(T1, "iron")
	spares_check(pick.tool_parts_split() && !pick.tool_head_lashed(), "an iron pickaxe wears head and handle apart, with no lashing")
	pick.health = pick.maxhealth / 2
	pick.sync_tool_parts()
	spares_check(abs(pick.tool_head_condition - 0.5) < 0.01 && abs(pick.tool_handle_condition - 0.5) < 0.01, "a pickaxe made before tracks its parts from its health")
	var/obj/item/weapon/material/pickaxe/pick2 = new(T1, "iron")
	pick2.apply_wear(pick2.maxhealth * 0.3)
	spares_check(pick2.tool_handle_condition < pick2.tool_head_condition, "the handle wears faster than an iron head")
	spares_check(pick2.repair_wear(pick2.maxhealth) && pick2.tool_head_condition == 1 && pick2.tool_handle_condition < 1, "sharpening restores the head only")
	for (var/i = 1 to 100)
		if (QDELETED(pick2))
			break
		pick2.apply_wear(pick2.maxhealth * 0.05)
	var/obj/item/weapon/material/part/pickaxe/head = locate() in T1
	spares_check(QDELETED(pick2) && head && head.health > 0, "a worn-out handle splinters and leaves the head, still usable")

	var/turf/T2 = locate(15, 3, 1)
	var/obj/item/weapon/material/pickaxe/stone/stone_pick = new(T2, "stone")
	spares_check(stone_pick.tool_parts_split() && stone_pick.tool_head_lashed(), "a stone pickaxe has a lashed head")
	stone_pick.apply_wear(stone_pick.maxhealth * 0.3)
	spares_check(stone_pick.tool_binding_condition < stone_pick.tool_handle_condition, "the lashing wears fastest")
	var/obj/item/stack/sinew/sinew = new(fitter, 3)
	fitter.r_hand = sinew
	spares_check(tool_relash(sinew, stone_pick, fitter) && stone_pick.tool_binding_condition == 1 && sinew.amount == 2, "sinew lashes the head tight again")
	var/turf/T2b = locate(16, 3, 1)
	var/obj/item/weapon/material/pickaxe/stone/fresh_pick = new(T2b, "stone")
	for (var/i = 1 to 100)
		if (QDELETED(fresh_pick))
			break
		fresh_pick.apply_wear(fresh_pick.maxhealth * 0.05)
	var/obj/item/weapon/material/part/pickaxe/stone_head = locate() in T2b
	var/obj/item/weapon/material/handle/stone_handle = locate() in T2b
	spares_check(QDELETED(fresh_pick) && stone_head && stone_handle && stone_handle.health > 0, "a worn-out lashing drops both the head and the handle")

	var/turf/T3 = locate(17, 3, 1)
	var/obj/item/weapon/material/hatchet/tribal/axe = new(T3, "stone")
	spares_check(axe.tool_head_lashed(), "a stone hatchet is lashed")
	axe.apply_wear(1)
	spares_check(axe.tool_binding_condition < 1, "and wears its lashing")
	axe.tool_binding_condition = 0.0001
	axe.apply_wear(1)
	var/obj/item/weapon/material/handle/axe_handle = locate() in T3
	spares_check(QDELETED(axe) && axe_handle, "when the lashing gives out the handle comes back")

	var/obj/item/weapon/material/pickaxe/jackhammer/jack = new(locate(19, 3, 1), "steel")
	spares_check(!jack.tool_parts_split(), "a jackhammer is not a hafted tool")

/proc/spares_retrofit_checks()
	var/obj/structure/engine/internal/diesel/D = new(locate(13, 7, 1))
	D.enginesize = 2000
	D.maxpower = initial(D.maxpower) * 2
	machine_set_slot_wear(D, "bearing", 20)
	machine_set_slot_wear(D, "spring", 30)
	spares_check(!engine_retrofit_refusal(D), "an idle, unplugged diesel can be retrofitted")
	D.on = TRUE
	spares_check(engine_retrofit_refusal(D), "a running engine cannot")
	D.on = FALSE
	spares_check(engine_retrofit_steel(/obj/structure/engine/internal/diesel, /obj/structure/engine/internal/diesel/biodiesel, 2000) == 10, "diesel to biodiesel pays the steel difference, at least 5 per 1000 cc")
	spares_check(engine_retrofit_steel(/obj/structure/engine/internal/gasoline, /obj/structure/engine/internal/gasoline/efficient, 2000) == 100, "plain to high-efficiency gasoline pays 50 per 1000 cc")
	var/list/springs = engine_retrofit_parts(25000)
	spares_check(springs[/obj/item/machine_part/spring] == 3, "a retrofit takes one valve spring per started 10,000 cc")
	spares_check(!length(engine_retrofit_family(/obj/structure/engine/internal/gasoline/twostroke)), "a two-stroke has no sister type")
	spares_check((/obj/structure/engine/internal/hesselman in engine_retrofit_family(/obj/structure/engine/internal/diesel)), "a diesel can become a Hesselman")
	var/obj/structure/engine/internal/diesel/biodiesel/B = engine_retrofit_build(D, /obj/structure/engine/internal/diesel/biodiesel)
	machine_set_slot_wear(B, "spring", 0)
	spares_check(QDELETED(D) && istype(B) && B.loc == locate(13, 7, 1), "the retrofit replaces the engine in place")
	spares_check(B.enginesize == 2000 && B.name == "2000cc biodiesel engine" && B.maxpower == initial(B.maxpower) * 2 && ("biodiesel" in B.fuels), "it keeps its size and takes the new type's power and fuels")
	spares_check(machine_slot_wear(B, "bearing") == 20 && machine_slot_wear(B, "spring") == 0, "worn bearings carry over; the new valve springs are fresh")

/proc/spares_run()
	try
		spares_checks()
		spares_recipe_checks(locate(/mob/living/human/spares_probe))
		spares_upkeep_checks(locate(/mob/living/human/spares_probe))
		spares_use_checks(locate(/mob/living/human/spares_probe))
		spares_structure_checks(locate(/mob/living/human/spares_probe))
		spares_tool_checks(locate(/mob/living/human/spares_probe))
		spares_retrofit_checks()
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
