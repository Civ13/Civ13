// Gas street lighting (Val, 2026-11-30): the town gas lamps of the 19th
// century, before electric street lights (Utilities).
//
// A gas lamp (Factories) burns town gas, the hydrogen a water-gas retort
// makes, or natural gas from a gas wellhead (natural_gas_wells.dm), drawn through the mains from the nearest gas holder within
// GAS_LAMP_MAINS tiles. A lamplighter lights it with a flame and puts it out
// by hand. Lit, it burns GAS_LAMP_DRAW units of the holder's gas every
// GAS_LAMP_INTERVAL and goes out when the holder runs dry.

#define GAS_LAMP_MAINS 12
#define GAS_LAMP_DRAW 1
#define GAS_LAMP_INTERVAL (2 MINUTES)

/obj/structure/gas_lamp
	name = "gas lamp"
	desc = "A cast-iron street lamp with a glass lantern, fed with town gas or natural gas from a gas holder through the mains. Light it with a flame; an empty hand puts it out."
	icon = 'icons/obj/gas_lamp.dmi'
	icon_state = "gas_lamp"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	layer = 3.2
	var/lit = FALSE
	var/tmp/burn_timer = null

/obj/structure/gas_lamp/persistence_runtime_var(key)
	return key == "burn_timer" || ..()

/obj/structure/gas_lamp/after_load()
	..()
	// The saved flame already paid for its current interval.
	if (lit)
		start_burning()

/obj/structure/gas_lamp/Destroy()
	if (burn_timer)
		deltimer(burn_timer)
		burn_timer = null
	return ..()

/obj/structure/gas_lamp/update_icon()
	icon_state = lit ? "gas_lamp_lit" : "gas_lamp"

/obj/structure/gas_lamp/examine(mob/user)
	. = ..()
	var/obj/structure/gas_holder/H = mains_holder()
	to_chat(user, lit ? "It is burning." : "It is out.")
	to_chat(user, H ? "Its mains run to a gas holder [get_dist(src, H)] tiles away." : "No gas holder with gas stands within [GAS_LAMP_MAINS] tiles.")

// The gas a lamp burns, held in R, or null: town gas (hydrogen) or natural gas.
/proc/gas_lamp_fuel(datum/reagents/R)
	if (!R)
		return null
	for (var/id in list("hydrogen", "methane"))
		if (R.get_reagent_amount(id) >= GAS_LAMP_DRAW)
			return id
	return null

/// Returns the nearest gas holder within reach of A's mains holding a gas a lamp burns, or null.
/proc/gas_mains_holder(atom/A)
	var/obj/structure/gas_holder/best = null
	for (var/obj/structure/gas_holder/H in range(GAS_LAMP_MAINS, A))
		if (QDELETED(H) || !gas_lamp_fuel(H.reagents))
			continue
		if (!best || get_dist(A, H) < get_dist(A, best))
			best = H
	return best

/// Burns amount units of gas from the holder feeding A's mains. Returns TRUE when gas came.
/proc/gas_mains_draw(atom/A, amount = GAS_LAMP_DRAW)
	var/obj/structure/gas_holder/H = gas_mains_holder(A)
	if (!H)
		return FALSE
	H.reagents.remove_reagent(gas_lamp_fuel(H.reagents), amount)
	H.update_icon()
	return TRUE

/// The tiles a gas holder's mains reach.
/proc/gas_mains_reach()
	return GAS_LAMP_MAINS

/// Returns the nearest gas holder in range with enough gas for the lamp, or null.
/obj/structure/gas_lamp/proc/mains_holder()
	return gas_mains_holder(src)

/obj/structure/gas_lamp/attackby(obj/item/W, mob/user)
	if (is_hot(W))
		if (lit)
			to_chat(user, SPAN_NOTICE("\The [src] is already burning."))
			return TRUE
		if (!light_up())
			to_chat(user, SPAN_WARNING("No gas comes: \the [src] needs a gas holder holding town gas or natural gas within [GAS_LAMP_MAINS] tiles."))
			return TRUE
		user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You turn the cock and light \the [src]."))
		return TRUE
	return ..()

/obj/structure/gas_lamp/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	if (!lit)
		to_chat(user, SPAN_NOTICE("\The [src] is out. Light it with a flame."))
		return
	put_out()
	user.visible_message(SPAN_NOTICE("[user] puts out \the [src]."), SPAN_NOTICE("You turn off the gas and \the [src] goes out."))

// Lights it if gas reaches it; TRUE when it burns.
/// Lights the lamp by drawing gas. Returns TRUE when it is lit.
/obj/structure/gas_lamp/proc/light_up()
	if (lit)
		return TRUE
	if (!draw_gas())
		return FALSE
	start_burning()
	return TRUE

/obj/structure/gas_lamp/proc/start_burning()
	lit = TRUE
	set_light(5, 1, "#FFD890")
	update_icon()
	if (!burn_timer)
		burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), GAS_LAMP_INTERVAL, TIMER_STOPPABLE)

/// Puts out the lamp and cancels its burn timer.
/obj/structure/gas_lamp/proc/put_out()
	lit = FALSE
	set_light(0)
	update_icon()
	if (burn_timer)
		deltimer(burn_timer)
		burn_timer = null

// Burns one draw of gas from the mains; FALSE when none came.
/// Draws one dose of gas from a nearby holder. Returns TRUE when it did.
/obj/structure/gas_lamp/proc/draw_gas()
	return gas_mains_draw(src)

/// Burns one interval of gas, putting the lamp out when the supply runs dry.
/obj/structure/gas_lamp/proc/burn_tick()
	burn_timer = null
	if (QDELETED(src) || !lit)
		return
	if (!draw_gas())
		put_out()
		visible_message(SPAN_NOTICE("\The [src] gutters and goes out."))
		return
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), GAS_LAMP_INTERVAL, TIMER_STOPPABLE)

#undef GAS_LAMP_MAINS
#undef GAS_LAMP_DRAW
#undef GAS_LAMP_INTERVAL
