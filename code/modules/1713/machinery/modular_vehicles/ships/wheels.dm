////////////WIP ship wheel////////////////////
/obj/structure/vehicleparts/shipwheel
	name = "ship wheel"
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "ship_wheel"
	layer = 2.99
	LAZY_VAR(/obj/structure/vehicleparts/axis, ship)
	var/spamtimer = -1
	var/lastdirchange = 0
	var/sails_on = FALSE
	var/tmp/mob/living/user = null
	var/reversed = FALSE

/// Opens the ship wheel interface for m.
/obj/structure/vehicleparts/shipwheel/proc/do_html(var/mob/m)
	if (m && ship)
		// An open window takes the new values in place; opening it afresh would blank it while it reloads.
		ui_interact(m, force_open = FALSE)

/obj/structure/vehicleparts/shipwheel/ui_actions(ui_key)
	return list("set_anchor", "set_sails", "set_heading_left", "set_heading_right", "set_rudder", "set_dead_slow", "set_reversed", "set_engine", "increase_speed", "decrease_speed", "bail_bilge", "take_channel", "plan_voyage", "helm_displays")

// The helm: heading and anchor always, sails with masts, engine and speed with an engine.
/obj/structure/vehicleparts/shipwheel/ui_interact(mob/viewer, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	if (!ship)
		GLOB.nanomanager.close_user_uis(viewer, src)
		return
	// A ship that steers freely turns by her rudder (naval/ship_free_steer.dm), not by quarter turns.
	var/list/rudder = rudder_row()
	// Only an engine can back her; a ship under sail alone has no Reverse.
	var/can_back = ship.engine || reversed
	var/list/heading_buttons = rudder ? (can_back ? list(panel_button("Reverse", "set_reversed", selected = reversed)) : list()) : (can_back ? list(panel_button("Turn left", "set_heading_left"), panel_button("Reverse", "set_reversed", selected = reversed), panel_button("Turn right", "set_heading_right")) : list(panel_button("Turn left", "set_heading_left"), panel_button("Turn right", "set_heading_right")))
	// With no compass aboard where the map hides north at sea, the wheel gives no compass heading (naval/sea_bearings.dm).
	var/obj/structure/vehicleparts/axis/ship/S = ship
	var/heading_word = (!istype(S) || S.heading_known()) ? dir2text(ship.dir) : "No compass aboard"
	// Steering freely she can lie at any angle: give it in degrees with the nearest point (craft/vehicle_free_steer_frame.dm).
	if (istype(S) && S.heading_known() && isnum(S.steer_heading))
		var/angle = round(S.steer_angle()) % 360
		heading_word = "[angle] degrees, [dir2text(angle2dir(angle))]"
	var/list/rows = list(panel_row("Heading", "[heading_word][reversed ? " (reversed)" : ""]", buttons = heading_buttons))
	if (rudder)
		rows += list(rudder)
		// Leading marks she can come in by (naval/harbour_approach.dm).
		var/list/channel = channel_row()
		if (channel)
			rows += list(channel)
		// Over the sea edges to another land (naval/voyage_plan.dm).
		var/list/bound = voyage_row()
		if (bound)
			rows += list(bound)
	rows += list(panel_row("Anchor", ship.anchor ? "Anchored" : "Lifted", buttons = list(panel_button(ship.anchor ? "Lift" : "Drop", "set_anchor"))))
	if (ship.masts.len >= 1)
		rows += list(panel_row("Sails", sails_on ? "Hoisted" : "Retracted", buttons = list(panel_button(sails_on ? "Retract" : "Hoist", "set_sails"))))
	if (ship.engine)
		rows += list(panel_row("Engine", ship.engine.on ? "On" : "Off", ship.engine.on ? "good" : "muted", list(panel_button(ship.engine.on ? "Turn off" : "Turn on", "set_engine"))))
		var/list/spd_btns = list(panel_button("Decrease", "decrease_speed"))
		if (istype(S) && !reversed && ship.engine.on)
			spd_btns += list(panel_button("Dead Slow", "set_dead_slow", selected = S.dead_slow && ship.moving && ship.currentspeed > 0))
		spd_btns += list(panel_button("Increase", "increase_speed"))
		rows += list(panel_row("Speed", speed2text(), buttons = spd_btns))
	// The HELM and CHART pages (naval/wheel_mfd.dm).
	if (istype(S))
		if (S.bilge_water > 0)
			rows += list(panel_row("Bilge", "[round(S.bilge_water)]/[S.max_bilge]", S.bilge_water >= S.max_bilge * 0.5 ? "bad" : "average", list(panel_button("Pump bilge", "bail_bilge"))))
		rows += list(panel_row("Displays", "", buttons = list(panel_button("Helm displays", "helm_displays"))))
	// Steering freely her heading turns on by itself, so the window keeps up with it.
	open_panel(viewer, name, 520, 400, list(panel_section("Helm", rows = rows)), ui = ui, force_open = force_open, auto_update = !!rudder)

/obj/structure/vehicleparts/shipwheel/interact(var/mob/m)
	if (user)
		if (!within_reach(src, user))
			SET_WEAK(user, null)
	if (!anchored)
		to_chat(m, "<span class = 'danger'>You need to fix it to the floor before using.</span>")
		SET_WEAK(user, null)
		return
	if (user && user != m)
		if (user.client)
			return
		else
			SET_WEAK(user, null)
	else
		SET_WEAK(user, m)
		if (ishuman(user))
			var/mob/living/human/H = user
			mfd_context_station_used(H, src)
			SET_WEAK_ON(H, limb_helm, src)
			H.limb_seat()
		do_html(user)

/obj/structure/vehicleparts/shipwheel/Topic(href, href_list, hsrc)

	var/mob/user = usr

	if (!user || user.lying)
		return

	user.face_atom(src)

	if (!within_reach(user, src))
		to_chat(user, "<span class = 'danger'>Get behind the wheel to use it.</span>")
		return FALSE

	if (!user.can_use_hands())
		to_chat(user, "<span class = 'danger'>You have no hands to use this with.</span>")
		return FALSE

	if (!anchored)
		to_chat(user, "<span class = 'danger'>You need to fix it to the floor before using.</span>")
		return FALSE

	if (ishuman(user))
		mfd_context_station_used(user, src)

	if (href_list["helm_displays"])
		var/why = vehicle_mfd_open(user, src)
		if (why)
			to_chat(user, SPAN_WARNING(why))
		return
	if (wheel_order(user, href_list))
		sleep(0.5)
		do_html(user)

/// Carries out the orders pressed at the wheel by user, the window's or a display's. Returns TRUE when the window needs to show what changed.
/obj/structure/vehicleparts/shipwheel/proc/wheel_order(mob/user, list/href_list)
	if (href_list["set_anchor"])
		if (ship)
			ship.anchor = !ship.anchor
			if (ship.anchor)
				visible_message("<b>[ship]</b>'s anchor is dropped!")
				// The anchor and going astern end a passage (naval/sea_passage.dm), as a hull's do.
				ship.steer_goal_end()
				ship.moving = FALSE
				ship.stopmovementloop()
			else
				visible_message("<b>[ship]'s</b> anchor is raised!")
				var/obj/structure/vehicleparts/axis/ship/S_ship = ship
				var/has_drive = istype(S_ship) ? ((sails_on && S_ship.masts.len && S_ship.ship_sail_factor() > 0) || (S_ship.engine && S_ship.engine.engine_propulsion_ready(TRUE) && S_ship.currentspeed > 0)) : ((sails_on && ship.masts.len) || (ship.engine && ship.engine.on && ship.currentspeed > 0))
				if (has_drive)
					ship.moving = TRUE
					ship.add_transporting()
					ship.startmovementloop()
			spamtimer = world.time + 20
	if (href_list["set_sails"])
		if (ship && ship.masts.len)
			if (world.time <= spamtimer)
				to_chat(user, SPAN_NOTICE("Wait a moment before adjusting the sails."))
				return FALSE
			var/next_sails = !sails_on
			for (var/obj/structure/vehicleparts/movement/sail/M in ship.masts)
				M.sails_on = next_sails
				M.update_icon()
			sails_on = next_sails
			spamtimer = world.time + 20
			if (next_sails)
				to_chat(user, "You hoist the sails on the [ship].")
			else
				to_chat(user, "You retract the sails on the [ship].")

	if (href_list["set_heading_left"])
		if (turndir(user,"left"))
			to_chat(user, "You turn the ship to the left.")
			spamtimer = world.time + 20
	if (href_list["set_heading_right"])
		if (turndir(user,"right"))
			to_chat(user, "You turn the ship to the right.")
			spamtimer = world.time + 20
	if (href_list["set_rudder"])
		if (wheel_set_rudder(user, href_list["set_rudder"]))
			spamtimer = max(spamtimer, world.time + 5)
	if (href_list["take_channel"])
		wheel_take_channel(user, href_list["take_channel"])
	if (href_list["plan_voyage"])
		wheel_plan_voyage(user, href_list["plan_voyage"])
	if (href_list["bail_bilge"])
		if (!ship)
			return FALSE
		if (world.time <= spamtimer)
			to_chat(user, SPAN_NOTICE("Wait a moment before pumping the bilge again."))
			return FALSE
		var/obj/structure/vehicleparts/axis/ship/S = ship
		if (istype(S) && S.bilge_water > 0)
			var/pumped = S.pump_bilge(15)
			if (pumped > 0)
				spamtimer = world.time + 20
				to_chat(user, SPAN_NOTICE("You pump water out of \the [S]'s bilge ([round(S.bilge_water)]/[S.max_bilge] left)."))
				return TRUE
		return FALSE
	if (href_list["set_dead_slow"])
		var/obj/structure/vehicleparts/axis/ship/S_ds = ship
		if (!istype(S_ds) || !S_ds.engine || !S_ds.engine.on)
			return FALSE
		if (S_ds.anchor)
			to_chat(user, SPAN_WARNING("Weigh anchor first."))
			return FALSE
		if (reversed)
			reversed = FALSE
			S_ds.reverse = FALSE
		S_ds.dead_slow = TRUE
		S_ds.currentspeed = 1
		var/ds_spd = max(NAVAL_MIN_STEP_DELAY, VESSEL_BASE_DELAY_DEAD_SLOW - 1)
		S_ds.vehicle_m_delay = ds_spd
		S_ds.moving = TRUE
		to_chat(user, "You set the speed to <b>dead slow ahead</b>.")
		playsound(loc, 'sound/effects/lever.ogg', 40, TRUE)
		S_ds.add_transporting()
		S_ds.startmovementloop()
		return TRUE
	if (href_list["set_reversed"])
		if (!ship)
			return FALSE
		// Only an engine backs her: a ship under sail alone cannot go astern.
		if (!reversed && !ship.engine)
			to_chat(user, SPAN_WARNING("A ship under sail alone cannot go astern."))
			return FALSE
		if (istype(ship, /obj/structure/vehicleparts/axis/ship))
			var/obj/structure/vehicleparts/axis/ship/S_rev = ship
			S_rev.dead_slow = FALSE
		if (!reversed)
			to_chat(user, "You reverse the [ship].")
			spamtimer = world.time + 20
			reversed = TRUE
			ship.reverse = TRUE
			if (ship.currentspeed > 1)
				ship.currentspeed = 1
				ship.vehicle_m_delay = ship.get_speed()
			ship.steer_goal_end()
		else
			to_chat(user, "You return the [ship] to the heading.")
			spamtimer = world.time + 20
			reversed = FALSE
			ship.reverse = FALSE
		return TRUE
//engine stuff
	if (href_list["set_engine"])
		if (!ship || !ship.engine)
			return FALSE
		else
			if (ship.engine.on)
				playsound(ship.engine.loc, ship.engine.ending_snd, 100, FALSE, 3)
				ship.engine.on = FALSE
				ship.engine.power_off_connections()
				ship.engine.currentspeed = 0
				ship.engine.currentpower = 0
				ship.engine.update_icon()
				return TRUE
			else
				var/was_on = ship.engine.on
				ship.engine.turn_on(user)
				return (ship?.engine && ship.engine.on != was_on)

	if (href_list["increase_speed"])
		if (!ship || !ship.engine)
			return FALSE
		var/obj/structure/vehicleparts/axis/ship/S_inc = ship
		var/was_dead_slow = istype(S_inc) && S_inc.dead_slow
		if (was_dead_slow)
			S_inc.dead_slow = FALSE
			ship.currentspeed = 0
		var/prev_speed = was_dead_slow ? 0 : ship.currentspeed
		if (ship.currentspeed < 0)
			ship.currentspeed = 0
		var/max_gear = reversed ? min(1, ship.speeds) : ship.speeds
		ship.currentspeed++
		if (ship.currentspeed > max_gear)
			ship.currentspeed = max_gear
			return (ship.currentspeed != prev_speed)

		else
			var/spd = ship.get_speed()
			ship.vehicle_m_delay = spd
			if (spd <= 0)
				return (ship.currentspeed != prev_speed)
			var/ahead = "ahead"
			if (reversed)
				ahead = "astern"
			if (ship.currentspeed == 1)
				ship.moving = TRUE
				to_chat(user, "You set the speed to <b>slow [ahead]</b>.")
				playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
				ship.vehicle_m_delay = spd
				ship.add_transporting()
				ship.startmovementloop()
				return TRUE
			else if (ship.currentspeed == 2)
				to_chat(user, "You change the speed to <b>half-speed [ahead]</b>.")
				playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
				ship.vehicle_m_delay = spd
				return TRUE
			else if (ship.currentspeed == 3)
				to_chat(user, "You change the speed to <b>full-speed [ahead]</b>.")
				playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
				ship.vehicle_m_delay = spd
				return TRUE
			else
				return (ship.currentspeed != prev_speed)

	if (href_list["decrease_speed"])
		if (!ship || !ship.engine)
			return FALSE
		if (ship && ship.engine && ship.currentspeed <= 0)
			if (ship.engine.on)
				to_chat(user, "You turn off the [ship.engine].")
				ship.engine.on = FALSE
				ship.moving = FALSE
				ship.currentspeed = 0
				ship.engine.update_icon()
				return TRUE
			return FALSE
		else
			if (istype(ship, /obj/structure/vehicleparts/axis/ship))
				var/obj/structure/vehicleparts/axis/ship/S_dec = ship
				S_dec.dead_slow = FALSE
			ship.currentspeed--
			var/spd = ship.get_speed()
			if (spd <= 0 || ship.currentspeed == 0)
				ship.moving = FALSE
				to_chat(user, "You stop the ship.")
				for (var/obj/structure/vehicleparts/movement/W in ship.wheels)
					W.update_icon()
				return TRUE
			else
				var/ahead = "ahead"
				if (reversed)
					ahead = "astern"
				if (ship.currentspeed == 1)
					ship.moving = TRUE
					to_chat(user, "You set the speed to <b>slow [ahead]</b>.")
					playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
					ship.vehicle_m_delay = spd
					ship.add_transporting()
					ship.startmovementloop()
					return TRUE
				else if (ship.currentspeed == 2)
					to_chat(user, "You change the speed to <b>half-speed [ahead]</b>.")
					playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
					ship.vehicle_m_delay = spd
					return TRUE
				else if (ship.currentspeed == 3)
					to_chat(user, "You change the speed to <b>full-speed [ahead]</b>.")
					playsound(loc, 'sound/effects/lever.ogg',40, TRUE)
					ship.vehicle_m_delay = spd
					return TRUE
				else
					return TRUE


	return TRUE

/// Returns the ship's current speed setting as text.
/obj/structure/vehicleparts/shipwheel/proc/speed2text()
	if (!ship)
		return ""
	if (!ship.engine)
		return "No Engine"
	if (ship.engine && !ship.engine.on)
		return "Engine Off"
	var/ahead = "Ahead"
	if (reversed)
		ahead = "Astern"

	if (ship.currentspeed == 1)
		var/obj/structure/vehicleparts/axis/ship/S_txt = ship
		if (istype(S_txt) && S_txt.dead_slow && !reversed)
			return "Dead Slow Ahead"
		return "Slow [ahead]"
	else if (ship.currentspeed == 2)
		return "Half-Speed [ahead]"
	else if (ship.currentspeed == 3)
		return "Full-Speed [ahead]"
	else if (ship.currentspeed == 0)
		return "Engine Idle"
	else
		return "Engine Off"
/// Turns the ship left or right per newdir for mob. Returns FALSE if it cannot turn now.
/obj/structure/vehicleparts/shipwheel/proc/turndir(var/mob/living/mob = null, var/newdir = "left")
	if (world.time <= lastdirchange)
		return FALSE
	lastdirchange = world.time+30
	if (!ship)
		return
	if (ship.moving == FALSE || ship.currentspeed == 0)
		return FALSE
	for(var/obj/effect/pseudovehicle/O in ship.components)
		for(var/obj/structure/vehicleparts/frame/VP in O.loc)
			if (VP.axis != ship)
				if (mob)
					to_chat(mob, "<span class='warning'>You can't turn, something is in the way!</span>")
				return FALSE
		for(var/obj/effect/pseudovehicle/PV in O.loc)
			if (PV.link != ship)
				if (mob)
					to_chat(mob, "<span class='warning'>You can't turn, something is in the way!</span>")
				return FALSE
/*
		var/turf/TF = get_turf(O)
		if (!istype(TF, /turf/floor/beach/water) && !istype(TF, /turf/floor/trench/flooded))
			to_chat(mob, "<span class='warning'>You can't turn, the ship will get stuck!</span>")
			return FALSE
*/
	if (newdir == "left")
		return ship.do_matrix(ship.dir,TURN_LEFT(ship.dir), newdir, mob)
	else
		return ship.do_matrix(ship.dir,TURN_RIGHT(ship.dir), newdir, mob)

/obj/structure/vehicleparts/shipwheel/attack_hand(var/mob/attacker)
	if (!anchored || !ship)
		to_chat(attacker, "<span class = 'warning'>Fix the wheel in place first.</span>")
		return
	else
		interact(attacker)