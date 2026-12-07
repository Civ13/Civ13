// Native poisons probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives code/modules/reagents/poisons.dm and the
// rebalanced cyanide, frog poison and arsenic.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/poison_probe/New()
	map = src
/obj/map_metadata/poison_probe/is_node_done(faction, node_id)
	return TRUE
/mob/living/human/poison_probe/New()
	icon_update = FALSE // skip body overlays when held items change
	species = all_species["Human"]
	if (!species)
		species = new /datum/species/human
	body_build = new /datum/body_build
	stat = CONSCIOUS
	return
var/poison_failures = 0
var/poison_runtime_error = FALSE
/proc/poison_check(condition, label)
	if (!condition)
		poison_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	poison_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		if (!all_species.len)
			makeDatumRefLists()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
		if (!research_nodes.len)
			build_research_tree()
		new /obj/map_metadata/poison_probe
		season = "SUMMER"
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		A.weather = WEATHER_NONE
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		poison_dose_checks()
		poison_curare_checks()
		poison_route_checks()
		poison_steep_checks()
		poison_plant_checks()
		poison_crop_checks()
		poison_keeping_checks()
		poison_coating_checks()
		poison_food_checks()
		poison_treatment_checks()
		poison_evidence_checks()
	catch(var/exception/e)
		poison_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = poison_failures, "runtime_error" = poison_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Toxin and suffocation damage. The probe body has no brain organ, so brain
// damage (frog poison's small extra) is left out.
/proc/poison_damage(mob/living/human/H)
	return H.toxloss + H.oxyloss

// Metabolises dose units of id straight into the blood, one life tick at a
// time, and returns the ticks until 200 damage (dead), or 0 if it never kills.
/proc/poison_ticks_to_kill(id, dose)
	var/mob/living/human/poison_probe/H = new(locate(2, 2, 1))
	var/path = null
	for (var/candidate in subtypesof(/datum/reagent))
		var/datum/reagent/C = candidate
		if (initial(C.id) == id)
			path = candidate
			break
	var/datum/reagent/R = new path
	R.volume = dose
	. = 0
	var/ticks = 0
	while (R.volume > 0 && ticks < 5000)
		ticks++
		var/removed = min(R.metabolism, R.volume)
		R.affect_blood(H, null, removed)
		R.volume -= removed
		if (poison_damage(H) >= 200)
			. = ticks
			break
	qdel(R)
	qdel(H)

/proc/poison_dose_checks()
	// Life ticks are about a second; a lethal dose must take two minutes or more.
	for (var/id in list("cyanide", "batrachotoxin", "arsenic", "hemlock", "aconite", "strychnine", "snake_venom", "ricin"))
		var/ticks = poison_ticks_to_kill(id, 15)
		poison_check(ticks == 0 || ticks >= 120, "15 units of [id] never kill in under two minutes ([ticks] ticks)")
	poison_check(poison_ticks_to_kill("cyanide", 15) > 0, "15 units of cyanide is still lethal")
	poison_check(poison_ticks_to_kill("batrachotoxin", 15) > 0, "a full vial of frog poison is still lethal")
	poison_check(!poison_ticks_to_kill("cyanide", 3), "a 3 unit coating dose of cyanide is not lethal alone")
	poison_check(!poison_ticks_to_kill("curare", 15), "curare alone does not kill")
	var/ricin_ticks = poison_ticks_to_kill("ricin", 15)
	poison_check(ricin_ticks >= 150, "15 units of ricin kill, but only after a quiet spell ([ricin_ticks] ticks)")

/proc/poison_curare_checks()
	var/mob/living/human/poison_probe/H = new(locate(3, 3, 1))
	var/datum/reagent/toxin/curare/C = new
	C.volume = 5
	C.affect_blood(H, null, C.metabolism)
	poison_check(H.weakened > 0 && H.weakened <= 60, "curare fells the victim for a capped time ([H.weakened])")
	var/resist = H.curare_resist_until
	poison_check(resist >= H.curare_weaken_until + 1200, "two minutes of resistance follow the collapse")
	H.weakened = 0
	H.curare_weaken_until = 0
	C.affect_blood(H, null, C.metabolism)
	poison_check(H.weakened == 0, "a second dose during the resistance does not fell again")
	C.volume = 50
	H.curare_resist_until = 0
	C.affect_blood(H, null, C.metabolism)
	poison_check(H.weakened <= 60, "even a huge dose is capped at 60 ticks ([H.weakened])")
	qdel(C)
	qdel(H)

/proc/poison_route_checks()
	var/mob/living/human/poison_probe/H = new(locate(4, 4, 1))
	var/datum/reagent/toxin/curare/C = new
	C.volume = 10
	C.affect_ingest(H, null, 1)
	poison_check(H.weakened == 0 && !H.getToxLoss(), "swallowed curare does nothing")
	var/datum/reagent/toxin/snake_venom/V = new
	V.volume = 10
	V.affect_ingest(H, null, 1)
	poison_check(!H.getToxLoss(), "swallowed venom does nothing")
	V.affect_blood(H, null, 1)
	poison_check(H.getToxLoss() > 0, "venom in the blood poisons")
	for (var/id in list("hemlock", "aconite", "nightshade", "foxglove", "curare", "snake_venom", "lead_acetate", "strychnine", "rat_poison"))
		var/datum/reagent/R = chemical_reagents_list[id]
		poison_check(R && medicine_is_poison(R), "[id] is a poison that tests name")
	qdel(C)
	qdel(V)
	qdel(H)

/proc/poison_steep_checks()
	var/turf/stand = locate(10, 10, 1)
	var/mob/living/human/poison_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(11, 10, 1))
	B.reagents.add_reagent("water", 20)
	var/obj/item/stack/medical/wild_herb/poison/hemlock/P = new(null, 2)
	P.loc = H
	poison_check(!P.steep(B, H) && P.amount == 2 && !B.reagents.has_reagent("hemlock"), "an unverified account cannot steep a poison")
	approved_list_ready = TRUE
	approved_list = list("poisonprobe")
	H.ckey = "poisonprobe"
	poison_check(account_verified(H.ckey), "the probe account is verified")
	poison_check(P.steep(B, H) && P.amount == 1 && B.reagents.get_reagent_amount("hemlock") == 5, "a verified account steeps 5 units of hemlock")
	var/obj/item/stack/medical/wild_herb/poison/strychnos/S = new(null, 2)
	S.loc = H
	var/obj/item/weapon/reagent_containers/glass/beaker/W = new(locate(11, 10, 1))
	W.reagents.add_reagent("water", 20)
	poison_check(S.steep(W, H) && W.reagents.get_reagent_amount("curare") == 5, "strychnos bark in water gives curare")
	var/obj/item/weapon/reagent_containers/glass/beaker/E = new(locate(11, 10, 1))
	E.reagents.add_reagent("ethanol", 20)
	poison_check(S.steep_strychnine(E, H) && E.reagents.get_reagent_amount("strychnine") == 5 && E.reagents.get_reagent_amount("ethanol") == 15, "strychnos bark in spirits gives strychnine")
	approved_list = list()
	H.ckey = null
	qdel(B)
	qdel(W)
	qdel(E)
	qdel(H)

/proc/poison_plant_checks()
	poison_check(wild_herb_types_for("temperate").len == 10 && wild_herb_types_for("semiarid").len == 5 && wild_herb_types_for("jungle").len == 2, "poison plants join the herbs of their climates")
	var/temperate_poison = 0
	for (var/i = 1, i <= 400, i++)
		var/path = wild_herb_pick(wild_herb_types_for("temperate"))
		if (ispath(path, /obj/structure/wild/flowers/wild_herb/poison))
			temperate_poison++
	poison_check(temperate_poison > 40 && temperate_poison < 160, "poison plants are rarer than medicinal herbs ([temperate_poison] of 400)")
	var/obj/structure/wild/flowers/wild_herb/poison/strychnos/V = new(locate(20, 20, 1))
	poison_check(V.icon == 'icons/farming/poison_plants.dmi' && V.sprig_type == /obj/item/stack/medical/wild_herb/poison/strychnos, "the strychnos vine gives strychnos bark")
	qdel(V)

// Farmed poison plants (poison_crops.dm).
/proc/poison_crop_checks()
	var/mob/living/human/poison_probe/H = new(locate(22, 22, 1))
	var/obj/structure/wild/flowers/wild_herb/poison/hemlock/P = new(locate(23, 22, 1))
	var/seeded = FALSE
	for (var/i = 1, i <= 60 && !seeded, i++)
		P.sprigs = 3
		P.finish_pick(H)
		for (var/obj/item/stack/farming/seeds/hemlock/S in range(1, H))
			seeded = TRUE
		if (!seeded && (locate(/obj/item/stack/farming/seeds/hemlock) in H.contents))
			seeded = TRUE
	poison_check(seeded, "picking a wild hemlock patch sometimes gives hemlock seeds")
	qdel(P)
	var/list/pairs = list(
		/obj/item/stack/farming/seeds/hemlock = /obj/item/stack/medical/wild_herb/poison/hemlock,
		/obj/item/stack/farming/seeds/wolfsbane = /obj/item/stack/medical/wild_herb/poison/aconite,
		/obj/item/stack/farming/seeds/nightshade = /obj/item/stack/medical/wild_herb/poison/nightshade,
		/obj/item/stack/farming/seeds/foxglove = /obj/item/stack/medical/wild_herb/poison/foxglove,
		/obj/item/stack/farming/seeds/deathcap = /obj/item/stack/medical/wild_herb/poison/death_cap,
		/obj/item/stack/farming/seeds/strychnos = /obj/item/stack/medical/wild_herb/poison/strychnos,
		/obj/item/stack/farming/seeds/castor = /obj/item/stack/medical/wild_herb/poison/castor)
	var/x = 2
	for (var/seed_path in pairs)
		var/turf/T = locate(x, 26, 1)
		x += 2
		var/obj/item/stack/farming/seeds/S = new seed_path(T, 1)
		var/obj/structure/farming/plant/C = S.spawn_plant(T)
		poison_check(istype(C) && (C.icon_state in icon_states(C.icon)), "[S.name] grow into a drawn crop ([C ? C.icon_state : "none"])")
		var/sprite = C.sprite_plant ? C.sprite_plant : C.plant
		var/list/states = icon_states(C.icon)
		poison_check(("[sprite]-harvest" in states) && ("[sprite]-dead" in states) && ("[sprite]-grow6" in states) && (S.icon_state in icon_states(S.icon)), "[C.plant] has every crop stage and a seed icon")
		C.spawn_produce()
		C.spawn_seeds()
		poison_check(locate(pairs[seed_path]) in T, "a ripe [C.plant] crop gives [initial(pairs[seed_path]:name)]")
		poison_check(locate(seed_path) in T, "a ripe [C.plant] crop gives back its seeds")
		for (var/atom/movable/AM in T)
			qdel(AM)
	var/obj/structure/farming/plant/deathcap/D = new(locate(28, 28, 1))
	poison_check(istype(D, /obj/structure/farming/plant/mushroom) && !D.max_water, "death caps grow like mushrooms, indoors and unwatered")
	qdel(D)
	var/obj/structure/wild/W = new /obj/structure/wild/smallbush(locate(28, 2, 1))
	var/clean = TRUE
	for (var/biome in list("temperate", "taiga", "tundra", "semiarid", "jungle"))
		for (var/i = 1, i <= 200, i++)
			if (W.pick_seed_by_biome(biome) in poison_seed_types())
				clean = FALSE
	poison_check(clean, "wild bushes never drop poison seeds")
	qdel(W)
	qdel(H)

// Kept snakes and poison frogs (venom_keeping.dm).
/proc/poison_keeping_checks()
	var/mob/living/human/poison_probe/H = new(locate(15, 3, 1))
	var/obj/item/weapon/snake_hook/K = new(locate(15, 3, 1))
	var/obj/structure/snake_box/X = new(locate(16, 3, 1))
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(15, 3, 1))
	K.held_type = /mob/living/simple_animal/hostile/poison/snake/cobra
	K.update_icon()
	poison_check(K.icon_state == "snake_hook_cobra" && (K.icon_state in icon_states(K.icon)), "a hooked cobra shows on the hook")
	poison_check(X.box_snake(K, H) && X.snakes == 1 && !K.held_type && K.icon_state == "snake_hook" && X.icon_state == "snake_box_snakes", "a hooked snake is lowered into the box")
	K.held_type = /mob/living/simple_animal/hostile/poison/snake
	poison_check(!X.box_snake(K, H) && X.snakes == 1, "one kind of snake to a box")
	K.held_type = /mob/living/simple_animal/hostile/poison/snake/cobra
	X.box_snake(K, H)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(locate(15, 3, 1))
	poison_check(snake_feed_ok(M), "raw meat feeds snakes")
	X.feed = 4
	X.snake_cycle(X.cycle_epoch)
	poison_check(X.venom == 10 && X.feed == 3, "two fed snakes make 10 units of venom in a cycle ([X.venom], feed [X.feed])")
	poison_check(!X.milk(B, H) && !B.reagents.total_volume, "an unverified account cannot milk kept snakes")
	X.feed = 0
	X.snakes = 2 // the fed cycle above may have bred one
	for (var/i = 1, i <= 6, i++)
		X.snake_cycle(X.cycle_epoch)
	poison_check(X.snakes == 1 && X.snake_type, "a snake dies after three hungry hours")
	var/bred = FALSE
	X.snakes = 2
	for (var/i = 1, i <= 80 && !bred, i++)
		X.feed = 12
		X.snake_cycle(X.cycle_epoch)
		bred = X.snakes > 2
	poison_check(bred, "fed snakes breed")
	var/obj/structure/frog_terrarium/T = new(locate(18, 3, 1))
	poison_check(T.icon_state == "terrarium" && (T.icon_state in icon_states(T.icon)), "a new terrarium is dry")
	var/obj/item/weapon/reagent_containers/glass/beaker/W = new(locate(15, 3, 1))
	W.reagents.add_reagent("water", 30)
	poison_check(T.pour_water(W, H) && T.water == 20 && W.reagents.get_reagent_amount("water") == 10 && T.icon_state == "terrarium_wet", "water poured into a terrarium")
	T.frogs = 2
	T.frog_cycle(T.cycle_epoch)
	poison_check(T.poison == 4 && T.water == 18, "two watered frogs sweat 4 units of poison ([T.poison])")
	poison_check(!T.wipe(B, H) && !B.reagents.total_volume, "an unverified account cannot wipe kept frogs")
	T.water = 0
	T.frogs = 2 // the watered cycle above may have bred one
	for (var/i = 1, i <= 3, i++)
		T.frog_cycle(T.cycle_epoch)
	poison_check(T.frogs == 1, "a frog dies after half an hour dry")
	bred = FALSE
	T.frogs = 2
	for (var/i = 1, i <= 200 && !bred, i++)
		T.water = 60
		T.frog_cycle(T.cycle_epoch)
		bred = T.frogs > 2
	poison_check(bred, "watered frogs breed")
	qdel(T)
	qdel(X)
	qdel(K)
	qdel(H)

// The probe body only measures damage; it never dies or draws a HUD.
/mob/living/human/poison_probe/death(gibbed)
	return
/mob/living/human/poison_probe/handle_hud_list()
	return

/proc/poison_coating_checks()
	var/mob/living/human/poison_probe/H = new(locate(12, 12, 1))
	var/mob/living/human/poison_probe/V = new(locate(13, 12, 1))
	if (!V.bloodstr)
		V.bloodstr = new /datum/reagents/metabolism(1000, V, CHEM_BLOOD)
	var/obj/item/weapon/material/kitchen/utensil/knife/K = new(locate(12, 12, 1))
	var/obj/item/ammo_casing/arrow/A = new(locate(12, 12, 1))
	var/obj/item/ammo_casing/chemdart/D = new(locate(12, 12, 1))
	var/obj/item/ammo_casing/musketball/M = new(locate(12, 12, 1))
	var/list/blade = K.coating_capacity()
	poison_check(blade && blade[1] == 6 && blade[2] == 3, "a knife takes a 6 unit coating for 3 hits")
	var/list/arrow = A.coating_capacity()
	poison_check(arrow && arrow[1] == 3 && arrow[2] == 1, "an arrow takes a 3 unit coating for one hit")
	var/list/dart = D.coating_capacity()
	poison_check(dart && dart[1] == 5, "a dart takes a 5 unit coating")
	poison_check(!M.coating_capacity(), "bullets cannot be coated")
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(12, 12, 1))
	B.reagents.add_reagent("cyanide", 20)
	poison_check(poison_coat_from_container(B, K, H) && !K.coating_id && B.reagents.get_reagent_amount("cyanide") == 20, "an unverified account cannot coat a blade")
	var/obj/item/weapon/reagent_containers/glass/beaker/W = new(locate(12, 12, 1))
	W.reagents.add_reagent("water", 20)
	poison_check(!poison_coat_from_container(W, K, H), "a container with no poison does not claim the click")
	K.apply_coating("cyanide", 6, 3, 30 MINUTES)
	poison_check(K.coating_active(), "a fresh coating is active")
	poison_check(!V.poison_coating_strike(K, H, 2) && K.coating_hits == 3, "a hit armour stopped delivers nothing")
	poison_check(!V.poison_coating_strike(K, H, 1) && K.coating_hits == 3, "a hit armour softened delivers nothing")
	V.poison_coating_strike(K, H, 0)
	poison_check(V.bloodstr.get_reagent_amount("cyanide") == 2 && K.coating_hits == 2 && K.coating_units == 4, "a clean cut delivers a third of the coating")
	V.poison_coating_strike(K, H, 0)
	V.poison_coating_strike(K, H, 0)
	poison_check(!K.coating_id && V.bloodstr.get_reagent_amount("cyanide") == 6, "three cuts spend the coating")
	K.apply_coating("cyanide", 6, 3, 30 MINUTES)
	K.coating_dries_at = world.realtime - 1
	poison_check(!V.poison_coating_strike(K, H, 0) && !K.coating_id, "a dried coating does nothing and is cleared")
	A.apply_coating("curare", 3, 1, 2 HOURS)
	poison_check(A.BB && A.BB.coating_id == "curare" && A.BB.coating_units == 3, "an arrow's coating reaches its projectile")
	A.BB.coating_id = null
	A.after_load()
	poison_check(A.BB.coating_id == "curare", "a saved arrow coating is restored to its projectile on load")
	qdel(B)
	qdel(W)
	qdel(K)
	qdel(A)
	qdel(D)
	qdel(M)
	qdel(H)
	qdel(V)

/proc/poison_food_checks()
	var/mob/living/human/poison_probe/H = new(locate(15, 15, 1))
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(15, 15, 1))
	B.reagents.add_reagent("cyanide", 10)
	var/obj/item/weapon/reagent_containers/glass/beaker/W = new(locate(15, 15, 1))
	W.reagents.add_reagent("water", 20)
	var/obj/item/weapon/reagent_containers/glass/beaker/E = new(locate(15, 15, 1))
	var/obj/item/weapon/reagent_containers/food/snacks/S = new(locate(15, 15, 1))
	S.reagents.add_reagent("nutriment", 3)
	poison_check(poison_target_is_food(W) && poison_target_is_food(S) && !poison_target_is_food(E), "water and food count as food or drink, an empty beaker does not")
	var/list/ids = murder_poisons_in(B.reagents)
	poison_check(ids.len == 1 && ids[1] == "cyanide", "cyanide counts as a poison for food")
	poison_check(poison_pour_check(W, S, H), "pouring water into food needs nothing")
	poison_check(poison_pour_check(B, E, H), "pouring poison into an empty beaker needs nothing")
	poison_check(!poison_pour_check(B, W, H), "an unverified account cannot pour poison into a drink")
	poison_check(!poison_pour_check(W, B, H), "an unverified account cannot pour a drink into poison")
	poison_check(poison_coat_from_container(B, S, H) && !S.reagents.has_reagent("cyanide"), "an unverified account cannot lace food")
	poison_check(!poison_coat_from_container(W, S, H), "water on food does not claim the click")
	approved_list_ready = TRUE
	approved_list = list("poisonprobe")
	H.ckey = "poisonprobe"
	poison_check(poison_pour_check(B, W, H) && findtext("[W.food_toxin_origin]", "cyanide poured in"), "a verified pour into a drink records the poisoner")
	poison_check(B.poison_smell_examine(H), "cyanide smells of bitter almonds up close")
	poison_check(!W.poison_smell_examine(H), "water does not smell of almonds")
	var/datum/reagents/arsenic_dose = new(10)
	arsenic_dose.add_reagent("arsenic", 5)
	poison_check(!H.poison_taste_notice(arsenic_dose), "arsenic is tasteless")
	var/datum/reagents/strych_dose = new(10)
	strych_dose.add_reagent("strychnine", 5)
	var/tasted = FALSE
	for (var/i in 1 to 20)
		if (H.poison_taste_notice(strych_dose))
			tasted = TRUE
			break
	poison_check(tasted, "strychnine tastes wrong")
	var/obj/item/weapon/reagent_containers/glass/beaker/L = new(locate(15, 15, 1))
	L.reagents.add_reagent("lead_acetate", 2)
	var/obj/item/weapon/material/kitchen/utensil/knife/fancy/silver/SK = new(locate(15, 15, 1))
	var/obj/item/weapon/material/kitchen/utensil/knife/K = new(locate(15, 15, 1))
	poison_check(silver_poison_test(SK, L, H), "silver darkens in sugar of lead")
	poison_check(!silver_poison_test(SK, W, H), "silver stays bright in water")
	poison_check(!silver_poison_test(K, L, H), "a steel knife shows nothing")
	L.flags &= ~OPENCONTAINER
	poison_check(!silver_poison_test(SK, L, H), "silver cannot test a sealed container")
	qdel(B)
	qdel(W)
	qdel(E)
	qdel(S)
	qdel(L)
	qdel(SK)
	qdel(K)
	qdel(H)

/proc/poison_treatment_checks()
	var/mob/living/human/poison_probe/H = new(locate(18, 18, 1))
	if (!H.bloodstr)
		H.bloodstr = new /datum/reagents/metabolism(1000, H, CHEM_BLOOD)
	if (!H.ingested)
		H.ingested = new /datum/reagents/metabolism(1000, H, CHEM_INGEST)
	H.bloodstr.add_reagent("strychnine", 5)
	var/list/signs = poison_sign_lines(null, H)
	poison_check(signs.len == 1 && findtext(signs[1], "arched back") && !findtext(signs[1], "strychnine"), "the handbook shows strychnine's signs without naming it")
	poison_check(poison_sign_text("snake_venom") && poison_sign_text("rat_poison") && !poison_sign_text("water"), "each poison has its own signs")
	poison_check(!poison_sedated(H), "no sedative yet")
	H.bloodstr.add_reagent("chloralhydrate", 1)
	poison_check(poison_sedated(H), "chloral hydrate sedates")
	H.bloodstr.clear_reagents()
	H.bloodstr.add_reagent("snake_venom", 8)
	var/datum/reagent/antivenom/AV = new
	AV.affect_blood(H, null, 1)
	poison_check(H.bloodstr.get_reagent_amount("snake_venom") == 4, "a unit of antivenom binds 4 units of venom")
	H.bloodstr.clear_reagents()
	H.bloodstr.add_reagent("rat_poison", 6)
	var/datum/reagent/vitamin_k/VK = new
	VK.affect_blood(H, null, 1)
	poison_check(H.bloodstr.get_reagent_amount("rat_poison") == 3, "a unit of vitamin K undoes 3 units of rat poison")
	H.bloodstr.clear_reagents()
	H.ingested.add_reagent("amatoxin", 4)
	milk_thistle_bind_amatoxin(H, 1)
	poison_check(H.ingested.get_reagent_amount("amatoxin") == 2, "milk thistle binds death cap poison")
	H.ingested.clear_reagents()
	var/obj/item/weapon/material/kitchen/utensil/knife/K = new(locate(18, 18, 1))
	K.apply_coating("curare", 6, 3, 30 MINUTES)
	var/list/residue = poison_residue_on(K)
	poison_check(residue.len == 1 && residue[1] == "Curare", "a coated knife carries curare residue")
	var/obj/item/weapon/forensics/swab/S = new(locate(18, 18, 1))
	poison_check(swab_poison_residue(S, K) && findtext(swab_poison_report(S), "Curare"), "a swab of the knife reports curare")
	var/obj/item/weapon/reagent_containers/glass/beaker/W = new(locate(18, 18, 1))
	W.reagents.add_reagent("water", 10)
	var/obj/item/weapon/forensics/swab/S2 = new(locate(18, 18, 1))
	poison_check(!swab_poison_residue(S2, W) && swab_poison_report(S2) == "", "clean water leaves no residue")
	qdel(K)
	qdel(S)
	qdel(S2)
	qdel(W)
	qdel(H)

/proc/poison_evidence_checks()
	var/obj/item/weapon/paper/P = new(locate(20, 20, 1))
	P.info = "<b>Blood test</b>: sample from Ann<br>Poisons found:<br>Strychnine: 4 units"
	justice_forensic_evidence(P, "blood test")
	poison_check(justice_evidence_valid(P.court_evidence) && P.court_evidence["kind"] == "blood test" && findtext(P.court_evidence["facts"], "Strychnine: 4 units"), "a blood test report is court evidence naming the poison")
	qdel(P)
