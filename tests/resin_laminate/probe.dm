// Phenolic resin and resin laminate (code/modules/1713/resin_laminate.dm): the
// bakelizer's resin setting and the hot press. The procs run; only the
// do_after wait and the probe mob's hands are stood in for.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/laminate_probe/New()
	return
/mob/living/human/laminate_probe/New()
	return
/mob/living/human/laminate_probe/put_in_hands(obj/item/W)
	return FALSE
var/laminate_failures = 0
var/laminate_runtime_error = FALSE
var/laminate_wait_ok = TRUE
/proc/laminate_check(condition, label)
	if (!condition)
		laminate_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	laminate_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/obj/structure/hot_press/press_wait(mob/living/human/H)
	return laminate_wait_ok

/proc/laminate_count(turf/T)
	. = 0
	for (var/obj/item/stack/material/resin_laminate/L in T)
		. += L.amount

/proc/laminate_refill_check(mob/living/human/laminate_probe/H)
	var/obj/structure/hot_press/P = new(locate(6, 6, 1))
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(get_turf(H))
	B.reagents.add_reagent("phenolic_resin", 6)
	B.reagents.add_reagent("resin", 5)
	B.reagents.add_reagent("water", 2)
	laminate_check(H.put_in_r_hand(B) && B.is_open_container(), "the player starts with an open beaker of both resins")
	B.attack_self(H)
	laminate_check(!B.is_open_container(), "using the beaker in hand closes its lid")
	P.attackby(B, H)
	laminate_check(P.reagents.total_volume == 0, "a closed beaker does not fill the press")
	laminate_check(B.reagents.get_reagent_amount("phenolic_resin") == 6 && B.reagents.get_reagent_amount("resin") == 5 && B.reagents.get_reagent_amount("water") == 2, "all liquid remains in the closed beaker")
	// Reset these holders so the open and full controls also run on an unfixed build.
	B.reagents.clear_reagents()
	B.reagents.add_reagent("phenolic_resin", 6)
	B.reagents.add_reagent("resin", 5)
	B.reagents.add_reagent("water", 2)
	P.reagents.clear_reagents()
	P.reagents.add_reagent("resin", 53)
	B.attack_self(H)
	laminate_check(B.is_open_container(), "using the beaker again opens its lid")
	P.attackby(B, H)
	laminate_check(P.reagents.get_reagent_amount("phenolic_resin") == 6 && P.reagents.get_reagent_amount("resin") == 54 && P.reagents.total_volume == 60, "an open beaker fills the free capacity with phenolic resin first")
	laminate_check(B.reagents.get_reagent_amount("phenolic_resin") == 0 && B.reagents.get_reagent_amount("resin") == 4 && B.reagents.get_reagent_amount("water") == 2, "only the transferred resin is paid from the open beaker")
	P.attackby(B, H)
	laminate_check(P.reagents.total_volume == 60 && B.reagents.get_reagent_amount("resin") == 4 && H.r_hand == B, "a full press takes no more resin or the player's beaker")

/proc/laminate_checks(mob/living/human/laminate_probe/H, turf/T)
	H.a_intent = I_HELP
	// Bakelizer.
	var/obj/structure/bakelizer/K = new(T)
	K.bakelizer_make()
	laminate_check(K.plastic == 1 && !K.stock, "the plastic setting makes plastic sheets")
	K.setting = "phenolic_resin"
	K.bakelizer_make()
	K.bakelizer_make()
	laminate_check(K.plastic == 1 && K.stock && K.stock["phenolic_resin"] == 20, "the phenolic setting makes 10 units per step")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(H)
	K.attackby(B, H)
	laminate_check(B.reagents.get_reagent_amount("phenolic_resin") == 20 && !K.stock.len, "an empty bucket draws the resin off")
	K.setting = "no_such_setting"
	K.bakelizer_make()
	laminate_check(K.setting == "plastic" && K.plastic == 2, "an unknown setting falls back to plastic")
	// Nylon.
	K.setting = "nylon_thread"
	K.bakelizer_make()
	laminate_check(K.nylon_thread == 2, "the nylon setting spins two skeins per step")
	laminate_check(K.bakelizer_eject_nylon(null) && K.nylon_thread == 0, "the Remove verb hands out the nylon thread")
	var/n = 0
	for (var/obj/item/stack/nylon_thread/NT in get_turf(K))
		n += NT.amount
	laminate_check(n == 2, "two skeins of nylon thread lie by the bakelizer")
	laminate_check(bakelizer_setting_age("nylon_thread") == 6 && bakelizer_setting_age("phenolic_resin") == 0, "nylon waits for WW2")
	K.setting = "photopolymer"
	K.bakelizer_make()
	laminate_check(K.photopolymer == 2 && K.bakelizer_eject_photopolymer(null) && K.photopolymer == 0 && bakelizer_setting_age("photopolymer") == 9, "the Digital Age photopolymer setting fills two bottles per step")
	// Synthetic rubber (synthetic_rubber.dm): from petroleum or alcohol.
	laminate_check(bakelizer_setting_age("synthetic_rubber") == 6 && bakelizer_solid_setting("synthetic_rubber"), "synthetic rubber is a WW2 setting with a solid product")
	var/obj/item/weapon/reagent_containers/glass/bucket/spirit = new(H)
	spirit.reagents.add_reagent("ethanol", 25)
	K.setting = "plastic"
	K.attackby(spirit, H)
	laminate_check(spirit.reagents.get_reagent_amount("ethanol") == 25 && K.alcohol == 0, "set to anything else, the bakelizer won't take alcohol")
	K.setting = "synthetic_rubber"
	K.volume = 0
	K.attackby(spirit, H)
	laminate_check(spirit.reagents.total_volume == 0 && K.alcohol == 25 && K.bakelizer_batch_ready(), "set to synthetic rubber, alcohol pours in and is a batch's feed")
	var/old_age = map ? map.ordinal_age : null
	if (map)
		map.ordinal_age = 6
	K.bakelizer_refine_batch()
	K.bakelizer_refine_batch()
	laminate_check(K.synthetic_rubber == 2 && K.alcohol == 5 && K.volume == 0 && !K.bakelizer_batch_ready(), "ten units of alcohol make a sheet of rubber, and five are not enough")
	K.volume = 5
	K.bakelizer_refine_batch()
	laminate_check(K.synthetic_rubber == 3 && K.volume == 0 && K.alcohol == 5, "five units of petroleum make one too")
	if (map)
		map.ordinal_age = old_age
	laminate_check(K.bakelizer_eject_rubber(null) && K.synthetic_rubber == 0, "the Remove verb hands out the rubber")
	var/rubber = 0
	for (var/obj/item/stack/material/rubber/RS in get_turf(K))
		rubber += RS.amount
	laminate_check(rubber == 3, "three sheets of rubber, the same rubber the era bills take, lie by the bakelizer")
	K.setting = "plastic"
	var/material/NY = get_material_by_name("nylon")
	laminate_check(NY && NY.stack_type == /obj/item/stack/material/nylon, "nylon is a material")
	// Hot press.
	var/obj/structure/hot_press/P = new(locate(6, 5, 1))
	var/turf/PT = get_turf(P)
	var/obj/item/stack/material/cloth/C = new(T, 10)
	P.attackby(C, H)
	laminate_check(C.amount == 10 && laminate_count(PT) == 0, "no resin, no laminate")
	P.attackby(B, H)
	laminate_check(P.reagents.get_reagent_amount("phenolic_resin") == 20 && B.reagents.total_volume == 0, "resin pours into the press")
	var/obj/item/stack/material/cloth/few = new(locate(8, 8, 1), 3)
	P.attackby(few, H)
	laminate_check(few.amount == 3 && laminate_count(PT) == 0, "three sheets are too few")
	laminate_wait_ok = FALSE
	P.attackby(C, H)
	laminate_wait_ok = TRUE
	laminate_check(C.amount == 10 && P.reagents.get_reagent_amount("phenolic_resin") == 20 && P.icon_state == "hot_press", "an interrupted pressing uses nothing")
	P.attackby(C, H)
	laminate_check(C.amount == 6 && P.reagents.get_reagent_amount("phenolic_resin") == 10 && laminate_count(PT) == 2, "phenolic resin and four cloth press two sheets")
	var/obj/item/stack/material/silk/S = new(T, 4)
	P.attackby(S, H)
	laminate_check(laminate_count(PT) == 5 && P.reagents.get_reagent_amount("phenolic_resin") == 0, "silk presses three sheets, the best grade")
	B.reagents.add_reagent("resin", 10)
	P.attackby(B, H)
	P.attackby(C, H)
	laminate_check(C.amount == 2 && laminate_count(PT) == 6 && P.reagents.get_reagent_amount("resin") == 0, "plain pine resin presses at half yield")
	var/obj/item/stack/material/oilcloth/O = new(T, 4)
	B.reagents.add_reagent("resin", 10)
	P.attackby(B, H)
	P.attackby(O, H)
	laminate_check(O.amount == 4 && laminate_count(PT) == 6, "oilcloth is not pressed")
	var/material/M = get_material_by_name("resin_laminate")
	laminate_check(M && M.stack_type == /obj/item/stack/material/resin_laminate, "resin laminate is a material")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/laminate_probe
		map.ordinal_age = 1
		populate_material_list()
		var/turf/T = locate(5, 5, 1)
		var/mob/living/human/laminate_probe/H = new(locate(5, 6, 1))
		laminate_check(!world.port, "fixture has no listening port")
		laminate_checks(H, T)
		laminate_refill_check(H)
	catch(var/exception/e)
		laminate_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = laminate_failures, "runtime_error" = laminate_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
