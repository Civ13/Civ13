// Crafting quality (crafting_quality.dm) on a synthetic 6x4x1 world.
/obj/map_metadata/crafting_quality_fixture/New()
	return
/proc/quality_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "crafting_quality_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf
/world/Topic(T, addr, master, key)
	return "Crafting quality fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "crafting_quality_result.txt")
	del(world)
	sleep(1)
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	map = new /obj/map_metadata/crafting_quality_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	var/mob/living/human/novice = new(locate(2,2,1))
	var/mob/living/human/master = new(locate(3,2,1))
	novice.setStat("crafting", 100)
	master.setStat("crafting", 300)
	var/novice_coeff = novice.getStatCoeff("crafting")
	var/master_coeff = master.getStatCoeff("crafting")
	quality_check(master_coeff > novice_coeff, "a 300 crafter has a higher coefficient ([master_coeff]) than a 100 one ([novice_coeff])")
	quality_check(abs(crafting_skill_factor(novice) - (0.9 + 0.1 * clamp(novice_coeff, 0.5, 2.5))) < 0.002, "skill factor follows the coefficient ([crafting_skill_factor(novice)])")
	quality_check(crafting_skill_factor(master) <= 1.1501 && crafting_skill_factor(master) > crafting_skill_factor(novice), "a master's factor is higher and capped ([crafting_skill_factor(master)])")
	quality_check(crafting_skill_factor(null) == 1, "anyone not human crafts at 1")

	// Rolls stay within the spread, and a masterwork only comes from a top crafter.
	var/novice_master = FALSE
	for(var/i in 1 to 200)
		var/list/roll = crafting_skill_roll(novice)
		quality_check(abs(roll[1] - crafting_skill_factor(novice)) <= 0.056 || (novice_coeff >= 1.75 && roll[2]), "a roll stays within 5% ([roll[1]])")
		if(roll[2]) novice_master = TRUE
	quality_check(novice_coeff >= 1.75 || !novice_master, "an ordinary crafter never rolls a masterwork")
	var/master_master = FALSE
	for(var/i in 1 to 400)
		var/list/roll = crafting_skill_roll(master)
		if(roll[2])
			master_master = TRUE
			quality_check(roll[1] >= crafting_skill_factor(master) + 0.04, "a masterwork roll is raised ([roll[1]])")
	quality_check(master_coeff < 1.75 || master_master, "a top crafter sometimes makes a masterwork")

	// A made weapon takes the maker's factor, mark and force.
	var/obj/item/weapon/material/kitchen/utensil/knife/plain = new(locate(1,1,1), "iron")
	var/obj/item/weapon/material/kitchen/utensil/knife/made = new(locate(1,1,1), "iron")
	var/factor = apply_maker_quality(master, made)
	quality_check(made.maker_quality == factor && abs(made.crafting_quality - factor) < 0.001, "the maker's factor sets quality ([made.crafting_quality] vs [factor])")
	quality_check(made.crafted_by == master.real_name, "the maker's name is recorded ([made.crafted_by])")
	quality_check(made.force == round(round(made.material.get_edge_damage() * made.force_divisor) * min(made.crafting_quality, 2)) || made.force == round(made.material.get_edge_damage() * made.force_divisor) * min(made.crafting_quality, 2), "force follows the new quality")
	quality_check(plain.crafting_quality == 1 && plain.maker_quality == 1 && !plain.crafted_by, "an uncrafted item stays at 1 with no maker")
	var/obj/item/stack/material/iron/sheets = new(locate(1,1,1), 5)
	apply_maker_quality(master, sheets)
	quality_check(!sheets.crafted_by && sheets.maker_quality == 1, "stacks take no maker's mark")

	// Good work wears more slowly; poor work faster.
	made.maker_quality = 1.1
	quality_check(abs(made.crafted_wear(12) - 10) < 0.001, "maker quality 1.1 wears 12 as 10 ([made.crafted_wear(12)])")
	made.maker_quality = 0.95
	quality_check(abs(made.crafted_wear(9) - 10) < 0.001, "maker quality 0.95 wears 9 as 10 ([made.crafted_wear(9)])")
	var/obj/item/weapon/material/kitchen/utensil/knife/worn = new(locate(1,1,1), "iron")
	worn.maxhealth = 100
	worn.health = 100
	worn.maker_quality = 1.25
	worn.apply_wear(15, WEAR_WORK)
	quality_check(abs(worn.health - 90) < 0.01, "apply_wear divides by the maker's quality (health [worn.health])")

	// Assembly averages the parts and nudges by the assembler at half strength.
	var/obj/item/weapon/material/kitchen/utensil/knife/part_a = new(locate(1,1,1), "iron")
	var/obj/item/weapon/material/kitchen/utensil/knife/part_b = new(locate(1,1,1), "iron")
	part_a.maker_quality = 1.2
	part_b.maker_quality = 1.0
	part_b.masterwork = TRUE
	var/obj/item/clothing/suit/armor/samurai/assembled = new(locate(1,1,1))
	var/assembler = apply_assembly_quality(novice, assembled, list(part_a, part_b))
	quality_check(abs(assembler - 1) <= 0.03, "an assembler's nudge is half a maker's roll ([assembler])")
	quality_check(abs(assembled.maker_quality - round(1.1 * assembler, 0.01)) < 0.001, "assembled maker quality is the parts' mean times the assembler ([assembled.maker_quality])")
	quality_check(assembled.masterwork && assembled.crafted_by == novice.real_name, "a masterwork part makes a masterwork piece, marked by its assembler")

	// Armour protection swings at most 10% either way.
	var/obj/item/clothing/suit/armor/samurai/fine = new(locate(1,1,1))
	var/obj/item/clothing/suit/armor/samurai/poor = new(locate(1,1,1))
	var/obj/item/clothing/suit/armor/samurai/great = new(locate(1,1,1))
	fine.crafting_quality = 1.2
	poor.crafting_quality = 0.8
	great.crafting_quality = 2
	quality_check(fine.armor_value(HIT_CUT) == 44 && poor.armor_value(HIT_CUT) == 36, "quality 1.2 / 0.8 samurai cut 44 / 36 ([fine.armor_value(HIT_CUT)] / [poor.armor_value(HIT_CUT)])")
	quality_check(great.armor_value(HIT_CUT) == 44, "the swing is capped at 10% ([great.armor_value(HIT_CUT)])")

	// A rating already above the family cap is never pulled down by good work.
	var/obj/item/clothing/head/helmet/modern/sovietfacehelmet/nomads/visor = new(locate(1,1,1))
	var/visor_base = visor.armor_value("arrow")
	visor.crafting_quality = 1.1
	quality_check(visor_base > 95 && visor.armor_value("arrow") >= visor_base, "good work keeps an above-cap rating ([visor_base] -> [visor.armor_value("arrow")])")

	// Quenching keeps the smith's factor.
	var/obj/structure/quench_tub/tub = new(locate(5,3,1))
	tub.water_store = tub.water_capacity
	var/obj/item/weapon/material/kitchen/utensil/knife/quenched = new(locate(1,1,1), "iron")
	quenched.maker_quality = 1.1
	quenched.crafting_quality = 1.1
	quality_check(tub.quench(quenched) && abs(quenched.crafting_quality - 1.32) < 0.001, "a skilled smith's quenched piece reaches 1.2 x 1.1 ([quenched.crafting_quality])")

	// Examine bands.
	quality_check(crafting_quality_band(1.2) == "Excellent" && crafting_quality_band(1, TRUE) == "Masterwork" && crafting_quality_band(0.9) == "Below Average", "examine bands")
	quality_check(crafting_quality_band(0.95) == "Below Average" && crafting_quality_band(0.9500005) == "Decent" && crafting_quality_band(1) == "Decent", "examine bands have no gaps")

	text2file("PASS: crafting quality follows the maker's skill", "crafting_quality_result.txt")
	del(world)
