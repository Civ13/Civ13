// ============================================================
// The reactor desk (crew submarine plan, wave 2)
// ------------------------------------------------------------
// A control desk for a reactor: its gauges, its rods, its coolant pumps and
// its scram, on a REACTOR display page and a menu. It runs any kind that
// answers the crewed reactor questions (reactor_crewed.dm), so one desk serves
// a submarine's naval plant, a base's compact reactor or any later kind.
//
// Aboard a commissioned hull it runs the first crewed reactor aboard her.
// Anywhere else it runs the nearest crewed reactor within REACTOR_DESK_REACH
// tiles on its own storey. The desk is cabled to power; water in its room
// shorts it like any board (hull_electrics.dm). Only the desk is saved.
// Its instrument battery keeps it lit for a few orders when the grid is dead,
// so a crew whose only power is the reactor can still reset a scram and
// restart; the battery recharges whenever the grid feeds the desk.
// ============================================================

#define REACTOR_DESK_REACH 7
#define REACTOR_DESK_BATTERY 12 // orders the instrument battery gives with the grid dead

/obj/structure/reactor_desk
	name = "reactor desk"
	desc = "A reactor's control desk: temperature and power gauges, the control rod drive, coolant pump switches and a guarded scram button. Cabled to power, it runs the reactor aboard her, or the nearest one in the building."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	powerneeded = 10
	var/battery_orders = REACTOR_DESK_BATTERY // orders left on the instrument battery

/obj/structure/reactor_desk/New()
	..()
	update_icon()

/obj/structure/reactor_desk/update_icon()
	overlays.Cut()
	overlays += image(icon = icon, icon_state = "rust_screen")

/// Returns the reactor this desk runs, or null.
/obj/structure/reactor_desk/proc/reactor()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/datum/hull_ledger/L = hull_ledger_at(T)
	var/datum/craft_body/built/B = (L && L.craft) ? L.craft.body : null
	if (istype(B) && B.placed())
		for (var/obj/structure/O in B.aboard())
			if (!QDELETED(O) && O.crewed_reactor())
				return O
		return null
	var/storey = storey_of_own(src)
	var/obj/structure/best = null
	for (var/obj/structure/O in range(REACTOR_DESK_REACH, T))
		if (O.crewed_reactor() && storey_of_own(O) == storey && (!best || get_dist(T, O) < get_dist(T, best)))
			best = O
	return best

/// Returns why the desk cannot work now, or null.
/obj/structure/reactor_desk/proc/desk_refusal()
	if (!reactor())
		return "No reactor answers it. Build it aboard the hull with the reactor, or within [REACTOR_DESK_REACH] tiles of one."
	if (!hull_breaker_closed())
		return "The desk is dead: its breaker has tripped."
	if (!desk_on_grid() && battery_orders <= 0)
		return "The desk is dark: its battery is flat. Cable it to a powered grid."
	return null

/// Returns TRUE when the grid powers the desk now, recharging its instrument battery.
/obj/structure/reactor_desk/proc/desk_on_grid()
	if (!draw_cable_power())
		return FALSE
	battery_orders = REACTOR_DESK_BATTERY
	return TRUE

/// Works key on the reactor for user. Returns why not, or null.
/obj/structure/reactor_desk/proc/work(key, mob/user)
	if (key == "Reset the desk breaker")
		return hull_breaker_reset(user)
	var/why = desk_refusal()
	if (why)
		return why
	var/obj/structure/R = reactor()
	if (!(key in R.crewed_reactor_controls()))
		return "That key is not on this desk."
	var/on_battery = !desk_on_grid()
	why = R.crewed_reactor_order(key, user)
	if (!why && on_battery)
		battery_orders = max(0, battery_orders - 1)
	if (!why && user)
		to_chat(user, SPAN_NOTICE("[key]: done. \The [R] is [R.crewed_reactor_state()]."))
		if (on_battery)
			to_chat(user, SPAN_WARNING("The grid is dead: the desk runs on its battery, [battery_orders] order\s left."))
	return why

/// Returns the reactor's gauges as text lines.
/obj/structure/reactor_desk/proc/gauge_lines()
	. = list()
	var/obj/structure/R = reactor()
	if (!R)
		return
	. += "[capitalize(R.name)]: [R.crewed_reactor_state()]."
	for (var/list/g in R.crewed_reactor_gauges())
		. += "[g["name"]]: [g["value"]][g["unit"] ? " [g["unit"]]" : ""][g["warn"] ? " (!)" : ""]"

/obj/structure/reactor_desk/examine(mob/user)
	. = ..()
	var/obj/structure/R = reactor()
	to_chat(user, SPAN_NOTICE(R ? "It runs \the [R]." : "No reactor answers it here."))
	to_chat(user, SPAN_NOTICE(powersource ? "It is cabled to a power grid." : "Run a cable to it to power it."))
	to_chat(user, SPAN_NOTICE("Its instrument battery holds [battery_orders] of [REACTOR_DESK_BATTERY] orders for when the grid is dead."))
	var/breaker = hull_breaker_text()
	if (breaker)
		to_chat(user, SPAN_WARNING(breaker))

/obj/structure/reactor_desk/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/// Returns the keys the desk shows now.
/obj/structure/reactor_desk/proc/desk_keys()
	. = list()
	if (breaker_tripped)
		. += "Reset the desk breaker"
		return
	var/obj/structure/R = reactor()
	if (R)
		. += R.crewed_reactor_controls()

/obj/structure/reactor_desk/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	mfd_context_station_used(H, src)
	var/why = desk_refusal()
	if (why && !breaker_tripped)
		to_chat(H, SPAN_WARNING(why))
		return
	if (!why)
		for (var/line in gauge_lines())
			to_chat(H, SPAN_NOTICE(line))
	var/list/keys = list("Reactor display") + desk_keys()
	var/choice = WWinput(H, "The reactor desk.", name, "Cancel", keys + "Cancel")
	if (choice == "Cancel" || !within_reach(H, src) || H.stat != CONSCIOUS)
		return
	if (choice == "Reactor display")
		why = vehicle_mfd_open(H, src)
	else
		why = work(choice, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))

// ---- The REACTOR display page ----

/obj/structure/reactor_desk/mfd_kind()
	return "reactor"

/obj/structure/reactor_desk/mfd_pages(mob/user)
	return list("REACTOR")

/obj/structure/reactor_desk/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && H.z == z && within_reach(H, src)

/obj/structure/reactor_desk/mfd_title(mob/user)
	var/obj/structure/R = reactor()
	return R ? "[R.name]" : "[name]"

/obj/structure/reactor_desk/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	if (page != "REACTOR")
		return list()
	var/list/D = list()
	var/why = desk_refusal()
	D["refusal"] = why
	D["breaker"] = breaker_tripped ? "tripped" : "closed"
	var/obj/structure/R = reactor()
	if (R && !why)
		D["reactor"] = R.name
		D["state"] = R.crewed_reactor_state()
		D["gauges"] = R.crewed_reactor_gauges()
	D["controls"] = desk_keys()
	return D

/obj/structure/reactor_desk/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated())
		return "You cannot work the desk like this."
	if (order != "control" || page != "REACTOR")
		return "The display makes nothing of that."
	return work(value, H)

#undef REACTOR_DESK_REACH
#undef REACTOR_DESK_BATTERY
