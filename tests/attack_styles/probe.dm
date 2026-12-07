// Attack styles (attack_styles.dm) on a synthetic 6x4x1 world.
/obj/map_metadata/attack_styles_fixture/New()
	return
/proc/style_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "attack_styles_result.txt")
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
	return "Attack styles fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "attack_styles_result.txt")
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
	map = new /obj/map_metadata/attack_styles_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Craft needs: leather lamellar from leather lames, metal from any metal lames, both laced.

	var/turf/T = locate(3,2,1)
	// Swords: the chosen style decides the kind of hit and costs force.
	var/obj/item/weapon/material/sword/sword = new(T)
	style_check(sword.get_hit_kind() == HIT_CUT && sword.attack_style_force_factor() == 1, "a sword swings to cut at full force")
	sword.apply_attack_style(STAB)
	style_check(sword.get_hit_kind() == HIT_PIERCE && sword.attack_style_force_factor() == 0.85, "a thrust pierces for 15% less")
	sword.apply_attack_style(BASH)
	style_check(sword.get_hit_kind() == HIT_BLUNT && sword.attack_style_force_factor() == 0.7, "a bash bludgeons for 30% less")
	var/obj/item/weapon/material/sword/rapier/rapier = new(T)
	rapier.apply_attack_style(BASH)
	style_check(rapier.get_hit_kind() == HIT_BLUNT, "even a rapier can bash with its hilt")

	// Polearms switch too; single-style weapons keep their blow.
	var/obj/item/weapon/material/spear/halberd/halberd = new(T)
	style_check(halberd.get_hit_kind() == HIT_CUT && (STAB in halberd.attack_style_options()), "a halberd swings and can thrust")
	var/mob/living/human/H = new(T)
	halberd.cycle_attack_style(H)
	style_check(halberd.get_hit_kind() == HIT_PIERCE, "Change attack style moves a halberd to a thrust")
	var/obj/item/weapon/material/spear/spear = new(T)
	style_check(!spear.attack_style_options() && spear.attack_style_force_factor() == 1 && spear.get_hit_kind() == HIT_PIERCE, "a plain spear only thrusts")

	// Measured stance: against mail it leaves the swing for a thrust or bash.
	var/mob/living/human/target = new(locate(4,2,1))
	target.equip_to_slot_or_del(new /obj/item/clothing/suit/armor/medieval/chainmail(target), slot_wear_suit)
	var/obj/item/weapon/material/sword/longsword = new(T)
	style_check(longsword.measured_attack_style(H, target, "chest") && longsword.current_attack_style() != SLASH, "Measured leaves the swing against mail")
	var/mob/living/human/bare = new(locate(5,2,1))
	var/obj/item/weapon/material/sword/second = new(T)
	style_check(!second.measured_attack_style(H, bare, "chest") && second.current_attack_style() == SLASH, "against no armour Measured keeps the full-force swing")

	text2file("PASS: attack styles change the kind of hit and cost force", "attack_styles_result.txt")
	del(world)
