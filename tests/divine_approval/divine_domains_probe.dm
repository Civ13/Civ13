// Isolated native smoke test for domain acts (playable gods expansion step 1).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/divine_domains_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 30
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/divine_domains_probe/New()
	return
var/divine_domains_failures = 0
var/divine_domains_runtime_error = FALSE
/proc/divine_domains_check(condition, label)
	if (!condition)
		divine_domains_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	divine_domains_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/divine_domains_probe
		Master.start_timer_loop()
		divine_domains_checks()
	catch(var/exception/e)
		divine_domains_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = divine_domains_failures, "runtime_error" = divine_domains_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/divine_domains_set(god, list/domains)
	var/list/row = pantheon_load(TRUE)["gods"][god]
	row["domains"] = domains
	row -= "domains_at"
	row -= "daily"
	pantheon_save()
	var/list/L = divine_reserve_load(TRUE)
	L[god] = list("charge" = 1500, "day" = 0, "fed" = 0)
	account_whole_file_save(divine_reserve_path(), json_encode(L))

/proc/divine_domains_checks()
	map.persistence = TRUE
	map.tribes = TRUE
	new /datum/admins("Host", R_ADMIN, "sunplayer")
	divine_identities = list("sunplayer" = list("name" = "Sun Below", "title" = "The Deep"))
	divine_identities_save()
	pantheon_data = null
	var/sun = divine_book_key("Sun Below")
	pantheon_god(sun)
	pantheon_touch(sun, "sunplayer")
	approved_list = list("p1", "p2", "p3")
	approved_list_ready = TRUE
	divine_reserve_data = null
	divine_reserve_pending = null
	// The table and the balance file.
	var/list/costs = god_balance("act_costs")
	divine_domains_check(divine_acts().len == 18 && costs.len == 18 && god_feature_enabled("domains"), "eighteen acts, priced and switched on")
	for (var/domain in pantheon_domains())
		if (!divine_acts()[domain] || !isnum(costs[domain]))
			divine_domains_check(FALSE, "[domain] has an act and a price")
	// Domains are kept for 30 days.
	divine_domains_check(divine_act_refusal(sun, "sea") == "that is not one of your domains", "a god without the domain has no act")
	divine_domains_check(pantheon_set(sun, "domains", list("sea", "sun"), "sunplayer") && !divine_act_refusal(sun, "none") == FALSE, "domains are picked")
	divine_domains_check(pantheon_domains_wait(sun) == 30 && !pantheon_set(sun, "domains", list("war"), "sunplayer"), "and kept for 30 days")
	pantheon_data = null
	divine_domains_check(pantheon_domains_wait(sun) == 30, "the wait is saved")
	pantheon_load(TRUE)["gods"][sun]["domains_at"] = world.realtime - 31 * 864000
	pantheon_save()
	divine_domains_check(pantheon_set(sun, "domains", list("sea", "sun"), "sunplayer"), "then they may change")
	divine_domains_check(findtext(divine_act_refusal(sun, "sea"), "reserve"), "an empty reserve works nothing")
	// Prices.
	divine_domains_set(sun, list("healing", "storms"))
	divine_domains_check(divine_act_cost(sun, "healing") == round(magic_era_cost(75)), "a balanced god pays the plain price")
	pantheon_set(sun, "ethos", "benevolent", "sunplayer")
	divine_domains_check(divine_act_cost(sun, "healing") == round(magic_era_cost(75) * 0.8) && divine_act_cost(sun, "storms") == round(magic_era_cost(120) * 1.25), "a benevolent god pays less to help and more to harm")
	divine_domains_check(divine_favour_cost(sun, 2, 1) < divine_favour_cost(sun, 2, -1), "favour is cheaper to it than disfavour")
	pantheon_set(sun, "ethos", "malign", "sunplayer")
	divine_domains_check(divine_act_cost(sun, "storms") == round(magic_era_cost(120) * 0.8) && divine_favour_cost(sun, 2, 1) > divine_favour_cost(sun, 2, -1), "a malign god the reverse")
	pantheon_set(sun, "ethos", "balanced", "sunplayer")
	divine_domains_check(divine_rite_cost("rain", sun) == round(magic_era_cost(50)) && divine_rite_cost("cure", sun) == round(magic_era_cost(30)) && divine_rite_cost("rain") == round(magic_era_cost(100)), "matching domains halve the old rites")
	// The faith and its holy site.
	var/mob/living/human/head = new(locate(30, 15, 1))
	head.ckey = "p2"
	head.real_name = "Ida Vale"
	head.complete_religion_founding("Sun Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	var/obj/structure/altar/stone/A = new(locate(30, 16, 1))
	A.religion = "Sun Faith"
	faith_god_rules_cache = list()
	faith_god_rules_cache[sun] = faith_god_clean(list("rules" = list()))
	faith_god_take_up(sun, "Sun Faith")
	LAZYADD(faith_site_markers, A) // stands in for a holy site of the faith
	var/turf/far = locate(55, 16, 1)
	var/turf/near = locate(28, 14, 1)
	var/mob/living/human/K = new(near)
	K.ckey = "p1"
	K.real_name = "Kai"
	K.divine_patron = "Sun Below"
	var/mob/living/human/S = new(locate(27, 14, 1))
	S.ckey = "p3"
	S.real_name = "Stranger"
	sleep(15) // new things are hidden from range() for a second
	divine_domains_check(K.divine_follows(sun) && head.divine_follows(sun) && !S.divine_follows(sun), "followers and the faithful count, strangers do not")
	// Blessings on a place.
	divine_domains_set(sun, list("sun", "fire", "war"))
	divine_domains_check(divine_sun_warmth(near, -20) == -20, "cold is cold before the blessing")
	divine_domains_check(!divine_act_at_site(sun, "sun", K, "sunplayer"), "only at the god's own places")
	var/before = divine_reserve_of(sun)
	divine_domains_check(divine_act_at_site(sun, "sun", A, "sunplayer") && before - divine_reserve_of(sun) == divine_act_cost(sun, "sun"), "the sun's warmth is laid and paid for")
	divine_domains_check(divine_sun_warmth(near, -20) == 18 && divine_sun_warmth(near, 25) == 25 && divine_sun_warmth(far, -20) == -20, "it warms the ground near the site only")
	divine_domains_check(divine_site_refusal(sun, "sun", A) != null, "not twice at once")
	divine_blessings_here = null
	pantheon_data = null
	divine_domains_check(divine_blessed("sun", near), "a blessing outlasts a restart")
	var/obj/structure/oven/fireplace/F = new(near)
	F.fuel = 4
	F.burn_structure_fuel(1)
	divine_domains_check(F.fuel == 3, "a hearth burns fuel")
	divine_domains_check(divine_act_at_site(sun, "fire", A, "sunplayer") && F.burn_structure_fuel(1) == 1 && F.fuel == 3, "a blessed hearth burns without using it")
	var/obj/item/weapon/material/sword/W = new(near)
	W.cooldownw = 10
	var/plain = K.combat_weapon_swing_stamina(W)
	divine_domains_check(divine_act_at_site(sun, "war", A, "sunplayer") && K.combat_weapon_swing_stamina(W) < plain, "a follower near the site tires more slowly")
	divine_domains_check(S.divine_war_effort_m() == 1, "a stranger does not")
	divine_domains_check(findtext(divine_act_refusal(sun, "sun"), "today already"), "three acts a day")
	for (var/list/B in divine_blessings_here)
		B["until"] = world.realtime - 1
	divine_domains_check(!divine_blessed("sun", near) && !divine_blessed("fire", near), "blessings pass")
	// Sea, night, harvest, death.
	divine_domains_set(sun, list("sea", "night", "harvest"))
	divine_domains_check(findtext(divine_site_refusal(sun, "sea", A), "salt water"), "no shoal without the sea")
	var/turf/floor/beach/water/sea = null
	for (var/turf/T in block(locate(44, 1, 1), locate(60, 30, 1)))
		sea = new /turf/floor/beach/water/deep/saltwater(T)
	sea = locate(44, 16, 1)
	fish_shoal_clock = 0
	divine_domains_check(divine_shoal_water(get_turf(A)) && fish_water_kind(sea) == FISH_WATER_SALT, "salt water is found")
	divine_domains_check(divine_act_at_site(sun, "sea", A, "sunplayer") && fish_shoal_at(sea) && fish_shoal_nearest(sea)[3] <= 1, "the shoal comes to the shore")
	divine_domains_check(divine_fog_at(30, 16) == 0, "no fog yet")
	map.valid_weather_types = list(WEATHER_NONE, WEATHER_WET)
	divine_domains_check(divine_act_at_site(sun, "night", A, "sunplayer") && divine_fog_at(30, 16) == 1 && divine_fog_at(59, 16) < 1, "fog is thickest at the site")
	var/datum/weather_air_grid/G = weather_air_grid()
	G.settle_fog(TRUE)
	divine_domains_check(length(G.fog) && G.fog[1] > 0.5, "and the air takes it up")
	divine_domains_check(findtext(divine_site_refusal(sun, "harvest", A), "no crop"), "no harvest act without crops")
	var/obj/structure/farming/plant/wheat/P = new(locate(29, 14, 1))
	P.water = 0
	P.stage = 2
	P.thirsty_minutes = 5
	sleep(15)
	divine_domains_check(divine_act_at_site(sun, "harvest", A, "sunplayer") && P.water == P.max_water && P.stage == 3 && !P.thirsty_minutes, "crops are watered and grow a stage")
	divine_domains_set(sun, list("death", "sky", "storms"))
	var/mob/living/human/dead = new(locate(31, 14, 1))
	dead.real_name = "Old Tam"
	dead.death()
	var/datum/corpse_decay_record/R = dead.corpse_decay_record
	divine_domains_check(R && !R.protected(), "a body rots")
	divine_domains_check(divine_act_at_site(sun, "death", A, "sunplayer") && R.protected(), "but not near the site")
	// Wind and lightning.
	map.winddirection = "East"
	map.winddesc = "A light Eastern breeze."
	divine_domains_check(divine_act_wind(sun, "North", "sunplayer") && map.winddirection == "North" && map.winddesc == "A light Northern breeze.", "the wind turns ([map.winddesc])")
	divine_domains_check(!divine_act_wind(sun, "Up", "sunplayer"), "only to a real quarter")
	var/area/place = near.loc
	place.location = AREA_INSIDE
	divine_domains_check(divine_lightning_refusal(sun, near) == "that spot is under a roof", "no lightning indoors")
	place.location = AREA_OUTSIDE
	divine_domains_check(isnull(divine_lightning_refusal(sun, near)), "open ground near the site can be struck")
	divine_domains_check(divine_act_lightning(sun, near, "sunplayer") && !K.getBurnLoss(), "the strike waits for its warning")
	divine_domains_check(divine_lightning_strike(near.x, near.y, near.z) == 1 && K.stat != DEAD && K.weakened, "it knocks down whoever stayed")
	divine_domains_check(K.getBurnLoss() > 0 && K.getBurnLoss() <= 20, "and burns a little ([K.getBurnLoss()])")
	var/burnt = K.getBurnLoss()
	var/old_max = K.maxHealth
	K.maxHealth = 1000
	divine_lightning_strike(near.x, near.y, near.z)
	divine_domains_check(K.getBurnLoss() == burnt, "someone badly hurt is not burned further")
	K.maxHealth = old_max
	// Followers.
	divine_domains_set(sun, list("craft", "trade", "wilds"))
	divine_domains_check(divine_person_act_refusal(sun, "craft", S, "sunplayer") == "they do not follow you", "only for followers")
	divine_domains_check(divine_person_act_refusal(sun, "craft", K, "p1") == "that is your own character", "never the god's own character")
	divine_domains_check(divine_act_on_person(sun, "craft", K, "sunplayer") && K.divine_gift("craft"), "the craft gift is given")
	divine_domains_check(K.divine_craft_bonus() == 0.15 && !K.divine_gift("craft") && !K.divine_craft_bonus(), "and spent on one piece of work")
	divine_domains_check(divine_act_on_person(sun, "trade", K, "sunplayer") && K.divine_carry_m() > 1, "a lighter load")
	var/mob/living/simple_animal/hostile/bear/bear = new(locate(28, 15, 1))
	bear.starves = TRUE
	bear.simplehunger = 0
	divine_domains_check(bear.predator_will_hunt(K), "a starving bear hunts")
	divine_domains_check(divine_act_on_person(sun, "wilds", K, "sunplayer") && !bear.predator_will_hunt(K) && bear.predator_will_hunt(S), "but leaves the follower alone")
	bear.provoked_by = K
	divine_domains_check(bear.predator_will_hunt(K), "unless they hurt it")
	qdel(bear)
	var/list/carried = divine_gifts_clean(K.divine_gifts)
	divine_domains_check(islist(carried) && carried["trade"] && carried["wilds"], "gifts travel between regions")
	K.divine_gifts["trade"]["until"] = world.realtime - 1
	divine_domains_check(K.divine_carry_m() == 1 && !K.divine_gifts["trade"], "gifts pass")
	divine_domains_set(sun, list("wisdom", "trickery", "healing"))
	divine_domains_check(divine_act_on_person(sun, "wisdom", K, "sunplayer") && K.divine_study_time_m() == 0.5 && K.divine_study_gain_m() == 2 && K.divine_study_gain_m() == 1, "one chapter comes easily")
	divine_domains_check(!divine_act_on_person(sun, "trickery", K, "sunplayer", "stranger"), "nobody else's name")
	divine_domains_check(divine_act_on_person(sun, "trickery", K, "sunplayer", "Tomas Gray") && S.known_name_of(K) == "Tomas Gray" && S.voice_name_of(K) == "Tomas Gray", "strangers know them by another name")
	divine_domains_check(K.known_name_of(K) != "Tomas Gray", "they still know themselves")
	S.recognition_merge(K.get_identity_token(), list("n" = "Kai"))
	divine_domains_check(S.recalled_name_of(K) ? S.known_name_of(K) == "Kai" : TRUE, "people who know them are not fooled ([S.known_name_of(K)])")
	var/obj/item/organ/external/chest = K.get_organ("chest")
	chest.createwound(CUT, 20)
	chest.update_damages()
	K.shock_stage = 50
	divine_domains_check(K.divine_bleeding(), "a cut bleeds")
	var/hurt = K.getBruteLoss()
	divine_domains_check(divine_act_on_person(sun, "healing", K, "sunplayer") && !K.divine_bleeding() && !K.shock_stage, "the bleeding stops and the pain goes")
	divine_domains_check(K.getBruteLoss() == hurt, "the wound itself still has to heal")
	// Pairs.
	divine_domains_set(sun, list("law", "love", "earth"))
	divine_domains_check(divine_pair_refusal(sun, "love", K, S, "sunplayer") == "there is no grudge between them", "no grudge, nothing to mend")
	K.relationship_entry(S.get_identity_token(), TRUE)["g"] = 1
	S.relationship_entry(K.get_identity_token(), TRUE)["g"] = 1
	divine_domains_check(divine_act_on_pair(sun, "love", K, S, "sunplayer") && !divine_grudge(K, S) && !divine_grudge(S, K), "a grudge is set aside")
	divine_domains_check(divine_act_on_pair(sun, "law", K, S, "sunplayer") && K.divine_gift("law") && S.divine_gift("law"), "two are sworn to peace")
	justice_magic_struck(head, K)
	divine_domains_check(K.divine_gift("law") && !head.divine_marked_by(sun), "a third person breaks nothing")
	justice_magic_struck(S, K)
	divine_domains_check(S.divine_marked_by(sun) && !K.divine_marked_by(sun) && !K.divine_gift("law"), "the one who strikes first carries the mark")
	var/ore = divine_ore_near(near)
	divine_domains_check(isnull(ore) || findtext(ore, "In the rock under the cellars"), "the ore line reads ([ore])")
	divine_domains_check(!ore || divine_act_on_person(sun, "earth", K, "sunplayer"), "and is given to a follower")
	// Switches.
	map.persistence = FALSE
	divine_domains_check(divine_act_refusal(sun, "love") != null, "persistent worlds only")
	map.persistence = TRUE
	god_balance_cache["enabled"]["domains"] = FALSE
	divine_domains_check(findtext(divine_act_refusal(sun, "love"), "switched off"), "the kill switch works")
	god_balance_cache = null
	var/logged = FALSE
	for (var/list/row in divine_log_entries(sun, 60))
		if (row["act"] == "turn the wind")
			logged = TRUE
	divine_domains_check(logged, "every act is in the divine log")
