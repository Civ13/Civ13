// Native probe for rendering animal fat: the rendering kettle, tallow candles
// and tallow soap (code/modules/1713/rendering_kettle.dm, candle.dm, glass.dm,
// Chemistry-Recipes.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/fat_rendering/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/fr_probe/New()
	return
/mob/living/human/fr_fixture/New()
	return
/mob/living/human/fr_fixture/update_icons()
	return
var/fr_failures = 0
var/fr_runtime_error = FALSE
/proc/fr_check(condition, label)
	if (!condition)
		fr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/fr_probe
		initialize_chemical_reactions()
		fr_checks()
	catch(var/exception/e)
		fr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fr_failures, "runtime_error" = fr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/fr_checks()
	var/turf/T = locate(3, 3, 1)
	var/mob/living/human/fr_fixture/U = new(locate(3, 4, 1))

	// The kettle: raw fat and lard go in, logs feed it, lard renders 2:1 into fat oil.
	var/obj/structure/reagent_dispensers/rendering_kettle/K = new(T)
	fr_check(K.reagents.maximum_volume == 500 && K.icon_state == "oil_pot0", "an empty kettle holds 500 units and shows the empty pot")
	K.attack_hand(U)
	fr_check(!K.on, "it does not light with no logs and no lard")
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/F = new(U)
	U.r_hand = F
	F.nodrop = TRUE
	K.attackby(F, U)
	fr_check(!QDELETED(F) && F.loc == U && U.r_hand == F && !K.reagents.total_volume && K.icon_state == "oil_pot0", "fat the cook cannot release stays in hand and leaves the kettle empty")
	if (QDELETED(F))
		K.reagents.clear_reagents()
		F = new(U)
		U.r_hand = F
	F.nodrop = FALSE
	K.attackby(F, U)
	fr_check(QDELETED(F) && K.reagents.get_reagent_amount("lard") == 10, "a piece of raw fat goes in as ten units of lard")
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/R = new(T)
	R.rotten = TRUE
	K.attackby(R, U)
	fr_check(!QDELETED(R) && K.reagents.get_reagent_amount("lard") == 10, "rotten fat is refused")
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new(T)
	B.reagents.add_reagent("lard", 90)
	K.attackby(B, U)
	fr_check(B.reagents.total_volume == 0 && K.reagents.get_reagent_amount("lard") == 100, "a vessel of lard pours into the kettle")
	K.attack_hand(U)
	fr_check(!K.on, "it does not light without logs")
	var/obj/item/stack/material/wood/W = new(U, 1, FALSE)
	U.r_hand = W
	W.nodrop = TRUE
	K.attackby(W, U)
	fr_check(!QDELETED(W) && W.loc == U && U.r_hand == W && W.amount == 1 && !K.fuel, "a log the cook cannot release stays in hand and adds no fuel")
	if (QDELETED(W))
		K.fuel = 0
		W = new(U, 1, FALSE)
		U.r_hand = W
	W.nodrop = FALSE
	K.attackby(W, U)
	fr_check(QDELETED(W) && K.fuel == 1, "a log goes into the firebox")
	K.attack_hand(U)
	fr_check(K.on && K.icon_state == "oil_pot2" && K.is_open_flame() && (K in processing_objects), "lit, it shows the boiling pot and is an open flame")
	for (var/i in 1 to 20)
		K.process()
	fr_check(!K.on && K.reagents.get_reagent_amount("lard") == 0 && K.reagents.get_reagent_amount("fat_oil") == 50, "100 lard renders into 50 fat oil and the fire dies down ([K.reagents.get_reagent_amount("fat_oil")] oil)")
	fr_check(abs(K.fuel - 0.8) < 0.001, "ten ticks burn a fifth of a log ([K.fuel] left)")
	fr_check(!(K in processing_objects), "it stops processing when done")
	K.attackby(B, U)
	fr_check(B.reagents.get_reagent_amount("fat_oil") == 50 && K.reagents.total_volume == 0, "an empty vessel draws the fat oil off")

	// Running out of logs stops the fire with lard left.
	K.reagents.add_reagent("lard", 500)
	K.fuel = 0.04
	K.attack_hand(U)
	for (var/i in 1 to 5)
		K.process()
	fr_check(!K.on && K.reagents.get_reagent_amount("lard") == 480, "the fire burns out with its logs ([K.reagents.get_reagent_amount("lard")] lard left)")

	// Tallow candles: rendered oil dips a longer candle than lard.
	var/obj/item/weapon/flame/candle/lard/tallow/C = new(T)
	var/obj/item/weapon/flame/candle/lard/L = new(T)
	fr_check(C.wax > L.wax, "a tallow candle holds more wax than a lard candle")
	C.on_runtime_spawn()
	fr_check(C.wax >= 1350 && C.wax <= 1650, "a dipped tallow candle burns 45-55 minutes ([C.wax])")
	C.update_icon()
	fr_check(C.icon_state == "candle1_lard", "it uses the lard candle sprites")

	// Tallow soap: 10 fat oil and 2 lye make a bar.
	var/obj/item/weapon/reagent_containers/glass/bucket/S = new(T)
	S.reagents.add_reagent("fat_oil", 10)
	S.reagents.add_reagent("lye", 2)
	S.reagents.process_reactions() // the chemistry process runs reactions in game
	var/bars = 0
	for (var/obj/item/weapon/soap/lard/bar in T)
		bars++
	fr_check(bars == 1 && S.reagents.total_volume < 0.1, "ten fat oil and two lye make one bar of soap ([bars])")
	var/obj/item/weapon/reagent_containers/glass/bucket/S2 = new(locate(5, 5, 1))
	S2.reagents.add_reagent("fat_oil", 9)
	S2.reagents.add_reagent("lye", 2)
	S2.reagents.process_reactions()
	fr_check(S2.reagents.get_reagent_amount("fat_oil") == 9, "nine fat oil is not enough for a bar")
