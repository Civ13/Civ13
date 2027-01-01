// ============================================================
// Player-built hulls (docs/craft-core.md): the tiller
// ------------------------------------------------------------
// Lay floors over water in any shape, free of the shore, set a tiller on one
// of them and commission the hull: every floor joined to the tiller's tile
// becomes one craft with a built body (craft/built_body.dm). She then sails
// like any ship: the tiller rings a speed, weighs the anchor, comes about and
// keeps the ship's papers. What is built aboard later rides along; "Refit"
// surveys the hull again after planks were added or cut away.
//
// The tiller saves the hull as offsets from its own tile, so a loaded world
// finds the hull again around the tiller wherever it lay.
// ============================================================

/obj/structure/hull_tiller
	name = "tiller"
	desc = "A tiller on its post, with a rudder under the planks. Set it on a floor built over water and commission the hull to sail her."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "ship_wheel"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	var/tmp/datum/craft/craft
	// Saved: the hull (json of body_state() with telegraph and anchor) and
	// the crew register, as text.
	var/hull_state = ""
	var/register_state = ""
	var/faction_ship_id // her row in the record of the faction she was built for (faction_vehicles.dm)

/obj/structure/hull_tiller/Destroy()
	var/obj/item/weapon/cartography_map/M = sea_chart()
	if (M)
		M.forceMove(get_turf(src))
	if (craft)
		var/datum/craft/C = craft
		craft = null
		C.crew_message(SPAN_WARNING("The tiller is gone: the [C.name] is a hull without a helm."))
		var/datum/craft_body/built/B = C.body
		if (istype(B))
			B.set_afloat(FALSE)
		qdel(C.body)
		qdel(C)
	return ..()

/// Returns the hull body of the tiller's craft, or null if it is not commissioned.
/obj/structure/hull_tiller/proc/body()
	return craft ? craft.body : null

// Surveys the floors around the tiller and makes (or remakes) the craft.
// Returns null when done, else the reason.
/// Commissions the hull around the tiller as a ship named hull_name with its bow toward heading. Returns a refusal text on failure.
/obj/structure/hull_tiller/proc/commission(hull_name = null, heading = null, list/crossing_offsets = null)
	if (craft?.ledger?.depth_disabled)
		return "Refloat her before refitting or recommissioning."
	var/turf/T = get_turf(src)
	// A refit would survey a holed tile out of her hull: patch her first.
	// A floor lifted from her edge is cut away from her shape, and at a
	// berth a floor lifted for a refit is meant to go (berth_refit.dm).
	if (craft && craft.ledger && craft.ledger.holes > 0 && !craft_berth(craft))
		var/inner = craft.ledger.inner_holes()
		if (inner > 0)
			return "Patch the [inner == 1 ? "hole" : "holes"] in her hull before she is surveyed again. A floor lifted from her edge is cut away by a refit, but not one inside her."
	var/survey = built_hull_survey(T, craft)
	if (istext(survey))
		return survey
	if (crossing_offsets)
		// Keep the packet's bay indices only for the exact surveyed hull.
		var/list/surveyed = survey
		if (crossing_offsets.len != surveyed.len)
			return "Her crossing record does not match the surveyed hull."
		var/list/ordered = list()
		for (var/list/O in crossing_offsets)
			var/turf/cell = locate(T.x + O[1], T.y + O[2], T.z)
			if (!(cell in surveyed) || (cell in ordered))
				return "Her crossing record does not match the surveyed hull."
			ordered += cell
		survey = ordered
	var/datum/craft_body/built/B = body()
	// A berth may ask more of her (berth_build.dm).
	var/obj/structure/berth = istype(T, /turf/floor/beach/water) ? null : berth_ground_at(T)
	var/berth_why = berth ? berth.berth_commission_refusal(survey, heading || (B ? B.dir : NORTH)) : null
	if (berth_why)
		return berth_why
	if (!B)
		B = new /datum/craft_body/built
		craft = new /datum/craft(B)
	if (B.placed())
		B.set_afloat(FALSE)
	B.adopt(survey, T, heading || B.dir)
	set_dir(B.dir) // whoever is at the wheel looks to her bow
	if (hull_name)
		B.hull_name = hull_name
		craft.name = hull_name
	// Her condition afloat: bilge water and what follows (hull_ledger.dm).
	craft.fit_ledger()
	// Decks built over her on the level above (or a hold below) before she was
	// commissioned become storeys of her own tiles at once (hull_storeys.dm).
	raise_old_hold()
	return null

// Strikes the hull: the floors stay where they are, nothing sails.
/// Strikes the hull's commission, ending any voyage and removing its craft and hull body.
/obj/structure/hull_tiller/proc/decommission()
	if (!craft)
		return
	end_voyage(null) // A struck or stripped hull is on no voyage, and shows no sea.
	var/datum/craft/C = craft
	craft = null
	var/datum/craft_body/built/B = C.body
	if (istype(B))
		B.set_afloat(FALSE)
	qdel(C.body)
	qdel(C)

/obj/structure/hull_tiller/before_save()
	..()
	var/datum/craft_body/built/B = body()
	if (!B || !B.placed())
		hull_state = ""
		register_state = ""
		return
	var/list/state = B.body_state()
	// A temporary character-control order cannot survive a reload.
	state["speed"] = craft.agent_sea_approach ? VESSEL_SPEED_STOP : craft.speed
	state["anchored"] = craft.anchored
	// Her place and motion on the open sea chart (open_sea_chart.dm).
	var/list/passage = craft.open_sea_state()
	if (passage)
		state["sea"] = passage
	if (craft.ledger)
		state["ledger"] = craft.ledger.to_list()
	// Her free course and rudder (hull_course.dm).
	if (isnum(craft.course))
		state["course"] = craft.course
	if (craft.rudder)
		state["rudder"] = craft.rudder
	if (isnum(craft.steer_to))
		state["steer_to"] = craft.steer_to
	if (craft.astern)
		state["astern"] = TRUE
	// What she flies at the masthead (prizes.dm).
	if (craft.colours)
		state["colours"] = craft.colours
	// Her name for piracy (sea_names.dm).
	if (craft.piracy)
		state["piracy"] = craft.piracy
	hull_state = json_encode(state)
	register_state = (craft.register && craft.register.party) ? craft.register.register_state() : ""

/obj/structure/hull_tiller/after_load()
	..()
	if (craft || !hull_state)
		return
	var/list/state = null
	try
		state = json_decode(hull_state)
	catch
		return
	var/datum/craft_body/built/B = new
	if (!B.restore_state(state, get_turf(src)))
		qdel(B)
		return
	set_dir(B.dir) // saved before commission() turned the wheel to her bow
	craft = new /datum/craft(B)
	craft.anchored = state["anchored"] ? TRUE : FALSE
	// A record with no ledger is from before there were any: an empty one
	// still tells her she is an old hull (hull_anchors.dm).
	craft.fit_ledger(islist(state["ledger"]) ? state["ledger"] : list())
	if (register_state)
		craft.register = craft_register_restore(register_state)
	if (istext(state["colours"]))
		craft.colours = copytext(state["colours"], 1, 100)
	if (isnum(state["piracy"]))
		craft.piracy = clamp(round(state["piracy"]), 0, 1000)
	craft.course_restore(state["course"], state["rudder"], state["steer_to"])
	if (isnum(state["speed"]) && state["speed"] > 0)
		craft.astern = state["astern"] ? TRUE : FALSE
		craft.set_speed(state["speed"])
	if (islist(state["sea"]) && open_sea_world())
		craft.open_sea_restore(state["sea"])
	// A hold on the level below her and decks on the levels above, from
	// before they were storeys, come onto her own tiles once every level is in
	// (hull_hold.dm, hull_storeys.dm).
	addtimer(CALLBACK(src, PROC_REF(raise_old_hold)), 50)

/// Brings an old hold of this hull up under her deck.
/obj/structure/hull_tiller/proc/raise_old_hold()
	var/datum/craft_body/built/B = craft?.body
	if (!istype(B))
		return
	var/raised = B.raise_level_hold()
	if (raised)
		log_game("Built hull [craft.name] at [x],[y],[z]: [raised] tile\s of her old hold brought up under her deck.")
	var/lowered = B.raise_level_decks()
	if (lowered)
		log_game("Built hull [craft.name] at [x],[y],[z]: [lowered] tile\s of her old decks above brought down onto her as storeys.")

/// Returns a text status line for the hull: size, speed, heading and open sides.
/obj/structure/hull_tiller/proc/status_text()
	if (!craft)
		return "The tiller is not commissioned. It must stand on a floor built over water, with the hull free of the shore."
	var/datum/craft_body/built/B = craft.body
	var/list/speeds = list("all stop", "slow ahead", "half ahead", "full ahead")
	var/upper = B.upper_tile_count()
	var/hold = B.lower_tile_count()
	var/top = upper ? B.top_tile_count() : 0
	var/list/open = open_sides()
	var/open_text = open.len ? " [open.len] side\s of her deck are open: rail them before she can be refitted." : ""
	var/astern_label = craft.speed >= VESSEL_SPEED_HALF ? "half astern" : "slow astern"
	var/ahead_label = (craft.dead_slow && craft.speed == VESSEL_SPEED_SLOW) ? "dead slow ahead" : speeds[craft.speed + 1]
	return "[capitalize(craft.name)]: [B.tile_count()] tiles of hull[upper ? "[hold ? "," : " and"] [upper] of upper deck[top ? " with [top] of second deck above" : ""]" : ""][hold ? " and [hold] of hold" : ""], [craft.astern && craft.speed > 0 ? astern_label : ahead_label][craft.heading_known() ? ", bow to the [dir2text(B.dir)]" : ""], anchor [craft.anchored ? "down" : "up"][craft.running_dark ? ", running dark" : ""], [craft.colours_text()][craft.grapple ? ", held by grappling lines" : ""]. [craft.drives_text()] [craft.magnetic_text()][craft.armour_text()][craft.ledger ? " [craft.ledger.status_text()]" : ""][open_text] [sea_chart_status()]"

/obj/structure/hull_tiller/examine(mob/user)
	..()
	to_chat(user, status_text())

/obj/structure/hull_tiller/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (!craft)
		// A spare tiller or steering oar on a commissioned deck: only the one
		// she was commissioned with steers her, so point the way to it.
		var/datum/craft/aboard = craft_at(get_turf(src))
		var/datum/craft_body/built/deck = aboard ? aboard.body : null
		if (istype(deck) && deck.placed())
			var/turf/helm = locate(deck.px, deck.py, deck.z)
			to_chat(H, SPAN_WARNING("This [name] does not steer the [aboard.name]. Her helm is the tiller or steering oar [get_dist(H, helm)] tile\s to the [dir2text(get_dir(H, helm))] of you: use that one to steer her or set out on a voyage."))
			return
		commission_menu(H)
		return
	var/obj/structure/bridge_helm/top_conn = craft_manned_upper_bridge(craft, H)
	if (top_conn)
		to_chat(H, SPAN_WARNING("The [top_conn.name] topside has the conn."))
		return
	mfd_context_station_used(H, src)
	open_helm_menu(H, src)

/// Opens the full helm order menu for H standing at station (either this tiller or an upper-deck /obj/structure/bridge_helm).
/obj/structure/hull_tiller/proc/open_helm_menu(mob/living/human/H, atom/station = src)
	if (!station)
		station = src
	mfd_context_station_used(H, station) // context_mfd.dm: the context display follows a helm worked
	sleep_sailing_helm_input(H)
	reclaim_agent_approach(H)
	craft.fit_drives()
	// At sea on the world chart (ship_voyage.dm), or bound for a land woken for
	// her (ship_crossing.dm): nobody steers until she is back, ashore or gone.
	if (voyage || crossing_hold_current())
		voyage_status_menu(H)
		return
	var/list/options = list("Chart station", "Sea chart", "Ship's papers", "Draw her lines", "Hail a ship", "Make for a berth")
	if (H.client && sea_edge_travel_on() && agent_control.enabled() && agent_control.allow_handover && craft.helm_access(H) == CRAFT_HELM_FREE)
		options += list("Prepare assisted sailing", "Authorize sleeping passage")
	// Open sides on her deck (hull_sides.dm).
	if (length(open_sides()))
		options += "Rail her sides"
	// Who stands at which station (hull_watch.dm).
	if (craft.ledger)
		options.Insert(4, "Muster the watch")
		options.Insert(5, "The ship's work")
	if (open_sea_world())
		options.Insert(2, "Open sea chart")
	// Off the edge of the map she can cross to a land across the sea (ship_crossing.dm).
	var/datum/craft_body/built/edge_body = craft.body
	if (istype(edge_body) && edge_body.at_map_edge() && !sea_edge_travel_on() && length(sea_crossing_destinations()))
		options.Insert(2, "Leave these waters")
	// Wake the land she is bound for before setting out (ship_edge_approach.dm).
	if (sea_edge_travel_on())
		options.Insert(2, "Send word ahead")
	// The linked boundary may be the edge of the map or an island's breakers.
	if (istype(edge_body) && edge_body.sea_edge_link())
		options.Insert(2, "Sail over the horizon")
	// Off a mainland's edge she can set out across the world chart (ship_voyage.dm).
	if (istype(edge_body) && edge_body.at_map_edge() && shard_group && shard_group.enabled)
		options.Insert(2, "Set out on a voyage")
	// A land across the sea nobody has settled yet (land_choices.dm).
	if (expedition_land_unsettled())
		options.Insert(2, "Settle this land")
	// Every player may claim one land across the sea as their own (land_choices.dm).
	var/own_claim = expedition_personal_claim_option(expedition_personal_claimant(H))
	if (own_claim)
		options.Insert(2, own_claim)
	// Over the sea edges to another land, the helm steering (voyage_plan.dm).
	options.Insert(2, voyage_plan_orders())
	// A refit to a draught at a berth (berth_refit.dm).
	options += refit_options(H)
	var/best = craft.max_speed()
	if (best >= VESSEL_SPEED_FULL)
		options += "Full ahead"
	if (best >= VESSEL_SPEED_HALF)
		options += "Half ahead"
	options += list("Slow ahead", "Dead slow ahead", "All stop", "Head north", "Head east", "Head south", "Head west", craft.anchored ? "Weigh anchor" : "Drop anchor", craft.running_dark ? "Show her lights" : "Run dark", craft.grapple ? (craft.grapple.thrower == craft ? "Cast off the grapple" : "Cut the grapple") : "Grapple a ship", "Refit the hull", "Strike the hull", "Cancel")
	// Oars and engines can back her; waterjets also offer Half astern (hull_astern.dm).
	if (craft.can_go_astern())
		if (craft.max_astern_speed() >= VESSEL_SPEED_HALF)
			options.Insert(options.Find("All stop"), "Half astern")
		options.Insert(options.Find("All stop"), "Slow astern")
	if (craft.has_active_azimuth_thruster())
		options.Insert(options.Find("All stop") + 1, list("Crab port", "Crab starboard"))
		if (craft.crab_dir)
			options.Insert(options.Find("Crab starboard") + 1, "Stop crabbing")
	if (craft.fitted_tug_winch())
		if (craft.tow_out)
			options.Insert(options.Find("Refit the hull"), list("Slew tow to port", "Slew tow to starboard", "Cast off tow"))
		else
			options.Insert(options.Find("Refit the hull"), "Pass tow hawser")
	// Going about across the wind under sail (hull_astern.dm).
	if (craft.course_free() && isnum(craft.tack_course()))
		options.Insert(options.Find("Head north"), "Tack")
	if (craft.anchored && craft.ledger?.weigh_time() > 0)
		options.Insert(options.Find("Weigh anchor") + 1, "Weigh anchor with a shanty")
	// The rudder, for a hull on a free course (hull_course.dm).
	if (craft.course_free())
		options.Insert(options.Find("Head north"), HULL_RUDDER_ORDERS)
	// Steering for a compass heading needs a compass aboard (sea_bearings.dm).
	if (!craft.heading_known())
		options -= list("Head north", "Head east", "Head south", "Head west")
	// Colours, striking them and prizes (prizes.dm).
	options.Insert(options.Find("Refit the hull"), craft.prize_helm_options(H))
	// The duty tally and sharing out a haul (crew_life.dm).
	options.Insert(options.Find("Refit the hull"), craft.articles_helm_options(H))
	// The same helm laid out large in a window or two (hull_mfd.dm).
	options.Insert(1, "Helm displays")
	var/choice = WWinput(H, status_text(), station.name, "Cancel", options)
	if (!choice || choice == "Cancel" || !craft || QDELETED(station) || !within_reach(H, station))
		return
	if (choice == "Helm displays")
		var/why = vehicle_mfd_open(H, station)
		if (why)
			to_chat(H, SPAN_WARNING(why))
		return
	helm_choice(H, choice, station)

// Carries out choice, one of the options the helm menu offers, for H at the
// tiller or elevated bridge helm. The menu and the helm displays (hull_mfd.dm)
// both order through it, so the refusals and the crew's words are the same.
/// Carries out the helm menu option choice for H standing at station (the tiller or an upper-deck bridge helm).
/obj/structure/hull_tiller/proc/helm_choice(mob/living/human/H, choice, atom/station = src)
	if (!station)
		station = src
	if (station == src)
		var/obj/structure/bridge_helm/top_conn = craft_manned_upper_bridge(craft, H)
		if (top_conn)
			to_chat(H, SPAN_WARNING("The [top_conn.name] topside has the conn."))
			return
	reclaim_agent_approach(H)
	if (choice in (list("Make for a berth", "Full ahead", "Half ahead", "Slow ahead", "Dead slow ahead", "Head north", "Head east", "Head south", "Head west", "Leave these waters", "Sail over the horizon", "Set out on a voyage", "Refit the hull") + HULL_RUDDER_ORDERS))
		var/plank = craft.gangplank_refusal()
		if (plank)
			to_chat(H, SPAN_WARNING(plank))
			return
	if (choice == "Sea chart")
		to_chat(H, craft.sea_chart_text())
		return
	if (choice == "Send word ahead")
		edge_call_ahead(H, sea_call_ahead_places(), "Send word ahead")
		return
	if (choice == "Open sea chart")
		craft.open_sea_menu(H, src)
		return
	if (choice == "Ship's papers")
		craft.papers(H, src)
		return
	if (choice == "Hail a ship")
		craft.hail_menu(H, src)
		return
	if (choice == "Muster the watch")
		if (craft.ledger)
			to_chat(H, SPAN_NOTICE(craft.ledger.muster_text()))
		return
	if (choice == "The duty tally" && craft.articles_helm_action(H, src, choice))
		return
	if (choice == "The ship's work")
		if (craft.ledger)
			to_chat(H, SPAN_NOTICE(craft.ledger.duties_text()))
		return
	// A registered hull answers to her crew (ship_papers.dm).
	if (choice == "Sail over the horizon" && agent_handover_in_progress(H)?.session_agent && craft.helm_access(H) != CRAFT_HELM_FREE)
		to_chat(H, SPAN_WARNING("The managed character needs ordinary permission to steer this ship."))
		return
	switch (craft.helm_access(H))
		if (CRAFT_HELM_CHAINED)
			to_chat(H, SPAN_WARNING("The tiller is chained. The [craft.name] is registered and none of her owners are about."))
			return
		if (CRAFT_HELM_FORCE)
			if (!craft.force_helm(H, src) || !craft)
				return
	if (choice in list("Prepare assisted sailing", "Authorize sleeping passage"))
		offer_sleep_sailing(H, choice == "Authorize sleeping passage")
		return
	if (choice != "Sail over the horizon" || !craft.sleep_sailing?.passage)
		craft.sleep_sailing?.stop("The crew took the helm.")
	if (craft.prize_helm_action(H, src, choice))
		return
	if (craft.articles_helm_action(H, src, choice))
		return
	if (choice == "Draw her lines")
		draw_lines(H)
		return
	if (refit_action(H, choice))
		return
	if (choice == "Rail her sides")
		rail_sides(H)
		return
	if (choice == "Leave these waters")
		crossing_menu(H)
		return
	if (choice == "Chart station")
		sea_chart_orders(H)
		return
	if (choice == "Set out on a voyage")
		voyage_menu(H)
		return
	if (choice == "Sail over the horizon")
		sea_edge_continue(H)
		return
	if (voyage_plan_order(H, choice))
		return
	if (choice == "Settle this land")
		settle_menu(H)
		return
	if (choice == "Claim this land" || choice == "Give up your claim")
		personal_claim_menu(H)
		return
	if (choice == "Make for a berth")
		if (craft.grapple)
			to_chat(H, SPAN_WARNING(craft.grapple_refusal()))
			return
		craft.dock_menu(H, src)
		return
	if (choice == "Run dark" || choice == "Show her lights")
		craft.dark_menu(H, src, choice == "Run dark")
		return
	if (choice == "Grapple a ship" || choice == "Cast off the grapple" || choice == "Cut the grapple")
		craft.grapple_menu(H, src)
		return
	if (craft.grapple && (choice in (list("Make for a berth", "Full ahead", "Half ahead", "Slow ahead", "Dead slow ahead", "Half astern", "Slow astern", "Crab port", "Crab starboard", "Tack", "Head north", "Head east", "Head south", "Head west", "Refit the hull") + HULL_RUDDER_ORDERS)))
		to_chat(H, SPAN_WARNING(craft.grapple_refusal()))
		return
	if (craft.tow_in && (choice in (list("Full ahead", "Half ahead", "Slow ahead", "Dead slow ahead", "Half astern", "Slow astern", "Crab port", "Crab starboard", "Tack"))))
		to_chat(H, SPAN_WARNING("She is under tow from the [craft.tow_in.tug ? craft.tow_in.tug.name : "tug"]; cast off the towline before working her drives."))
		return
	// Any ahead order ends going astern (hull_astern.dm).
	if (choice in list("Full ahead", "Half ahead", "Slow ahead", "Dead slow ahead"))
		craft.astern = FALSE
	switch (choice)
		if ("Full ahead") craft.set_speed(VESSEL_SPEED_FULL)
		if ("Half ahead") craft.set_speed(VESSEL_SPEED_HALF)
		if ("Slow ahead") craft.set_speed(VESSEL_SPEED_SLOW)
		if ("Dead slow ahead") craft.set_speed(VESSEL_SPEED_SLOW, TRUE)
		if ("All stop") craft.set_speed(VESSEL_SPEED_STOP)
		if ("Tack")
			if (craft.anchored)
				to_chat(H, SPAN_WARNING("Weigh anchor before going about."))
				return
			var/tack = craft.tack_course()
			if (!isnum(tack))
				to_chat(H, SPAN_WARNING("The wind is behind her: there is nothing to tack across."))
				return
			if (craft.voyage_plan)
				craft.voyage_plan.drop()
			craft.steer_course(tack)
			if (craft.speed <= 0 && craft.can_dock_warp())
				craft.dock_warping = TRUE
				craft.start_sailing()
			craft.crew_message(SPAN_NOTICE("[H] at the tiller: ready about! She goes about across the wind.[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
			return
		if ("Slow astern", "Half astern")
			var/ast_step = (choice == "Half astern") ? VESSEL_SPEED_HALF : VESSEL_SPEED_SLOW
			if (!craft.go_astern(ast_step))
				to_chat(H, SPAN_WARNING("She cannot go astern: [craft.last_refusal]."))
				return
			// A passage is sailed ahead (sea_passage.dm).
			craft.passage?.finish(null)
		if ("Crab port", "Crab starboard", "Stop crabbing")
			var/c_dir = (choice == "Crab port") ? -1 : ((choice == "Crab starboard") ? 1 : 0)
			var/c_err = craft.set_crab_order(c_dir)
			if (c_err)
				to_chat(H, SPAN_WARNING(c_err))
				return
			craft.ledger?.note_storm_pilot(c_dir ? H : null)
			craft.crew_message(SPAN_NOTICE("[H] at the helm: [lowertext(choice)]."))
			return
		if ("Pass tow hawser")
			var/obj/structure/tug_winch/W = craft.fitted_tug_winch()
			if (!W)
				to_chat(H, SPAN_WARNING("Bolt a towing winch to her deck before passing a hawser."))
				return
			var/list/cands = craft.nearby_tow_candidates()
			if (!cands.len)
				to_chat(H, SPAN_WARNING("No other commissioned vessel lies within [NAVAL_TUG_TOW_MAX_GAP] tiles of the hull."))
				return
			var/err_tow = craft.pass_tow_hawser(cands[1], W, H)
			if (err_tow)
				to_chat(H, SPAN_WARNING(err_tow))
			return
		if ("Cast off tow")
			if (craft.tow_out)
				var/t_name = craft.tow_out.towed ? craft.tow_out.towed.name : "vessel"
				craft.tow_out.release("[H] casts off the towing hawser from the [t_name].")
			return
		if ("Slew tow to port", "Slew tow to starboard")
			var/slew_err = craft.tug_slew_tow(choice == "Slew tow to starboard" ? 90 : -90, H)
			if (slew_err)
				to_chat(H, SPAN_WARNING(slew_err))
			return
		if ("Weigh anchor", "Weigh anchor with a shanty")
			// Her crew heave her anchors up (hull_capstan.dm).
			if (!weigh_anchor(H, choice == "Weigh anchor with a shanty") || !craft)
				return
			choice = "Weigh anchor"
		if ("Drop anchor") craft.set_anchor(TRUE)
		if ("Port rudder", "Hard to port", "Rudder amidships", "Starboard rudder", "Hard to starboard")
			if (!craft.course_free())
				return
			if (craft.voyage_plan)
				craft.voyage_plan.drop()
			craft.set_rudder(hull_rudder_value(choice))
			if (craft.speed <= 0 && !craft.anchored && craft.has_active_azimuth_thruster() && craft.rudder != 0)
				craft.dock_warping = FALSE
				craft.start_sailing()
			else if (craft.speed <= 0 && craft.can_dock_warp())
				craft.dock_warping = TRUE
				craft.start_sailing()
			craft.ledger?.note_storm_pilot(H)
			craft.crew_message(SPAN_NOTICE("[H] at the tiller: [lowertext(choice)]. [craft.course_still_note() || status_text()]"))
			return
		if ("Head north", "Head east", "Head south", "Head west")
			if (!craft.heading_known())
				to_chat(H, SPAN_WARNING("With no compass aboard there is no telling which way that is."))
				return
			var/heading = text2dir(copytext(choice, 6))
			if (craft.anchored)
				to_chat(H, SPAN_WARNING("Weigh anchor before coming about."))
				return
			if (craft.voyage_plan)
				craft.voyage_plan.drop()
			// On a free course the helm brings her round under way, on azimuth pods, or by dockside warping (hull_course.dm).
			if (craft.course_free())
				craft.steer_course(dir2angle(heading))
				if (craft.speed <= 0 && craft.has_active_azimuth_thruster())
					craft.dock_warping = FALSE
					craft.start_sailing()
				else if (craft.speed <= 0 && craft.can_dock_warp())
					craft.dock_warping = TRUE
					craft.start_sailing()
				craft.ledger?.note_storm_pilot(H)
				craft.crew_message(SPAN_NOTICE("[H] at the tiller: bring her round to the [dir2text(heading)].[craft.course_still_note() ? " [craft.course_still_note()]" : ""]"))
				return
			if (!craft.order_turn(heading))
				to_chat(H, SPAN_WARNING("She cannot come about here: [craft.last_refusal]."))
				return
			craft.ledger?.note_storm_pilot(H)
			if (craft.turning_to)
				craft.crew_message(SPAN_NOTICE("[H] at the tiller: coming about to the [dir2text(heading)]. [craft.glides() ? "Stand clear." : "Stand clear of the marked water."]"))
			return
		if ("Refit the hull")
			if (!craft.anchored)
				to_chat(H, SPAN_WARNING("Drop anchor before refitting."))
				return
			var/list/refit_survey = built_hull_survey(get_turf(src), craft)
			var/sides = istext(refit_survey) ? null : hull_sides_refusal(refit_survey)
			if (sides)
				to_chat(H, SPAN_WARNING(sides))
				return
			var/problem = commission()
			if (problem)
				to_chat(H, SPAN_WARNING(problem))
				return
			to_chat(H, SPAN_NOTICE("The hull is surveyed again. [status_text()]"))
			if (refit_code)
				report_refit(H, mark_refit(), FALSE)
			return
		if ("Strike the hull")
			if (craft.ledger?.depth_disabled)
				to_chat(H, SPAN_WARNING("Refloat her before striking the hull."))
				return
			if (WWinput(H, "Strike the [craft.name]? Her floors stay where they are, but she is no longer a ship and her papers are lost.", station.name, "No", list("Yes", "No")) != "Yes" || !craft || craft.ledger?.depth_disabled || QDELETED(station) || !within_reach(H, station))
				return
			log_game("[key_name(H)] struck the built hull [craft.name] at [x],[y],[z].")
			craft.crew_message(SPAN_NOTICE("[H] strikes the [craft.name]. She is a raft of planks again."))
			decommission()
			return
	if (choice in list("Full ahead", "Half ahead", "Slow ahead", "Slow astern", "Weigh anchor"))
		craft.ledger?.note_storm_pilot(H)
	else if (choice in list("All stop", "Drop anchor"))
		craft.ledger?.note_storm_pilot(null)
	else if (choice in list("Half astern", "Dead slow ahead"))
		var/mob/living/human/pilot = H
		craft.ledger?.note_storm_pilot(pilot)
	craft.crew_message(SPAN_NOTICE("[H] at the tiller: [choice]. [status_text()]"))

/// Asks H which way the bow should point and what to name her, then commissions the hull. Offers to rail open sides first.
/obj/structure/hull_tiller/proc/commission_menu(mob/living/human/H)
	var/survey = built_hull_survey(get_turf(src))
	if (istext(survey))
		to_chat(H, SPAN_WARNING(survey))
		return
	var/list/found = survey
	var/sides = hull_sides_refusal(found)
	if (sides)
		if (WWinput(H, sides, name, "Cancel", list("Rail her sides", "Cancel")) == "Rail her sides" && !craft && within_reach(H, src))
			rail_sides(H)
		return
	var/list/headings = list("Bow to the north" = NORTH, "Bow to the east" = EAST, "Bow to the south" = SOUTH, "Bow to the west" = WEST)
	var/choice = WWinput(H, "The hull around this tiller is [found.len] tiles of floor. Commission her? Choose where her bow points.", name, "Cancel", headings + list("Cancel"))
	if (isnull(headings[choice]) || craft || !within_reach(H, src))
		return
	var/hull_name = player_input(H, "Name her.", name, "hull", "text", null, TRUE)
	if (isnull(hull_name) || craft || !within_reach(H, src))
		return
	hull_name = sanitize(copytext(hull_name, 1, 40))
	if (!length(hull_name))
		hull_name = "hull"
	var/problem = commission(hull_name, headings[choice])
	if (problem)
		to_chat(H, SPAN_WARNING(problem))
		return
	log_game("[key_name(H)] commissioned the built hull [hull_name] ([found.len] tiles) at [x],[y],[z].")
	visible_message(SPAN_NOTICE("[H] commissions the [hull_name]. She lies at anchor."))
