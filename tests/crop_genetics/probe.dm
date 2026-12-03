// Native probe for crop genetics (code/modules/1713/crop_genetics.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/crop_genetics/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/cg_probe/New()
	return
/obj/structure/farming/plant/potato/cg_probe/New()
	return
/mob/living/human/cg_probe/New()
	return
/mob/living/human/cg_probe/update_icons()
	return

var/cg_failures = 0
var/cg_runtime_error = FALSE
/proc/cg_check(condition, label)
	if (!condition)
		cg_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	cg_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/cg_probe
		cg_stack_checks()
		cg_seed_collector_checks()
		cg_harvest_checks()
		cg_selection_checks()
		cg_trait_checks()
		cg_tray_checks()
		cg_save_checks()
		cg_landrace_checks()
		cg_cross_checks()
		cg_hardy_checks()
		cg_blight_checks()
		cg_hybrid_checks()
		cg_mutation_checks()
		cg_gm_checks()
		cg_gene_lab_checks()
	catch(var/exception/e)
		cg_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = cg_failures, "runtime_error" = cg_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/cg_clear(turf/T)
	for (var/atom/movable/A in T)
		qdel(A)

/proc/cg_seed_piles(turf/T)
	. = list()
	for (var/obj/item/stack/farming/seeds/S in T)
		if (!QDELETED(S))
			. += S

/proc/cg_stack_checks()
	var/turf/T = locate(2, 2, 1)
	var/obj/item/stack/farming/seeds/potato/plain = new(T, 5, FALSE)
	cg_check(crop_gene_total(plain) == 0 && !plain.strain_name && plain.name == initial(plain.name), "plain seed is an unnamed landrace")
	var/obj/item/stack/farming/seeds/potato/bred = new(T, 3, FALSE)
	bred.strain_name = "Ada's potato"
	bred.gene_yield = 2
	bred.update_strain_name()
	cg_check(findtext(bred.name, "Ada's potato"), "a strain's seed carries its name ([bred.name])")
	cg_check(!plain.stack_compatible(bred) && !bred.stack_compatible(plain), "a strain and a landrace are not compatible")
	cg_check(!bred.merge(plain) && plain.amount == 5 && bred.amount == 3, "a strain never merges into landrace seed")
	var/obj/item/stack/farming/seeds/potato/half = bred.split(1)
	cg_check(half && crop_genes_same(half, bred) && half.amount == 1 && bred.amount == 2, "a split stack keeps its strain")
	cg_check(half.stack_compatible(bred) && half.merge(bred) && bred.amount == 3, "seed of one strain merges")
	var/obj/item/stack/farming/seeds/potato/other = new(T, 1, FALSE)
	crop_genes_copy(bred, other)
	other.gene_vigour = 1
	cg_check(!other.stack_compatible(bred), "different traits do not merge")
	var/obj/item/stack/farming/seeds/potato/arrival = new(T, 1)
	cg_check(!QDELETED(arrival) || plain.amount == 6, "a new plain stack still joins plain seed on its tile")
	cg_check(bred.amount == 3, "a new plain stack leaves the strain pile alone")
	cg_clear(T)

/proc/cg_harvest_checks()
	var/turf/T = locate(4, 2, 1)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	var/obj/item/stack/farming/seeds/potato/seed = new(T, 2, FALSE)
	seed.strain_name = "Ada's potato"
	seed.gene_yield = 1
	seed.gene_resistance = 2
	seed.sow_genes(P)
	cg_check(crop_genes_same(P, seed), "sowing copies the seed's strain into the crop")
	qdel(seed)
	var/obj/item/stack/farming/seeds/potato/landrace = new(T, 4, FALSE)
	P.spawn_seeds(0)
	var/list/piles = cg_seed_piles(T)
	var/found_strain = FALSE
	for (var/obj/item/stack/farming/seeds/S in piles)
		if (S != landrace && crop_genes_same(S, P))
			found_strain = TRUE
	cg_check(found_strain && landrace.amount == 4, "harvest seed keeps the crop's strain and stays off the landrace pile")
	P.spawn_seeds(0)
	var/list/strain_piles = list()
	for (var/obj/item/stack/farming/seeds/S in cg_seed_piles(T))
		if (crop_genes_same(S, P))
			strain_piles += S
	// Seed piles do not auto-merge (can_stack is off), as before; by hand they do.
	var/obj/item/stack/farming/seeds/first = strain_piles.len == 2 ? strain_piles[1] : null
	var/obj/item/stack/farming/seeds/second = strain_piles.len == 2 ? strain_piles[2] : null
	cg_check(first && second && first.merge(second), "two harvests of one strain merge by hand")
	cg_clear(T)
	// Sowing through the farming path copies the strain too.
	var/obj/item/stack/farming/seeds/potato/sown = new(T, 1, FALSE)
	sown.strain_name = "Sown"
	sown.gene_hardiness = 1
	var/obj/structure/farming/plant/grown = sown.spawn_plant(T)
	cg_check(istype(grown) && grown.strain_name == "Sown" && grown.gene_hardiness == 1, "spawn_plant gives the crop the seed's strain")
	cg_clear(T)

/proc/cg_seed_collector_checks()
	var/turf/site = locate(14, 7, 1)
	var/mob/living/human/cg_probe/operator = new(site)
	var/obj/item/weapon/storage/seed_collector/collector = new(site)
	cg_check(operator.put_in_active_hand(collector), "the farmer holds the seed collector")
	var/obj/item/stack/farming/seeds/potato/plain = new(collector, 10, FALSE)
	var/obj/item/stack/farming/seeds/potato/named = new(site, 3, FALSE)
	named.strain_name = "Selected potato"
	named.gene_yield = 2
	named.update_strain_name()
	var/obj/item/stack/farming/seeds/potato/matching = new(site, 4, FALSE)

	usr = operator
	collector.attack_self(operator)
	usr = null
	cg_check(!QDELETED(named) && named.loc == collector && named.amount == 3 && named.gene_yield == 2, "the seed collector keeps a distinct strain in its own stack")
	cg_check(plain.amount == 14 && QDELETED(matching), "the seed collector still combines compatible seeds")

	collector.storage_slots = collector.contents.len
	var/obj/item/stack/farming/seeds/potato/other = new(site, 2, FALSE)
	other.strain_name = "Late potato"
	other.gene_hardiness = 2
	other.update_strain_name()
	usr = operator
	collector.attack_self(operator)
	usr = null
	cg_check(!QDELETED(other) && other.loc == site && other.amount == 2 && other.gene_hardiness == 2, "a full seed collector leaves an incompatible strain on the floor")
	cg_clear(site)

/proc/cg_selection_checks()
	var/turf/T = locate(6, 2, 1)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	var/raised = 0
	for (var/i = 1 to 400)
		if (crop_select_seed(P, null, 0, TRUE, FALSE, "potato"))
			raised++
	cg_check(raised == 8, "selection raises each trait to the cap of 2 and no further ([raised] raises)")
	cg_check(P.gene_yield == 2 && P.gene_vigour == 2 && P.gene_hardiness == 2 && P.gene_resistance == 2, "every trait reaches 2 by selection")
	cg_check(P.strain_name == "Common potato", "the first improvement names the strain ([P.strain_name])")
	cg_check(crop_gene_raise(P, 3) && crop_gene_total(P) == 9, "a higher cap allows another point")
	var/before = crop_gene_total(P)
	var/drifted = 0
	for (var/i = 1 to 400)
		if (crop_select_seed(P, null, 0, FALSE, TRUE, "potato"))
			drifted++
	cg_check(drifted > 0 && crop_gene_total(P) < before, "a starved crop loses traits ([before] -> [crop_gene_total(P)])")
	var/obj/structure/farming/plant/potato/cg_probe/Q = new(T)
	for (var/i = 1 to 200)
		crop_select_seed(Q, null, 0, FALSE, FALSE, "potato")
	cg_check(crop_gene_total(Q) == 0 && !Q.strain_name, "an ordinary crop neither gains nor loses")
	cg_check(crop_selection_cap(null) == 2, "selection without Advanced Agriculture caps at 2")
	cg_clear(T)

/proc/cg_trait_checks()
	var/turf/T = locate(8, 2, 1)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	cg_check(P.crop_gene_nutrition(30) == 30, "a landrace reads the soil as it is")
	cg_check(P.crop_gene_water_saved(25) == 0, "a landrace saves no water")
	var/resisted = 0
	for (var/i = 1 to 200)
		if (P.crop_gene_resists_pests())
			resisted++
	cg_check(resisted == 0, "a landrace never resists mice")
	cg_check(crop_gene_bonus_unit(0) == 0, "no yield trait, no extra crop")
	P.gene_vigour = 3
	P.gene_hardiness = 5
	P.gene_resistance = 5
	cg_check(P.crop_gene_nutrition(30) == 60, "vigour 3 reads poor soil 30 as 60")
	cg_check(P.crop_gene_nutrition(140) == P.max_plant_nutrition, "vigour never exceeds the crop's nutrition cap")
	cg_check(P.crop_gene_water_saved(25) == 10, "hardiness 5 saves 40% of 25 water")
	for (var/i = 1 to 400)
		if (P.crop_gene_resists_pests())
			resisted++
	cg_check(resisted > 220 && resisted < 380, "resistance 5 turns most mice away ([resisted]/400)")
	var/extra = 0
	for (var/i = 1 to 1000)
		extra += crop_gene_bonus_unit(5)
	cg_check(extra > 720 && extra < 880, "yield 5 adds a unit about 80% of the time ([extra]/1000)")
	cg_clear(T)

/proc/cg_tray_checks()
	var/turf/T = locate(10, 2, 1)
	var/obj/structure/hydroponics_tray/tray = new(T)
	tray.anchored = TRUE
	var/obj/item/stack/farming/seeds/potato/seed = new(T, 2, FALSE)
	seed.strain_name = "Tray potato"
	seed.gene_yield = 2
	cg_check(tray.plant_seed(null, seed), "a tray takes strain seed")
	cg_check(tray.strain_name == "Tray potato" && tray.gene_yield == 2, "the tray crop keeps the strain")
	tray.stage = 7
	cg_check(tray.ready() && tray.harvest(null, 1), "the tray harvests")
	var/kept = FALSE
	for (var/obj/item/stack/farming/seeds/potato/S in T)
		if (S != seed && S.strain_name == "Tray potato" && S.gene_yield >= 2)
			kept = TRUE
	cg_check(kept, "tray seed keeps the strain")
	cg_check(!tray.strain_name && crop_gene_total(tray) == 0, "an empty tray forgets the strain")
	cg_clear(T)

/proc/cg_save_checks()
	var/obj/item/stack/farming/seeds/potato/S = new(locate(1, 7, 1), 1, FALSE)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(locate(2, 7, 1))
	var/obj/structure/hydroponics_tray/tray = new(locate(3, 7, 1))
	var/saved = issaved(S.strain_name) && issaved(S.strain_named) && issaved(S.gene_yield) && issaved(S.gene_vigour) && issaved(S.gene_hardiness) && issaved(S.gene_resistance)
	saved = saved && issaved(P.strain_name) && issaved(P.strain_named) && issaved(P.gene_yield) && issaved(P.gene_vigour) && issaved(P.gene_hardiness) && issaved(P.gene_resistance)
	saved = saved && issaved(tray.strain_name) && issaved(tray.strain_named) && issaved(tray.gene_yield) && issaved(tray.gene_vigour) && issaved(tray.gene_hardiness) && issaved(tray.gene_resistance)
	cg_check(saved, "strain fields are saved fields on seeds, crops and trays")

/proc/cg_landrace_checks()
	var/turf/T = locate(5, 5, 1)
	var/old_id = map.ID
	map.ID = MAP_NOMADS_EARTH_EUROPE
	var/obj/item/stack/farming/seeds/wheat/W = new(T, 1, FALSE)
	cg_check(crop_land_landrace(W) && W.strain_name == "European wheat" && W.gene_yield == 1 && crop_gene_total(W) == 1, "wild seed in Europe is European wheat with yield 1")
	cg_check(findtext(W.name, "European wheat"), "the landrace shows in the seed's name ([W.name])")
	cg_check(!crop_land_landrace(W) && crop_gene_total(W) == 1, "a landrace is applied once")
	var/obj/item/stack/farming/seeds/wheat/bred = new(T, 1, FALSE)
	bred.strain_name = "Ada's wheat"
	bred.gene_vigour = 2
	cg_check(!crop_land_landrace(bred) && bred.strain_name == "Ada's wheat", "a bred strain keeps its own name")
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	map.ID = MAP_NOMADS_AMERICAS_SOUTH
	cg_check(crop_land_landrace(P) && P.strain_name == "Andean potato" && P.gene_yield == 1, "a wild crop in South America is an Andean potato")
	var/obj/item/stack/farming/seeds/herbs/H = new(T, 1, FALSE)
	cg_check(!crop_land_landrace(H), "herbs carry no landrace")
	map.ID = MAP_NOMADS_GAIA
	var/obj/item/stack/farming/seeds/wheat/G = new(T, 1, FALSE)
	cg_check(!crop_land_landrace(G) && !G.strain_name, "Gaia's wild seed stays common")
	map.ID = old_id
	cg_clear(T)

/proc/cg_cross_checks()
	var/turf/T = locate(7, 5, 1)
	var/obj/structure/farming/plant/potato/cg_probe/A = new(T)
	A.strain_name = "Tall"
	A.gene_yield = 3
	A.gene_vigour = 0
	A.stage = 4
	var/obj/structure/farming/plant/potato/cg_probe/B = new(locate(8, 5, 1))
	B.strain_name = "Tough"
	B.gene_resistance = 3
	B.stage = 4
	var/obj/item/pollinating_brush/brush = new(T)
	cg_check(brush.brush(A, null) && brush.pollen && brush.pollen[2] == "Tall", "the brush gathers a flowering crop's pollen")
	A.stage = 8
	cg_check(!A.crop_flowering(), "a ripe crop is not in flower")
	B.pollen = brush.pollen.Copy()
	cg_check(B.crop_genetics_harvest(null, 0) == "cross" && !B.pollen, "a dusted crop's harvest is a cross")
	cg_check((B.gene_yield == 0 || B.gene_yield == 3) && (B.gene_resistance == 0 || B.gene_resistance == 3), "each trait comes from one parent ([B.gene_yield], [B.gene_resistance])")
	cg_check(B.strain_name == "Tough x Tall" && !B.strain_named, "the cross is named for both parents and can be renamed")
	var/both = 0
	for (var/i = 1 to 300)
		var/obj/structure/farming/plant/potato/cg_probe/C = new(T)
		C.gene_yield = 3
		C.gene_resistance = 3
		C.pollen = list("potato", "Tall", 3, 0, 0, 3)
		C.crop_cross(null)
		if (C.gene_yield == 4)
			both++
		cg_check(C.gene_yield <= 4, "a cross never goes past 4") 
		qdel(C)
	cg_check(both > 20 && both < 110, "a trait both parents share sometimes rises by one ([both]/300)")
	var/obj/structure/farming/plant/wheat/W = new /obj/structure/farming/plant/wheat(T)
	W.pollen = list("potato", "Tall", 3, 0, 0, 0)
	W.crop_cross(null)
	cg_check(W.gene_yield == 0 && !W.pollen, "pollen of another crop does nothing")
	cg_clear(T)
	cg_clear(locate(8, 5, 1))

/proc/cg_hardy_checks()
	var/obj/structure/farming/plant/potato/cg_probe/P = new(locate(9, 5, 1))
	var/obj/item/stack/farming/seeds/potato/S = new(P.loc, 1, FALSE)
	S.gene_hardiness = 4
	var/list/before = P.seasons.Copy()
	S.sow_genes(P)
	cg_check(P.seasons.len == before.len + 1 || before.len >= 4, "hardiness 4 adds one season ([jointext(before, ",")] -> [jointext(P.seasons, ",")])")
	cg_check(P.winter_hardy, "hardiness 4 makes the crop frost-hardy")
	var/obj/structure/farming/plant/potato/cg_probe/Q = new(locate(9, 6, 1))
	var/list/q_before = Q.seasons.Copy()
	var/obj/item/stack/farming/seeds/potato/S2 = new(Q.loc, 1, FALSE)
	S2.gene_hardiness = 3
	S2.sow_genes(Q)
	cg_check(Q.seasons.len == q_before.len, "hardiness 3 keeps the crop's seasons")
	cg_clear(locate(9, 5, 1))
	cg_clear(locate(9, 6, 1))

/proc/cg_blight_checks()
	var/list/row = list()
	for (var/x = 2 to 6)
		var/obj/structure/farming/plant/potato/cg_probe/P = new(locate(x, 3, 1))
		P.stage = 4
		row += P
	var/obj/structure/farming/plant/potato/cg_probe/other = row[4]
	other.strain_name = "Other"
	other.gene_vigour = 1
	var/obj/structure/farming/plant/potato/cg_probe/first = row[1]
	cg_check(first.crop_blight_infect() && first.blighted && first.color, "a crop can catch blight")
	cg_check(first.crop_blight_step() && first.blight_steps == 1 && first.stage == 3, "blight holds the crop back")
	var/obj/structure/farming/plant/potato/cg_probe/second = row[2]
	cg_check(second.blighted, "blight passes to the same strain beside it")
	second.crop_blight_step()
	var/obj/structure/farming/plant/potato/cg_probe/third = row[3]
	third.crop_blight_step()
	cg_check(third.blighted, "blight runs down a row of one strain")
	third.crop_blight_step()
	cg_check(!other.blighted, "another strain stops the blight")
	first.crop_blight_step()
	first.crop_blight_step()
	cg_check(first.stage > first.readyStageMax, "a blighted crop dies after [3] steps")
	var/datum/reagents/R = new(20)
	R.add_reagent("bordeaux_mixture", 10)
	var/used = crop_bordeaux_treat_turf(get_turf(second), R)
	cg_check(used == 2 && !second.blighted && second.blight_proof, "Bordeaux mixture cures the blight")
	cg_check(!second.crop_blight_infect(), "a sprayed crop cannot catch blight")
	cg_check(crop_bordeaux_treat_turf(get_turf(second), R) == 0, "a sprayed crop takes no second dose")
	var/obj/structure/farming/plant/potato/cg_probe/tough = new(locate(9, 3, 1))
	tough.stage = 4
	tough.gene_resistance = 2
	var/caught = 0
	for (var/i = 1 to 20000)
		tough.crop_blight_step()
		if (tough.blighted)
			caught++
			break
	cg_check(!caught, "resistance 2 never catches blight by itself")
	for (var/x = 2 to 6)
		cg_clear(locate(x, 3, 1))
	cg_clear(locate(9, 3, 1))

/proc/cg_hybrid_checks()
	var/turf/T = locate(10, 5, 1)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	P.strain_name = "Tough"
	P.gene_resistance = 3
	P.gene_yield = 1
	P.strain_purity = 3
	P.pollen = list("potato", "Tall", 3, 0, 0, 0, 3, TRUE)
	cg_check(P.crop_genetics_harvest(null, 0) == "hybrid", "two pure lines cross into a hybrid")
	cg_check(P.strain_hybrid && P.gene_yield == 4 && P.gene_resistance == 4 && P.gene_vigour == 1, "an F1 takes the better parent plus one ([P.gene_yield], [P.gene_resistance], [P.gene_vigour])")
	cg_check(P.strain_name == "Tough x Tall F1" && P.strain_purity == 0, "the hybrid is named F1 ([P.strain_name])")
	var/obj/item/stack/farming/seeds/potato/S = crop_spawn_seeds(/obj/item/stack/farming/seeds/potato, T, 2, P)
	cg_check(istype(S) && S.strain_hybrid && S.gene_yield == 4, "F1 seed keeps the hybrid's traits")
	cg_check(P.crop_genetics_harvest(null, 0) == "segregated", "an F1 crop's own harvest segregates")
	cg_check(!P.strain_hybrid && P.gene_yield >= 2 && P.gene_yield <= 3 && P.strain_name == "Tough x Tall F2", "saved F1 seed is poorer ([P.gene_yield], [P.strain_name])")
	var/obj/structure/farming/plant/potato/cg_probe/Q = new(T)
	Q.strain_name = "Tough"
	Q.gene_resistance = 3
	Q.strain_purity = 1
	Q.pollen = list("potato", "Tall", 3, 0, 0, 0, 3, TRUE)
	Q.crop_genetics_harvest(null, 0)
	cg_check(!Q.strain_hybrid && Q.gene_yield <= 4, "an impure mother gives an ordinary cross")
	var/obj/structure/farming/plant/potato/cg_probe/R = new(T)
	R.strain_name = "Tough"
	R.strain_purity = 3
	R.pollen = list("potato", "Tall", 3, 0, 0, 0, 3, FALSE)
	R.crop_genetics_harvest(null, 0)
	cg_check(!R.strain_hybrid, "a brusher without Hybrid Seed makes an ordinary cross")
	var/obj/structure/farming/plant/potato/cg_probe/K = new(T)
	K.strain_name = "Kept"
	for (var/i = 1 to 5)
		crop_keep_pure(K)
	cg_check(K.strain_purity == 3, "a strain kept pure reaches a pure line and stops ([K.strain_purity])")
	var/obj/structure/farming/plant/potato/cg_probe/L = new(T)
	crop_keep_pure(L)
	cg_check(L.strain_purity == 0, "a landrace has no line to keep pure")
	cg_clear(T)

/proc/cg_mutation_checks()
	var/turf/T = locate(11, 5, 1)
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	var/obj/item/stack/farming/seeds/potato/S = new(T, 1, FALSE)
	S.radiation = 6
	S.sow_genes(P)
	cg_check(P.radiation == 6, "irradiated seed carries its radiation into the crop")
	var/obj/item/stack/farming/seeds/potato/F = new(T, 2, FALSE)
	var/obj/item/stack/farming/seeds/potato/G = new(T, 2, FALSE)
	F.rad_act(100)
	cg_check(F.radiation == 7, "seed soaks up radiation but never enough to burn its crop ([F.radiation])")
	cg_check(!F.stack_compatible(G), "irradiated seed does not merge with plain seed")
	var/obj/item/stack/farming/seeds/potato/H = F.split(1)
	cg_check(H && H.radiation == 7, "split irradiated seed stays irradiated")
	cg_check(P.crop_genetics_harvest(null, 0) != "mutant", "nobody without Mutation Breeding mutates a crop")
	var/sterile = 0
	var/changed = 0
	for (var/i = 1 to 300)
		var/obj/structure/farming/plant/potato/cg_probe/M = new(T)
		M.gene_yield = 2
		M.gene_vigour = 2
		M.gene_hardiness = 2
		M.gene_resistance = 2
		var/result = M.crop_mutate(null)
		if (result == "sterile")
			sterile++
			cg_check(!crop_spawn_seeds(/obj/item/stack/farming/seeds/potato, T, 2, M), "a sterile harvest sets no seed")
		else
			if (crop_gene_total(M) != 8)
				changed++
			cg_check(M.gene_yield >= 0 && M.gene_yield <= 4 && findtext(M.strain_name, "mutant"), "a mutant stays within 2 of its parent")
		qdel(M)
	cg_check(sterile > 20 && sterile < 80, "about one irradiated harvest in seven is sterile ([sterile]/300)")
	cg_check(changed > 150, "most mutants differ from their parent ([changed])")
	cg_clear(T)

/proc/cg_gm_checks()
	var/turf/T = locate(12, 5, 1)
	var/obj/item/stack/farming/seeds/potato/S = new(T, 3, FALSE)
	var/obj/item/stack/farming/seeds/potato/one = gene_insert(S, "pest toxin", null)
	cg_check(one && one != S && one.amount == 1 && S.amount == 2, "the gene gun changes one seed of a pile")
	cg_check((one.gene_flags & GM_BT) && one.strain_name == "common potato Bt" && !S.gene_flags, "the engineered seed is named for its gene ([one.strain_name])")
	cg_check(!one.stack_compatible(S), "engineered seed does not merge with plain seed")
	var/obj/structure/farming/plant/potato/cg_probe/P = new(T)
	one.sow_genes(P)
	cg_check(P.gene_flags & GM_BT, "the crop keeps the seed's gene")
	cg_check(P.crop_gene_resists_pests() && !P.crop_blight_infect(), "a pest-toxin crop resists mice and blight")
	var/obj/item/stack/farming/seeds/potato/saved = crop_spawn_seeds(/obj/item/stack/farming/seeds/potato, T, 2, P)
	cg_check(saved && (saved.gene_flags & GM_BT), "its own saved seed keeps the gene")
	cg_check(findtext(jointext(crop_strain_lines(P, 1), " "), "pest toxin"), "the crop reads as engineered")
	var/obj/structure/farming/plant/potato/cg_probe/D = new(T)
	D.gene_flags = GM_DROUGHT
	cg_check(D.crop_gene_water_saved(25) == 10, "drought tolerance saves water like hardiness 5")
	var/obj/structure/farming/plant/potato/cg_probe/C = new(T)
	var/list/before = C.biomes.Copy()
	var/obj/item/stack/farming/seeds/potato/cs = new(T, 1, FALSE)
	cs.gene_flags = GM_COLD
	cs.sow_genes(C)
	cg_check(C.biomes.len == before.len + 1 || before.len >= 8 || (("temperate" in before) && ("taiga" in before) && ("tundra" in before)), "cold tolerance adds one colder biome")
	var/obj/structure/farming/plant/potato/cg_probe/V = new(T)
	V.gene_flags = GM_VITAMIN
	var/obj/item/weapon/reagent_containers/food/snacks/grown/old = new /obj/item/weapon/reagent_containers/food/snacks/grown/apple(T)
	V.crop_genetics_harvest(null, 0)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/fresh = new /obj/item/weapon/reagent_containers/food/snacks/grown/apple(T)
	var/old_volume = old.reagents.total_volume
	var/fresh_volume = fresh.reagents.total_volume
	cg_check(V.crop_gm_enrich_produce() == 1 && fresh.reagents.total_volume == fresh_volume + 1 && old.reagents.total_volume == old_volume, "vitamin enrichment reaches only this harvest's produce")
	var/flowed = 0
	for (var/i = 1 to 200)
		var/obj/structure/farming/plant/potato/cg_probe/X = new(T)
		X.pollen = list("potato", "Engineered", 0, 0, 0, 0, 0, FALSE, GM_HERBICIDE)
		X.crop_cross(null)
		if (X.gene_flags & GM_HERBICIDE)
			flowed++
		qdel(X)
	cg_check(flowed > 60 && flowed < 140, "a cross takes the pollen parent's gene half the time ([flowed]/200)")
	cg_clear(T)

/proc/cg_gene_lab_checks()
	var/turf/T = locate(13, 5, 1)
	cg_check(gene_donor_traits(new /obj/item/stack/farming/seeds/agave(T, 1, FALSE))[1] == "drought tolerance", "agave seed gives drought tolerance")
	cg_check(gene_donor_traits(new /obj/item/stack/farming/seeds/carrot(T, 1, FALSE))[1] == "vitamin enrichment", "carrot seed gives vitamin enrichment")
	cg_check(gene_donor_traits(new /obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer(T)).len == 2, "compost offers two soil bacterium genes")
	cg_check(!gene_donor_traits(new /obj/item/stack/farming/seeds/banana(T, 1, FALSE)).len, "banana seed gives nothing")
	var/obj/structure/gene_lab/L = new(T)
	L.cartridges = 1
	var/obj/item/stack/farming/seeds/agave/A = new(T, 2, FALSE)
	var/obj/item/gene_cartridge/C = L.finish_cartridge(A, "drought tolerance", null)
	cg_check(C && C.trait == "drought tolerance" && C.icon_state == "gene_cartridge" && L.cartridges == 0 && A.amount == 1, "the bench uses one donor and fills one cartridge")
	var/obj/item/gene_gun/G = new(T)
	G.loaded = C
	C.forceMove(G)
	var/obj/item/stack/farming/seeds/wheat/W = new(T, 4, FALSE)
	cg_check(!G.fire_at(W, null, FALSE) && !G.loaded && W.amount == 4 && !W.gene_flags, "a miss spends the cartridge and spares the seed")
	var/obj/item/gene_cartridge/C2 = new(T)
	C2.fill("herbicide tolerance")
	G.loaded = C2
	var/obj/item/stack/farming/seeds/wheat/hit = G.fire_at(W, null, TRUE)
	cg_check(hit && (hit.gene_flags & GM_HERBICIDE) && W.amount == 3, "a hit changes one seed")
	var/obj/item/gene_cartridge/F = new(T)
	F.fill("fast-growing fish")
	G.loaded = F
	cg_check(!G.fire_at(W, null, TRUE) && G.loaded == F, "a fish gene will not go into seed")
	var/obj/structure/fish_pen/pen = new(T)
	pen.stock = 3
	cg_check(G.fire_at(pen, null, TRUE) == pen && pen.fast_fish && pen.fish_breed_step() == 2, "a fish gene speeds a stocked pen's breeding")
	var/obj/item/stack/farming/seeds/potato/E = new(T, 2, FALSE)
	var/obj/item/stack/farming/seeds/potato/edited = L.finish_edit(E, "yield", null)
	cg_check(edited && edited.gene_yield == 1 && E.gene_yield == 0 && E.amount == 1, "gene editing raises one trait of one seed")
	cg_clear(T)
	var/turf/field = locate(14, 5, 1)
	var/obj/structure/farming/plant/potato/cg_probe/plain = new(field)
	plain.stage = 4
	var/obj/structure/farming/plant/potato/cg_probe/tolerant = new(field)
	tolerant.stage = 4
	tolerant.gene_flags = GM_HERBICIDE
	var/datum/reagents/R = new(20)
	R.add_reagent("glyphosate", 10)
	var/used = glyphosate_treat_turf(field, R)
	cg_check(used == 2, "a dose of broad-spectrum herbicide is spent ([used])")
	cg_check(plain.stage > plain.readyStageMax, "broad-spectrum herbicide kills a sown crop ([plain.stage])")
	cg_check(tolerant.stage == 4, "a tolerant crop survives it ([tolerant.stage])")
	cg_clear(field)
