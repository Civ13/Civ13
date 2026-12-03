// Native prototype contract. An isolated world exercises gameplay, menu actions and temporary body saves.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/effort_probe/New()
	return
/obj/item/effort_probe
	force = 10
	cooldownw = 10
	no_attack_log = TRUE
/mob/living/human/effort_target
	var/received_force = 0
/mob/living/human/effort_target/resolve_item_attack(obj/item/I, mob/living/user, target_zone)
	return "chest"
/mob/living/human/effort_target/hit_with_weapon(obj/item/I, mob/living/user, effective_force, hit_zone)
	received_force = effective_force

var/effort_failures = 0
var/effort_runtime = FALSE
/proc/effort_check(value, label)
	if (!value)
		effort_failures++
	world.log << "[value ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	effort_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.nanomanager = new
		movementMachine = new
		map = new /obj/map_metadata/effort_probe
		if (!all_species.len)
			makeDatumRefLists()
		effort_checks()
	catch(var/exception/e)
		effort_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = effort_failures, "runtime_error" = effort_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/effort_checks()
	var/turf/site = locate(9, 9, 1)
	var/mob/living/human/H = new(site)
	var/datum/agent_character/C = new
	C.body = H
	C.owner_agent = "effort_probe"
	agent_characters[H] = C
	usr = H
	H.stats["stamina"] = list(100, 100)
	effort_check(!length(H.ui_actions("known_languages")), "the existing Known Languages reader still has no actions")
	H.stamina_menu()
	var/list/screens = agent_screen_rows(H)
	effort_check(length(screens) == 1 && screens[1]["status"] == "interactive", "IC Stamina opens an interactive window")
	if (!length(screens))
		return
	var/list/activities = list("Work", "Movement", "Power", "Footwork")
	for (var/activity in activities)
		effort_check(H.stamina_weight(activity) == "Balanced", "[activity] defaults to Balanced")
		agent_control.agent_screen(C, list("screen" = "Stamina", "act" = "effort_[lowertext(activity)]", "value" = "Push"), TRUE)
		effort_check(H.stamina_weight(activity) == "Push", "the [activity] button selects Push")
	for (var/activity in activities)
		effort_check(H.stamina_weight(activity) == "Push", "[activity] stays at Push with all four rows selected")
	effort_check(H.stats["stamina"][1] == 100 && H.stamina_reserve_left() == 12 && !H.stamina_conserve_ticks, "buttons spend nothing")
	resource_power_checks(H)
	var/mob/living/human/effort_target/T = new(locate(10, 9, 1))
	var/obj/item/effort_probe/tool = new(H)
	H.a_intent = I_HARM
	H.set_stamina_weight("Power", "Balanced")
	var/ordinary_cost = H.combat_weapon_swing_stamina(tool)
	tool.attack(T, H)
	effort_check(H.stats["stamina"][1] == 100 - ordinary_cost && T.received_force == tool.force, "Balanced swing preserves its cost and force")
	H.set_stamina_weight("Power", "Push")
	H.stats["stamina"][1] = 2
	tool.attack(T, H)
	effort_check(T.received_force == tool.force * 1.2 && !H.stats["stamina"][1], "Push swing buys bounded force and spends normal stamina first")
	var/left = H.stamina_reserve_left()
	effort_check(abs(left - (12 - (ordinary_cost * 1.5 - 2))) < 0.01, "swing borrows only its shortfall")
	effort_check(H.pay_running_effort(1) == 1.2 && abs(H.stamina_reserve_left() - (left - 1.5)) < 0.01, "running draws from that same reserve")
	left = H.stamina_reserve_left()
	effort_check(!H.exert_stamina("Footwork", 15) && H.stamina_reserve_left() == left, "over-budget effort is refused without a partial debit")
	H.set_stamina_weight("Power", "Conserve")
	H.set_stamina_weight("Movement", "Balanced")
	effort_check(H.stamina_reserve_left() == left && !H.stamina_conserve_ticks, "switching categories leaves the reserve and recovery untouched")
	H.stats["stamina"][1] = 50
	H.Life()
	var/rest_gain = H.stats["stamina"][1] - 50
	effort_check(rest_gain > 0 && H.stamina_reserve_left() == left, "ordinary rest restores the normal pool before the reserve")
	H.stats["stamina"][1] = 50
	ordinary_cost = H.combat_weapon_swing_stamina(tool)
	tool.attack(T, H)
	effort_check(abs(T.received_force - tool.force * 0.8) < 0.01, "a conserved swing has lower force ([T.received_force])")
	effort_check(abs(50 - H.stats["stamina"][1] - ordinary_cost * 0.65) < 0.01, "a conserved swing spends less ([50 - H.stats["stamina"][1]] vs usual [ordinary_cost])")
	H.set_stamina_weight("Power", "Balanced")
	var/before = H.stats["stamina"][1]
	H.Life()
	effort_check(abs(H.stats["stamina"][1] - before - rest_gain * 0.75) < 0.01, "only recent conserved work slows recovery, even after changing the setting")
	H.Life()
	H.Life()
	before = H.stats["stamina"][1]
	H.Life()
	effort_check(abs(H.stats["stamina"][1] - before - rest_gain) < 0.01, "ordinary recovery resumes after three Life ticks")
	H.stats["stamina"][1] = H.diet_stamina_cap()
	H.Life()
	effort_check(H.stamina_reserve_left() > left, "a tick beginning at normal capacity replenishes reserve")
	H.stats["stamina"][1] = 50
	var/obj/structure/cellar_pump/lever/pump = new(get_turf(H))
	pump.pumped_until = world.time + 2700
	H.set_stamina_weight("Work", "Push")
	pump.attack_hand(H)
	effort_check(!pump.busy && abs(50 - H.stats["stamina"][1] - 3) < 0.01, "one completed Push stroke charges three stamina")
	pump.pumped_until = world.time + 2900
	before = H.stats["stamina"][1]
	pump.attack_hand(H)
	effort_check(!pump.busy && H.stats["stamina"][1] == before, "a stroke that already reaches the dry limit spends no extra stamina")
	pump.pumped_until = world.time
	pump.stroke(1.2)
	effort_check(pump.pumped_until == world.time + 360, "a Push pump stroke gives 360 deciseconds of drainage")
	H.set_stamina_weight("Footwork", "Push")
	H.defense_intent = I_DODGE
	H.lying = FALSE
	before = H.stats["stamina"][1]
	H.attempt_dodge()
	effort_check(H.stats["stamina"][1] == before - 6, "a Push dodge attempt is charged whether it lands or misses")
	H.defense_intent = I_PARRY
	before = H.stats["stamina"][1]
	H.attempt_dodge()
	effort_check(H.stats["stamina"][1] == before, "no dodge effort is spent outside dodge stance")
	H.SetWeakened(8)
	H.next_get_up = 0
	before = H.stats["stamina"][1]
	var/usual_wait = H.get_up_delay()
	var/started = world.time
	var/stood = H.try_get_up()
	effort_check(stood && !H.weakened && world.time - started < usual_wait, "Push gets the character back up sooner")
	effort_check(H.stats["stamina"][1] == before - 22.5, "Push rise pays its Footwork cost once")
	var/mob/living/human/carrier = new(locate(13, 13, 1))
	var/mob/living/human/passenger = new(locate(14, 13, 1))
	passenger.Weaken(100)
	passenger.lying = TRUE
	var/obj/item/weapon/grab/G = new(carrier, passenger)
	carrier.put_in_active_hand(G)
	G.state = GRAB_AGGRESSIVE
	G.fireman_carry_click()
	carrier.m_intent = "run"
	carrier.stats["stamina"] = list(10, 100)
	effort_check(G.carrying && carrier.grab_move_delay() == 0.25 && carrier.stats["stamina"][1] == 9, "ordinary loaded run keeps its pace and one-point cost")
	carrier.set_stamina_weight("Work", "Conserve")
	before = carrier.stats["stamina"][1]
	effort_check(carrier.grab_move_cost() == 1 && carrier.stats["stamina"][1] == before, "Check Movement quotes the slower carry without spending")
	effort_check(carrier.grab_move_delay() == 1 && abs(before - carrier.stats["stamina"][1] - 0.65) < 0.01, "conserved carrying saves stamina")
	carrier.set_stamina_weight("Work", "Push")
	carrier.stats["stamina"][1] = 0
	effort_check(carrier.grab_move_delay() == 0 && carrier.stamina_reserve_spent == 1.5, "a pushed carry removes its extra delay and borrows from reserve")
	carrier.set_stamina_weight("Movement", "Push")
	before = carrier.stamina_reserve_left()
	effort_check(abs(carrier.movement_check_intent_mult() - 1 / 1.2) < 0.001 && carrier.stamina_reserve_left() == before, "Check Movement previews paid running without drawing on reserve")
	G.stop_fireman_carry()
	// A fresh runner on an empty strip has no lingering knockdown, grab or combat target.
	var/mob/living/human/runner = new(locate(5, 5, 1))
	var/datum/agent_identity/identity = new
	var/datum/agent_character/running_character = new
	running_character.body = runner
	agent_characters[runner] = running_character
	runner.m_intent = "run"
	runner.set_stamina_weight("Movement", "Push")
	runner.stats["stamina"][1] = 0
	runner.stamina_reserve_spent = 8
	var/list/step_result = agent_control.agent_walk_step(identity, running_character, NORTH, TRUE)
	effort_check(step_result["moved"] && runner.y == 6 && runner.stamina_reserve_spent == 9.5 && runner.m_intent == "run", "a normal agent running step spends shared reserve and can continue (y=[runner.y], debt=[runner.stamina_reserve_spent], [runner.m_intent])")
	step_result = agent_control.agent_walk_step(identity, running_character, NORTH, TRUE)
	effort_check(step_result["moved"] && runner.y == 7 && runner.stamina_reserve_spent == 11 && runner.m_intent == "walk", "the runner slows once the shared reserve cannot fund another step (y=[runner.y], debt=[runner.stamina_reserve_spent], [runner.m_intent])")
	agent_characters -= runner
	var/obj/screen/needs/hud = new
	hud.parentmob = H
	H.stamina_reserve_spent = 0
	hud.update_icon()
	effort_check(hud.overlays.len == 3, "the full reserve leaves the ordinary HUD unchanged")
	H.stamina_reserve_spent = 4
	hud.update_icon()
	effort_check(hud.overlays.len == 4, "a shared-reserve notch appears below the normal bar after borrowing")
	H.set_stamina_weight("Footwork", "Conserve")
	H.set_stamina_weight("Movement", "Push")
	H.stamina_conserve_ticks = 2
	H.stamina_menu()
	var/datum/nanoui/window = GLOB.nanomanager.get_open_ui(H, H, "stamina")
	text2file(json_encode(window.agent_screen_data()), "stamina-menu.json")
	agent_control.agent_screen(C, list("screen" = "Stamina", "act" = "effort_work", "value" = "Conserve"), TRUE)
	text2file(json_encode(window.agent_screen_data()), "stamina-menu-click.json")
	GLOB.nanomanager.close_user_uis(H, H)
	agent_characters -= H
	H.persistence_owner_ckey = "effortfixture"
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/savefile/F = new("effort.sav")
	F["/format_version"] << 2
	var/entry = map_storage.BuildVarDirectory(F, H, 1)
	F.Flush()
	F = null
	F = new("effort.sav")
	map_storage.clear_bookkeeping()
	var/mob/living/human/restored = map_storage.Load_Entry(F, entry, starting_loc = site)
	effort_check(restored && restored != H && restored.stamina_weights ~= H.stamina_weights, "a new body restores independent choices")
	effort_check(restored && restored.stamina_reserve_spent == H.stamina_reserve_spent && restored.stamina_conserve_ticks == 2, "save and load preserve reserve debt and recent exertion")
	var/savefile/legacy = new("legacy.sav")
	legacy["/entries/1/type"] << /mob/living/human
	map_storage.clear_bookkeeping()
	var/mob/living/human/old = map_storage.Load_Entry(legacy, 1, starting_loc = locate(18, 18, 1))
	effort_check(old && !old.stamina_weights && old.stamina_weight("Work") == "Balanced" && old.stamina_reserve_left() == 12 && !old.stamina_conserve_ticks, "a legacy body with no effort fields loads Balanced and fully rested")

/proc/resource_power_checks(mob/living/human/H)
	H.set_stamina_weight("Power", "Balanced")
	H.stats["stamina"][1] = 100
	effort_check(resource_power_delay(H, 60, 4) == 60 && H.stats["stamina"][1] == 96, "Balanced chopping keeps its time")
	H.set_stamina_weight("Power", "Push")
	H.stats["stamina"][1] = 100
	effort_check(abs(resource_power_delay(H, 120, 6) - 100) < 0.01 && H.stats["stamina"][1] == 91, "Push mining shortens the actual wait and spends more")
	H.set_stamina_weight("Power", "Conserve")
	H.stats["stamina"][1] = 100
	effort_check(resource_power_delay(H, 120, 6) == 150 && abs(H.stats["stamina"][1] - 96.1) < 0.01, "Conserve mining lengthens the wait and spends less")
	H.set_stamina_weight("Power", "Push")
	H.stats["stamina"][1] = 3
	effort_check(abs(resource_power_delay(H, 60, 4) - 50) < 0.01 && H.stats["stamina"][1] == 0 && H.stamina_reserve_spent == 3, "Push chopping can draw exactly the shortfall")
	H.stamina_reserve_spent = 12
	H.stats["stamina"][1] = 5
	effort_check(resource_power_delay(H, 60, 4) == 60 && H.stats["stamina"][1] == 1, "unfunded Push drops to the normal timed action")
	effort_check(resource_power_delay(H, 60, 4) == 75 && H.stats["stamina"][1] == 1, "exhausted players can still work slowly")
	H.stats["stamina"][1] = 100
	H.may_do_after = FALSE
	effort_check(resource_power_delay(H, 60, 4) == 60 && H.stats["stamina"][1] == 100, "a repeated action rejected by do_after spends nothing")
	H.may_do_after = TRUE
	H.stamina_reserve_spent = 0
	H.stamina_conserve_ticks = 0
