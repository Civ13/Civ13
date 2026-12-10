// Diving bells, air pumps and the air hose (docs/diving-bells.md).
//
// Before the diving bottle (Submarines, 1903) a diver had two ways to stay
// down longer than one breath:
//
// - The diving bell (Wagons & Ships, 1713). Lowered from the open sea onto
//   the shelf or open water below, it holds air for divers working the
//   seabed: a free diver standing in it breathes from the bell instead of
//   holding their breath, and anyone near a bell with air in it may work as
//   deep as the bell, whatever their swimming. The bell's air runs out with
//   use; raised to the surface it fills again, and a cranked air pump tops it
//   up where it lies.
// - The air pump and hose (Naval Mines, 1873). A diver in a diving dress
//   and helmet wears an air hose on their back instead of a bottle and
//   couples it to a pump on a deck or the shore. While someone cranks the
//   pump, every stroke feeds the hoses coupled to it within reach; a hose
//   holds a short reserve, so the diver must stay on a working pump.
//
// Couplings are not saved: after a restart a hose has to be coupled again.

#define BELL_AIR_MAX 600 // seconds of one diver's breathing
#define BELL_REACH 3     // how far from a bell a diver may work as deep as it
#define BELL_MOVE_TIME 50
#define PUMP_REACH 10    // tiles across, one level up or down
#define PUMP_STROKE_TIME 20
#define PUMP_STROKE_AIR 30
#define HOSE_AIR_MAX 120

var/global/list/diving_bells // every diving bell in the world; lazy

// A bell with air on the seabed at T itself, or null.
/// Returns a working diving bell on the seabed at turf T that still has air, or null. storey: only a bell on that storey (down the water storeys, storey_sea_works.dm).
/proc/diving_bell_at(turf/T, storey = null)
	if (!T)
		return null
	for (var/obj/structure/diving_bell/B in T)
		if (B.on_seabed() && B.air > 0 && (isnull(storey) || B.storey_fitting == storey))
			return B
	return null

// A bell with air on the seabed within BELL_REACH of T, or null.
/// Returns a working seabed diving bell with air within reach of turf T, or null. storey: only a bell on that storey.
/proc/diving_bell_near(turf/T, storey = null)
	if (!T)
		return null
	for (var/obj/structure/diving_bell/B in diving_bells)
		if (B.z == T.z && get_dist(B, T) <= BELL_REACH && B.on_seabed() && B.air > 0 && (isnull(storey) || B.storey_fitting == storey))
			return B
	return null

// TRUE when A is within reach of a pump at P: across, and on its level or
// the one below.
/// Returns TRUE when pump P is close enough to atom A, on the same or the level below, to supply it.
/proc/diving_pump_reaches(atom/P, atom/A)
	var/turf/PT = get_turf(P)
	var/turf/AT = get_turf(A)
	if (!PT || !AT)
		return FALSE
	if (AT.z != PT.z && AT.z != multiz_level_below(PT.z))
		return FALSE
	return abs(PT.x - AT.x) <= PUMP_REACH && abs(PT.y - AT.y) <= PUMP_REACH

// ---- The diving bell ----

/obj/structure/diving_bell
	name = "diving bell"
	desc = "A heavy bell open at the bottom. Lowered to the seabed it holds air for divers: stand in it to breathe, and work as deep as the bell lies while it has air."
	icon = 'icons/obj/diving_bell.dmi'
	icon_state = "diving_bell"
	anchored = TRUE
	density = FALSE
	layer = MOB_LAYER + 0.1
	not_movable = FALSE
	not_disassemblable = FALSE
	var/air = BELL_AIR_MAX
	var/tmp/busy = FALSE

/obj/structure/diving_bell/persistence_runtime_var(key)
	return key == "busy" || ..()

/obj/structure/diving_bell/New()
	..()
	LAZYDISTINCTADD(diving_bells, src)

/obj/structure/diving_bell/after_load()
	..()
	LAZYDISTINCTADD(diving_bells, src)
	air = isnum(air) ? clamp(air, 0, BELL_AIR_MAX) : BELL_AIR_MAX

/obj/structure/diving_bell/Destroy()
	LAZYREMOVE(diving_bells, src)
	return ..()

/// Returns TRUE when the bell is on the seabed.
/obj/structure/diving_bell/proc/on_seabed()
	// Down the water storeys it lies on the bottom storey of its tile (storey_sea_works.dm).
	if (storey_fitting < 0)
		return storey_fitting == sea_seabed_storey(get_turf(src))
	return sea_layer_cell(get_turf(src)) ? TRUE : FALSE

/// Returns text describing how much air the bell holds.
/obj/structure/diving_bell/proc/air_text()
	return "It holds about [round(air / 60)] minute\s of air."

/obj/structure/diving_bell/examine(mob/user, distance = -1)
	..()
	to_chat(user, SPAN_NOTICE(air_text()))

// One second of breathing for a diver in it. TRUE when the bell gave it.
/// Uses one unit of air while on the seabed. Returns FALSE when there is none.
/obj/structure/diving_bell/proc/breathe()
	if (air <= 0 || !on_seabed())
		return FALSE
	air = max(0, air - 1)
	return TRUE

// Why the bell can't go down from here, or null.
/// Returns the reason the bell cannot be lowered, or null when it can.
/obj/structure/diving_bell/proc/lower_refusal()
	if (on_seabed())
		return "it is already on the seabed"
	if (sea_storey_diving_on())
		return sea_storey_bell_lower_refusal(src)
	var/turf/B = free_dive_target(get_turf(src))
	if (!B)
		return "it must float on the open sea, over a seabed with nothing on it"
	if (sea_zone_of(B) > SEA_ZONE_OPEN)
		return "the seabed here is too deep for a bell's line"
	return null

// Sends it down, with the swimmers beside it. TRUE once down.
/// Lowers the bell to the seabed. Returns FALSE when it cannot.
/obj/structure/diving_bell/proc/lower()
	if (lower_refusal())
		return FALSE
	if (sea_storey_diving_on())
		return sea_storey_bell_lower(src)
	var/turf/T = get_turf(src)
	var/turf/B = free_dive_target(T)
	// A save can refuse a cross-level move after the lowering action starts.
	if (!B || !forceMove(B) || loc != B)
		return FALSE
	for (var/mob/living/human/H in T)
		if (H.stat || H.buckled || H.seabed_diving_rating())
			continue
		if (!H.forceMove(B) || H.loc != B)
			continue
		H.free_diving = TRUE
		H.swim_breath = H.swim_breath_max()
		to_chat(H, SPAN_NOTICE("You ride the bell down to the seabed. Breathe in it; work near it."))
	return TRUE

/// Returns the reason the bell cannot be raised, or null when it can.
/obj/structure/diving_bell/proc/raise_refusal()
	if (!on_seabed())
		return "it is not on the seabed"
	if (storey_fitting < 0)
		return sea_storey_bell_raise_refusal(src)
	var/turf/T = get_turf(src)
	var/turf/up = locate(T.x, T.y, multiz_level_above(T.z))
	if (!sea_layer_open_surface(up) || up.iscovered())
		return "something floats on the water above it"
	return null

// Hauls it up. At the surface it fills with fresh air.
/// Raises the bell to the surface and refills its air. Returns FALSE when it cannot.
/obj/structure/diving_bell/proc/raise()
	if (raise_refusal())
		return FALSE
	if (storey_fitting < 0)
		storey_fitting_put(0)
		air = BELL_AIR_MAX
		return TRUE
	var/turf/T = get_turf(src)
	var/turf/destination = locate(T.x, T.y, multiz_level_above(T.z))
	if (!destination || !forceMove(destination) || loc != destination)
		return FALSE
	air = BELL_AIR_MAX
	return TRUE

/obj/structure/diving_bell/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.Adjacent(src) || busy)
		return ..()
	var/going_down = !on_seabed()
	var/why = going_down ? lower_refusal() : raise_refusal()
	if (why)
		to_chat(user, SPAN_WARNING("The bell can't be [going_down ? "lowered" : "raised"]: [why]. [air_text()]"))
		return
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts to [going_down ? "lower" : "haul up"] \the [src]."))
	var/done = do_after(user, BELL_MOVE_TIME, src)
	busy = FALSE
	if (!done)
		return
	if (going_down ? lower() : raise())
		visible_message(SPAN_NOTICE("\The [src] [going_down ? "sinks out of sight on its line" : "comes up streaming water"]."))
	else
		to_chat(user, SPAN_WARNING(persistence_save_active() ? "The bell cannot move while the region is saving. Try again shortly." : "The bell did not move."))

// ---- The air pump ----

/obj/structure/diving_air_pump
	name = "diving air pump"
	desc = "A two-handled pump in a wooden case. Couple an air hose to it; while someone cranks it, it feeds air down the hoses coupled to it and tops up a diving bell within reach."
	icon = 'icons/obj/diving_bell.dmi'
	icon_state = "air_pump"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/tmp/list/hoses
	var/tmp/busy = FALSE

/obj/structure/diving_air_pump/persistence_runtime_var(key)
	return key == "hoses" || key == "busy" || ..()

/obj/structure/diving_air_pump/Destroy()
	for (var/obj/item/pressure_tank/air_hose/A in hoses)
		if (A.pump == src)
			A.pump = null
	hoses = null
	return ..()

// One stroke. Returns how many hoses and bells it fed.
/// Pumps air through the connected hoses. Returns the number supplied.
/obj/structure/diving_air_pump/proc/stroke()
	. = 0
	for (var/obj/item/pressure_tank/air_hose/A in hoses)
		if (QDELETED(A) || A.pump != src)
			hoses -= A
			continue
		if (!diving_pump_reaches(src, A))
			var/mob/M = A.loc
			if (ismob(M))
				to_chat(M, SPAN_WARNING("Your air hose pulls taut: you are too far from the pump."))
			continue
		A.air_seconds = min(HOSE_AIR_MAX, A.air_seconds + PUMP_STROKE_AIR)
		.++
	for (var/obj/structure/diving_bell/B in diving_bells)
		if (B.on_seabed() && B.air < BELL_AIR_MAX && diving_pump_reaches(src, B))
			B.air = min(BELL_AIR_MAX, B.air + PUMP_STROKE_AIR)
			.++

/obj/structure/diving_air_pump/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.Adjacent(src))
		return ..()
	if (busy)
		to_chat(user, SPAN_WARNING("Someone is already working \the [src]."))
		return
	if (!machine_hand_work(src, user)) // machine_upkeep.dm
		return
	busy = TRUE
	icon_state = "air_pump_on"
	user.visible_message(SPAN_NOTICE("[user] starts working \the [src]."), SPAN_NOTICE("You crank \the [src]. Keep at it while your diver is down."))
	while (do_after(user, PUMP_STROKE_TIME, src))
		stroke()
	busy = FALSE
	icon_state = "air_pump"

/obj/structure/diving_air_pump/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/pressure_tank/air_hose))
		var/obj/item/pressure_tank/air_hose/A = W
		A.couple(src)
		to_chat(user, SPAN_NOTICE("You couple \the [A] to \the [src]."))
		return TRUE
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(user)
		return TRUE
	return ..()

// ---- The air hose ----

/obj/item/pressure_tank/air_hose
	name = "air hose"
	desc = "A rubbered canvas hose with a helmet coupling, worn coiled on the back in place of an air bottle. Couple it to a diving air pump: it carries only a short reserve, so someone must keep cranking while you are down."
	icon = 'icons/obj/diving_bell.dmi'
	icon_state = "air_hose"
	item_state = "air_hose"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/diving_bell.dmi',
		slot_r_hand_str = 'icons/obj/diving_bell.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "air_hose_l",
		slot_r_hand_str = "air_hose_r",
		)
	air_seconds = 0
	var/tmp/obj/structure/diving_air_pump/pump

/obj/item/pressure_tank/air_hose/persistence_runtime_var(key)
	return key == "pump" || ..()

/obj/item/pressure_tank/air_hose/Destroy()
	if (pump)
		pump.hoses -= src
		pump = null
	return ..()

/// Connects this air hose to pump P.
/obj/item/pressure_tank/air_hose/proc/couple(obj/structure/diving_air_pump/P)
	if (pump && pump != P && pump.hoses)
		pump.hoses -= src
	pump = P
	LAZYDISTINCTADD(P.hoses, src)

// A hose holds no bottled air: only a pump feeds it.
/obj/item/pressure_tank/air_hose/refill_need()
	return 0

/obj/item/pressure_tank/air_hose/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE(pump ? "It is coupled to a diving air pump." : "It is not coupled to a pump."))

#undef BELL_AIR_MAX
#undef BELL_REACH
#undef BELL_MOVE_TIME
#undef PUMP_REACH
#undef PUMP_STROKE_TIME
#undef PUMP_STROKE_AIR
#undef HOSE_AIR_MAX
