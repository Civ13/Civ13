// Oven loading, refueling and tool actions must preserve held inventory.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/clockwork_kitchen/oven_load_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/oven_load_probe/New()
	map = src

var/oven_load_probe_checks = 0
var/oven_load_probe_failures = 0
var/oven_load_probe_runtime_error = FALSE

/proc/oven_load_probe_check(condition, label)
	oven_load_probe_checks++
	if (!condition)
		oven_load_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	oven_load_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/oven_load_probe
		oven_load_probe_cases()
	catch(var/exception/e)
		oven_load_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = oven_load_probe_checks, "failures" = oven_load_probe_failures, "runtime_error" = oven_load_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/oven_load_probe_cases()
	var/turf/site = locate(3, 4, 1)
	var/obj/structure/oven/O = new(site)
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.hand = 0
	var/obj/item/weapon/reagent_containers/food/snacks/grown/apple/F = new(H.loc)
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(H.loc)
	oven_load_probe_check(H.put_in_r_hand(F) && H.put_in_l_hand(P), "the cook holds food and a pot")
	F.nodrop = TRUE
	P.nodrop = TRUE
	O.attackby(F, H)
	oven_load_probe_check(F.loc == H && H.r_hand == F && !(F in O.contents), "food that cannot be released stays in hand and out of the oven")
	O.attackby(P, H)
	oven_load_probe_check(P.loc == H && H.l_hand == P && !P.on_stove, "a pot that cannot be released stays in hand and off the stove")
	F.nodrop = FALSE
	P.nodrop = FALSE
	if (F.loc == H)
		O.attackby(F, H)
	if (P.loc == H)
		O.attackby(P, H)
	oven_load_probe_check(F.loc == O && !H.r_hand, "ordinary food still goes into the oven and clears the correct hand")
	oven_load_probe_check(P.loc == site && P.on_stove && !H.l_hand, "an ordinary pot still goes on top and clears its hand")

	oven_load_fuel_cases(H, O)
	turnspit_roast_probe_cases(H)
	turnspit_storey_probe_cases(H)
	oven_tool_probe_case(/obj/item/weapon/wrench, FALSE)
	oven_tool_probe_case(/obj/item/weapon/hammer, FALSE)
	oven_tool_probe_case(/obj/item/weapon/wrench, TRUE)
	oven_tool_probe_case(/obj/item/weapon/hammer, TRUE)

/proc/oven_load_fuel_cases(mob/living/human/H, obj/structure/oven/O)
	var/obj/item/stack/material/wood/logs = new(get_turf(H))
	logs.amount = 3
	oven_load_probe_check(H.put_in_r_hand(logs), "the cook holds a stack of logs")
	var/datum/wood_fuel_residue/account = O.wood_residue_account()
	logs.nodrop = TRUE
	O.attackby(logs, H)
	oven_load_probe_check(!QDELETED(logs) && logs.loc == H && H.r_hand == logs && logs.amount == 3, "logs that cannot be released stay in hand and keep their amount")
	oven_load_probe_check(O.fuel == 0 && account.wood_remaining == 0, "refused logs give neither fuel nor wood ash credit")

	var/obj/item/stack/ore/coal/coal = new(get_turf(H))
	coal.amount = 2
	oven_load_probe_check(H.put_in_l_hand(coal), "the cook holds coal in the other hand")
	var/fuel_before = O.fuel
	var/wood_before = account.wood_remaining
	O.attackby(coal, H)
	oven_load_probe_check(QDELETED(coal) && !H.l_hand, "ordinary coal is consumed and clears its hand")
	oven_load_probe_check(O.fuel == fuel_before + 6 && account.wood_remaining == wood_before, "coal keeps its existing fuel value without producing wood ash")

	if (!QDELETED(logs))
		logs.nodrop = FALSE
		fuel_before = O.fuel
		wood_before = account.wood_remaining
		O.attackby(logs, H)
		oven_load_probe_check(QDELETED(logs) && !H.r_hand, "ordinary logs are consumed and clear the correct hand")
		oven_load_probe_check(O.fuel == fuel_before + 3 && account.wood_remaining == wood_before + 3, "ordinary logs give fuel and wood ash credit exactly once")

/proc/turnspit_roast_probe_cases(mob/living/human/H)
	var/turf/site = locate(6, 4, 1)
	H.forceMove(locate(6, 3, 1))
	var/obj/structure/oven/fireplace/fire = new(site)
	var/obj/structure/turnspit/T = new(site)
	T.turns_left = 6
	fire.on = TRUE

	fire.process()
	oven_load_probe_check(T.turns_left == 6, "an empty cooking cycle does not spend a turn")

	var/obj/item/weapon/reagent_containers/food/snacks/sliceable/flatdough/dough = new(get_turf(H))
	H.put_in_active_hand(dough)
	fire.attackby(dough, H)
	oven_load_probe_check(dough.loc == fire, "the cook loads the dough normally")
	fire.process()
	oven_load_probe_check(T.turns_left == 6 && (locate(/obj/item/weapon/reagent_containers/food/snacks/flatbread) in site), "baking bread does not spend a turn")

	var/obj/item/weapon/reagent_containers/food/snacks/meat/A = new(get_turf(H))
	var/obj/item/weapon/reagent_containers/food/snacks/meat/B = new(get_turf(H))
	H.put_in_active_hand(A)
	fire.attackby(A, H)
	H.put_in_active_hand(B)
	fire.attackby(B, H)
	var/before_roast = T.turns_left
	fire.process()
	oven_load_probe_check(T.turns_left == before_roast - 1, "one batch of roast food uses exactly one turn")
	oven_load_probe_check(A.loc == site && B.loc == site && findtext(A.name, "spit-roasted") && findtext(B.name, "spit-roasted"), "both pieces in the batch are spit-roasted and delivered")


/proc/turnspit_storey_probe_cases(mob/living/human/H)
	var/turf/site = locate(7, 7, 1)
	var/turf/approach = locate(7, 6, 1)
	var/obj/structure/loft/cover = new(site)
	var/obj/structure/loft/loft_approach = new(approach)
	cover.loft_register()
	loft_approach.loft_register()
	var/obj/structure/oven/fireplace/ground_fire = new(site)
	var/obj/structure/oven/fireplace/upper_fire = new(site)
	upper_fire.storey_fitting_put(1)
	H.forceMove(approach)
	H.loft_wake_on(1)
	var/obj/item/weapon/turnspit/kit = new(approach)
	kit.turns_left = 4
	oven_load_probe_check(H.put_in_active_hand(kit) && upper_fire.set_up_turnspit(kit, H), "loft cook installs a spit on their own fire")
	var/obj/structure/turnspit/upper_spit = upper_fire.turnspit()
	oven_load_probe_check(upper_spit && upper_spit.storey_fitting == 1 && upper_spit.fire() == upper_fire, "the mounted spit links back to its own loft fire")
	oven_load_probe_check(!ground_fire.turnspit() && !ground_fire.turnspit_space(), "loft spit adds no room to the fire below")
	if (!upper_spit)
		return
	var/obj/structure/turnspit/ground_spit = new(site)
	ground_spit.turns_left = 2
	oven_load_probe_check(ground_fire.turnspit() == ground_spit && ground_spit.fire() == ground_fire && upper_fire.turnspit() == upper_spit, "both fireplaces find their own spit")
	ground_fire.turnspit_turned()
	oven_load_probe_check(ground_spit.turns_left == 1 && upper_spit.turns_left == 4, "ground roast spends only the ground spit’s turn")
	upper_fire.turnspit_turned()
	oven_load_probe_check(ground_spit.turns_left == 1 && upper_spit.turns_left == 3, "loft roast spends only the loft spit’s turn")
	H.loft_wake_on(0)

/proc/oven_tool_probe_case(tool_type, interrupted)
	var/obj/structure/oven/woodstove/oven = new(locate(4, 6, 1))
	var/mob/living/human/cook = new(locate(4, 5, 1))
	var/obj/item/tool = new tool_type(get_turf(cook))
	if (!cook.put_in_active_hand(tool))
		oven_load_probe_check(FALSE, "holds the [tool.name] for an oven tool action")
		return
	var/anchored_before = oven.anchored
	if (interrupted)
		spawn(3)
			cook.forceMove(locate(2, 5, 1))
	oven.attackby(tool, cook)
	var/held = cook.get_active_hand() == tool && tool.loc == cook
	if (interrupted)
		oven_load_probe_check(!QDELETED(oven) && oven.anchored == anchored_before && held && !(tool in oven.contents), "an interrupted [tool.name] action leaves the tool in hand")
	else if (istype(tool, /obj/item/weapon/wrench))
		oven_load_probe_check(!QDELETED(oven) && oven.anchored != anchored_before && held, "the successful wrench action toggles the oven's anchor")
	else
		oven_load_probe_check(QDELETED(oven) && held, "the successful hammer action dismantles the oven and keeps the hammer")
	if (!QDELETED(oven))
		qdel(oven)
	qdel(cook)
