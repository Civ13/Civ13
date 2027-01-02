//two main types of engines: external combustion and internal combustion.
//
//fossil fuels:
//petroleum - unrefined crude oil
//gasoline - refined from petroleum
//diesel - refined from petroleum
//
//biofuels:
// ethanol - from fermentation and destilation
//biodiesel - using a special machine to process various farming products
//olive oil - from olives
//
//from the heavyest to the lightest: petroleum > olive oil > biodiesel > diesel > gasoline > ethanol


/obj/structure/engine
	name = "engine"
	desc = "A basic engine."
	icon = 'icons/obj/engines.dmi'
	icon_state = "steam_static"
	var/engineclass = "steam"
	flammable = FALSE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	layer = 3.98
	var/broken = FALSE

	var/weight = 20 //how much the engine weights (duh). For ICEs, this value is per liter (1000 cc)

	var/maxpower = 0 //how powerful (in kw/hp) the engine is. Both for vehicles and static engines. For internal combustion engines, this value is per liter (1000 cc)
	// Torque curve (engine_torque()): the crankshaft speed at full power, the
	// speed of greatest torque (0 for engines strongest from a standstill, like
	// steam) and how far peak torque rises above the torque at full power.
	var/rated_rpm = 3000
	var/peak_torque_rpm = 2000
	var/torque_rise = 1.1
	var/tmp/shaft_draw = 0 // kW a line shaft takes through a belt pulley (transmission.dm)
	var/tmp/shaft_draw_until = 0

	var/currentweight = 0 //weight being dragged. Only used for vehicles. For ICEs, this value is per liter (1000 cc)
	var/currentpower = 0 //power being used

	var/currentspeed = 0 //current speed. Mostly used for vehicles

	var/enginetype = "external" //internal or external. External requires a separate combustion source.
	var/list/connections = list() // what this engine is connected to. cam be an axis, oil well, etc.

	LAZY_VAR(/obj/item/weapon/reagent_containers/glass/barrel, fueltank)  //only used for internal combustion, but needs to be here because its checked by vehicles
	var/on = FALSE
	var/waterlogged = FALSE // saved; pumping out the hull does not service an engine
	var/tmp/run_generation = 0
	var/tmp/battery_charge_epoch = -1
	var/tmp/battery_charge_power = 0

	var/starting_snd = 'sound/machines/diesel_starting.ogg'
	var/running_snd = 'sound/machines/diesel_loop.ogg'
	var/ending_snd = 'sound/machines/diesel_ending.ogg'

	var/starting_snd_len = 29 //Length in time of the starting_snd, used for time before the running_snd is played, default is 29
	var/running_snd_len = 27 //Length in time of the running_snd, used for repeating the sound, default is 27

/obj/structure/engine/persistence_runtime_var(key)
	return key == "run_generation" || ..()

/obj/structure/engine/examine(mob/user)
	..()
	machine_examine_parts(src, user)
	airscrew_examine(user)
	if (waterlogged)
		to_chat(user, SPAN_WARNING("It is waterlogged. Once it is out of the water, service it with a wrench."))
	if (in_range(src, user))
		// Pulling power is the vehicle load limit (axis.dm compares weight with
		// it). Machines on a cable grid only get maxpower, so show both.
		var/pull = (locate(/obj/structure/vehicleparts/frame/car/aircraft) in loc) ? maxpower * 2 : vehicle_pull_power()
		if (istype(src, /obj/structure/engine/external))
			for(var/obj/structure/vehicleparts/frame/ship/S in loc)
				pull = maxpower * 20
				break
		to_chat(user, "<span class='notice'>Pulling power (vehicles): <b>[pull]</b>.</span>")
		to_chat(user, "<span class='notice'>Cable power output: <b>[power_text(maxpower)]</b>.</span>")
		to_chat(user, "<span class='notice'>Generator: <b>[generator_current == POWER_AC ? "alternator (AC)" : "dynamo (DC)"]</b>. Right-click it to swap while it is stopped.</span>")
		engine_torque_examine(user)
/// Hook for turning the engine on. Does nothing by default.
/obj/structure/engine/proc/turn_on()
	return

/// Hook for the engine's running state. Does nothing by default.
/obj/structure/engine/proc/running()
	return

/// Works out the power the engine supplies to its connections this tick.
/obj/structure/engine/proc/process_power_output()
	for (var/obj/structure/cable/CB in connections)
		CB.rebuild_supply()
	var/powerused = battery_charge_epoch == round(world.time / 10) ? battery_charge_power : 0
	if (world.time < shaft_draw_until)
		powerused += shaft_draw // machines on a belt pulley (transmission.dm)
	currentspeed = 0
	if (!isemptylist(connections))
		for (var/obj/C in connections)
			if (istype(C, /obj/structure/cable))
				var/obj/structure/cable/CBL = C
				// An engine of the other current kind idles on this grid (power_current.dm).
				if (CBL.powerflow > 0 && (src in CBL.rebuild_engines))
					// Split shared cable demand between the contributing engines.
					powerused += min(CBL.currentflow, CBL.powerflow) * maxpower / CBL.powerflow
				continue
			if (C.powerneeded <= (maxpower - powerused))
//				if (!istype(C, /obj/structure/vehicleparts/axis))
				powerused += C.powerneeded
				C.powered = TRUE
/*				else
					powerused += process_load(C)
					C.powered = TRUE
*/
			else
				C.powered = FALSE
	var/out_power = min(max(powerused,maxpower*ENGINE_IDLE_POWER_SHARE), maxpower) //minimum powerused is 10% of maxpower, maximum is the maxpower value
	if (out_power > 0 && isturf(loc))
		air_pollution_emit(loc, max(0.2, out_power * 0.04))
	return out_power
	//TODO: differentiating between "movement" connections and "static" connections, so speed and weight can be calculated.


// Torque in Nm at the crankshaft at rpm, from the power the engine puts out.
// Torque at full power is 9549 x kW / rated rpm; peak torque is that times
// torque_rise, at peak_torque_rpm. Below the peak torque eases off toward a
// standstill (to 70%), above it falls to the full-power figure at rated speed,
// and past rated speed the governor cuts it to nothing a quarter higher up.
/// Returns the engine's torque in Nm at rpm when it puts out power kW.
/obj/structure/engine/proc/engine_torque(rpm, power = null)
	if (isnull(power))
		power = engine_rated_power()
	return engine_curve_torque(rpm, power, rated_rpm, peak_torque_rpm, torque_rise)

// The same curve for any engine from its figures, so a design sheet can show
// an engine type's torque before one is built.
/// Returns the torque in Nm at rpm of an engine with these figures putting out power kW.
/proc/engine_curve_torque(rpm, power, rated_rpm, peak_rpm, rise)
	if (power <= 0 || rated_rpm <= 0)
		return 0
	var/rated = 9549 * power / rated_rpm
	var/peak = rated * rise
	if (rpm <= peak_rpm)
		if (peak_rpm <= 0)
			return round(peak)
		var/below = (peak_rpm - rpm) / peak_rpm
		return round(peak * (1 - 0.3 * below * below))
	if (rpm <= rated_rpm)
		var/above = (rpm - peak_rpm) / max(1, rated_rpm - peak_rpm)
		return round(peak - (peak - rated) * above * above)
	return round(max(0, rated * (1 - (rpm - rated_rpm) / (rated_rpm * 0.25))))

// An engine type's figures at power kW, for design sheets: its peak torque in
// Nm and the rpm it peaks from (0 from a standstill), its torque at full
// power and rated rpm, its torque rise, and what it pulls on a land vehicle.
/// Returns list(peak Nm, peak rpm, rated Nm, rated rpm, rise, land pull) for engine type path at power.
/proc/engine_type_torque(path, power)
	var/obj/structure/engine/E = path
	if (!ispath(path, /obj/structure/engine))
		return list(0, 0, 0, 0, 1, 0)
	var/rated_rpm = initial(E.rated_rpm)
	var/peak_rpm = initial(E.peak_torque_rpm)
	var/rise = initial(E.torque_rise)
	return list(engine_curve_torque(peak_rpm, power, rated_rpm, peak_rpm, rise), peak_rpm, engine_curve_torque(rated_rpm, power, rated_rpm, peak_rpm, rise), rated_rpm, rise, engine_type_pull(path, power))

/// Returns what an engine of type path putting out power pulls on a land vehicle.
/proc/engine_type_pull(path, power)
	var/obj/structure/engine/E = path
	return round(power * VEHICLE_PULL_FACTOR * initial(E.torque_rise) / VEHICLE_PULL_TORQUE_BASE)

/// Returns a short line of an engine type's torque at power, such as "peak 120 Nm from 3000 rpm, 105 Nm at 5000 rpm".
/proc/engine_type_torque_text(path, power)
	var/list/T = engine_type_torque(path, power)
	if (!T[1])
		return "no torque figures"
	return "peak [T[1]] Nm [T[2] ? "from [T[2]] rpm" : "from a standstill"], [T[3]] Nm at full power ([T[4]] rpm)"

// The power it is built for: what it puts out now, or when warmed up.
/// Returns the engine's full output in kW.
/obj/structure/engine/proc/engine_rated_power()
	return maxpower

/// Returns the engine's greatest torque in Nm at power kW.
/obj/structure/engine/proc/engine_peak_torque(power = null)
	if (isnull(power))
		power = engine_rated_power()
	return engine_torque(peak_torque_rpm, power)

// Torque a belt pulley passes to a line shaft: the engine at its peak,
// geared down from rated speed to LINE_SHAFT_RPM, less the belt's losses.
/// Returns the torque in Nm a line shaft gets from this engine through a belt pulley at power kW.
/obj/structure/engine/proc/engine_shaft_torque(power = null)
	if (isnull(power))
		power = engine_rated_power()
	return round(engine_peak_torque(power) * max(1, rated_rpm / LINE_SHAFT_RPM) * BELT_EFFICIENCY)

// Pulling power on a land vehicle: twice its output, scaled by how far its
// torque rises against a four-stroke gasoline engine's, so a diesel or a steam
// engine hauls more for its power and a two-stroke a little less. Aircraft
// pull by their propeller's power alone (axis/aircraft/engine_pull_power()).
/// Returns the weight this engine can pull on a land vehicle.
/obj/structure/engine/proc/vehicle_pull_power()
	return engine_type_pull(type, maxpower)

/// Tells user the engine's torque figures.
/obj/structure/engine/proc/engine_torque_examine(mob/user)
	var/power = engine_rated_power()
	if (power <= 0)
		return
	var/peak_at = peak_torque_rpm > 0 ? "[peak_torque_rpm] rpm" : "a standstill"
	to_chat(user, "<span class='notice'>Torque: <b>[engine_peak_torque(power)] Nm</b> at its peak from [peak_at], [engine_torque(rated_rpm, power)] Nm at full power ([rated_rpm] rpm). On a belt pulley it gives a line shaft up to [engine_shaft_torque(power)] Nm.</span>")

/// Plays the running sound and repeats it while the engine runs in the same generation.
/obj/structure/engine/proc/running_sound(generation = null)
	if (isnull(generation))
		generation = run_generation
	if (on && !waterlogged && generation == run_generation)
		playsound(loc, running_snd, 35, FALSE, 2)
		spawn(running_snd_len)
			running_sound(generation)
	return


/obj/structure/engine/attack_hand(mob/user as mob)
	if (on)
		on = FALSE
		visible_message("[user] turns the [src] off.","You turn the [src] off.")
		playsound(loc, ending_snd, 35, FALSE, 3)
		power_off_connections()
		currentspeed = 0
		currentpower = 0
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		update_icon()
		return
	else
		turn_on(user)
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		return


/obj/structure/engine/update_icon()
	..()
	// Headlights follow the engine (modular_vehicles/vehicle_electrics.dm).
	refresh_vehicle_lights()
	// An airframe nose shows its propeller turning while the engine runs.
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in loc)
		F.update_icon()
	if (engineclass == "carengine")
		switch(dir)
			if (NORTH)
				pixel_x = 16
				pixel_y = 0
			if (SOUTH)
				pixel_x = -16
				pixel_y = 0
			if (WEST)
				pixel_x = 0
				pixel_y = 16
			if (EAST)
				pixel_x = 0
				pixel_y = -16
	if (broken)
		icon_state = "[engineclass]_broken"
	else if (on)
		icon_state = "[engineclass]_on"
	else
		icon_state = "[engineclass]_static"
	fit_airframe() // aircraft_skin.dm

/// Marks everything connected to the engine as unpowered.
/obj/structure/engine/proc/power_off_connections()
	for (var/obj/C in connections)
		if (C.powerneeded > 0 && C.powersource == src)
			C.powered = 0
		if (istype(C, /obj/structure/cable))
			var/obj/structure/cable/CBL = C
			CBL.powered = FALSE
			CBL.power_off(maxpower)
	return

// Disable this engine (not other drives, pumps, or dry compartments) once.
/// Floods the engine with water, stopping it. Returns FALSE if already flooded.
/obj/structure/engine/proc/ship_waterlog()
	if (waterlogged && !on)
		return FALSE
	var/first = !waterlogged
	waterlogged = TRUE
	run_generation++
	on = FALSE
	currentspeed = 0
	currentpower = 0
	power_off_connections()
	update_icon()
	if (first)
		visible_message(SPAN_WARNING("Water floods \the [src]. It will need servicing once dry."))
	return first

/// Returns TRUE when the engine may start, otherwise floods it and warns user.
/obj/structure/engine/proc/ship_engine_start_allowed(mob/user)
	if (!waterlogged && !ship_engine_wet(src))
		return TRUE
	if (!waterlogged || on)
		ship_waterlog()
	if (user)
		to_chat(user, SPAN_WARNING("\The [src] is waterlogged. Pump the water out or haul it clear, then service it with a wrench."))
	return FALSE

/// Dries out a flooded engine using tool W by H.
/obj/structure/engine/proc/dry_service(obj/item/W, mob/living/human/H)
	if (!istype(H) || H.incapacitated() || persistence_admission_blocked())
		return
	if (ship_engine_wet(src))
		to_chat(H, SPAN_WARNING("\The [src] is still in water. Pump it out or haul it clear first."))
		return
	var/turf/start = get_turf(src)
	var/datum/admission = persistence_admission_identity
	to_chat(H, SPAN_NOTICE("You start draining and servicing \the [src]."))
	if (!do_after(H, trade_time(H, 120, "mechanic"), src))
		return
	if (QDELETED(src) || QDELETED(W) || QDELETED(H) || H.incapacitated() || !waterlogged || persistence_admission_changed(admission))
		return
	if (!start || get_turf(src) != start || start.z != H.z || !within_reach(start, H) || (H.get_active_hand() != W && H.get_inactive_hand() != W) || !is_tool(W, TOOL_WRENCH) || ship_engine_wet(src))
		return
	waterlogged = FALSE
	to_chat(H, SPAN_NOTICE("You finish servicing \the [src]."))
	update_icon()

/obj/structure/engine/attackby(obj/item/W as obj, mob/user as mob)
	// A propeller for its airscrew, aboard an airship (naval/air_maintenance.dm).
	if (airscrew_attackby(W, user))
		return TRUE
	// Spare bearings and springs for a combustion engine (materials/machine_slots.dm).
	if (istype(W, /obj/item/machine_part) && machine_slots(src) && machine_install_part(src, W, user))
		return TRUE
	// A wet engine may still be unfastened by a diver for recovery.
	if (waterlogged && is_tool(W, TOOL_WRENCH) && (!anchored || !ship_engine_wet(src)))
		dry_service(W, user)
		return TRUE
	if (broken && is_tool(W, TOOL_WELDER))
		visible_message("[user] starts repairing \the [src]...")
		if (do_after(user, trade_time(user, 200, "mechanic"), src))
			visible_message("[user] successfully repairs \the [src].")
			broken = FALSE
			return
	else if (is_tool(W, TOOL_WRENCH) && !not_movable)
		if (powersource)
			to_chat(user, "<span class='notice'>Remove the cables first.</span>")
			return
		if (!isemptylist(connections))
			to_chat(user, "<span class='notice'>Remove the cables first.</span>")
			return
		toggle_anchor(user)
		for(var/obj/structure/vehicleparts/frame/F in src.loc)
			if (F.axis)
				if (anchored)
					if (!F.axis.engine)
						SET_LAZY_ON(F.axis, engine, src)
				else
					if (F.axis && F.axis.engine && F.axis.engine == src)
						SET_LAZY_ON(F.axis, engine, null)
		return
	else if (istype(W, /obj/item/stack/cable_coil))
		if (!anchored)
			to_chat(user, "<span class='notice'>Fix the engine in place with a wrench first.</span>")
			return
		for(var/obj/structure/cable/EXC in connections)
			to_chat(user, "There's already a cable connected here! Split it further from the engine.")
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/NCC = CC.place_turf(get_turf(src), user, turn(get_dir(user,src),180))
		if (!NCC) return
		NCC.connections += src
		connections += NCC
		to_chat(user, "You connect the cable to \the [src].")
		var/opdir1 = 0
		var/opdir2 = 0
		if (NCC.tiledir == "horizontal")
			opdir1 = 4
			opdir2 = 8
		else if  (NCC.tiledir == "vertical")
			opdir1 = 1
			opdir2 = 2
		NCC.update_icon()

		if (opdir1 != 0 && opdir2 != 0)
			for(var/obj/structure/cable/NCOO in storey_contents(get_turf(get_step(NCC,opdir1)), src))
				if ((NCOO.tiledir == NCC.tiledir) && NCOO != NCC && NCC.same_wiring_domain(NCOO))
					if (!(NCC in NCOO.connections) && !list_cmp(NCC.connections, NCOO.connections))
						NCOO.connections += NCC
					if (!(NCOO in NCC.connections) && !list_cmp(NCC.connections, NCOO.connections))
						NCC.connections += NCOO
					to_chat(user, "You connect the two cables.")

			for(var/obj/structure/cable/NCOC in storey_contents(get_turf(get_step(NCC,opdir2)), src))
				if ((NCOC.tiledir == NCC.tiledir) && NCOC != NCC && NCC.same_wiring_domain(NCOC))
					if (!(NCC in NCOC.connections) && !list_cmp(NCC.connections, NCOC.connections))
						NCOC.connections += NCC
					if (!(NCOC in NCC.connections) && !list_cmp(NCC.connections, NCOC.connections))
						NCC.connections += NCOC
					to_chat(user, "You connect the two cables.")
	else
		..()

/////ENGINE MAKER/////////
/obj/item/weapon/enginemaker
	name = "engine maker"
	desc = "Use this to craft engines."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "tools"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	var/done = FALSE
	var/steelamt = 0
	var/enginesize = 0


// Takes engine steel from a held stack after the build wait. The amount shown
// before the prompts can be stale (a lagged repeat click), so pay from the
// stack as it is now and refuse when it is short.
/// Takes cost steel from the hands of H. Returns TRUE when it was paid.
/proc/enginemaker_pay_steel(mob/living/human/H, cost)
	if (QDELETED(H) || cost <= 0)
		return FALSE
	for (var/obj/item/stack/material/steel/S in list(H.l_hand, H.r_hand))
		if (!QDELETED(S) && S.can_use(cost))
			return S.use(cost)
	return FALSE

// Engines are built from the same metal machine parts as the chainsaw and
// jackhammer (config/craft_needs.json): a crankshaft or rotor shaft, a gear set
// for timing or reduction, two bushings per started 10,000 cc, and on engines
// with valves (four-stroke, diesel, Hesselman) two valve springs per started
// 10,000 cc. Two-stroke, hot bulb and turbine engines have no valves.
/// Returns list(machine part type = amount) the engine maker uses for engine type path at cc.
/proc/enginemaker_parts(path, cc)
	var/blocks = max(1, -round(-max(cc, 1) / 10000))
	var/list/parts = list(
		/obj/item/machine_part/shaft = 1,
		/obj/item/machine_part/gear = 1,
		/obj/item/machine_part/bearing = 2 * blocks)
	if (!ispath(path, /obj/structure/engine/internal/gasoline/twostroke) && (ispath(path, /obj/structure/engine/internal/gasoline) || ispath(path, /obj/structure/engine/internal/diesel) || ispath(path, /obj/structure/engine/internal/hesselman)))
		parts[/obj/item/machine_part/spring] = 2 * blocks
	return parts

// Engines built from a design sheet (vehicle press, airship yard, slipway,
// piece-by-piece projects) take the same parts as at the engine maker, from
// whoever builds them: list(list(engine path, cc), ...) -> summed parts.
/// Returns list(machine part type = amount) for every list(path, cc) entry in engines.
/proc/engine_parts_total(list/engines)
	. = list()
	for (var/list/E in engines)
		var/list/parts = enginemaker_parts(E[1], E[2])
		for (var/part_type in parts)
			.[part_type] = (.[part_type] || 0) + parts[part_type]

/// Returns machine parts list(type = amount) as readable text, each counted as metal.
/proc/machine_parts_text(list/parts)
	var/list/words = list()
	for (var/part_type in parts)
		var/obj/item/machine_part/P = part_type
		words += "[parts[part_type]] metal [initial(P.part_noun)][parts[part_type] > 1 ? "s" : ""]"
	return english_list(words)

/// Returns the engine maker's parts for engine type path at cc as readable text.
/proc/enginemaker_parts_text(path, cc)
	return machine_parts_text(enginemaker_parts(path, cc))

/// Returns null when H has the metal parts within reach, else a refusal naming them.
/proc/machine_parts_refusal(mob/living/human/H, list/parts, what = "This engine")
	if (!length(parts))
		return null
	var/list/candidates = QDELETED(H) ? list() : craft_need_candidates(H)
	for (var/part_type in parts)
		if (!craft_need_items(part_type, parts[part_type], candidates, TRUE))
			return "[what] also needs [machine_parts_text(parts)] (held, worn or loose within reach)."
	return null

// Call right after machine_parts_refusal() returned null, with no wait in between.
/// Uses up the metal parts from what H has within reach.
/proc/take_machine_parts(mob/living/human/H, list/parts)
	var/list/candidates = craft_need_candidates(H)
	for (var/part_type in parts)
		var/list/found = craft_need_items(part_type, parts[part_type], candidates, TRUE)
		for (var/obj/item/I in found)
			candidates -= I
			if (I.loc == H)
				H.drop_from_inventory(I)
			qdel(I)

/// Returns TRUE when H has the metal parts for engine type path at cc within reach; warns and returns FALSE otherwise.
/proc/enginemaker_has_parts(mob/living/human/H, path, cc)
	if (QDELETED(H))
		return FALSE
	var/refusal = machine_parts_refusal(H, enginemaker_parts(path, cc))
	if (refusal)
		to_chat(H, "<span class = 'warning'>[refusal]</span>")
		return FALSE
	return TRUE

// Call right after enginemaker_has_parts() returned TRUE, with no wait in between.
/// Uses up the metal parts for engine type path at cc from what H has within reach.
/proc/enginemaker_pay_parts(mob/living/human/H, path, cc)
	take_machine_parts(H, enginemaker_parts(path, cc))

// The same limits the size prompt clamps to in attack_self(), and the fuels each type burns.
/// Returns list(smallest cc, largest cc, fuel text) for the engine type path the engine maker builds.
/proc/enginemaker_facts(path)
	switch (path)
		if (/obj/structure/engine/internal/hotbulb)
			return list(200, 45000, "Any liquid fuel")
		if (/obj/structure/engine/internal/turbine)
			return list(250, 18000, "Any liquid fuel")
		if (/obj/structure/engine/internal/gasoline/twostroke)
			return list(49, 1000, "Gasoline")
		if (/obj/structure/engine/internal/gasoline)
			return list(80, 30000, "Gasoline")
		if (/obj/structure/engine/internal/gasoline/efficient)
			return list(100, 30000, "Gasoline")
		if (/obj/structure/engine/internal/gasoline/ethanol)
			return list(80, 30000, "Gasoline or ethanol")
		if (/obj/structure/engine/internal/diesel)
			return list(300, 45000, "Diesel")
		if (/obj/structure/engine/internal/diesel/biodiesel)
			return list(300, 45000, "Diesel or biodiesel")
		if (/obj/structure/engine/internal/hesselman)
			return list(200, 55000, "Diesel, biodiesel or gasoline")
		if (/obj/structure/engine/internal/diesel/azimuth)
			return list(1000, 20000, "Diesel")
		if (/obj/structure/engine/internal/turbine/waterjet)
			return list(500, 8000, "Any liquid fuel")
	return list(0, 0, "")

// label is the engine maker's own choice text, "Name (N sheets per 1000 cc)", and stays the answer.
/// Returns the picker row for building engine type path with steel sheets of steel in hand.
/proc/enginemaker_row(label, path, steel)
	var/bracket = findtext(label, " (")
	var/per_litre = text2num(copytext(label, bracket + 2))
	var/list/facts = enginemaker_facts(path)
	var/smallest_cost = -round(-(facts[1] / 1000 * per_litre))
	var/list/details = list("Runs on: [facts[3]]", "[per_litre] steel per 1000 cc", "[facts[1]] to [facts[2]] cc", "Also needs, up to 10,000 cc: [enginemaker_parts_text(path, facts[1])]")
	var/refusal = null
	if (steel < smallest_cost)
		refusal = "The smallest needs [smallest_cost] steel; you hold [steel]."
	else
		details += "Up to [min(facts[2], Floor(steel / per_litre * 1000))] cc with your steel"
	return picker_option(copytext(label, 1, bracket), null, path, details, refusal, label)

/// Checks standalone engine work; vehicle drafts retain their own rules.
/proc/standalone_engine_build_allowed(mob/living/human/H, path)
	if (map && map.persistence && path == /obj/structure/engine/internal/hesselman)
		return crafting_node_allowed(H, "machined_tools")
	return engine_age_allowed(path)

/obj/item/weapon/enginemaker/attack_self(mob/living/human/H)
	if (!istype(H.l_hand, /obj/item/stack/material/steel) && !istype(H.r_hand, /obj/item/stack/material/steel))
		to_chat(H, "<span class = 'warning'>You need to have a steel stack in one of your hands in order to make this.</span>")
		return
	else
		steelamt = 0
		enginesize = 0
		if (istype(H.l_hand, /obj/item/stack/material/steel))
			steelamt = H.l_hand.amount
		else if (istype(H.r_hand, /obj/item/stack/material/steel))
			steelamt = H.r_hand.amount
		if (steelamt == 0)
			return

		var/list/rows = list()
		var/list/offered = list(
			"Turbine Engine (73 sheets per 1000 cc)" = /obj/structure/engine/internal/turbine,
			"Hot Bulb Engine (33 sheets per 1000 cc)" = /obj/structure/engine/internal/hotbulb,
			"4-Stroke Gasoline Engine (50 sheets per 1000 cc)" = /obj/structure/engine/internal/gasoline,
			"High Efficiency 4-Stroke Gasoline Engine (100 sheets per 1000 cc)" = /obj/structure/engine/internal/gasoline/efficient,
			"4-Stroke Ethanol-Gasoline Engine (60 sheets per 1000 cc)" = /obj/structure/engine/internal/gasoline/ethanol,
			"2-Stroke Gasoline Engine (40 sheets per 1000 cc)" = /obj/structure/engine/internal/gasoline/twostroke,
			"Diesel Engine (40 sheets per 1000 cc)" = /obj/structure/engine/internal/diesel,
			"Biodiesel Engine (45 sheets per 1000 cc)" = /obj/structure/engine/internal/diesel/biodiesel,
			"Hesselman Engine (43 sheets per 1000 cc)" = /obj/structure/engine/internal/hesselman,
			"Azimuth Thruster Pod (45 sheets per 1000 cc)" = /obj/structure/engine/internal/diesel/azimuth,
			"Waterjet Drive (64 sheets per 1000 cc)" = /obj/structure/engine/internal/turbine/waterjet)
		// Availability is checked again when a selected Hesselman is committed.
		for (var/label in offered)
			if (standalone_engine_build_allowed(H, offered[label]))
				rows += list(enginemaker_row(label, offered[label], steelamt))
		var/choice = pick_option(H, "What engine do you want to make? You choose its size next; a bigger engine costs more steel and gives more power.", "Engines", rows)
		if (!choice)
			return
		else if (choice == "Hot Bulb Engine (33 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 200, maximum 45000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 200, 45000)
			if ((enginesize/1000)*33 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*33] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/hotbulb, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 220, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/hotbulb, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*33))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/hotbulb, enginesize)
						var/obj/structure/engine/internal/hotbulb/NEN = new/obj/structure/engine/internal/hotbulb(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc hot bulb engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Turbine Engine (73 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 250, maximum 18000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 250, 18000)
			if ((enginesize/1000)*73 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*73] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/turbine, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 220, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/turbine, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*73))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/turbine, enginesize)
						var/obj/structure/engine/internal/turbine/NEN = new/obj/structure/engine/internal/turbine(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc turbine engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "2-Stroke Gasoline Engine (40 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 49, maximum 1000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 49, 1000)
			if ((enginesize/1000)*40 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*40] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/twostroke, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 200, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/twostroke, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*40))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/gasoline/twostroke, enginesize)
						var/obj/structure/engine/internal/gasoline/twostroke/NEN = new/obj/structure/engine/internal/gasoline/twostroke(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc 2-S gasoline engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "4-Stroke Gasoline Engine (50 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 80, maximum 30000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 80, 30000)
			if ((enginesize/1000)*50 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*50] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 200, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*50))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/gasoline, enginesize)
						var/obj/structure/engine/internal/gasoline/NEN = new/obj/structure/engine/internal/gasoline(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc 4-S gasoline engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "High Efficiency 4-Stroke Gasoline Engine (100 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 100, maximum 30000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 100, 30000)
			if ((enginesize/1000)*100 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*100] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/efficient, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 200, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/efficient, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*100))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/gasoline/efficient, enginesize)
						var/obj/structure/engine/internal/gasoline/efficient/NEN = new/obj/structure/engine/internal/gasoline/efficient(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 40*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc 4-S gasoline engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "4-Stroke Ethanol-Gasoline Engine (60 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 80, maximum 30000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 80, 30000)
			if ((enginesize/1000)*60 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*60] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/ethanol, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 200, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/gasoline/ethanol, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*60))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/gasoline/ethanol, enginesize)
						var/obj/structure/engine/internal/gasoline/ethanol/NEN = new/obj/structure/engine/internal/gasoline/ethanol(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc 4-S ethanol-gasoline engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Diesel Engine (40 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 300, maximum 45000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 300, 45000)
			if ((enginesize/1000)*40 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*40] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 270, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*40))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/diesel, enginesize)
						var/obj/structure/engine/internal/diesel/NEN = new/obj/structure/engine/internal/diesel(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc diesel engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Biodiesel Engine (45 sheets per 1000 cc)")
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 300, maximum 45000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 300, 45000)
			if ((enginesize/1000)*45 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*45] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel/biodiesel, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 270, "mechanic"),src))
					if (done)
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel/biodiesel, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*45))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/diesel/biodiesel, enginesize)
						var/obj/structure/engine/internal/diesel/biodiesel/NEN = new/obj/structure/engine/internal/diesel/biodiesel(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc biodiesel engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Hesselman Engine (43 sheets per 1000 cc)")
			if (!(choice in offered) || !standalone_engine_build_allowed(H, offered[choice]))
				return
			enginesize = player_input(H, "Choose the engine size, in cc: (minimum 200, maximum 55000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 200, 55000)
			if ((enginesize/1000)*43 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*43] and you have [steelamt]. Try building a smaller engine.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/hesselman, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H,trade_time(H, 240, "mechanic"),src))
					if (done)
						if (!standalone_engine_build_allowed(H, offered[choice]))
							done = FALSE
							return
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/hesselman, enginesize))
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*43))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this engine.</span>")
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/hesselman, enginesize)
						var/obj/structure/engine/internal/hesselman/NEN = new/obj/structure/engine/internal/hesselman(get_turf(H))
						NEN.enginesize = enginesize
						NEN.weight = 20*(NEN.enginesize/1000)
						NEN.name = "[NEN.enginesize]cc hesselman engine"
						NEN.maxpower *= (NEN.enginesize/1000)
						NEN.fuelefficiency *= (NEN.enginesize/1000)
						to_chat(H, "You finish building the engine.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Azimuth Thruster Pod (45 sheets per 1000 cc)")
			if (!(choice in offered) || !standalone_engine_build_allowed(H, offered[choice]))
				return
			enginesize = player_input(H, "Choose the thruster pod size, in cc: (minimum 1000, maximum 20000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 1000, 20000)
			if ((enginesize/1000)*45 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*45] and you have [steelamt]. Try building a smaller pod.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel/azimuth, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H, trade_time(H, 240, "mechanic"), src))
					if (done)
						if (!standalone_engine_build_allowed(H, offered[choice]))
							done = FALSE
							return
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/diesel/azimuth, enginesize))
							done = FALSE
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*45))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this thruster pod.</span>")
							done = FALSE
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/diesel/azimuth, enginesize)
						var/obj/structure/engine/internal/diesel/azimuth/NAZ = new/obj/structure/engine/internal/diesel/azimuth(get_turf(H))
						NAZ.enginesize = enginesize
						NAZ.weight = 20 * (NAZ.enginesize / 1000)
						NAZ.name = "[NAZ.enginesize]cc azimuth thruster pod"
						NAZ.maxpower *= (NAZ.enginesize / 1000)
						NAZ.fuelefficiency *= (NAZ.enginesize / 1000)
						to_chat(H, "You finish building the azimuth thruster pod.")
						done = FALSE
						return
				else
					done = FALSE
					return
		else if (choice == "Waterjet Drive (64 sheets per 1000 cc)")
			if (!(choice in offered) || !standalone_engine_build_allowed(H, offered[choice]))
				return
			enginesize = player_input(H, "Choose the waterjet drive size, in cc: (minimum 500, maximum 8000)", null, null, "num", null, FALSE)
			enginesize = Clamp(enginesize, 500, 8000)
			if ((enginesize/1000)*64 > steelamt)
				to_chat(H, "You don't have enough steel. You need [(enginesize/1000)*64] and you have [steelamt]. Try building a smaller waterjet.")
				return
			else if (!enginemaker_has_parts(H, /obj/structure/engine/internal/turbine/waterjet, enginesize))
				return
			else
				to_chat(H, "You start building the engine...")
				done = TRUE
				if (do_after(H, trade_time(H, 240, "mechanic"), src))
					if (done)
						if (!standalone_engine_build_allowed(H, offered[choice]))
							done = FALSE
							return
						if (!enginemaker_has_parts(H, /obj/structure/engine/internal/turbine/waterjet, enginesize))
							done = FALSE
							return
						if (!enginemaker_pay_steel(H, (enginesize/1000)*64))
							to_chat(H, "<span class = 'warning'>You no longer have enough steel in hand for this waterjet.</span>")
							done = FALSE
							return
						enginemaker_pay_parts(H, /obj/structure/engine/internal/turbine/waterjet, enginesize)
						var/obj/structure/engine/internal/turbine/waterjet/NWJ = new/obj/structure/engine/internal/turbine/waterjet(get_turf(H))
						NWJ.enginesize = enginesize
						NWJ.weight = 20 * (NWJ.enginesize / 1000)
						NWJ.name = "[NWJ.enginesize]cc waterjet drive"
						NWJ.maxpower *= (NWJ.enginesize / 1000)
						NWJ.fuelefficiency *= (NWJ.enginesize / 1000)
						to_chat(H, "You finish building the waterjet drive.")
						done = FALSE
						return
				else
					done = FALSE
					return

/// Disconnects the engine from all its cables.
/obj/structure/engine/proc/disconnect_cables()
	for (var/obj/structure/cable/CB in connections.Copy())
		connections -= CB
		CB.connections -= src
		CB.rebuild_supply()

/obj/structure/engine/Destroy()
	on = FALSE
	disconnect_cables()
	return ..()

/obj/structure/engine/Move()
	var/atom/previous_location = loc
	. = ..()
	if (. && loc != previous_location)
		disconnect_cables()

/obj/structure/engine/forceMove(atom/destination, var/special_event)
	var/atom/previous_location = loc
	. = ..()
	// A craft carries its wiring whole (craft/rigid_move.dm).
	if (. && loc != previous_location && !craft_carrying())
		disconnect_cables()
