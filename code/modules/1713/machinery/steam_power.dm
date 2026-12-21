// Boilers and steam lines (PR 1 of the nuclear and steam power plan).
//
// A boiler turns heat from the fires and furnaces next to it into steam,
// boiling off feedwater as it goes. Steam engines next to a boiler, or
// joined to it by a fluid pipe network, draw that steam. Steam moves by its
// own pressure, so a steam line needs no pump; feedwater pumped down the same
// pipes still needs one. A condenser beside open water, next to the boiler or
// on its network, returns most of the water and gives more steam per fire.
//
// Steam is held as kW-seconds of engine work, the same units engines and
// generators already use. Heat is in kW. There is no offline catch-up: a
// boiler only boils for the time the world actually runs.

#define BOILER_FURNACE_HEAT 15 // kW of heat from one lit iron furnace, as engines got directly
#define BOILER_WATER_PER_HEAT 0.02 // feedwater units boiled per kW-second of heat
#define BOILER_CONDENSER_BONUS 1.25 // steam yield with a working condenser
#define BOILER_CONDENSER_RETURN 0.8 // share of boiled water a condenser returns
#define BOILER_SAFETY_VENT 0.9 // the safety valve lifts above this share of capacity
#define BOILER_BURST_SECONDS 20 // seconds held at full pressure with heat before a tied-down boiler bursts
#define BOILER_DRY_CRACK 60 // seconds of dry firing before the boiler cracks
#define BOILER_SCALE_PER_WATER 0.01 // scale gained per unit of water boiled
#define BOILER_SCALE_MAX 100
#define BOILER_SCALE_PENALTY 0.3 // steam yield lost at full scale
#define BOILER_COOLING 0.002 // share of capacity lost each second with no heat
#define BOILER_MAX_STEP 5 // seconds settled in one process call at most
#define BOILER_COLD_LOOK 100 // deciseconds between looks for a fire while cold
#define BOILER_REPAIR_STEEL 5

/// Returns the kW of heat this object gives a boiler next to it. Zero by default.
/obj/proc/boiler_heat_output()
	return 0

/obj/structure/heatsource/boiler_heat_output()
	return on ? heat_output : 0

/// Returns the boilers that can feed steam to A: those next to it and those on its pipe network.
/proc/steam_boilers_for(atom/A)
	var/list/found = list()
	if (!A || !isturf(A.loc))
		return found
	for (var/obj/structure/steam_boiler/B in range(1, A))
		if (B != A && B.can_supply())
			found |= B
	if (isobj(A))
		var/datum/fluid_network/N = fluid_network_of(A)
		if (N)
			for (var/obj/structure/steam_boiler/B in N.members)
				if (B != A && B.can_supply())
					found |= B
	return found

/// Returns the steam, in kW-seconds, that the boilers feeding A hold now.
/proc/steam_available_for(atom/A)
	. = 0
	for (var/obj/structure/steam_boiler/B in steam_boilers_for(A))
		. += B.steam

/// Draws up to amount kW-seconds of steam for A from its boilers. Returns the amount drawn.
/proc/steam_draw_for(atom/A, amount)
	. = 0
	if (amount <= 0)
		return
	for (var/obj/structure/steam_boiler/B in steam_boilers_for(A))
		. += B.draw_steam(amount - .)
		if (. >= amount)
			return

//////////////////////////////////////////////////////////////////////////////
// Boilers

/obj/structure/steam_boiler
	name = "fire-tube boiler"
	desc = "A riveted iron shell full of water with fire tubes running through it. Light furnaces beside it and keep it fed with water, and it makes steam for the engines beside it or along its pipes. It stores a lot of water and forgives a slow stoker."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "firetube_boiler"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/base_state = "firetube_boiler"
	var/water = 0 // feedwater units held
	var/water_max = 400
	var/steam = 0 // kW-seconds of engine work held
	var/steam_max = 900
	var/heat_max = 60 // kW of fire it can take; more is wasted
	var/efficiency = 1.3 // steam per unit of heat
	var/scale_rate = 1 // share of the usual scale its feedwater leaves
	var/scale = 0
	var/wear = 0 // seconds of dry firing
	var/cracked = FALSE
	var/valve_tied = FALSE
	var/overpressure = 0 // seconds held at full pressure with the valve tied
	var/tmp/last_settle = 0
	var/tmp/last_heat = 0
	var/tmp/condensing = FALSE
	var/tmp/venting = FALSE

/obj/structure/steam_boiler/water_tube
	name = "water-tube boiler"
	desc = "Banks of water tubes over a firebox, with a steam drum on top. It raises steam fast and takes a big fire, but holds little water, so a careless stoker can boil it dry in minutes."
	icon_state = "watertube_boiler"
	base_state = "watertube_boiler"
	water_max = 200
	steam_max = 450
	heat_max = 120
	efficiency = 1.6

/obj/structure/steam_boiler/New()
	..()
	last_settle = world.time
	processing_objects |= src
	fluid_mark_dirty()

/obj/structure/steam_boiler/Destroy()
	processing_objects -= src
	object_wake_cancel(src)
	fluid_mark_dirty()
	return ..()

/obj/structure/steam_boiler/persistence_runtime_var(key)
	return (key in list("last_settle", "last_heat", "condensing", "venting")) || ..()

/obj/structure/steam_boiler/after_load()
	. = ..()
	water = clamp(water, 0, water_max)
	steam = clamp(steam, 0, steam_max)
	scale = clamp(scale, 0, BOILER_SCALE_MAX)
	wear = clamp(wear, 0, BOILER_DRY_CRACK)
	overpressure = 0
	last_settle = world.time
	processing_objects |= src
	fluid_mark_dirty()
	update_icon()

/// Returns TRUE when the boiler is set up to give steam.
/obj/structure/steam_boiler/proc/can_supply()
	return anchored && !cracked && isturf(loc) && !QDELETED(src)

/// Returns the kW of heat the boiler gets from the fires next to it, up to what it can take.
/obj/structure/steam_boiler/proc/heat_input()
	. = 0
	if (!anchored || !isturf(loc))
		return
	for (var/obj/structure/O in range(1, src))
		if (O != src)
			. += O.boiler_heat_output()
	. = min(., heat_max)

/// Returns TRUE when a working condenser is next to the boiler or on its pipe network.
/obj/structure/steam_boiler/proc/has_condenser()
	return steam_condenser_for(src) ? TRUE : FALSE

/// Returns the pressure as a whole percentage of the boiler's capacity.
/obj/structure/steam_boiler/proc/pressure_percent()
	return steam_max > 0 ? round(100 * steam / steam_max) : 0

/// Takes up to amount kW-seconds of steam. Returns the amount taken.
/obj/structure/steam_boiler/proc/draw_steam(amount)
	if (amount <= 0 || !can_supply())
		return 0
	var/taken = min(amount, steam)
	steam -= taken
	return taken

/// Settles seconds of boiling: heat in, water boiled off, steam raised, valve and damage checks.
/obj/structure/steam_boiler/proc/settle(seconds)
	if (seconds <= 0)
		return
	var/heat = cracked ? 0 : heat_input()
	last_heat = heat
	var/obj/structure/steam_condenser/condenser = heat > 0 ? steam_condenser_for(src) : null
	condensing = condenser ? TRUE : FALSE
	venting = FALSE
	if (heat <= 0)
		steam = max(0, steam - steam_max * BOILER_COOLING * seconds)
		overpressure = max(0, overpressure - seconds)
		return
	if (water <= 0)
		// Firing an empty boiler burns the shell.
		wear = min(BOILER_DRY_CRACK, wear + seconds)
		if (wear >= BOILER_DRY_CRACK)
			crack()
		return
	var/boiled = min(water, heat * BOILER_WATER_PER_HEAT * seconds)
	var/used_heat = boiled / BOILER_WATER_PER_HEAT
	var/yield = efficiency * (1 - BOILER_SCALE_PENALTY * scale / BOILER_SCALE_MAX)
	if (condenser)
		yield *= BOILER_CONDENSER_BONUS
		water -= boiled * (1 - condenser.water_return())
		condenser.condense(boiled)
	else
		water -= boiled
	water = max(0, water)
	scale = min(BOILER_SCALE_MAX, scale + boiled * BOILER_SCALE_PER_WATER * scale_rate)
	steam += used_heat * yield
	if (!valve_tied && steam > steam_max * BOILER_SAFETY_VENT)
		steam = steam_max * BOILER_SAFETY_VENT
		venting = TRUE
	if (steam >= steam_max)
		steam = steam_max
		overpressure += seconds
		if (overpressure >= BOILER_BURST_SECONDS)
			burst()
	else
		overpressure = max(0, overpressure - seconds)

/obj/structure/steam_boiler/process()
	var/seconds = min(BOILER_MAX_STEP, (world.time - last_settle) / 10)
	last_settle = world.time
	settle(seconds)
	update_icon()

// A cold boiler with no steam left has nothing to settle: it leaves the object
// loop and looks for a fire every 10 s (object_wake.dm). Boilers whose fire
// draws grid power keep ticking so the grid sees their demand.
/obj/structure/steam_boiler/process_interval(configured_seconds = 2)
	. = ..()
	if (. == PROCESS_KILL || QDELETED(src))
		return PROCESS_KILL
	if (!powerneeded && last_heat <= 0 && steam <= 0 && overpressure <= 0)
		object_wake_at(src, world.time + BOILER_COLD_LOOK)
		return PROCESS_KILL

/obj/structure/steam_boiler/deadline_wake()
	if (QDELETED(src))
		return
	if (heat_input() > 0)
		last_settle = world.time
		processing_objects |= src
	else
		object_wake_at(src, world.time + BOILER_COLD_LOOK)

/// Cracks the shell after dry firing; it holds no steam until patched.
/obj/structure/steam_boiler/proc/crack()
	if (cracked)
		return
	cracked = TRUE
	steam = 0
	overpressure = 0
	visible_message(SPAN_DANGER("\The [src]'s shell cracks with a bang as it glows red, boiled dry!"))
	update_icon()

/// Bursts the boiler: a blast, scalding steam around it, and the boiler gone.
/obj/structure/steam_boiler/proc/burst()
	var/turf/T = get_turf(src)
	visible_message(SPAN_DANGER("\The [src] bursts with a deafening roar of steam!"))
	log_game("[src] burst with its safety valve tied down at ([x],[y],[z]).")
	for (var/mob/living/L in range(2, T))
		if (storey_out_of_reach(src, L))
			continue
		L.take_overall_damage(0, 30)
		to_chat(L, SPAN_DANGER("Scalding steam engulfs you!"))
	qdel(src)
	if (T)
		explosion(T, 0, 1, 2, 3)

/obj/structure/steam_boiler/update_icon()
	if (cracked)
		icon_state = "[base_state]_cracked"
	else if (last_heat > 0 && water > 0)
		icon_state = "[base_state]_on"
	else
		icon_state = base_state

/obj/structure/steam_boiler/examine(mob/user, distance)
	..(user, distance)
	if (cracked)
		to_chat(user, SPAN_WARNING("Its shell is cracked. Patch it with [BOILER_REPAIR_STEEL] steel sheets while it is cold."))
		return
	to_chat(user, SPAN_NOTICE("Pressure gauge: [pressure_percent()]%. Water glass: [round(100 * water / water_max)]%. Fire: [round(last_heat)] of [heat_max] kW."))
	if (scale >= 20)
		to_chat(user, SPAN_NOTICE("Scale inside costs it [round(BOILER_SCALE_PENALTY * scale)]% of its steam. Blow it down to clear it."))
	if (condensing)
		to_chat(user, SPAN_NOTICE("A condenser is returning its water."))
	if (venting)
		to_chat(user, SPAN_NOTICE("The safety valve is lifting, blowing off steam."))
	if (valve_tied)
		to_chat(user, SPAN_WARNING("The safety valve is tied down!"))
	if (water <= 0 && last_heat > 0)
		to_chat(user, SPAN_DANGER("The water glass is empty and the fire is lit!"))

/obj/structure/steam_boiler/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (steam > 0 || last_heat > 0)
			to_chat(user, SPAN_WARNING("Let \the [src] cool and lose its steam first."))
			return
		if (timed_toggle_anchor(user))
			fluid_mark_dirty()
		return
	if (istype(W, /obj/item/stack/material/steel) && cracked)
		var/obj/item/stack/material/steel/S = W
		if (last_heat > 0)
			to_chat(user, SPAN_WARNING("Put the fires out before patching \the [src]."))
			return
		if (S.amount < BOILER_REPAIR_STEEL)
			to_chat(user, SPAN_WARNING("You need [BOILER_REPAIR_STEEL] steel sheets to patch \the [src]."))
			return
		if (!do_after(user, 100, src))
			return
		if (!cracked || !S.use(BOILER_REPAIR_STEEL))
			return
		cracked = FALSE
		wear = 0
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] patches \the [src]'s shell."), SPAN_NOTICE("You patch \the [src]'s shell."))
		return
	if (W.reagents && W.reagents.get_reagent_amount("water") >= 1)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("Open \the [W] first."))
			return
		var/transfer = min(water_max - water, W.reagents.get_reagent_amount("water"))
		if (transfer <= 0)
			to_chat(user, SPAN_WARNING("\The [src] is full."))
			return
		W.reagents.remove_reagent("water", transfer)
		water += transfer
		user.visible_message(SPAN_NOTICE("[user] fills \the [src] with water."), SPAN_NOTICE("You fill \the [src] with [round(transfer)] units of water."))
		return
	return ..()

/obj/structure/steam_boiler/verb/blow_down()
	set name = "Blow Down Boiler"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	if (pressure_percent() < 20)
		to_chat(L, SPAN_WARNING("It needs at least 20% pressure to blow down."))
		return
	scale = max(0, scale - 50)
	water = max(0, water - water_max * 0.25)
	steam = max(0, steam - steam_max * 0.1)
	L.visible_message(SPAN_NOTICE("[L] opens \the [src]'s blowdown cock; muddy water and steam roar out."), SPAN_NOTICE("You blow down \the [src], clearing out scale."))

/obj/structure/steam_boiler/verb/tie_safety_valve()
	set name = "Tie Safety Valve"
	set category = null
	set src in oview(1)
	var/mob/living/L = usr
	if (!istype(L) || L.incapacitated())
		return
	if (!do_after(L, 30, src))
		return
	valve_tied = !valve_tied
	if (valve_tied)
		log_game("[key_name(L)] tied down the safety valve of [src] at ([x],[y],[z]).")
		L.visible_message(SPAN_WARNING("[L] ties down \the [src]'s safety valve."), SPAN_WARNING("You tie down the safety valve. It will no longer blow off steam."))
	else
		L.visible_message(SPAN_NOTICE("[L] frees \the [src]'s safety valve."), SPAN_NOTICE("You free the safety valve."))

// Feedwater comes down the pipes; steam leaves by its own pressure.
/obj/structure/steam_boiler/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/obj/structure/steam_boiler/fluid_demand(id)
	return (id == "water" && anchored && !cracked) ? max(0, water_max - water) : 0

/obj/structure/steam_boiler/fluid_receive(id, amount, data)
	var/taken = min(amount, fluid_demand(id))
	if (taken <= 0)
		return 0
	water += taken
	return taken

//////////////////////////////////////////////////////////////////////////////
// Condenser

/obj/structure/steam_condenser
	name = "steam condenser"
	desc = "A tank of cooling tubes that turns spent steam back into water. Set it beside open water, next to a boiler or on the boiler's pipes, and the boiler needs far less feedwater and makes more steam from the same fire."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "condenser"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/steam_condenser/New()
	..()
	fluid_mark_dirty()

/obj/structure/steam_condenser/Destroy()
	fluid_mark_dirty()
	return ..()

/// Returns a working condenser next to A or on its pipe network, or null.
/proc/steam_condenser_for(atom/A)
	if (!A || !isturf(A.loc))
		return null
	for (var/obj/structure/steam_condenser/C in range(1, A))
		if (C.working())
			return C
	if (isobj(A))
		var/datum/fluid_network/N = fluid_network_of(A)
		if (N)
			for (var/obj/structure/steam_condenser/C in N.members)
				if (C.working())
					return C
	return null

/// Hook called when a boiler condenses amount units of boiled water through this condenser.
/obj/structure/steam_condenser/proc/condense(amount)
	return

/// Returns the share of the boiled water this condenser gives back to the boiler.
/obj/structure/steam_condenser/proc/water_return()
	return BOILER_CONDENSER_RETURN

/// Returns TRUE when the condenser is fixed in place beside open water for cooling.
/obj/structure/steam_condenser/proc/working()
	if (!anchored || !isturf(loc) || QDELETED(src))
		return FALSE
	return cooling_water() ? TRUE : FALSE

/// Returns an adjacent unfrozen water turf that cools the condenser, or null.
/obj/structure/steam_condenser/proc/cooling_water()
	for (var/d in cardinal)
		var/turf/floor/beach/water/W = get_step(src, d)
		if (istype(W) && !istype(W, /turf/floor/beach/water/ice))
			return W
	return null

// A pipe member so a condenser anywhere on the line serves the boiler.
/obj/structure/steam_condenser/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/obj/structure/steam_condenser/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, condenser_status())

/// Returns the examine line saying whether the condenser is cooling.
/obj/structure/steam_condenser/proc/condenser_status()
	return working() ? SPAN_NOTICE("Cold water runs around its tubes.") : SPAN_WARNING("It needs open water beside it to cool.")

/obj/structure/steam_condenser/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		if (timed_toggle_anchor(user))
			fluid_mark_dirty()
		return
	return ..()

//////////////////////////////////////////////////////////////////////////////
// Engines on steam

// Steam engines join pipe networks so a boiler down the line can feed them.
/obj/structure/engine/external/fluid_demand_tier()
	return (engineclass == "steam" && anchored) ? FLUID_TIER_SINK : 0

/// Returns TRUE when this engine can run on boiler steam.
/obj/structure/engine/external/proc/uses_boiler_steam()
	return engineclass == "steam"

/// Returns the kW this engine gets this second: lit furnaces beside it, topped up with boiler steam.
/obj/structure/engine/external/proc/external_heat_power(draw = TRUE)
	. = 0
	for (var/obj/structure/heatsource/HS in range(1, src))
		if (HS.on)
			. += BOILER_FURNACE_HEAT
	. = min(., defaultmaxpower)
	if (. < defaultmaxpower && uses_boiler_steam())
		if (draw)
			. += steam_draw_for(src, defaultmaxpower - .)
		else
			. += min(defaultmaxpower - ., steam_available_for(src))

// The stationary steam engine runs on boiler steam once its own firebox is cold.
#define STEAM_MOVER_DRAW 3 // kW-seconds of steam a stationary steam engine uses each second

/// Draws steam for the time since the last draw. Returns TRUE when a boiler is feeding it.
/obj/structure/workshop_machine/mover/steam_engine/proc/boiler_feed()
	var/seconds = last_steam_draw ? clamp((world.time - last_steam_draw) / 10, 0, BOILER_MAX_STEP) : 0
	last_steam_draw = world.time
	if (steam_available_for(src) <= 0)
		return FALSE
	steam_draw_for(src, max(1, seconds * STEAM_MOVER_DRAW))
	return TRUE

/obj/structure/workshop_machine/mover/steam_engine/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

#undef STEAM_MOVER_DRAW
#undef BOILER_FURNACE_HEAT
#undef BOILER_WATER_PER_HEAT
#undef BOILER_CONDENSER_BONUS
#undef BOILER_CONDENSER_RETURN
#undef BOILER_SAFETY_VENT
#undef BOILER_BURST_SECONDS
#undef BOILER_DRY_CRACK
#undef BOILER_SCALE_PER_WATER
#undef BOILER_SCALE_MAX
#undef BOILER_SCALE_PENALTY
#undef BOILER_COOLING
#undef BOILER_MAX_STEP
#undef BOILER_COLD_LOOK
#undef BOILER_REPAIR_STEEL
