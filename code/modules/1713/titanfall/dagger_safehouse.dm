// Persistent Dagger Shuttle safehouse region, two-door party airlock, and
// Helm / Armory / Black Market / Firing Range terminals + TGUI bridge.
// Activates code/modules/1713/extraction/instances.dm (dagger_home_draft_v4).

/// Returns the static template descriptor matching maps/WIP/dagger_train_home.template.json.
/proc/dagger_shuttle_template()
	var/static/list/template
	if (!template)
		template = list(
			"schema" = 1,
			"template_id" = "dagger_home_draft_v4",
			"revision" = 1,
			"width" = 30,
			"height" = 102,
			"decks" = list(
				list("layer" = 1, "id" = "ground"),
				list("layer" = 2, "id" = "upper_1"),
				list("layer" = 3, "id" = "upper_2"),
				list("layer" = 4, "id" = "roof")),
			"berths" = list("raid_west", "raid_east"))
	return template

/// Returns the lazy singleton persistent Dagger safehouse region manager.
/proc/dagger_safehouse_region()
	var/static/datum/dagger_safehouse_region/region
	if (!region)
		region = new
	return region

/datum/dagger_safehouse_region
	var/tmp/datum/extraction_instance_ledger/ledger
	var/tmp/datum/extraction_instance_registry/registry
	var/tmp/list/home_tokens
	var/tmp/list/home_origins
	var/tmp/list/berth_tokens
	var/tmp/list/party_shuttles
	var/tmp/map_id = "dagger_safehouse_region"
	var/tmp/generation = "gen_1"

/datum/dagger_safehouse_region/New()
	..()
	ledger = new
	registry = new(map_id, generation)

/// Configures the runtime map incarnation scope for the Dagger region registry.
/datum/dagger_safehouse_region/proc/configure_scope(scope_map, scope_generation)
	if (!extraction_instance_id(scope_map) || !extraction_instance_id(scope_generation))
		return FALSE
	map_id = scope_map
	generation = scope_generation
	registry = new(map_id, generation)
	home_tokens = null
	home_origins = null
	berth_tokens = null
	party_shuttles = null
	return TRUE

/// Reserves a persistent 4-deck Dagger shuttle z-interval for party_id at origin within world bounds.
/datum/dagger_safehouse_region/proc/allocate_dagger(instance_id, party_id, list/origin, list/bounds)
	var/list/record = list(
		"schema" = 1,
		"instance_id" = instance_id,
		"party_id" = party_id,
		"kind" = "dagger",
		"template_id" = "dagger_home_draft_v4",
		"template_revision" = 1)
	if (!ledger.register(record))
		return null
	var/datum/extraction_instance_token/token = registry.reserve_home(record, dagger_shuttle_template(), origin, bounds, map_id, generation)
	if (!token)
		return null
	LAZYINITLIST(home_tokens)
	LAZYINITLIST(home_origins)
	LAZYINITLIST(party_shuttles)
	home_tokens[instance_id] = token
	home_origins[instance_id] = origin.Copy()
	party_shuttles[party_id] = instance_id
	return token

/// Releases the runtime 4-deck z-interval lease for instance_id while keeping its logical ledger record.
/datum/dagger_safehouse_region/proc/release_dagger(instance_id)
	if (!home_tokens || !home_tokens[instance_id])
		return FALSE
	var/datum/extraction_instance_token/token = home_tokens[instance_id]
	if (!registry.release_home(instance_id, token, map_id, generation))
		return FALSE
	home_tokens -= instance_id
	if (home_origins) home_origins -= instance_id
	return TRUE

/// Atomically claims one destination berth (raid_west or raid_east) for a Frontier raid.
/datum/dagger_safehouse_region/proc/claim_berth(destination_id, berth_id)
	var/datum/extraction_instance_token/token = registry.acquire_berth(destination_id, berth_id, map_id, generation)
	if (!token)
		return null
	LAZYINITLIST(berth_tokens)
	berth_tokens["[destination_id]:[berth_id]"] = token
	return token

/// Releases a previously claimed destination berth.
/datum/dagger_safehouse_region/proc/release_berth(destination_id, berth_id)
	var/key = "[destination_id]:[berth_id]"
	if (!berth_tokens || !berth_tokens[key])
		return FALSE
	var/datum/extraction_instance_token/token = berth_tokens[key]
	if (!registry.release_berth(destination_id, berth_id, token, map_id, generation))
		return FALSE
	berth_tokens -= key
	return TRUE

/// Returns TRUE when atom A sits inside the ground-deck protected safe compartment (x0..29, y0..38, z0).
/datum/dagger_safehouse_region/proc/in_safe_compartment(instance_id, atom/A)
	if (!A || !home_origins || !home_origins[instance_id])
		return FALSE
	var/list/origin = home_origins[instance_id]
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	return T.z == origin[3] && T.x >= origin[1] && T.x <= origin[1] + 29 && T.y >= origin[2] && T.y <= origin[2] + 38

/// Applies one passive sustenance tick to an authorized party member inside the protected rear compartment.
/datum/dagger_safehouse_region/proc/apply_sustenance(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD)
		return FALSE
	var/applied = FALSE
	if (H.nutrition < 400)
		H.nutrition = min(400, H.nutrition + 4)
		applied = TRUE
	if (H.water < 400)
		H.water = min(400, H.water + 4)
		applied = TRUE
	return applied

// ---------------------------------------------------------------------------
// Two-door party airlock with interlock and permanent-structure protection
// ---------------------------------------------------------------------------

/obj/structure/simple_door/dagger_airlock
	name = "dagger airlock door"
	desc = "An armored party airlock door. Only owning crew members can cycle it, and both airlock doors can never be open at once."
	not_movable = TRUE
	not_disassemblable = TRUE
	var/party_id = ""
	var/airlock_pair_id = "dagger_airlock"
	var/crew = ""

/obj/structure/simple_door/dagger_airlock/New(newloc, material_name)
	..(newloc, "steel")
	name = initial(name)

/obj/structure/simple_door/dagger_airlock/proc/authorized_user(mob/user)
	var/mob/living/human/H = user
	if (!istype(H))
		return FALSE
	if (length(crew) && H.train_raid_crew == crew)
		return TRUE
	if (length(party_id) && H.client && "ckey:[H.client.ckey]" == party_id)
		return TRUE
	return FALSE

/obj/structure/simple_door/dagger_airlock/proc/partner_door_open()
	for (var/obj/structure/simple_door/dagger_airlock/other in range(8, src))
		if (other != src && other.airlock_pair_id == airlock_pair_id && (other.state || other.isSwitchingStates))
			return TRUE
	return FALSE

/obj/structure/simple_door/dagger_airlock/door_hand_locked(mob/user)
	return !authorized_user(user)

/obj/structure/simple_door/dagger_airlock/canOpen(mob/user)
	if (!authorized_user(user))
		return FALSE
	if (!state && partner_door_open())
		to_chat(user, SPAN_WARNING("Close the other airlock door first."))
		return FALSE
	return TRUE

/obj/structure/simple_door/dagger_airlock/door_kick(mob/user)
	to_chat(user, SPAN_WARNING("The armored airlock bulkhead does not budge."))
	return

/obj/structure/simple_door/dagger_airlock/attackby(obj/item/weapon/W, mob/user)
	if (!authorized_user(user))
		door_rattle(user)
		return
	return door_intent_interact(user)

/obj/structure/simple_door/dagger_airlock/bullet_act(obj/item/projectile/P)
	return

/obj/structure/simple_door/dagger_airlock/ex_act(severity)
	return

/obj/structure/simple_door/dagger_airlock/fire_act(temperature)
	return

/obj/structure/simple_door/dagger_airlock/TemperatureAct(temperature)
	return

/obj/structure/simple_door/dagger_airlock/CheckHardness()
	return

/obj/structure/simple_door/dagger_airlock/Dismantle(devastated = FALSE)
	return

// ---------------------------------------------------------------------------
// Dagger Shuttle Terminals (Helm, Armory, Black Market, Firing Range) + TGUI
// ---------------------------------------------------------------------------

/obj/structure/dagger_terminal
	name = "dagger shuttle terminal"
	desc = "Shipboard control terminal for the Dagger shuttle."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/terminal_tab = "helm" // "helm", "armory", "black_market", "firing_range"
	var/crew = "west"
	var/party_id = ""

/obj/structure/dagger_terminal/helm
	name = "dagger helm terminal"
	desc = "Controls shuttle fuel, boarding pass clearance, berth docking, and Frontier raid launch."
	terminal_tab = "helm"

/obj/structure/dagger_terminal/armory
	name = "dagger armory terminal"
	desc = "Equips Pilot jumpkits and swaps Grapple, Stim, and Cloak tactical rigs."
	terminal_tab = "armory"

/obj/structure/dagger_terminal/black_market
	name = "frontier black market terminal"
	desc = "Trade salvage for fuel cells, boarding passes, lift balloons, and Frontier tactical gear."
	terminal_tab = "black_market"

/obj/structure/dagger_terminal/firing_range
	name = "dagger firing range terminal"
	desc = "Monitors onboard shooting range targets and resets hit telemetry."
	terminal_tab = "firing_range"

/obj/structure/dagger_terminal/ex_act(severity)
	return

/obj/structure/dagger_terminal/bullet_act(obj/item/projectile/P)
	return

/// Returns the reserve storage key for this Dagger shuttle terminal.
/obj/structure/dagger_terminal/proc/reserve_key()
	return length(party_id) ? "dagger:[party_id]" : "dagger_crew:[crew || "west"]"

/// Builds the TGUI payload for H using this Dagger shuttle terminal.
/obj/structure/dagger_terminal/proc/dagger_tgui_data(mob/living/human/H)
	var/obj/map_metadata/train_raid/TR = map
	var/datum/train_raid_crew/C = istype(TR) ? TR.crew(crew) : null
	var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(H)
	var/list/range_targets = list()
	for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
		range_targets += list(T.telemetry())
	var/datum/extraction_session/S = H.extraction_session
	return list(
		"active_tab" = terminal_tab,
		"shuttle_name" = C ? "[C.title] Dagger Shuttle" : "Dagger Shuttle",
		"captain" = C?.captain || "Unassigned",
		"state" = C?.state || "home",
		"status_text" = C ? C.status_text() : "Docked in persistent safehouse berth.",
		"fuel" = C ? C.fuel : 6,
		"fuel_max" = 20,
		"clearance" = C ? train_raid_section_name(C.clearance) : "rear cars",
		"remaining_text" = istype(TR) ? TR.remaining_text() : "Safe",
		"has_jumpkit" = !!kit,
		"tactical_mode" = kit ? kit.tactical_mode : (H.pilot_tactical_mode || "grapple"),
		"boost_charges" = kit ? kit.sync_charges() : 0,
		"market_items" = warzone_shared_market().legacy_shuttle_items(),
		"range_targets" = range_targets,
		"mission" = frontier_current_mission().to_tgui_data(),
		"mission_contracts" = list(
			list("id" = "sabotage", "name" = "Sabotage Power Conduits", "desc" = "Destroy or breach 2 IMC power conduits."),
			list("id" = "intel_slice", "name" = "Slice Intel Terminals", "desc" = "Hack 2 intel terminals against drop-pod waves."),
			list("id" = "vip_rescue", "name" = "VIP Rescue", "desc" = "Rescue the trapped Frontier engineer and extract."),
			list("id" = "titan_hunt", "name" = "Apex Titan Hunt", "desc" = "Destroy the sector's Apex Boss Auto-Titan.")),
		"squad_roster" = frontier_get_commando_roster(H),
		"career" = warzone_career_tgui_data(H, S?.profile),
		"shared_market" = warzone_shared_market().to_tgui_data(H),
		"reserves" = warzone_get_reserves(S?.profile, reserve_key()))

/// Opens or refreshes the Dagger Shuttle TGUI terminal for H.
/obj/structure/dagger_terminal/proc/open_dagger_tgui(mob/living/human/H, datum/nanoui/ui = null, force_open = TRUE)
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return FALSE
	if (!H.client && !(islist(agent_characters) && agent_screen_viewer(H)))
		return FALSE
	open_tgui(H, DAGGER_SHUTTLE_TGUI_KEY, "dagger_shuttle_terminal.tmpl", name, 780, 600, dagger_tgui_data(H), ui, force_open)
	return TRUE

/obj/structure/dagger_terminal/attack_hand(mob/user, icon_x, icon_y)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (open_dagger_tgui(H))
		return
	var/choice = WWinput(H, "Dagger Shuttle Armory & Controls. Equip Pilot Jumpkit or choose tactical mode.", name, "Close", list("Equip Jumpkit (Grapple)", "Equip Jumpkit (Stim)", "Equip Jumpkit (Cloak)", "Reset Firing Range", "Close"))
	if (!Adjacent(H) || H.stat != CONSCIOUS)
		return
	switch (choice)
		if ("Equip Jumpkit (Grapple)")
			equip_pilot_kit(H, "grapple")
			to_chat(H, SPAN_NOTICE("Pilot jumpkit equipped with Grapple tactical."))
		if ("Equip Jumpkit (Stim)")
			equip_pilot_kit(H, "stim")
			to_chat(H, SPAN_NOTICE("Pilot jumpkit equipped with Stim tactical."))
		if ("Equip Jumpkit (Cloak)")
			equip_pilot_kit(H, "cloak")
			to_chat(H, SPAN_NOTICE("Pilot jumpkit equipped with Cloak tactical."))
		if ("Reset Firing Range")
			var/cleared = 0
			for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
				T.reset_stats()
				cleared++
			to_chat(H, "Reset [cleared] firing range target\s.")

/obj/structure/dagger_terminal/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (ui_key == DAGGER_SHUTTLE_TGUI_KEY)
		return open_dagger_tgui(user, ui, force_open)
	return ..()

/obj/structure/dagger_terminal/ui_actions(ui_key)
	if (ui_key == DAGGER_SHUTTLE_TGUI_KEY)
		return list(
			"depart_now", "match_speed", "run_slower", "run_faster",
			"equip_pilot", "set_tactical", "buy_market", "reset_range",
			"select_mission", "deploy_squad", "set_career",
			"buy_shared_market", "sell_shared_market", "claim_locker",
			"turn_in_water", "turn_in_power", "recharge_reserve")
	return ..()

/obj/structure/dagger_terminal/ui_action_fields(ui_key, action)
	if (ui_key == DAGGER_SHUTTLE_TGUI_KEY)
		switch (action)
			if ("equip_pilot", "set_tactical") return list("tactical")
			if ("buy_market", "buy_shared_market", "sell_shared_market") return list("item_id")
			if ("select_mission") return list("contract_id")
			if ("set_career") return list("career")
			if ("recharge_reserve") return list("kind")
	return ..()

/// Purchases a Frontier Black Market supply item through the shared Warzone Black Market ledger.
/obj/structure/dagger_terminal/proc/purchase_market_item(mob/living/human/H, item_id)
	return warzone_shared_market().buy_with_parts(H, item_id, null, "Dagger Shuttle", get_turf(H), FALSE)

/obj/structure/dagger_terminal/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	if (!ui || ui.ui_key != DAGGER_SHUTTLE_TGUI_KEY)
		return ..()
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return FALSE
	var/obj/map_metadata/train_raid/TR = map
	var/datum/train_raid_crew/C = istype(TR) ? TR.crew(crew) : null
	switch (action)
		if ("depart_now")
			if (C && H.train_raid_crew == crew) C.depart_now(H)
		if ("match_speed")
			if (C && H.train_raid_crew == crew) C.set_approach_speed(5)
		if ("run_slower")
			if (C && H.train_raid_crew == crew) C.set_approach_speed(4)
		if ("run_faster")
			if (C && H.train_raid_crew == crew) C.set_approach_speed(6)
		if ("equip_pilot")
			var/mode = params["tactical"]
			if (!(mode in list("grapple", "stim", "cloak"))) mode = "grapple"
			equip_pilot_kit(H, mode)
			to_chat(H, SPAN_NOTICE("Pilot jumpkit equipped ([mode])."))
		if ("set_tactical")
			var/mode = params["tactical"]
			if (mode in list("grapple", "stim", "cloak"))
				equip_pilot_kit(H, mode)
				to_chat(H, SPAN_NOTICE("Pilot tactical rig set to [mode]."))
		if ("buy_market")
			var/item_id = params["item_id"]
			if (istext(item_id))
				purchase_market_item(H, item_id)
		if ("reset_range")
			var/cleared = 0
			for (var/obj/structure/extraction_shooting_range_target/T in range(16, src))
				T.reset_stats()
				cleared++
			to_chat(H, "Reset [cleared] firing range target\s.")
		if ("select_mission")
			var/cid = params["contract_id"]
			if (cid in list("sabotage", "intel_slice", "vip_rescue", "titan_hunt"))
				frontier_current_mission().configure_contract(cid)
				to_chat(H, SPAN_NOTICE("Mission contract locked: [frontier_current_mission().title]."))
		if ("deploy_squad")
			frontier_ensure_squad_fill(H)
		if ("set_career")
			var/career = params["career"]
			if (career in list("scav", "pilot"))
				warzone_set_career(H, career, H.extraction_session)
		if ("buy_shared_market")
			var/item_id = params["item_id"]
			if (istext(item_id))
				warzone_shared_market().buy_with_parts(H, item_id, null, "Dagger Shuttle", get_turf(H), FALSE)
		if ("sell_shared_market")
			var/item_id = params["item_id"]
			if (istext(item_id))
				warzone_shared_market().sell_for_parts(H, item_id, null, "Dagger Shuttle", get_turf(H))
		if ("claim_locker")
			warzone_shared_market().claim_deliveries(H, get_turf(H))
		if ("turn_in_water")
			warzone_turn_in_reserve_item(H, "water", H.extraction_session, null, reserve_key())
		if ("turn_in_power")
			warzone_turn_in_reserve_item(H, "power", H.extraction_session, null, reserve_key())
		if ("recharge_reserve")
			var/kind = params["kind"]
			if (kind in list("water", "power"))
				warzone_recharge_reserve(H, kind, H.extraction_session, null, reserve_key())
	if (Adjacent(H) && H.stat == CONSCIOUS)
		open_dagger_tgui(H, ui, FALSE)
	return TRUE
