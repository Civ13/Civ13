// Headless EFT & Titanfall Phases 2-3 native DreamDaemon probe.
// Test-only: tests/titanfall/native_probe.py appends this to a temporary copy
// of civ13.dme with maps/EFT/train_raid.dmm selected.
var/global/datum/eft_titanfall_probe/eft_titanfall_probe = new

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
