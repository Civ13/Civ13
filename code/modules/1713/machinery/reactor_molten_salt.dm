// Thorium molten-salt reactor (Station Crew plan, wave 2).
//
// A single-fluid molten-salt reactor after Oak Ridge's MSRE (1965-1969) and
// China's TMSR-LF1 (critical 2023, thorium from 2024). The fuel is dissolved in
// FLiBe salt (lithium-7 and beryllium fluorides), which freezes at about
// 459 C and runs at about 650 C at near atmospheric pressure:
//
// - Fuel salt canisters carry low-enriched uranium; that starts and runs the
//   core. Thorium salt slowly turns into uranium-233 that burns in place, so
//   with thorium in the salt the uranium lasts about a tenth longer. Nothing
//   is ever separated from the salt.
// - Hot salt expands, so power falls as the salt heats: the core follows the
//   load it is given. The rods trim and shut it down.
// - The salt must stay molten. Trace heaters hold it above freezing when it is
//   not making heat; without them it slowly freezes solid and has to be
//   thawed before anything moves.
// - A plug of frozen salt in the drain line is held solid by a fan. If the fan
//   stops, or the salt gets too hot to hold, the plug thaws in a few minutes
//   and the salt drains by gravity into the drain tank, where it cannot stay
//   critical. Thawing it on purpose is the last-resort shutdown. Refilling
//   needs the plug frozen again and the salt molten.
// - Heat leaves through the coolant-salt loop to boilers (steam generators)
//   or radiator panels beside the vessel, and only while the coolant pump
//   runs. Helium sparged through the salt carries xenon away to the off-gas
//   beds; with the sparge off xenon builds up and chokes the power.
// - It cannot melt down: the fuel is already liquid. Kept too hot, the vessel
//   wears and finally cracks, spilling salt that freezes where it lands.
//
// Pumps, heaters, the plug fan and the sparge run on grid power. The reactor
// desk keys and the REACTOR page gauges come from msr_controls(), msr_order()
// and msr_gauges().

#define MSR_FREEZE_C 459 // FLiBe freezes below this
#define MSR_RUN_C 650 // the temperature it is designed to run at
#define MSR_HEATER_HOLD_C 560 // trace heaters hold the salt this hot
#define MSR_ALARM_C 690
#define MSR_LIMIT_C 704 // Hastelloy-N: the vessel wears above this
#define MSR_SCRAM_C 720 // the rods drop in by themselves
#define MSR_PLUG_HOLD_C 710 // the plug fan cannot keep the plug frozen above this
#define MSR_AMBIENT_C 20
#define MSR_HEAT_CAPACITY 600 // kJ to warm the salt and vessel by 1 C
#define MSR_LOSS_PER_C 0.05 // kW the salt loses per C above ambient
#define MSR_HEATER_KW 150
#define MSR_TEMP_COEFF 0.01 // share of power lost per C above MSR_RUN_C
#define MSR_PLUG_THAW 240 // seconds the plug lasts once its fan stops
#define MSR_PLUG_FREEZE 600 // seconds the fan needs to freeze an open plug again
#define MSR_FILL_SECONDS 60 // seconds to push the salt back up into the core
#define MSR_DRAIN_COOLING 40 // kW the drain tank's own cooling takes away
#define MSR_XENON_RATE 0.0005 // xenon gained a second at full power with no sparge
#define MSR_XENON_CLEAR 0.005 // xenon cleared a second with the sparge on
#define MSR_XENON_CHOKE 0.3 // share of power fully built-up xenon takes away
#define MSR_THORIUM_SHARE 0.9 // uranium burned with thorium in the salt
#define MSR_THORIUM_CHARGES 4
#define MSR_THORIUM_LIFE 5184000 // seconds of full power one thorium charge lasts
#define MSR_WEAR_RATE 0.01 // vessel wear a second per C above MSR_LIMIT_C
#define MSR_MAX_STEP 60 // seconds settled at once at most
#define MSR_CORE_SCALE 60 / (MSR_SCRAM_C - MSR_AMBIENT_C) // salt C to the shared 0-100 scale (scram at 60)

/obj/item/reactor_fuel_element/fuel_salt
	name = "fuel salt canister"
	desc = "A shielded steel canister of FLiBe fuel salt carrying low-enriched uranium fluoride. It is mixed into a running molten-salt reactor, never opened by hand."
	icon = 'icons/obj/reactor_msr.dmi'
	icon_state = "fuel_salt"
	base_state = "fuel_salt"
	w_class = ITEM_SIZE_LARGE
	life = 2592000 // thirty days of full power
	fuel_left = 2592000

/obj/item/reactor_fuel_element/fuel_salt/initial_cooling()
	return 3600

/obj/item/thorium_salt
	name = "thorium salt canister"
	desc = "A steel canister of FLiBe salt carrying thorium fluoride. Mixed into a molten-salt reactor, its thorium slowly turns into fuel that burns in place and stretches the uranium."
	icon = 'icons/obj/reactor_msr.dmi'
	icon_state = "thorium_salt"
	w_class = ITEM_SIZE_LARGE
	flammable = FALSE

//////////////////////////////////////////////////////////////////////////////
// Radiator panels: dump heat where there is nothing to boil

/obj/structure/heat_radiator
	name = "radiator panel"
	desc = "A wing of dark fins with coolant headers along its edges. Bolted down beside a molten-salt reactor, it sheds the coolant loop's heat as glow. A damaged panel sheds less; weld it to mend it."
	icon = 'icons/obj/reactor_msr.dmi'
	icon_state = "heat_radiator"
	anchored = TRUE
	not_movable = FALSE // a wrench unbolts it to move
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	var/rated_kw = 80
	var/integrity = 100
	var/tmp/glowing = FALSE

/obj/structure/heat_radiator/persistence_runtime_var(key)
	return key == "glowing" || ..()

/obj/structure/heat_radiator/after_load()
	. = ..()
	integrity = clamp(integrity, 0, 100)
	update_icon()

/// Returns the kW the panel can shed now; nothing until it is bolted down.
/obj/structure/heat_radiator/proc/sink_kw()
	return anchored ? rated_kw * integrity / 100 : 0

// Delivered loose (station_cargo.dm), to be moved into place and bolted down.
/obj/structure/heat_radiator/unbolted
	anchored = FALSE

/// Shows the panel glowing while a reactor sheds heat through it.
/obj/structure/heat_radiator/proc/set_glow(on)
	if (glowing == on)
		return
	glowing = on
	update_icon()

/obj/structure/heat_radiator/anchor_changed()
	. = ..()
	// Unbolted it sheds nothing; a reactor it is bolted beside lights it again.
	if (!anchored)
		set_glow(FALSE)

/obj/structure/heat_radiator/update_icon()
	if (integrity < 50)
		icon_state = "heat_radiator_damaged"
	else
		icon_state = glowing ? "heat_radiator_on" : "heat_radiator"

/obj/structure/heat_radiator/ex_act(severity)
	integrity = max(0, integrity - (severity == 1 ? 100 : (severity == 2 ? 60 : 30)))
	update_icon()

/obj/structure/heat_radiator/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WELDER))
		if (integrity >= 100)
			to_chat(user, SPAN_NOTICE("\The [src] needs no mending."))
			return
		if (!do_after(user, 60, src))
			return
		integrity = min(100, integrity + 25)
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] welds the fins of \the [src] back together."), SPAN_NOTICE("You mend \the [src]. It sheds [integrity]% of its rated heat."))
		return
	return ..()

/obj/structure/heat_radiator/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It sheds [round(sink_kw())] of [rated_kw] kW."))

//////////////////////////////////////////////////////////////////////////////
// The reactor

/obj/structure/reactor_core/molten_salt
	name = "thorium molten-salt reactor"
	desc = "A squat vessel of nickel alloy full of graphite, through which molten fluoride salt carrying the fuel is pumped, in a shielded cell. Trace heaters keep its salt from freezing, a frozen plug in the drain line holds the salt in the core, and its coolant loop carries heat to the boilers or radiator panels beside it. Its pumps, trace heaters and plug fan need grid power."
	icon = 'icons/obj/reactor_msr.dmi'
	icon_state = "msr_reactor"
	base_state = "msr_reactor"
	rated_heat = 300
	slots = 6
	fuel_type = /obj/item/reactor_fuel_element/fuel_salt
	online_refuel = TRUE
	powerneeded = 40
	meltdown_reach = 1
	var/salt_temp = MSR_HEATER_HOLD_C // C
	var/salt_in_core = FALSE // FALSE: in the drain tank
	var/plug_heat = 0 // seconds the plug has gone unheld; open at MSR_PLUG_THAW
	var/plug_fan = TRUE
	var/heaters = TRUE
	var/coolant_pump = TRUE
	var/sparge = TRUE
	var/xenon = 0 // 0 to 1
	var/thorium_left = 0 // seconds of full power left in the thorium salt
	var/vessel_wear = 0 // 0 to 100: the vessel cracks at 100
	var/fill_left = 0 // seconds until the salt is back in the core
	var/prefuel = 0 // fuel salt canisters it starts with when built on a map
	var/tmp/grid_on = FALSE
	var/tmp/alarm_on = FALSE

/obj/structure/reactor_core/molten_salt/New()
	..()
	for (var/i in 1 to min(prefuel, slots))
		new /obj/item/reactor_fuel_element/fuel_salt(src)
	prefuel = 0
	update_icon()

/obj/structure/reactor_core/molten_salt/persistence_runtime_var(key)
	return (key in list("grid_on", "alarm_on")) || ..()

/obj/structure/reactor_core/molten_salt/after_load()
	. = ..()
	salt_temp = clamp(salt_temp, MSR_AMBIENT_C, 1000)
	plug_heat = clamp(plug_heat, 0, MSR_PLUG_THAW)
	xenon = clamp(xenon, 0, 1)
	vessel_wear = clamp(vessel_wear, 0, 100)
	thorium_left = clamp(thorium_left, 0, MSR_THORIUM_CHARGES * MSR_THORIUM_LIFE)
	fill_left = max(0, fill_left)

/obj/structure/reactor_core/molten_salt/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (istype(W, /obj/item/thorium_salt))
		if (!msr_salt_ready(user))
			return
		if (thorium_left > (MSR_THORIUM_CHARGES - 1) * MSR_THORIUM_LIFE)
			to_chat(user, SPAN_WARNING("The salt already carries all the thorium it can take."))
			return
		if (!user.unEquip(W, FALSE, src))
			return
		qdel(W)
		thorium_left += MSR_THORIUM_LIFE
		user.visible_message(SPAN_NOTICE("[user] mixes thorium salt into \the [src]."), SPAN_NOTICE("You mix the thorium salt into the fuel salt."))
		return
	return ..()

/// Returns TRUE when salt can be mixed in now: molten and in the core.
/obj/structure/reactor_core/molten_salt/proc/msr_salt_ready(mob/user)
	if (melted)
		to_chat(user, SPAN_WARNING("The vessel is cracked."))
		return FALSE
	if (!salt_in_core || msr_frozen())
		to_chat(user, SPAN_WARNING("Salt can only be mixed in while the fuel salt is molten and in the core."))
		return FALSE
	return TRUE

/obj/structure/reactor_core/molten_salt/can_refuel(mob/user)
	if (!..())
		return FALSE
	// With the core drained, canisters go into the drain tank until it is full.
	if (!salt_in_core && loaded_fuel().len < slots)
		return TRUE
	return msr_salt_ready(user)

/// Returns TRUE when the grid powers the pumps, heaters, plug fan and sparge this step.
/obj/structure/reactor_core/molten_salt/proc/msr_grid_power()
	return powersource && draw_cable_power()

/// Returns TRUE when the salt is frozen solid.
/obj/structure/reactor_core/molten_salt/proc/msr_frozen()
	return salt_temp < MSR_FREEZE_C

/// Returns TRUE when the freeze plug has thawed open.
/obj/structure/reactor_core/molten_salt/proc/msr_plug_open()
	return plug_heat >= MSR_PLUG_THAW

/// Returns TRUE when coolant salt carries heat out of the core now.
/obj/structure/reactor_core/molten_salt/proc/msr_circulating()
	return grid_on && coolant_pump && salt_in_core && !msr_frozen() && !fill_left

/obj/structure/reactor_core/molten_salt/target_power()
	if (melted || !salt_in_core || fill_left || msr_frozen())
		return 0
	var/feedback = clamp(1 - MSR_TEMP_COEFF * (salt_temp - MSR_RUN_C), 0, 1)
	return ..() * feedback * (1 - MSR_XENON_CHOKE * xenon)

/obj/structure/reactor_core/molten_salt/heat_sinks()
	if (!msr_circulating())
		return list()
	return ..()

/// A boiler next to the core gets its share of the heat the exchanger actually passed this settle.
/obj/structure/reactor_core/molten_salt/boiler_heat_output()
	var/list/sinks = heat_sinks()
	if (!sinks.len)
		return 0
	return last_removed / sinks.len

/obj/structure/reactor_core/molten_salt/own_cooling()
	return salt_in_core ? 0 : MSR_DRAIN_COOLING

/obj/structure/reactor_core/molten_salt/settle(seconds)
	if (melted)
		return
	grid_on = msr_grid_power()
	seconds = min(seconds, MSR_MAX_STEP)
	if (seconds <= 0)
		return
	if (fill_left && grid_on && !msr_frozen()) // the fill pump runs on grid power
		fill_left = max(0, fill_left - seconds)
		if (!fill_left)
			visible_message(SPAN_NOTICE("\The [src] hums as the fuel salt reaches the core."))
			crew_alarm_over("Engineering", "reactor drained")
	var/target = target_power()
	if (power < target)
		power = min(target, power + rated_heat * 0.05 * seconds)
	else
		power = max(target, power - rated_heat * 0.2 * seconds)
	if (!salt_in_core)
		power = 0 // the drain tank's shape keeps it far from critical
	if (power > 0)
		var/load = seconds * power / rated_heat
		var/share = thorium_left > 0 ? MSR_THORIUM_SHARE : 1
		thorium_left = max(0, thorium_left - load)
		for (var/obj/item/reactor_fuel_element/F in contents)
			if (F.fuel_left > 0)
				F.burn(load * share)
	decay_heat = max(decay_heat * (0.99 ** seconds), power * 0.07)
	if (decay_heat < 0.05)
		decay_heat = 0
	msr_settle_xenon(seconds)
	var/generated = power + decay_heat
	var/list/sinks = heat_sinks()
	var/capacity = own_cooling()
	var/loop = 0
	for (var/obj/O in sinks)
		loop += reactor_heat_sink_capacity(O)
	// The exchanger passes heat in step with how far the salt is above freezing.
	capacity += loop * clamp((salt_temp - MSR_FREEZE_C) / (MSR_RUN_C - MSR_FREEZE_C), 0, 1.5)
	last_removed = min(generated, capacity)
	var/heat_in = generated - last_removed
	var/loss = MSR_LOSS_PER_C * (salt_temp - MSR_AMBIENT_C)
	var/new_temp = salt_temp + (heat_in - loss) / MSR_HEAT_CAPACITY * seconds
	if (heaters && grid_on && salt_temp < MSR_HEATER_HOLD_C)
		// The heaters' thermostat stops them at their mark.
		new_temp = max(new_temp, min(new_temp + MSR_HEATER_KW / MSR_HEAT_CAPACITY * seconds, MSR_HEATER_HOLD_C))
	salt_temp = max(MSR_AMBIENT_C, new_temp)
	core_temp = clamp((salt_temp - MSR_AMBIENT_C) * MSR_CORE_SCALE, 0, 100)
	for (var/obj/structure/heat_radiator/R in range(1, src))
		R.set_glow((R in sinks) && last_removed > 0)
	msr_settle_plug(seconds)
	msr_sound_alarm()
	if (salt_temp >= MSR_SCRAM_C && rods < 100 && salt_in_core)
		scram("salt over [MSR_SCRAM_C] C")
	if (salt_temp > MSR_LIMIT_C && salt_in_core)
		vessel_wear = min(100, vessel_wear + (salt_temp - MSR_LIMIT_C) * MSR_WEAR_RATE * seconds)
		if (vessel_wear >= 100)
			meltdown()

/// Builds xenon up while running without the sparge, and clears it with the sparge on.
/obj/structure/reactor_core/molten_salt/proc/msr_settle_xenon(seconds)
	if (sparge && grid_on && salt_in_core && !msr_frozen())
		xenon = max(0, xenon - MSR_XENON_CLEAR * seconds)
	else if (power > 0)
		xenon = min(1, xenon + MSR_XENON_RATE * seconds * power / rated_heat)

/// Holds the freeze plug with its fan, or lets it thaw; an open plug drains the core.
/obj/structure/reactor_core/molten_salt/proc/msr_settle_plug(seconds)
	if (plug_fan && grid_on && salt_temp < MSR_PLUG_HOLD_C)
		plug_heat = max(0, plug_heat - seconds * MSR_PLUG_THAW / MSR_PLUG_FREEZE)
	else
		plug_heat = min(MSR_PLUG_THAW, plug_heat + seconds)
	if (msr_plug_open() && (salt_in_core || fill_left) && !msr_frozen())
		msr_drain()

/// Drains the fuel salt into the drain tank.
/obj/structure/reactor_core/molten_salt/proc/msr_drain()
	salt_in_core = FALSE
	fill_left = 0
	power = 0
	visible_message(SPAN_DANGER("The freeze plug of \the [src] gives way: the fuel salt drains into the drain tank."))
	crew_alarm_task("Engineering", "reactor drained", "Fill the reactor core again and bring it back up", "Reactor alarm")
	log_game("[src] drained at ([x],[y],[z]).")
	update_icon()

/// Warns once each time the salt climbs past the alarm temperature.
/obj/structure/reactor_core/molten_salt/proc/msr_sound_alarm()
	if (salt_temp >= MSR_ALARM_C && !alarm_on)
		alarm_on = TRUE
		visible_message(SPAN_DANGER("An alarm sounds on \the [src]: salt temperature [round(salt_temp)] C!"))
		playsound(src, 'sound/ambience/alarm4.ogg', 50, TRUE)
		crew_alarm_task("Engineering", "reactor hot", "Cool the reactor: its salt is too hot", "Reactor alarm")
	else if (alarm_on && salt_temp < MSR_ALARM_C - 10)
		alarm_on = FALSE
		crew_alarm_over("Engineering", "reactor hot")

/obj/structure/reactor_core/molten_salt/scram(reason)
	if (rods >= 100)
		return
	rods = 100
	visible_message(SPAN_DANGER("\The [src] scrams[reason ? ": [reason]" : ""]! The control rods drop into the graphite."))
	log_game("[src] scrammed ([reason]) at ([x],[y],[z]).")

/// A cracked vessel: salt spills and freezes where it lands, fission gas escapes. Nothing burns or bursts.
/obj/structure/reactor_core/molten_salt/meltdown()
	if (melted)
		return
	melted = TRUE
	power = 0
	rods = 100
	salt_in_core = FALSE
	fill_left = 0
	last_removed = 0
	for (var/obj/structure/heat_radiator/R in range(1, src))
		R.set_glow(FALSE)
	visible_message(SPAN_DANGER("The vessel of \the [src] cracks! Glowing fuel salt spills into the drip pan and freezes white."))
	crew_alarm_over("Engineering", "reactor hot")
	log_game("[src] cracked at ([x],[y],[z]).")
	message_admins("[src] cracked at ([x],[y],[z]).")
	for (var/obj/item/reactor_fuel_element/F in contents)
		F.fuel_left = 0
		F.cooling_left = F.initial_cooling()
	var/list/spots = list()
	for (var/turf/T in range(meltdown_reach, src))
		if (!T.density && T != get_turf(src))
			spots += T
	for (var/i in 1 to min(2, spots.len))
		new /obj/structure/radioactive_debris(pick_n_take(spots))
	radiation_pulse(get_turf(src), 4, rated_heat * 3, 1, TRUE, TRUE)
	update_icon()

/obj/structure/reactor_core/molten_salt/ruin_text()
	return "The vessel is cracked and frozen salt fills its drip pan. It is ruined and dangerously radioactive. Seal it under 20 concrete sheets."

/obj/structure/reactor_core/molten_salt/update_icon()
	if (melted)
		icon_state = entombed ? "[base_state]_entombed" : "[base_state]_melted"
	else if (msr_frozen())
		icon_state = "[base_state]_frozen"
	else if (!salt_in_core)
		icon_state = "[base_state]_drained"
	else if (power > 0)
		icon_state = "[base_state]_on"
	else
		icon_state = base_state

/// Returns the reactor's gauges, each list("name", "value", "unit", "warn"), with "max" where a gauge has a ceiling.
/obj/structure/reactor_core/molten_salt/proc/msr_gauges()
	. = list()
	. += list(msr_gauge("Salt temperature", round(salt_temp), "C", salt_temp >= MSR_ALARM_C || msr_frozen(), 800))
	. += list(msr_gauge("Salt", msr_salt_word(), "", !salt_in_core && !fill_left))
	. += list(msr_gauge("Rods in", rods, "%", FALSE, 100))
	. += list(msr_gauge("Power", round(power, 0.1), "kW", FALSE, rated_heat))
	. += list(msr_gauge("Decay heat", round(decay_heat, 0.1), "kW"))
	. += list(msr_gauge("Heat carried away", round(last_removed, 0.1), "kW"))
	. += list(msr_gauge("Freeze plug", msr_plug_open() ? "open" : (plug_heat > 0 ? "thawing" : "frozen"), "", plug_heat > 0))
	. += list(msr_gauge("Xenon", round(xenon * 100), "%", xenon >= 0.5, 100))
	. += list(msr_gauge("Vessel wear", round(vessel_wear), "%", vessel_wear >= 50, 100))
	. += list(msr_gauge("Fresh fuel", round(fresh_fraction() * 100), "%", fresh_fraction() < 0.2, 100))
	. += list(msr_gauge("Thorium", round(thorium_left / MSR_THORIUM_LIFE * 100 / MSR_THORIUM_CHARGES), "%", FALSE, 100))
	. += list(msr_gauge("Grid power", grid_on ? "on" : "off", "", !grid_on))

/// Returns one gauge, in the shape a reactor desk reads.
/obj/structure/reactor_core/molten_salt/proc/msr_gauge(name, value, unit = "", warn = FALSE, max = null)
	. = list("name" = name, "value" = value, "unit" = unit, "warn" = warn ? TRUE : FALSE)
	if (!isnull(max))
		.["max"] = max

/// Returns where the salt is, in one or two words.
/obj/structure/reactor_core/molten_salt/proc/msr_salt_word()
	if (msr_frozen())
		return salt_in_core ? "frozen in core" : "frozen in tank"
	if (fill_left)
		return "filling"
	return salt_in_core ? "in core" : "in drain tank"

/// Returns the keys a crew can work now.
/obj/structure/reactor_core/molten_salt/proc/msr_controls()
	if (melted)
		return list()
	. = list("Rods in 10", "Rods out 10", "Scram")
	. += salt_in_core || fill_left ? "Thaw freeze plug" : "Fill core"
	. += plug_fan ? "Plug fan off" : "Plug fan on"
	. += heaters ? "Trace heaters off" : "Trace heaters on"
	. += coolant_pump ? "Coolant pump off" : "Coolant pump on"
	. += sparge ? "Sparge off" : "Sparge on"

/// Works key for user. Returns why not, or null.
/obj/structure/reactor_core/molten_salt/proc/msr_order(key, mob/user)
	if (melted)
		return "The vessel is cracked."
	if (!(key in msr_controls()))
		return "That key does nothing here."
	switch (key)
		if ("Rods in 10")
			rods = min(100, rods + 10)
		if ("Rods out 10")
			if (salt_temp >= MSR_SCRAM_C)
				return "The salt is too hot to draw the rods."
			rods = max(0, rods - 10)
		if ("Scram")
			scram("by hand")
		if ("Thaw freeze plug")
			plug_fan = FALSE
			if (user)
				to_chat(user, SPAN_NOTICE("The plug fan stops. The plug will thaw and drain the core in about [round((MSR_PLUG_THAW - plug_heat) / 60)] minutes."))
		if ("Fill core")
			if (!loaded_fuel().len)
				return "The drain tank holds no salt. Add fuel salt canisters first."
			if (msr_frozen())
				return "The salt in the drain tank is frozen. Run the trace heaters until it is above [MSR_FREEZE_C] C."
			if (plug_heat > 0)
				return "The freeze plug is not frozen yet. Run the plug fan until it is."
			if (!grid_on)
				return "The fill pump needs grid power."
			fill_left = MSR_FILL_SECONDS
			salt_in_core = TRUE
		if ("Plug fan off")
			plug_fan = FALSE
		if ("Plug fan on")
			plug_fan = TRUE
		if ("Trace heaters off")
			heaters = FALSE
		if ("Trace heaters on")
			heaters = TRUE
		if ("Coolant pump off")
			coolant_pump = FALSE
		if ("Coolant pump on")
			coolant_pump = TRUE
		if ("Sparge off")
			sparge = FALSE
		if ("Sparge on")
			sparge = TRUE
	if (user)
		log_game("[key_name(user)] worked [key] on [src] at ([x],[y],[z]).")
	update_icon()
	return null

// The reactor desk and its REACTOR page read the same keys and gauges.
/obj/structure/reactor_core/molten_salt/crewed_reactor_gauges()
	return msr_gauges()

/obj/structure/reactor_core/molten_salt/crewed_reactor_controls()
	return msr_controls()

/obj/structure/reactor_core/molten_salt/crewed_reactor_order(key, mob/user)
	return msr_order(key, user)

/obj/structure/reactor_core/molten_salt/attack_hand(mob/living/user)
	if (!istype(user) || user.incapacitated() || melted)
		return ..()
	var/list/keys = msr_controls()
	var/choice = player_input(user, "Salt [round(salt_temp)] C, [msr_salt_word()]. Power [round(power)] of [rated_heat] kW.", "Reactor controls", null, "anything", keys, TRUE)
	if (!choice || user.incapacitated() || !within_reach(user, src))
		return
	var/why = msr_order(choice, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
	else
		to_chat(user, SPAN_NOTICE("[choice]: done."))

/obj/structure/reactor_core/molten_salt/core_report(mob/user)
	var/list/fuel = loaded_fuel()
	to_chat(user, SPAN_NOTICE("Salt: [round(salt_temp)] C, [msr_salt_word()] (freezes below [MSR_FREEZE_C] C, runs near [MSR_RUN_C] C, rods drop at [MSR_SCRAM_C] C)."))
	to_chat(user, SPAN_NOTICE("Rods: [rods]% in. Power: [round(power, 0.1)] of [rated_heat] kW, decay heat [round(decay_heat, 0.1)] kW, [round(last_removed, 0.1)] kW carried away."))
	to_chat(user, SPAN_NOTICE("Fuel salt: [fuel.len] of [slots] canisters mixed in, [round(fresh_fraction() * 100)]% fresh. Thorium: [thorium_left > 0 ? "in the salt" : "none"]. Xenon: [round(xenon * 100)]%."))
	var/list/faults = list()
	if (!grid_on)
		faults += "no grid power"
	if (plug_heat > 0)
		faults += msr_plug_open() ? "freeze plug open" : "freeze plug thawing"
	if (!heaters)
		faults += "trace heaters off"
	if (!coolant_pump)
		faults += "coolant pump off"
	if (!sparge)
		faults += "sparge off"
	if (vessel_wear > 0)
		faults += "vessel wear [round(vessel_wear)]%"
	if (faults.len)
		to_chat(user, SPAN_WARNING("[capitalize(english_list(faults))]."))

#undef MSR_FREEZE_C
#undef MSR_RUN_C
#undef MSR_HEATER_HOLD_C
#undef MSR_ALARM_C
#undef MSR_LIMIT_C
#undef MSR_SCRAM_C
#undef MSR_PLUG_HOLD_C
#undef MSR_AMBIENT_C
#undef MSR_HEAT_CAPACITY
#undef MSR_LOSS_PER_C
#undef MSR_HEATER_KW
#undef MSR_TEMP_COEFF
#undef MSR_PLUG_THAW
#undef MSR_PLUG_FREEZE
#undef MSR_FILL_SECONDS
#undef MSR_DRAIN_COOLING
#undef MSR_XENON_RATE
#undef MSR_XENON_CLEAR
#undef MSR_XENON_CHOKE
#undef MSR_THORIUM_SHARE
#undef MSR_THORIUM_CHARGES
#undef MSR_THORIUM_LIFE
#undef MSR_WEAR_RATE
#undef MSR_MAX_STEP
#undef MSR_CORE_SCALE
