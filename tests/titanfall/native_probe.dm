// Headless EFT & Titanfall Phases 2-3 native DreamDaemon probe.
// Test-only: tests/titanfall/native_probe.py appends this to a temporary copy
// of civ13.dme with maps/EFT/train_raid.dmm selected.
var/global/datum/eft_titanfall_probe/eft_titanfall_probe = new

/mob/living/human/probe_pilot/ssd_check()
	return FALSE

/datum/eft_titanfall_probe
	var/list/checks = list()
	var/phase = "startup"
	var/started_tod = 0

/datum/eft_titanfall_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/eft_titanfall_probe/proc/mark(name)
	phase = name
	fdel("phase.json")
	text2file(json_encode(list("phase" = name, "world_time" = world.time)), "phase.json")

/datum/eft_titanfall_probe/proc/pass(name, list/details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/eft_titanfall_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/eft_titanfall_probe/proc/find_open_turf()
	for (var/turf/T in block(locate(10, 10, 1), locate(min(world.maxx - 5, 60), min(world.maxy - 5, 60), 1)))
		if (!T.density)
			var/turf/e1 = get_step(T, EAST)
			var/turf/e2 = e1 ? get_step(e1, EAST) : null
			if (e1 && !e1.density && e2 && !e2.density)
				return T
	return locate(15, 15, 1)

/datum/eft_titanfall_probe/proc/turf_is_open(turf/T)
	if (!istype(T) || T.density || !checkTurfPassable(T))
		return FALSE
	for (var/atom/movable/A in T)
		if (A.density)
			return FALSE
	return TRUE

/// Finds the south-west corner of a clear (width x height) open floor rectangle on z=1.
/datum/eft_titanfall_probe/proc/find_open_box(width = 8, height = 3)
	var/max_x = min(world.maxx - width - 2, 70)
	var/max_y = min(world.maxy - height - 2, 70)
	for (var/y in 8 to max_y)
		for (var/x in 8 to max_x)
			var/clear = TRUE
			for (var/dy in 0 to (height - 1))
				for (var/dx in 0 to (width - 1))
					if (!turf_is_open(locate(x + dx, y + dy, 1)))
						clear = FALSE
						break
				if (!clear)
					break
			if (clear)
				return locate(x, y, 1)
	return null

/// Returns the types of the Frontier and Extraction modes whose picture isn't in its icon file, each with the file and the state. Those with no icon file at all go into iconless.
/datum/eft_titanfall_probe/proc/undrawn_things(list/iconless)
	. = list()
	var/list/states = list()
	for (var/atom/movable/path as anything in typesof(/obj) + typesof(/mob/living))
		var/name = "[path]"
		if (!findtext(name, "frontier") && !findtext(name, "titan") && !findtext(name, "pilot") && !findtext(name, "extraction") && !findtext(name, "commando"))
			continue
		var/icon = initial(path.icon)
		if (!icon)
			iconless += name
			continue
		if (ispath(path, /obj/effect/frontier) && !initial(path.icon_state))
			continue // what the drawn ones are made from, or gets its look as it is thrown
		if (!states["[icon]"])
			states["[icon]"] = icon_states(icon)
		var/state = initial(path.icon_state) || ""
		if (!(state in states["[icon]"]))
			. += "[name] ([icon] \"[state]\")"
			continue
		var/obj/structure/S = path
		if (!ispath(path, /obj/structure) || initial(S.tilt_state) != "=")
			continue
		var/sides = initial(S.tilt_icon)
		if (!states["[sides]"])
			states["[sides]"] = icon_states(sides)
		if (!("[state]-0" in states["[sides]"]) || !("[state]-15" in states["[sides]"]))
			. += "[name] ([sides] \"[state]-0\" to \"-15\")"

/datum/eft_titanfall_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("wait_world")
		var/until = world.time + 300
		while (!ticker && world.time < until)
			sleep(5)
		var/turf/arena = find_open_turf()
		require(istype(arena), "no open arena turf found")

		// 1. Titan Meter + Orbital Titanfall Call-in + Crush + Dome Shield
		mark("titan_meter_and_drop")
		var/mob/living/human/pilot = new(arena)
		pilot.dir = EAST
		require(pilot_charge_titan_meter(pilot, 60, "test") == 60, "titan meter did not reach 60")
		require(!pilot_call_titanfall(pilot), "titanfall allowed below 100%")
		require(pilot_charge_titan_meter(pilot, 50, "test") == 100, "titan meter did not cap at 100")
		var/turf/drop_t = get_step(get_step(arena, EAST), EAST)
		var/mob/living/simple_animal/hostile/human/frontier/grunt/victim = new(drop_t)
		require(pilot_call_titanfall(pilot, drop_t), "pilot_call_titanfall failed at 100%")
		require(pilot.titan_meter == 0, "titan meter not reset to 0 after call-in")
		var/obj/effect/titanfall_beacon/beacon = locate() in drop_t
		require(istype(beacon), "titanfall beacon not placed")
		titanfall_complete_drop(beacon, pilot)
		var/obj/structure/titan/T = pilot.active_titan
		require(istype(T, /obj/structure/titan/atlas), "Atlas Titan not spawned on drop")
		require(T.dome_active(), "Dome Shield not active after standard drop")
		require(victim.health < victim.maxHealth, "orbital crush did not damage victim")
		pass("titan_meter_and_drop")

		// 2. Titan Embark, Shield -> Hull -> Doomed -> Nuclear Eject
		mark("titan_embark_damage_doomed_eject")
		require(T.embark_pilot(pilot), "embark_pilot failed")
		require(T.pilot == pilot && pilot.loc == T && !T.dome_active(), "embark state invalid")
		var/obj/structure/titan/enemy_t = new /obj/structure/titan/ogre(get_step(drop_t, NORTH))
		T.take_titan_damage(200, "test_shield")
		require(T.shield == 0 && T.hull == T.max_hull && !T.doomed, "shield absorption failed")
		T.take_titan_damage(500, "test_hull")
		require(T.hull == 0 && T.doomed, "Titan did not enter Doomed state at 0 hull")
		var/enemy_shield_before = enemy_t.shield
		require(T.eject_pilot(TRUE), "nuclear eject failed")
		require(isturf(pilot.loc) && pilot.loc != T, "ejected pilot not on turf")
		T.detonate_nuclear_eject(pilot)
		require(QDELETED(T), "Titan not deleted after nuclear eject detonation")
		require(enemy_t.shield < enemy_shield_before || enemy_t.hull < enemy_t.max_hull, "nuclear eject did not damage nearby enemy Titan")
		qdel(enemy_t)
		pass("titan_embark_damage_doomed_eject")

		// 3. Stryder/Ogre, Rodeo + Electric Smoke + Battery + Core + Titan Cockpit MFD
		mark("titan_rodeo_smoke_battery_core_mfd")
		var/obj/structure/titan/stryder/S_titan = new(drop_t)
		S_titan.owner_mob = pilot
		require(S_titan.max_dashes == 3 && S_titan.max_hull == 350, "Stryder stats wrong")
		var/mob/living/human/raider = new(get_step(drop_t, SOUTH))
		S_titan.rodeo_rider = raider
		var/raider_smoke_hp = raider.health
		require(S_titan.deploy_electric_smoke(), "deploy_electric_smoke failed")
		require(isnull(S_titan.rodeo_rider) && raider.health < raider_smoke_hp, "electric smoke did not flush/burn rodeo rider")
		S_titan.take_titan_damage(200, "test")
		var/obj/item/weapon/titan_battery/bat = new(raider)
		require(S_titan.insert_battery(raider, bat), "insert_battery failed")
		require(S_titan.shield == S_titan.max_shield && S_titan.core_meter == 20, "battery did not restore shield and core")
		S_titan.embark_pilot(pilot)
		require(S_titan.mfd_kind() == "titan", "mfd_kind not titan")
		var/list/ch = S_titan.mfd_reading("CHASSIS", pilot, null)
		require(ch["chassis"] == "stryder" && ch["dashes"] == 3, "MFD CHASSIS reading invalid")
		S_titan.mfd_order("AI", "ai_guard", null, pilot, null)
		require(S_titan.ai_mode == "guard", "MFD ai_guard order failed")
		S_titan.core_meter = 100
		var/raider_hp_before = raider.health
		require(S_titan.activate_core(), "activate_core failed at 100%")
		require(S_titan.core_meter == 0 && raider.health < raider_hp_before, "Core ability did not reset meter or damage enemy")
		S_titan.disembark_pilot(FALSE)
		qdel(S_titan)
		pass("titan_rodeo_smoke_battery_core_mfd")

		// 4. Titan Bay Customizer warpfall toggle (tests string "0"/"false" bug fix)
		mark("titan_bay_warpfall_toggle")
		var/obj/structure/dagger_terminal/titan_bay/bay = new(get_step(arena, NORTH))
		pilot.forceMove(arena)
		var/datum/nanoui/fake_ui = new(pilot, bay, TITAN_BAY_TGUI_KEY, "titan_bay_customizer.tmpl", "Titan Bay", 720, 560)
		bay.ui_act("set_drop_kit", list("warpfall" = "1"), pilot, fake_ui)
		require(pilot.titan_drop_warpfall == TRUE, "warpfall did not enable for '1'")
		bay.ui_act("set_drop_kit", list("warpfall" = "0"), pilot, fake_ui)
		require(pilot.titan_drop_warpfall == FALSE, "warpfall stayed TRUE for '0'")
		bay.ui_act("set_drop_kit", list("warpfall" = "true"), pilot, fake_ui)
		require(pilot.titan_drop_warpfall == TRUE, "warpfall did not enable for 'true'")
		bay.ui_act("set_drop_kit", list("warpfall" = "false"), pilot, fake_ui)
		require(pilot.titan_drop_warpfall == FALSE, "warpfall stayed TRUE for 'false'")
		qdel(bay)
		pass("titan_bay_warpfall_toggle")

		// 5. Anti-Titan Arsenal, Drop-Pod Squad, and Headless Spectre Data Knife
		mark("antititan_arsenal_and_ai")
		require(frontier_issue_pilot_arsenal(pilot), "frontier_issue_pilot_arsenal failed")
		var/obj/item/weapon/titanfall_antititan/charge_rifle/cr = locate() in arena
		require(istype(cr), "Charge Rifle not issued")
		var/obj/structure/titan/atlas/target_t = new(drop_t)
		pilot.titan_meter = 0
		cr.afterattack(target_t, pilot, FALSE)
		require(target_t.shield < target_t.max_shield && pilot.titan_meter == 12, "Charge Rifle did not damage Titan or charge meter")
		qdel(target_t)
		var/obj/structure/frontier_drop_pod/pod = new(drop_t)
		require(pod.deploy_squad(2) == 2, "drop-pod did not deploy 2 units")
		var/obj/item/weapon/data_knife/dk = locate() in arena
		require(istype(dk), "Data Knife not issued")
		var/mob/living/simple_animal/hostile/human/frontier/spectre/spec = new(get_step(arena, EAST))
		var/h_key = pilot.ckey ? pilot.ckey : "\ref[pilot]"
		require(spec.hacked_owner_ckey != h_key, "unhacked Spectre matched empty ckey")
		qdel(spec)
		qdel(pod)
		pass("antititan_arsenal_and_ai")

		// 6. Timed Dropship Evac Finale (verifies Pilot is NOT stranded in nullspace!)
		mark("dropship_evac_finale")
		var/obj/structure/frontier_dropship/ship = frontier_start_dropship_evac(drop_t, 50, 50)
		require(istype(ship) && !ship.boarding_open, "dropship not created sealed")
		frontier_dropship_land(ship, drop_t, 50)
		require(ship.boarding_open, "dropship did not open boarding on land")
		pilot.forceMove(get_step(drop_t, WEST))
		ship.attack_hand(pilot)
		require(pilot.loc == ship, "pilot did not board dropship")
		frontier_dropship_depart(ship)
		require(QDELETED(ship), "dropship not deleted after depart")
		require(isturf(pilot.loc), "boarded pilot was stranded in nullspace after dropship departure!")
		pass("dropship_evac_finale")

		// 7. EFT Loyalty Levels, Flea Fee, Fence Uninsured Capture, Kappa 12-slot Pouch
		mark("eft_loyalty_flea_fence_pouch")
		var/list/p_ll1 = list("xp" = 0, "standing" = list(), "trader_spend" = list())
		var/list/p_ll4 = list("xp" = 50000, "standing" = list("armourer" = 70), "trader_spend" = list("armourer" = 15000))
		extraction_record_trader_spend(p_ll4, "armourer", 6000)
		require(p_ll4["trader_spend"]["armourer"] == 21000, "trader spend did not accumulate numerically")
		require(extraction_trader_loyalty_level(p_ll1, "armourer") == 1, "LL1 check failed")
		require(extraction_trader_loyalty_level(p_ll4, "armourer") == 4, "LL4 check failed")
		require(extraction_flea_fee(10000, 10000) < extraction_flea_fee(10000, 50000), "flea fee did not scale with overpricing")
		var/obj/item/extraction_valuable/phone/unins = new(arena)
		var/obj/item/extraction_valuable/phone/ins = new(arena)
		ins.extraction_insurance_token = "tok123"
		require(extraction_fence_capture_uninsured(unins), "Fence did not capture uninsured item")
		require(!extraction_fence_capture_uninsured(ins), "Fence captured an insured item!")
		require(extraction_fence_uninsured_pool().len >= 1, "Fence pool empty after capture")
		var/list/p_kappa = list("level" = 1, "rooms" = list(), "secure_container" = "kappa", "pouch" = list())
		require(extraction_effective_pouch_slots(p_kappa) == 12, "Kappa container did not grant 12 pouch slots")
		var/list/twelve = list()
		for (var/i in 1 to 12)
			twelve += list(list("id" = "k_[i]", "equipment" = list("schema" = 2)))
		p_kappa["pouch"] = twelve
		require(extraction_pouch_valid(p_kappa), "extraction_pouch_valid rejected 12-item Kappa pouch")
		qdel(unins)
		qdel(ins)
		pass("eft_loyalty_flea_fence_pouch")

		// 8. EFT Field Medical Single-Use Guard (no infinite heal exploit!)
		mark("eft_field_medical_single_use")
		pilot.adjustBruteLoss(40)
		pilot.updatehealth()
		var/hp_hurt = pilot.health
		var/obj/item/weapon/reagent_containers/syringe/autoinjector/propital/prop = new(arena)
		require(!prop.used, "Propital spawned already used")
		prop.afterattack(pilot, pilot, TRUE)
		require(prop.used && pilot.health > hp_hurt, "Propital did not heal or mark used on first click")
		var/hp_after_one = pilot.health
		prop.afterattack(pilot, pilot, TRUE)
		require(pilot.health == hp_after_one, "Propital healed a second time (infinite heal exploit!)")
		qdel(prop)
		pass("eft_field_medical_single_use")

		// 9. EFT Weapon Presets DM Backend (save, data, delete)
		mark("eft_weapon_presets")
		var/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4/gun = new(pilot)
		pilot.put_in_hands(gun)
		require(gun.weapon_inspect_act(pilot, "save_preset", "Factory CQB"), "save_preset failed")
		var/list/idata = gun.weapon_inspect_data(pilot)
		require(islist(idata["presets"]) && idata["presets"].len == 1 && idata["presets"][1]["name"] == "Factory CQB", "weapon_inspect_data missing saved preset")
		require(gun.weapon_inspect_act(pilot, "delete_preset", "Factory CQB"), "delete_preset failed")
		idata = gun.weapon_inspect_data(pilot)
		require(islist(idata["presets"]) && idata["presets"].len == 0, "delete_preset did not remove preset")
		qdel(gun)
		pass("eft_weapon_presets")

		// 10. XCOM Cover (HALF/FULL), Flanking Bonus, Overwatch Reaction Shot & Pod Activation
		mark("xcom_cover_flank_overwatch_pod")
		var/turf/c_mid = locate(arena.x + 2, arena.y + 4, arena.z)
		var/turf/c_cov = get_step(c_mid, WEST)
		var/turf/c_flank = get_step(c_mid, EAST)
		var/obj/structure/frontier_barricade/half_b = new(c_cov)
		var/obj/structure/frontier_barricade/full/full_b = new(get_step(c_mid, NORTH))
		var/mob/living/simple_animal/hostile/human/frontier/grunt/pod_g = new(c_mid)
		var/mob/living/human/attacker_w = new(get_step(c_cov, WEST))
		var/mob/living/human/attacker_n = new(get_step(get_step(c_mid, NORTH), NORTH))
		var/mob/living/human/attacker_e = new(get_step(c_flank, EAST))
		require(frontier_cover_level(pod_g, attacker_w) == FRONTIER_COVER_HALF, "half cover not detected")
		require(frontier_cover_level(pod_g, attacker_n) == FRONTIER_COVER_FULL, "full cover not detected")
		require(frontier_is_flanked(pod_g, attacker_e), "flanking not detected")
		require(frontier_tactical_damage(pod_g, attacker_e, 20, FALSE) == 27, "flank +35% bonus wrong")
		require(frontier_tactical_damage(pod_g, attacker_n, 20, FALSE) == 12, "full cover -40% mitigation wrong")
		// Enemy Pod activation & Overwatch reaction shot
		var/datum/frontier_enemy_pod/epod = new(c_mid, "grunt")
		pod_g.assigned_pod = epod
		epod.members += pod_g
		require(epod.activate_pod(attacker_e) && epod.activated && pod_g.pod_alerted, "enemy pod did not activate")
		// Step pod_g into clear LOS of attacker_e (in case scamper hid it behind full_b) to verify Overwatch reaction shot.
		pod_g.forceMove(c_flank)
		require(frontier_set_overwatch(attacker_e, 10) && attacker_e.overwatch_active, "overwatch failed to activate")
		var/pod_g_hp = pod_g.health
		var/ow_fired = frontier_check_overwatch_triggers(pod_g)
		require(ow_fired >= 1 && !attacker_e.overwatch_active && pod_g.health < pod_g_hp, "overwatch reaction shot did not fire (fired=[ow_fired] active=[attacker_e.overwatch_active] hp=[pod_g.health]/[pod_g_hp] los=[ai_check_los(attacker_e, pod_g)] hostile=[frontier_units_hostile(attacker_e, pod_g)] dist=[get_dist(attacker_e, pod_g)])")
		qdel(pod_g)
		qdel(half_b)
		qdel(full_b)
		qdel(attacker_w)
		qdel(attacker_n)
		qdel(attacker_e)
		pass("xcom_cover_flank_overwatch_pod")

		// 11. Republic Commando 4-Pilot Squad Auto-fill, Orders, Maneuver Spot & Downed Revive
		mark("commando_squad_orders_revive")
		var/list/sq = frontier_ensure_squad_fill(pilot)
		require(sq.len == 3, "squad did not auto-fill to 3 AI Commandos (4 total Pilots)")
		require(frontier_issue_squad_order(pilot, "hold_overwatch"), "hold_overwatch order failed")
		require(frontier_issue_squad_order(pilot, "search_destroy"), "search_destroy order failed")
		var/obj/effect/frontier_maneuver_spot/breach/bspot = new(get_step(arena, SOUTH))
		require(frontier_issue_squad_order(pilot, "maneuver", bspot), "maneuver order failed")
		require(bspot.execute_maneuver(sq[1]) && bspot.completed, "breach maneuver did not complete")
		// Downed / bleedout & AI Commando revive
		require(frontier_down_unit(pilot, 300) && pilot.frontier_downed, "pilot did not enter downed state")
		require(frontier_issue_squad_order(pilot, "revive"), "revive order failed")
		require(frontier_revive_unit(pilot, sq[1], TRUE) && !pilot.frontier_downed, "revive failed")
		require(frontier_issue_squad_order(pilot, "form_up"), "form_up order failed")
		qdel(bspot)
		pass("commando_squad_orders_revive")

		// 12. Mission Contract Objectives -> Auto Dropship Evac Unlock -> Commando XP/Promotion
		mark("mission_goals_evac_xp")
		var/datum/frontier_mission/FM = frontier_current_mission()
		FM.configure_contract("sabotage")
		FM.evac_turf = drop_t
		var/obj/structure/frontier_objective/conduit/c1 = new(get_step(arena, WEST))
		var/obj/structure/frontier_objective/conduit/c2 = new(get_step(arena, NORTH))
		require(c1.complete_objective(pilot) && !FM.evac_unlocked, "evac unlocked prematurely after 1/2 conduits")
		require(c2.complete_objective(pilot) && FM.primary_complete && FM.evac_unlocked, "mission did not complete and unlock evac after 2/2 conduits")
		var/list/roster = frontier_get_commando_roster(pilot)
		require(roster[1]["xp"] >= 100 && roster[1]["rank"] != "Rookie", "Commando XP/promotion did not advance")
		var/list/hud_d = frontier_squad_hud_data(pilot)
		require(islist(hud_d["members"]) && hud_d["members"].len == 4 && hud_d["mission"]["evac_unlocked"], "Squad HUD data invalid")
		qdel(c1)
		qdel(c2)
		for (var/mob/living/simple_animal/hostile/human/frontier/commando/CM in frontier_get_leader_squad(pilot))
			qdel(CM)
		pass("mission_goals_evac_xp")

		// 13. Unified Tactical Cover System (Tarkov / TDM / Titanfall)
		mark("tactical_cover_tarkov_tdm")
		var/turf/tc_mid = locate(arena.x + 6, arena.y + 4, arena.z)
		var/turf/tc_w = get_step(tc_mid, WEST)
		var/turf/tc_e = get_step(tc_mid, EAST)
		var/obj/structure/frontier_barricade/tc_half = new(tc_w)
		var/mob/living/human/tc_target = new(tc_mid)
		var/mob/living/human/tc_west = new(get_step(tc_w, WEST))
		var/mob/living/human/tc_east = new(get_step(tc_e, EAST))
		require(tactical_cover_edge_grade(tc_mid, WEST, tc_target) == TACTICAL_COVER_HALF, "edge grade WEST not HALF")
		require(tactical_cover_grade(tc_target, tc_west) == TACTICAL_COVER_HALF, "standing half cover failed")
		tc_target.lying = 1
		require(tactical_cover_grade(tc_target, tc_west) == TACTICAL_COVER_FULL, "prone behind half cover did not upgrade to FULL")
		tc_target.lying = 0
		require(tactical_cover_flanked(tc_target, tc_east), "flanking from EAST not detected")
		var/obj/item/projectile/p_std = new(tc_west)
		p_std.firer = tc_west
		p_std.damage = 20
		p_std.penetrating = 0
		tactical_cover_apply_projectile(tc_target, p_std, "chest")
		require(p_std.damage == 16, "half cover std damage expected 16, got [p_std.damage]")
		var/obj/item/projectile/p_ap = new(tc_west)
		p_ap.firer = tc_west
		p_ap.damage = 20
		p_ap.penetrating = 1
		tactical_cover_apply_projectile(tc_target, p_ap, "chest")
		require(p_ap.damage == 18, "half cover AP damage expected 18, got [p_ap.damage]")
		var/obj/item/projectile/p_flank = new(tc_east)
		p_flank.firer = tc_east
		p_flank.damage = 20
		p_flank.penetrating = 0
		tactical_cover_apply_projectile(tc_target, p_flank, "chest")
		require(p_flank.damage == 27, "Titanfall flanked damage expected 27, got [p_flank.damage]")
		tc_target.lying = 1
		var/obj/item/projectile/p_head = new(tc_west)
		p_head.firer = tc_west
		p_head.damage = 20
		var/res_zone = tactical_cover_apply_projectile(tc_target, p_head, "head")
		require(res_zone == "chest" && p_head.damage == 12, "prone-full cover did not suppress headshot or mitigate to 12")
		qdel(p_std)
		qdel(p_ap)
		qdel(p_flank)
		qdel(p_head)
		qdel(tc_half)
		qdel(tc_target)
		qdel(tc_west)
		qdel(tc_east)
		pass("tactical_cover_tarkov_tdm")

		// 14. AI Continuous Movement Pace (Soldier exact-tile cover, Overwatch on step, downed stop, Reaper -step)
		mark("ai_movement_pace")
		sleep(1)
		var/turf/box_sw = find_open_box(10, 3)
		require(istype(box_sw), "no clear 10x3 open box found for pace/wallrun checks")
		var/row_y = box_sw.y + 1
		var/turf/s1 = locate(box_sw.x + 1, row_y, box_sw.z)
		var/turf/s2 = locate(box_sw.x + 2, row_y, box_sw.z)
		var/turf/s4 = locate(box_sw.x + 4, row_y, box_sw.z)
		var/turf/s6 = locate(box_sw.x + 6, row_y, box_sw.z)
		var/turf/s7 = locate(box_sw.x + 7, row_y, box_sw.z)
		var/turf/s8 = locate(box_sw.x + 8, row_y, box_sw.z)
		var/mob/living/simple_animal/hostile/human/frontier/grunt/pace_g = new(s1)
		require(pace_g.frontier_walk_to(s6, exact = TRUE), "grunt frontier_walk_to failed")
		require(pace_g.moving, "grunt did not enter continuous moving state")
		sleep(36)
		require(pace_g.loc == s6, "grunt did not reach exact cover turf s6 (at [pace_g.x],[pace_g.y], expected [s6.x],[s6.y], moving=[pace_g.moving], path=[pace_g.found_path.len])")
		// Overwatch reaction shot on step
		var/mob/living/human/ow_p = new(s7)
		require(frontier_set_overwatch(ow_p, 10) && ow_p.overwatch_active, "ow_p overwatch failed")
		var/pace_g_hp = pace_g.health
		pace_g.frontier_walk_to(s4, exact = TRUE)
		sleep(16)
		require(!ow_p.overwatch_active && pace_g.health < pace_g_hp, "overwatch did not trigger during continuous walk")
		// Immediate stop when downed
		pace_g.frontier_walk_to(s1, exact = TRUE)
		pace_g.frontier_downed = TRUE
		sleep(10)
		var/turf/downed_loc = pace_g.loc
		sleep(10)
		require(!pace_g.moving && pace_g.loc == downed_loc, "downed grunt kept walking")
		qdel(pace_g)
		qdel(ow_p)
		// Reaper -step picture check
		var/mob/living/simple_animal/hostile/human/frontier/reaper/pace_r = new(s1)
		require(step(pace_r, EAST) && pace_r.loc == s2, "reaper step failed")
		require(findtext(pace_r.icon_state, "-step"), "reaper did not enter -step icon_state (got [pace_r.icon_state])")
		qdel(pace_r)
		pass("ai_movement_pace")

		// 15. Auto-Titan Continuous Pace, Dense Structure Blocking, Guard/Embark Stop
		mark("auto_titan_pace")
		var/mob/living/human/move_pilot = new /mob/living/human/probe_pilot(s8)
		var/obj/structure/titan/atlas/auto_t = new(s1)
		auto_t.owner_mob = move_pilot
		auto_t.ai_mode = "follow"
		auto_t.next_move_time = 0
		require(auto_t.auto_follow_tick(), "auto_follow_tick did not start")
		require(auto_t.auto_walking, "auto_t did not schedule continuous follow timer")
		sleep(25)
		require(get_dist(auto_t, move_pilot) <= 2 && !auto_t.auto_walking, "Auto-Titan did not reach within 2 tiles of pilot (dist=[get_dist(auto_t, move_pilot)] walking=[auto_t.auto_walking])")
		// Dense structure blocking
		auto_t.forceMove(s1)
		auto_t.next_move_time = 0
		var/obj/structure/frontier_barricade/full/t_block = new(s2)
		require(!auto_t.titan_step_dir(EAST, FALSE) && auto_t.loc == s1, "Auto-Titan walked through dense structure")
		qdel(t_block)
		// Guard mode & embark stop
		auto_t.ai_mode = "guard"
		require(!auto_t.can_auto_follow() && !auto_t.auto_follow_tick(), "Auto-Titan followed in guard mode")
		auto_t.ai_mode = "follow"
		move_pilot.forceMove(s2)
		move_pilot.sleeping = 0
		move_pilot.paralysis = 0
		move_pilot.lying = 0
		move_pilot.stat = CONSCIOUS
		require(auto_t.embark_pilot(move_pilot), "pilot embark failed during auto_titan_pace (stat=[move_pilot.stat] hp=[move_pilot.health] sleep=[move_pilot.sleeping] para=[move_pilot.paralysis])")
		require(!auto_t.can_auto_follow() && !auto_t.auto_walking, "Auto-Titan kept auto-following while piloted")
		auto_t.disembark_pilot(TRUE)
		qdel(auto_t)
		pass("auto_titan_pace")

		// 16. 2.5D Wallrunning & Wall-to-Wall Jump Chaining
		mark("wallrun_25d_and_walljump")
		equip_pilot_kit(move_pilot, "grapple")
		var/turf/w_west = locate(box_sw.x + 4, row_y, box_sw.z)
		var/turf/w_start = locate(box_sw.x + 5, row_y, box_sw.z)
		var/turf/w_dest = locate(box_sw.x + 7, row_y, box_sw.z)
		var/turf/w_east = locate(box_sw.x + 8, row_y, box_sw.z)
		var/obj/structure/frontier_barricade/full/wall_w = new(w_west)
		var/obj/structure/frontier_barricade/full/wall_e = new(w_east)
		move_pilot.forceMove(w_start)
		move_pilot.dir = EAST
		move_pilot.sleeping = 0
		move_pilot.paralysis = 0
		move_pilot.stunned = 0
		move_pilot.weakened = 0
		move_pilot.lying = 0
		move_pilot.prone = 0
		move_pilot.stat = CONSCIOUS
		move_pilot.pilot_wallrun_ready = 0
		// 16a. Attach & 2.5D elevation/offset
		require(move_pilot.pilot_wallrun(), "pilot_wallrun attach failed")
		require(move_pilot.pilot_wallrun_active && move_pilot.pilot_wallrun_side == WEST, "wallrun state/side wrong (active=[move_pilot.pilot_wallrun_active] side=[move_pilot.pilot_wallrun_side])")
		require(move_pilot.pilot_wallrun_height == 12 && move_pilot.view_flies() == 12, "wallrun height/view_flies not 12")
		var/list/w_off = move_pilot.pilot_wallrun_offset()
		require(islist(w_off) && w_off.len >= 2 && w_off[1] < 0, "pilot_wallrun_offset did not point WEST")
		require(move_pilot.pilot_mobility_delay() <= -1.2, "wallrun speed boost not applied")
		// 16b. Same-wall guard
		require(pilot_is_same_wall_surface(w_west.x, w_west.y, w_west.z, WEST, w_west, WEST), "same-wall surface guard returned FALSE")
		require(pilot_wall_side(w_start, WEST, move_pilot, w_west.x, w_west.y, w_west.z, WEST) == 0, "pilot_wall_side re-latched excluded wall")
		// 16c. Wall-to-wall jump across open tiles to opposite wall
		require(move_pilot.pilot_wall_jump(), "pilot_wall_jump across corridor failed")
		require(move_pilot.loc == w_dest, "wall jump did not land at opposite wall turf (at [move_pilot.x],[move_pilot.y], expected [w_dest.x],[w_dest.y])")
		require(move_pilot.pilot_wallrun_active && move_pilot.pilot_wallrun_side == EAST && move_pilot.pilot_wallrun_chain == 1, "wall jump did not chain onto EAST wall")
		require(move_pilot.pilot_wallrun_height == 18 && move_pilot.pilot_mobility_delay() <= -1.4, "wall jump apex or chain speed boost wrong")
		sleep(8)
		require(move_pilot.pilot_wallrun_active && move_pilot.pilot_wallrun_height == 12, "chained wallrun did not settle to height 12")
		// 16d. Kick-off into open space (remove west wall)
		qdel(wall_w)
		move_pilot.dir = WEST
		require(move_pilot.pilot_wall_jump(), "pilot_wall_jump into open space failed")
		require(!move_pilot.pilot_wallrun_active && move_pilot.pilot_wallrun_side == 0 && move_pilot.pilot_wallrun_chain == 0, "open-space kick-off stayed active")
		sleep(10)
		require(move_pilot.pilot_wallrun_height == 0 && move_pilot.view_flies() == 0 && isnull(move_pilot.pilot_wallrun_offset()), "open-space landing did not reset height/offset")
		// 16e. Clean drop-off on stun
		move_pilot.forceMove(w_dest)
		move_pilot.dir = WEST
		move_pilot.sleeping = 0
		move_pilot.paralysis = 0
		move_pilot.lying = 0
		move_pilot.stat = CONSCIOUS
		move_pilot.pilot_wallrun_ready = 0
		require(move_pilot.pilot_wallrun() && move_pilot.pilot_wallrun_active, "re-attach for stun drop test failed")
		move_pilot.stunned = 2
		sleep(4)
		require(!move_pilot.pilot_wallrun_active && move_pilot.pilot_wallrun_side == 0 && move_pilot.pilot_wallrun_height == 0 && move_pilot.pixel_w == 0 && move_pilot.pixel_z == 0, "stun did not cleanly drop wallrun")
		move_pilot.stunned = 0
		qdel(wall_e)
		qdel(move_pilot)
		pass("wallrun_25d_and_walljump")

		// Every picture that the mode's things are first drawn with exists, flat and from every side.
		mark("pictures_exist")
		var/list/iconless = list()
		var/list/undrawn = undrawn_things(iconless)
		require(!undrawn.len, "no picture for [jointext(undrawn, ", ")]")
		pass("pictures_exist", list("without_an_icon" = iconless))

		qdel(raider)
		qdel(pilot)
	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	mark("finished")
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: eft_titanfall probe: [failure]" : "PASS: eft_titanfall probe")
	sleep(5)
	del(world)
