// ============================================================
// Personal submersible and the moon pool docking bay (ocean phase 6)
// ------------------------------------------------------------
// A small sealed two-seat submersible. Its crew sit inside it (in its
// contents), out of the water: the cabin keeps its own air (a habitat ledger
// topped up from an oxygen flask while the battery lasts) and the keys of
// whoever took the pilot's seat steer it.
//
// - On the surface it runs over open water like a small boat. Dive takes it
//   down the water storeys under it (submersible_storeys.dm); Surface brings
//   it back up under open sky.
// - Its hull is rated for open water: it never goes deeper than that.
// - It runs on a battery: moving, the lamps and the cabin scrubbers draw on it.
//   A submersible charger (a cabled machine) within two tiles recharges it.
// - The hatch opens only on the surface or in a docking bay, never on the
//   seabed: nobody steps out into the sea from it.
// - A docking bay holds one submersible. A submerged moon pool module is one:
//   the submersible docks up into the pool, its crew climb out into the
//   module, and a charger in the module recharges it. Other bays (the dived
//   hull's deck bay, hull_diving.dm) use the same calls: dock_into(bay),
//   undock(out), charge(amount), and the bay's submersible_dock_site() and
//   submersible_launch_site() (submersible_bay_site(bay) reads the first).
// Nothing here runs while the submersible is empty, dark and fully charged.
// ============================================================

#define SUBMERSIBLE_BATTERY_MAX 1200
#define SUBMERSIBLE_TILE_COST 1
#define SUBMERSIBLE_LAMP_COST 1 // per second
#define SUBMERSIBLE_SCRUB_COST 0.25 // per second, while crewed and submerged
#define SUBMERSIBLE_PING_COST 20
#define SUBMERSIBLE_CHARGE_RATE 20 // per second from a powered charger
#define SUBMERSIBLE_CHARGER_RANGE 2
#define SUBMERSIBLE_SEATS 2
#define SUBMERSIBLE_DIVE_TIME (3 SECONDS)
#define SUBMERSIBLE_BOARD_TIME (2 SECONDS)
#define SUBMERSIBLE_LAMP_RANGE 5
#define SUBMERSIBLE_DOCK_RANGE 4
#define SUBMERSIBLE_SONAR_RANGE 14
// A ram by a large sea animal (storey_sea_predators.dm): hull points it takes, and the floor a fresh hull is knocked to.
#define SUBMERSIBLE_RAM_DAMAGE 25
#define SUBMERSIBLE_RAM_FLOOR 25
// Cabin air: kPa-tiles of oxygen in a fresh cabin and in the flask.
#define SUBMERSIBLE_CABIN_O2 21
#define SUBMERSIBLE_CABIN_INERT 79
#define SUBMERSIBLE_FLASK 2400

/obj/structure/submersible
	name = "personal submersible"
	desc = "A small sealed submersible for two, with a clear bow canopy and a battery-driven ducted propeller. Its hull is built for open water."
	icon = 'icons/obj/vehicles/submersible.dmi'
	icon_state = "submersible"
	pixel_x = -16
	pixel_y = -16
	density = TRUE
	anchored = FALSE
	opacity = FALSE
	layer = MOB_LAYER + 0.1
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	sinkable = FALSE // it floats (floor_types.dm check_sinking)
	health = 150
	var/hull_max = 150
	var/battery = SUBMERSIBLE_BATTERY_MAX
	var/lamps = FALSE
	var/oxygen_flask = SUBMERSIBLE_FLASK
	// The bay it is docked in, or null.
	LAZY_VAR(/obj, docked)
	var/tmp/mob/living/pilot = null // carried
	var/tmp/datum/habitat_ledger/cabin_air = null
	var/tmp/next_move = 0
	var/tmp/last_process = 0
	var/tmp/busy = FALSE
	var/tmp/warned_low = FALSE
	// The last sonar ping: echo tiles by direction (0 for open water).
	var/tmp/list/last_sonar = null
	var/tmp/drift_accum_x = 0
	var/tmp/drift_accum_y = 0
	var/tmp/buffet_warn_at = 0

/obj/structure/submersible/persistence_runtime_var(key)
	return (key in list("pilot", "cabin_air", "next_move", "last_process", "busy", "warned_low", "last_sonar", "drift_accum_x", "drift_accum_y", "buffet_warn_at")) || ..(key)

/obj/structure/submersible/New()
	..()
	processing_objects |= src
	update_icon()

// The lamps, their light and the docked look are derived from saved fields.
/obj/structure/submersible/after_load()
	. = ..()
	update_icon()

/obj/structure/submersible/Destroy()
	processing_objects -= src
	set_light(0)
	for (var/mob/living/M in crew())
		eject(M, get_turf(src), TRUE)
	SET_LAZY(docked, null)
	pilot = null
	return ..()

// ---- State ----

/// Returns the list of mobs inside the submersible.
/obj/structure/submersible/proc/crew()
	. = list()
	for (var/mob/living/M in contents)
		. += M

// TRUE while it is down the water storeys, out in the open sea. Docked in a
// dived submarine's bay it is inside her, not in the sea.
/// Returns TRUE when the submersible is under water and not docked.
/obj/structure/submersible/proc/submerged()
	// Down the water storeys it keeps its storey (submersible_storeys.dm).
	return isturf(loc) && !docked && storey_fitting < 0

// The sea zone of the water it is in, from its storey down the water storeys.
/// Returns the sea zone of the water the submersible is in.
/obj/structure/submersible/proc/water_zone()
	return sea_zone_for_storey(storey_fitting)

// The deepest sea zone the hull is built for; a battered hull only the shelf.
/// Returns the deepest sea zone the hull can take, shallower when damaged.
/obj/structure/submersible/proc/depth_rating()
	return health < hull_max / 2 ? SEA_ZONE_SHELF : SEA_ZONE_OPEN

/// Returns TRUE when the lamps are on and the battery has charge.
/obj/structure/submersible/proc/lamps_lit()
	return lamps && battery > 0

/// Draws amount from the battery and extinguishes the lamps when the charge reaches zero. Returns TRUE if the draw was fully paid.
/obj/structure/submersible/proc/battery_draw(amount)
	if (amount <= 0)
		return TRUE
	var/paid = battery >= amount
	battery = max(0, battery - amount)
	if (!battery && lamps)
		set_lamps(FALSE)
		crew_message(SPAN_WARNING("The lamps die: the battery is flat."))
	return paid

// Takes up to amount of charge; returns what it took.
/// Charges the battery by up to amount. Returns the amount accepted.
/obj/structure/submersible/proc/charge(amount)
	. = max(0, min(amount, SUBMERSIBLE_BATTERY_MAX - battery))
	battery += .
	if (battery > SUBMERSIBLE_BATTERY_MAX / 5)
		warned_low = FALSE

/// Sends text to everyone inside the submersible.
/obj/structure/submersible/proc/crew_message(text)
	for (var/mob/M in crew())
		to_chat(M, text)

/obj/structure/submersible/update_icon()
	overlays.Cut()
	if (docked)
		icon_state = "submersible_docked"
		dir = SOUTH
	else
		icon_state = (world.time < next_move + 10) ? "submersible_moving" : "submersible"
		if (lamps_lit())
			add_overlay(image(icon, "submersible_lights", dir = dir))
	set_light(lamps_lit() && !docked ? SUBMERSIBLE_LAMP_RANGE : 0, 1, "#e8f4ff")

/obj/structure/submersible/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Battery [round(battery * 100 / SUBMERSIBLE_BATTERY_MAX)]%. Hull [round(health * 100 / hull_max)]%, rated for [sea_zone_name(depth_rating())]. [length(crew())]/[SUBMERSIBLE_SEATS] aboard."))
	if (docked)
		to_chat(user, SPAN_NOTICE("It is docked in \the [docked]."))

// ---- The cabin ----

/// Returns the cabin air ledger, creating it when needed.
/obj/structure/submersible/proc/cabin()
	if (!cabin_air)
		cabin_air = new /datum/habitat_ledger(1)
		cabin_air.oxygen = SUBMERSIBLE_CABIN_O2
		cabin_air.inert = SUBMERSIBLE_CABIN_INERT
		cabin_air.temperature = 18
	return cabin_air

// The crew's air (outside_exposure.dm and surface_rovers.dm ask for it).
/obj/structure/submersible/sealed_cabin()
	return cabin()

// One cabin step: breathing, then the flask and scrubbers while there is power.
// With the hatch able to open (surface or bay) it simply airs out.
/// Advances the cabin air by the given seconds, refreshing it when surfaced.
/obj/structure/submersible/proc/cabin_step(seconds)
	var/datum/habitat_ledger/L = cabin()
	if (!submerged())
		L.oxygen = SUBMERSIBLE_CABIN_O2
		L.co2 = 0
		L.inert = SUBMERSIBLE_CABIN_INERT
		L.temperature = 18
		return
	var/list/C = crew()
	L.advance(seconds, C.len, 0, sea_zone_temperature_c(water_zone()))
	if (!C.len || !battery_draw(SUBMERSIBLE_SCRUB_COST * seconds))
		return
	var/give = min(max(0, SUBMERSIBLE_CABIN_O2 - L.oxygen), oxygen_flask)
	if (give > 0)
		oxygen_flask -= give
		L.add_gas(give)
	if (L.co2 > 0)
		L.scrub_co2(L.co2)
	L.temperature = 18

// ---- Boarding ----

// Why M cannot board now, or null.
/// Returns why M cannot board the submersible now, or null when they can.
/obj/structure/submersible/proc/board_refusal(mob/living/M)
	if (submerged())
		return "Its hatch cannot open under water."
	if (length(crew()) >= SUBMERSIBLE_SEATS)
		return "Both seats are taken."
	if (!M.Adjacent(src) || M.buckled || M.restrained() || M.stat)
		return "You cannot climb in from there."
	return null

/// Has M climb into the submersible. Returns TRUE on success.
/obj/structure/submersible/proc/board(mob/living/M)
	var/why = board_refusal(M)
	if (why)
		to_chat(M, SPAN_WARNING(why))
		return FALSE
	M.visible_message(SPAN_NOTICE("[M] starts climbing into \the [src]."), SPAN_NOTICE("You open the hatch and climb in..."))
	if (!do_after(M, SUBMERSIBLE_BOARD_TIME, src))
		return FALSE
	why = board_refusal(M)
	if (why)
		to_chat(M, SPAN_WARNING(why))
		return FALSE
	M.stop_pulling()
	M.forceMove(src)
	if (!pilot || QDELETED(pilot) || pilot.loc != src)
		pilot = M
	if (M.client)
		M.client.perspective = EYE_PERSPECTIVE
		M.client.eye = src
	to_chat(M, SPAN_NOTICE(pilot == M ? "You take the pilot's seat. Steer with the movement keys; the submersible's verbs dive, surface, dock, switch the lamps and ping." : "You take the passenger seat."))
	return TRUE

// Lets M out at T (or beside it). forced skips the hatch rule (the hull is lost).
/// Lets M out of the submersible onto turf T or a free exit. Returns TRUE on success.
/obj/structure/submersible/proc/eject(mob/living/M, turf/T = null, forced = FALSE)
	if (!M || M.loc != src)
		return FALSE
	if (!forced && submerged())
		to_chat(M, SPAN_WARNING("The hatch will not open under water. Surface or dock first."))
		return FALSE
	if (!T)
		T = exit_turf()
	if (!T)
		if (!forced)
			to_chat(M, SPAN_WARNING("There is nowhere to climb out to."))
			return FALSE
		T = get_turf(src)
	M.forceMove(T)
	if (M.client)
		M.client.perspective = MOB_PERSPECTIVE
		M.client.eye = M
	if (pilot == M)
		pilot = null
		for (var/mob/living/other in crew())
			pilot = other
			to_chat(other, SPAN_NOTICE("You slide over into the pilot's seat."))
			break
	return TRUE

// A tile beside it to climb out onto: dry floor first, then water.
/// Returns a free turf beside the submersible where an occupant can step out, or null.
/obj/structure/submersible/proc/exit_turf()
	var/turf/wet = null
	for (var/d in alldirs)
		var/turf/T = get_step(src, d)
		if (!T || T.density)
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in storey_contents(T, src))
			if (A.density)
				blocked = TRUE
				break
		if (blocked)
			continue
		if (!istype(T, /turf/floor/beach/water))
			return T
		if (!wet)
			wet = T
	return wet

/obj/structure/submersible/attack_hand(mob/user as mob)
	if (isliving(user) && user.loc != src)
		board(user)
		return
	return ..()

/obj/structure/submersible/MouseDrop_T(atom/A, mob/living/user)
	if (A == user && isliving(user))
		board(user)
		return
	return ..()

/obj/structure/submersible/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WELDER))
		if (health >= hull_max)
			to_chat(user, SPAN_NOTICE("The hull is sound."))
			return
		if (submerged())
			to_chat(user, SPAN_WARNING("Bring it up first."))
			return
		to_chat(user, SPAN_NOTICE("You start welding the dented plates of \the [src]..."))
		if (do_after(user, 5 SECONDS, src))
			health = min(hull_max, health + 40)
			to_chat(user, SPAN_NOTICE("You patch the hull ([round(health * 100 / hull_max)]%)."))
		return
	return ..()

// ---- Driving ----

// TRUE when it may move onto T now.
/// Returns TRUE when the submersible can move into turf T.
/obj/structure/submersible/proc/can_enter(turf/T)
	if (!T || T.density || T.z != z)
		return FALSE
	// Only what is on its own storey is in its way (submersible_storeys.dm).
	var/own = storey_of(src)
	for (var/atom/movable/A in storey_contents(T, src))
		if (A.density && A != src && storey_of(A) == own)
			return FALSE
	if (storey_fitting < 0)
		return sea_storey_sub_can_enter(T)
	return istype(T, /turf/floor/beach/water) && !T.iscovered()

/obj/structure/submersible/relaymove(mob/user, direction)
	if (user != pilot || user.stat || user.restrained() || busy || docked)
		return FALSE
	if (anchored) // her bay was destroyed around her
		anchored = FALSE
		update_icon()
	if (world.time < next_move)
		return FALSE
	set_dir(direction)
	var/turf/T = get_step(src, direction)
	if (!can_enter(T))
		update_icon()
		return FALSE
	var/cost = submerged() ? SUBMERSIBLE_TILE_COST : SUBMERSIBLE_TILE_COST / 2
	if (!battery_draw(cost))
		to_chat(user, SPAN_WARNING("The battery is flat. Find a charger."))
		return FALSE
	forceMove(T)
	var/is_sub = submerged()
	var/delay = is_sub ? SUBMERSIBLE_MOVE_SUBMERGED : SUBMERSIBLE_MOVE_SURFACE
	var/angle = dir2angle(direction)
	if (!isnull(angle))
		var/factor = water_medium_speed_factor(T, angle, 10 / max(1, delay), is_sub)
		if (factor > 0 && factor != 1)
			delay = clamp(round(delay / factor, 0.1), delay * 0.75, delay * 1.4)
	if (sea_motion_on() && !is_sub && (weather_wind_at(T) >= 3 || sea_swell_at(T) >= 3))
		delay = round(delay * 1.2, 0.1)
		if (world.time >= buffet_warn_at + 100)
			buffet_warn_at = world.time
			to_chat(user, SPAN_WARNING("Heavy waves toss \the [src] across the swell."))
	next_move = world.time + delay
	update_icon()
	return TRUE

// ---- Diving ----

// Why it cannot dive now, or null.
/// Returns why the submersible cannot dive here, or null when it can.
/obj/structure/submersible/proc/dive_refusal()
	if (docked)
		return "Launch from the bay first."
	if (submerged())
		return "It is already down."
	// Down the water storeys under it (submersible_storeys.dm).
	if (!sea_storey_diving_on())
		return "The water is not deep and open enough here."
	. = sea_storey_sub_room(-1, TRUE)
	if (!. && battery <= 0)
		. = "The battery is flat."

/// Dives the submersible. Returns FALSE when it cannot dive.
/obj/structure/submersible/proc/dive(mob/user)
	if (busy)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING("\The [src] is already changing depth."))
		return FALSE
	var/why = dive_refusal()
	if (why)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING(why))
		return FALSE
	busy = TRUE
	crew_message(SPAN_NOTICE("The ballast starts to flood."))
	sleep(SUBMERSIBLE_DIVE_TIME)
	if (QDELETED(src))
		return FALSE
	busy = FALSE
	why = dive_refusal()
	if (why)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING(why))
		return FALSE
	sea_storey_sub_set(-1)
	crew_message(SPAN_NOTICE("\The [src] slips under."))
	return TRUE

/// Starts a dive asynchronously for a display order, locking busy synchronously. Returns a refusal text or null.
/obj/structure/submersible/proc/begin_dive(mob/user)
	if (busy)
		return "It is already changing depth."
	var/why = dive_refusal()
	if (why)
		return why
	busy = TRUE
	crew_message(SPAN_NOTICE("The ballast starts to flood."))
	addtimer(CALLBACK(src, PROC_REF(finish_dive), user), SUBMERSIBLE_DIVE_TIME)
	return null

/// Completes a dive started by begin_dive().
/obj/structure/submersible/proc/finish_dive(mob/user)
	if (QDELETED(src))
		return FALSE
	busy = FALSE
	var/why = dive_refusal()
	if (why)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING(why))
		return FALSE
	sea_storey_sub_set(-1)
	crew_message(SPAN_NOTICE("\The [src] slips under."))
	return TRUE

// The open sea straight above, or null.
/// Returns the open surface turf above the submersible, or null when blocked.
/obj/structure/submersible/proc/surface_turf()
	return submerged() ? sea_storey_sub_surface_turf() : null

/// Returns why the submersible cannot surface here, or null when it can.
/obj/structure/submersible/proc/surface_refusal()
	if (!submerged())
		return "It is not under water."
	if (!surface_turf())
		return "Something is overhead, or the sea above is not open."
	return null

/// Brings the submersible up to the surface. Returns FALSE when it cannot.
/obj/structure/submersible/proc/surface(mob/user)
	if (busy)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING("\The [src] is already changing depth."))
		return FALSE
	var/why = surface_refusal()
	if (why)
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING(why))
		return FALSE
	busy = TRUE
	crew_message(SPAN_NOTICE("Air hisses into the ballast."))
	sleep(SUBMERSIBLE_DIVE_TIME)
	if (QDELETED(src))
		return FALSE
	busy = FALSE
	if (!surface_turf())
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING("Something moved overhead."))
		return FALSE
	sea_storey_sub_set(0)
	update_icon()
	crew_message(SPAN_NOTICE("\The [src] reaches the surface."))
	return TRUE

/// Starts surfacing asynchronously for a display order, locking busy synchronously. Returns a refusal text or null.
/obj/structure/submersible/proc/begin_surface(mob/user)
	if (busy)
		return "It is already changing depth."
	var/why = surface_refusal()
	if (why)
		return why
	busy = TRUE
	crew_message(SPAN_NOTICE("Air hisses into the ballast."))
	addtimer(CALLBACK(src, PROC_REF(finish_surface), user), SUBMERSIBLE_DIVE_TIME)
	return null

/// Completes surfacing started by begin_surface().
/obj/structure/submersible/proc/finish_surface(mob/user)
	if (QDELETED(src))
		return FALSE
	busy = FALSE
	if (!surface_turf())
		if (user && !QDELETED(user))
			to_chat(user, SPAN_WARNING("Something moved overhead."))
		return FALSE
	sea_storey_sub_set(0)
	update_icon()
	crew_message(SPAN_NOTICE("\The [src] reaches the surface."))
	return TRUE

// ---- Docking bays ----

/// Returns the turf where a submersible docks in this object, or null by default.
/obj/proc/submersible_dock_site()
	return null

/// Returns the turf where a submersible is launched from this object, or null by default.
/obj/proc/submersible_launch_site()
	return null

// Where a submersible sits in bay, or null. (Global: inside an obj, the bare
// name would resolve to the obj's own submersible_dock_site().)
/// Returns the dock site turfs of bay, or null.
/proc/submersible_bay_site(obj/bay)
	return bay ? bay.submersible_dock_site() : null

// The submersible in a bay, or null.
/// Returns the submersible docked at bay, or null.
/proc/submersible_in_bay(obj/bay)
	for (var/obj/structure/submersible/S in submersible_bay_site(bay))
		if (S.docked == bay)
			return S
	return null

// Why it cannot dock in bay now, or null.
/// Returns why the submersible cannot dock in bay, or null when it can.
/obj/structure/submersible/proc/dock_refusal(obj/bay)
	if (docked)
		return "It is already docked."
	var/turf/site = submersible_bay_site(bay)
	if (!site)
		return "That bay cannot take it now."
	if (submersible_in_bay(bay))
		return "The bay already holds a submersible."
	if (storey_fitting < 0 || sea_storey_bay_storey(bay) < 0)
		return sea_storey_sub_dock_refusal(bay) // submersible_storeys.dm
	return null

/// Docks the submersible into bay. Returns TRUE on success.
/obj/structure/submersible/proc/dock_into(obj/bay)
	if (dock_refusal(bay))
		return FALSE
	var/from_storey = storey_fitting
	SET_LAZY(docked, bay)
	anchored = TRUE
	// In a module's moon pool down the water storeys she stays on its storey (submersible_storeys.dm).
	var/bay_storey = istype(bay, /obj/structure/habitat_core) ? sea_storey_bay_storey(bay) : 0
	if (from_storey < 0 || bay_storey)
		sea_storey_sub_set(bay_storey)
	forceMove(submersible_bay_site(bay))
	if (from_storey < 0)
		sea_storey_sub_docked(bay) // submersible_storeys.dm: aboard the submarine she docked in
	update_icon()
	crew_message(SPAN_NOTICE("\The [src] rises into \the [bay] and the cradle takes her weight. The hatch can open."))
	return TRUE

// Out of its bay onto out (the bay's launch site by default).
/// Launches the submersible from its bay to turf out or the bay's launch site. Returns TRUE on success.
/obj/structure/submersible/proc/undock(turf/out = null)
	if (!docked)
		return FALSE
	var/obj/structure/habitat_core/moon_pool/pool = docked
	if (!out)
		out = istype(pool) ? pool.dive_exit() : docked.submersible_launch_site()
	if (!out || (istype(pool) && sea_zone_for_storey(pool.storey_fitting) > depth_rating()))
		return FALSE
	var/obj/bay = docked
	SET_LAZY(docked, null)
	anchored = FALSE
	var/out_storey = sea_storey_bay_storey(bay) // submersible_storeys.dm
	if (aloft_in)
		aloft_unmark(src)
	forceMove(out)
	if (out_storey < 0)
		sea_storey_sub_set(out_storey)
	update_icon()
	crew_message(SPAN_NOTICE("\The [src] drops out of \the [bay] into the sea."))
	return TRUE

// The nearest bay it could dock in from here: a moon pool, or anything else
// that gives a dock site (a large submarine's bay, naval/hull_sub_bay.dm).
/// Returns a nearby bay the submersible could dock in, or null.
/obj/structure/submersible/proc/bay_near()
	if (!submerged())
		return null
	for (var/obj/structure/habitat_core/moon_pool/P in range(SUBMERSIBLE_DOCK_RANGE, src))
		if (!dock_refusal(P))
			return P
	for (var/obj/structure/O in range(SUBMERSIBLE_DOCK_RANGE, src))
		if (O != src && !istype(O, /obj/structure/habitat_core/moon_pool) && O.submersible_dock_site() && !dock_refusal(O))
			return O
	return null

// ---- Lamps and sonar ----

/// Turns the lamps on or off.
/obj/structure/submersible/proc/set_lamps(on)
	lamps = on
	update_icon()

/// Sends a sonar ping for user, using battery. Returns FALSE when it cannot.
/obj/structure/submersible/proc/ping(mob/user)
	if (!submerged())
		to_chat(user, SPAN_WARNING("The sonar only works under water."))
		return FALSE
	if (!battery_draw(SUBMERSIBLE_PING_COST))
		to_chat(user, SPAN_WARNING("The battery is too low for a ping."))
		return FALSE
	crew_message(SPAN_NOTICE("<b>PING.</b> [sea_zone_name(water_zone())]."))
	last_sonar = list()
	for (var/d in cardinal)
		var/run = sonar_clear_run(loc, d, SUBMERSIBLE_SONAR_RANGE, min(storey_fitting, 0))
		last_sonar[dir2text(d)] = run >= SUBMERSIBLE_SONAR_RANGE ? 0 : run + 1
		crew_message(SPAN_NOTICE("[dir2text(d)]: [run >= SUBMERSIBLE_SONAR_RANGE ? "open water" : "rock at [run + 1] tiles"]."))
	// Sea animals hear it (storey_sea_life.dm).
	sea_noise(loc, SUBMERSIBLE_SONAR_RANGE, storey_fitting)
	return TRUE

/// Takes a ram from a large sea animal: a dent in the hull and a jolt for the crew.
/obj/structure/submersible/proc/take_ram()
	health = max(min(health, SUBMERSIBLE_RAM_FLOOR), health - SUBMERSIBLE_RAM_DAMAGE)
	crew_message(SPAN_DANGER("Something huge slams into \the [src]! The canopy creaks. (Hull [round(health * 100 / hull_max)]%)"))
	for (var/mob/M in crew())
		shake_camera(M, 4, 3)
	if (submerged() && water_zone() > depth_rating())
		crew_message(SPAN_DANGER("The battered hull cannot take this depth. Get shallower!"))

// ---- Running ----

/obj/structure/submersible/process()
	var/seconds = last_process ? min(10, (world.time - last_process) / 10) : 2
	last_process = world.time
	var/list/C = crew()
	if (docked || !isturf(loc))
		drift_accum_x = 0
		drift_accum_y = 0
	if (!C.len && !lamps && battery >= SUBMERSIBLE_BATTERY_MAX && (!sea_motion_on() || docked || !isturf(loc)))
		return
	if (lamps)
		battery_draw(SUBMERSIBLE_LAMP_COST * seconds)
	if (C.len)
		cabin_step(seconds)
	if (sea_motion_on() && isturf(loc) && !docked && !busy)
		var/turf/here = loc
		var/list/cur = sea_current_at(here)
		if (islist(cur) && cur.len >= 2)
			var/drift_scale = submerged() ? (storey_fitting <= -2 ? 0.15 : 0.2) : 0.35
			drift_accum_x += cur[1] * seconds * drift_scale
			drift_accum_y += cur[2] * seconds * drift_scale
			var/dx = 0
			var/dy = 0
			if (abs(drift_accum_x) >= 1)
				dx = drift_accum_x > 0 ? 1 : -1
				drift_accum_x -= dx
			if (abs(drift_accum_y) >= 1)
				dy = drift_accum_y > 0 ? 1 : -1
				drift_accum_y -= dy
			if (dx || dy)
				var/turf/dest = locate(here.x + dx, here.y + dy, here.z)
				if (dest && can_enter(dest))
					forceMove(dest)
				else
					drift_accum_x = 0
					drift_accum_y = 0
		if (!submerged() && (weather_wind_at(here) >= 3 || sea_swell_at(here) >= 3))
			for (var/mob/M in C)
				shake_camera(M, 2, 1)
			if (C.len && world.time >= buffet_warn_at + 120)
				buffet_warn_at = world.time
				crew_message(SPAN_WARNING("Storm waves buffet \the [src] on the surface. Dive below the swell."))
			if ((weather_wind_at(here) >= 4 || sea_swell_at(here) >= 4) && prob(25))
				var/wdir = weather_wind_dir_at(here)
				if (wdir)
					var/turf/shove = get_step(here, OPPOSITE_DIR(wdir))
					if (shove && can_enter(shove))
						forceMove(shove)
	if (battery < SUBMERSIBLE_BATTERY_MAX)
		for (var/obj/structure/life_support/submersible_charger/G in range(SUBMERSIBLE_CHARGER_RANGE, src))
			if (G.has_power())
				charge(SUBMERSIBLE_CHARGE_RATE * seconds)
				break
	if (!warned_low && battery < SUBMERSIBLE_BATTERY_MAX / 5 && C.len)
		warned_low = TRUE
		crew_message(SPAN_WARNING("The battery is low."))
	if (world.time >= next_move + 10 && icon_state == "submersible_moving")
		update_icon()

// ---- Verbs (crew) ----

/// Returns TRUE when user is inside, awake and able to use crew verbs.
/obj/structure/submersible/proc/crew_verb_ok(mob/user)
	return user && user.loc == src && !user.stat && !user.restrained()

/obj/structure/submersible/verb/sub_dive()
	set name = "Dive"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr) && usr == pilot)
		dive(usr)

/obj/structure/submersible/verb/sub_surface()
	set name = "Surface"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr) && usr == pilot)
		surface(usr)

/obj/structure/submersible/verb/sub_lamps()
	set name = "Toggle Lamps"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr))
		set_lamps(!lamps)
		to_chat(usr, SPAN_NOTICE("You switch the lamps [lamps ? "on" : "off"]."))

/obj/structure/submersible/verb/sub_ping()
	set name = "Sonar Ping"
	set category = "Submersible"
	set src = usr.loc
	if (crew_verb_ok(usr))
		ping(usr)

/obj/structure/submersible/verb/sub_dock()
	set name = "Dock or Launch"
	set category = "Submersible"
	set src = usr.loc
	if (!crew_verb_ok(usr) || usr != pilot)
		return
	if (docked)
		var/in_moon_pool = istype(docked, /obj/structure/habitat_core/moon_pool)
		if (!undock())
			to_chat(usr, SPAN_WARNING(in_moon_pool ? "There is no clear water outside the moon pool within this hull's depth rating." : "There is no clear water outside the bay to launch into."))
		return
	var/obj/bay = bay_near()
	if (!bay)
		to_chat(usr, SPAN_WARNING("There is no free docking bay close enough. Bring her under a moon pool module or beside the bay of a dived submarine."))
		return
	dock_into(bay)

/obj/structure/submersible/verb/sub_leave()
	set name = "Leave Submersible"
	set category = "Submersible"
	set src = usr.loc
	if (usr.loc == src)
		eject(usr)

/obj/structure/submersible/verb/sub_status()
	set name = "Gauges"
	set category = "Submersible"
	set src = usr.loc
	if (!crew_verb_ok(usr))
		return
	var/datum/habitat_ledger/L = cabin()
	to_chat(usr, SPAN_NOTICE("Battery [round(battery * 100 / SUBMERSIBLE_BATTERY_MAX)]%. Hull [round(health * 100 / hull_max)]%, rated for [sea_zone_name(depth_rating())]. Oxygen flask [round(oxygen_flask * 100 / SUBMERSIBLE_FLASK)]%. Cabin air [L.breathable() ? "good" : "foul"].[submerged() ? " Depth: [sea_zone_name(water_zone())][storey_fitting < 0 ? ", [-storey_fitting] storey\s down" : ""]." : ""]"))

// ---- Gauges for the DIVE display (submersible_mfd.dm) ----

/// Returns the submersible's DIVE display reading as a list.
/obj/structure/submersible/proc/dive_gauges()
	var/datum/habitat_ledger/L = cabin()
	var/zone = submerged() ? water_zone() : 0
	var/obj/bay = submerged() ? bay_near() : null
	var/list/crew_names = list()
	for (var/mob/living/M in crew())
		crew_names += list(list("name" = "[M.name]", "pilot" = M == pilot, "awake" = !M.stat))
	return list(
		"state" = docked ? "docked" : (submerged() ? "submerged" : "surface"),
		"busy" = busy,
		"docked_in" = docked ? "[docked.name]" : null,
		"bay_near" = bay ? "[bay.name]" : null,
		"zone" = zone ? sea_zone_name(zone) : null,
		"rating" = sea_zone_name(depth_rating()),
		"too_deep" = zone > depth_rating(),
		"hull" = round(health / hull_max, 0.01),
		"battery" = round(battery / SUBMERSIBLE_BATTERY_MAX, 0.01),
		"lamps" = lamps_lit(),
		"flask" = round(oxygen_flask / SUBMERSIBLE_FLASK, 0.01),
		"oxygen" = round(L.oxygen, 0.1),
		"oxygen_fresh" = SUBMERSIBLE_CABIN_O2,
		"co2" = round(L.co2, 0.1),
		"cabin_temp" = round(L.temperature, 0.1),
		"breathable" = L.breathable(),
		"crew" = crew_names,
		"seats" = SUBMERSIBLE_SEATS,
		"sonar" = last_sonar,
		"sonar_range" = SUBMERSIBLE_SONAR_RANGE,
		"storey" = storey_fitting < 0 ? storey_fitting : 0,
		"dive_refusal" = submerged() ? null : dive_refusal())

// ---- The charger ----

/obj/structure/life_support/submersible_charger
	name = "submersible charger"
	desc = "A cabled charging post with a heavy lead on a reel. A personal submersible within two tiles of it, on the surface or docked in a moon pool, charges from it."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"
	powerneeded = 20

/obj/structure/life_support/submersible_charger/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("It charges a personal submersible within [SUBMERSIBLE_CHARGER_RANGE] tiles."))

// ---- Shared hooks ----

// The sealed cabin air a container gives the mob inside it, or null.
/// Returns the sealed cabin this object provides to its occupants, or null. Null by default.
/atom/movable/proc/sealed_cabin()
	return null

// The sealed vehicle cabin this person sits in, or null.
/// Returns the sealed cabin the mob is sheltering in, or null when it is on a turf.
/mob/living/human/proc/sheltering_cabin()
	var/atom/movable/A = loc
	if (!istype(A) || isturf(A))
		return null
	return A.sealed_cabin()

/obj/structure/habitat_core/moon_pool/submersible_dock_site()
	return submerged() && !flooded() ? get_turf(src) : null

/obj/structure/habitat_core/moon_pool/submersible_launch_site()
	return dive_exit()

#undef SUBMERSIBLE_BATTERY_MAX
#undef SUBMERSIBLE_TILE_COST
#undef SUBMERSIBLE_LAMP_COST
#undef SUBMERSIBLE_SCRUB_COST
#undef SUBMERSIBLE_PING_COST
#undef SUBMERSIBLE_CHARGE_RATE
#undef SUBMERSIBLE_CHARGER_RANGE
#undef SUBMERSIBLE_SEATS
#undef SUBMERSIBLE_DIVE_TIME
#undef SUBMERSIBLE_BOARD_TIME
#undef SUBMERSIBLE_LAMP_RANGE
#undef SUBMERSIBLE_DOCK_RANGE
#undef SUBMERSIBLE_SONAR_RANGE
#undef SUBMERSIBLE_RAM_DAMAGE
#undef SUBMERSIBLE_RAM_FLOOR
#undef SUBMERSIBLE_CABIN_O2
#undef SUBMERSIBLE_CABIN_INERT
#undef SUBMERSIBLE_FLASK
