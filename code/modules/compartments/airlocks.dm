// ============================================================
// Cycling airlocks and emergency pressure shutters
// ------------------------------------------------------------
// An airlock is a small room between an inner door (the station side) and an
// outer door (open space). Both doors carry the same airlock_id and their side;
// a cycling panel with that id hangs in the chamber. Trying to open a closed
// airlock door asks the panel to cycle towards it: the other door closes, the
// chamber's air is pumped into the panel's tank (going out) or back from it,
// topped up from the station supply (coming in), and then the door opens. The
// two doors are never open together.
//
// Emergency shutters: fire doors standing open in a room that loses pressure
// through a breach close on their own, so the breach takes only its own
// section. When the breach opens the room works out when it will cross the
// line and sets one wake for then (compartment_shutter_wake).
// ============================================================

#define AIRLOCK_PUMP_TIME 30
#define AIRLOCK_DOOR_TIME 15
// A breached room below this pressure (kPa) shuts its fire doors.
#define SHUTTER_PRESSURE_KPA 80

/obj/structure/simple_door
	// Airlock membership (airlocks.dm): the id shared with its cycling panel.
	var/airlock_id = null
	// "inner" for the station side, "outer" for the space side.
	var/airlock_side = null

/// Returns every cycling panel, created on first use.
/proc/airlock_panels()
	var/static/list/panels = list()
	return panels

/// Returns the cycling panel with airlock id, or null.
/proc/airlock_panel(id)
	for (var/obj/structure/airlock_panel/P in airlock_panels())
		if (P.airlock_id == id && !QDELETED(P))
			return P
	return null

// Called from canOpen (door.dm) for doors with an airlock_id.
/// Returns TRUE when this airlock door must not be opened by hand; asks the panel to cycle towards it instead.
/obj/structure/simple_door/proc/airlock_refuses(mob/user)
	if (!airlock_id || state)
		return FALSE
	var/obj/structure/airlock_panel/P = airlock_panel(airlock_id)
	if (!P)
		return FALSE
	var/refusal = P.cycle_to(airlock_side)
	if (user && refusal)
		to_chat(user, SPAN_WARNING(refusal))
	else if (user)
		to_chat(user, SPAN_NOTICE("The airlock starts to cycle."))
	return TRUE

/obj/structure/airlock_panel
	name = "airlock cycling panel"
	desc = "Pumps the airlock chamber out before the outer door opens and fills it again before the inner door opens."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "panel_idle"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/airlock_id = null
	var/cycling = FALSE
	// Air pumped out of the chamber, kept to fill it again.
	var/tank_oxygen = 0
	var/tank_co2 = 0
	var/tank_inert = 0

/obj/structure/airlock_panel/New()
	..()
	var/list/panels = airlock_panels()
	panels += src

/obj/structure/airlock_panel/Destroy()
	var/list/panels = airlock_panels()
	panels -= src
	return ..()

/// Returns this airlock's door on side ("inner" or "outer") on the panel's own storey, or null.
/obj/structure/airlock_panel/proc/door(side)
	for (var/obj/structure/simple_door/D in range(4, src))
		if (D.airlock_id == airlock_id && D.airlock_side == side && D.storey_fitting == storey_fitting)
			return D
	return null

/// Returns the chamber room this panel hangs in, or null.
/obj/structure/airlock_panel/proc/chamber()
	return compartment_of(src)

/obj/structure/airlock_panel/attack_hand(mob/user)
	var/obj/structure/simple_door/inner = door("inner")
	var/towards = (inner && inner.state) ? "outer" : "inner"
	var/refusal = cycle_to(towards)
	to_chat(user, refusal ? SPAN_WARNING(refusal) : SPAN_NOTICE("You cycle the airlock towards the [towards == "outer" ? "outer door" : "inner door"]."))

/obj/structure/airlock_panel/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	var/datum/compartment/R = chamber()
	if (R)
		to_chat(user, SPAN_NOTICE("Chamber pressure: [round(R.air().pressure_kpa())] kPa."))

/// Starts cycling so the door on side opens. Returns a refusal message, or null when the cycle started.
/obj/structure/airlock_panel/proc/cycle_to(side)
	if (cycling)
		return "The airlock is already cycling."
	var/obj/structure/simple_door/target = door(side)
	var/obj/structure/simple_door/other = door(side == "outer" ? "inner" : "outer")
	if (!target || !other)
		return "The airlock is missing a door."
	if (target.state)
		return "That door is already open."
	cycling = TRUE
	icon_state = "panel_cycling"
	if (other.state && !other.isSwitchingStates)
		other.Close()
	addtimer(CALLBACK(src, PROC_REF(cycle_pump), side), AIRLOCK_DOOR_TIME)
	return null

/// Pumps the chamber out (going outside) or fills it (coming inside) once the other door has shut.
/obj/structure/airlock_panel/proc/cycle_pump(side)
	var/obj/structure/simple_door/other = door(side == "outer" ? "inner" : "outer")
	if (!other || other.state)
		cycling = FALSE
		icon_state = "panel_idle"
		return
	compartment_flush()
	var/datum/compartment/R = chamber()
	if (R)
		var/datum/habitat_ledger/A = R.air()
		if (side == "outer")
			tank_oxygen += A.oxygen
			tank_co2 += A.co2
			tank_inert += A.inert
			A.oxygen = 0
			A.co2 = 0
			A.inert = 0
		else
			A.oxygen = max(A.oxygen + tank_oxygen, 21 * A.volume)
			A.co2 += tank_co2
			A.inert = max(A.inert + tank_inert, 80 * A.volume)
			A.temperature = max(A.temperature, 20)
			tank_oxygen = 0
			tank_co2 = 0
			tank_inert = 0
		A.clamp_contents()
	addtimer(CALLBACK(src, PROC_REF(cycle_open), side), AIRLOCK_PUMP_TIME)

/// Opens the door on side and ends the cycle.
/obj/structure/airlock_panel/proc/cycle_open(side)
	var/obj/structure/simple_door/target = door(side)
	if (target && !target.state && !target.isSwitchingStates)
		target.Open()
	cycling = FALSE
	icon_state = side == "outer" ? "panel_vacuum" : "panel_idle"

// ---------------------------------------------------------------- shutters

/obj/structure/pressure_alarm
	name = "pressure alarm"
	desc = "Flashes when the section it watches loses pressure."
	icon = 'icons/obj/structures/airlock_panel.dmi'
	icon_state = "pressure_alarm"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE

// Called by compartments.dm when a room with a breach is found.
/// Sets one wake for when breached room R falls below the shutter pressure. Returns the delay in deciseconds, or null when none is needed.
/proc/compartment_shutter_wake(datum/compartment/R)
	if (!R || R.gone || R.shuttered)
		return null
	var/seconds = R.seconds_until_pressure(SHUTTER_PRESSURE_KPA)
	if (isnull(seconds))
		return null
	var/delay = max(1, round(seconds * 10) + 1)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(compartment_pressure_check), R), delay)
	return delay

/// Shuts the open fire doors in room R when a breach has dropped its pressure. Returns how many doors began to close.
/proc/compartment_pressure_check(datum/compartment/R)
	if (!R || R.gone || !R.breaches || R.shuttered)
		return 0
	if (R.air().pressure_kpa() >= SHUTTER_PRESSURE_KPA)
		compartment_shutter_wake(R) // still above the mark (a breach was patched and reopened, or air was added): look again later
		return 0
	R.shuttered = TRUE
	. = 0
	for (var/n in 1 to R.turfs.len)
		var/turf/T = R.turfs[n]
		var/storey = R.storeys[n]
		for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
			if (D.storey_fitting == storey && D.state && !D.isSwitchingStates && D.is_fire_door())
				D.visible_message(SPAN_DANGER("\The [D] slams shut against the falling pressure!"))
				D.Close(TRUE)
				.++

#undef AIRLOCK_PUMP_TIME
#undef AIRLOCK_DOOR_TIME
#undef SHUTTER_PRESSURE_KPA
