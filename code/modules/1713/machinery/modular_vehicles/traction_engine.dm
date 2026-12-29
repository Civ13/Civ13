// Steam traction engines
// ------------------------------------------------------------
// A road locomotive of the 1900s: a steam engine and its firebox furnace on
// a short, heavy chassis on four wheels. It has no fuel tank: stoke the
// furnace with coal or wood and light it, then start the engine from the
// driver's wheel. It is slow (the "traction" row of the speed ladder,
// vehicle_speeds.dm) but pulls hard: up to TRACTION_PULL_FACTOR times what
// its engine puts out, as a ship's steam engine does (engines.dm), against a
// car engine's two. It tows other vehicles on a rope (craft/vehicle_tow.dm)
// and a hand cart with the cart's Hitch Cart verb (cart_hitch.dm).
//
// Parked with its engine running it drives a machine belted to it like a
// stationary engine: belt_power_available() is what a belt-driven machine
// next to any engine asks.
//
// The automobile workshop builds it (craft/vehicle_works.dm); it can also be
// assembled by hand, since its axis takes a steam engine without a tank
// (runs_on_steam(), craft/vehicle_assembly.dm).
// ============================================================

#define TRACTION_PULL_FACTOR 30
// How far a hitched cart may be from its place behind before it comes loose:
// a turn swings the back of the engine round by up to three tiles.
#define TRACTION_CART_SLACK 4

// ---- Belt power ----

// Power a belt-driven machine next to this can draw now; 0 for none.
/// Returns the belt power this object offers. Zero by default.
/obj/proc/belt_power_available()
	return 0

// A running engine drives a belt, but one aboard a moving vehicle does not.
/obj/structure/engine/belt_power_available()
	if (!on || broken || waterlogged || maxpower <= 0)
		return 0
	var/obj/structure/vehicleparts/frame/F = locate() in loc
	if (F && F.axis && F.axis.moving && F.axis.currentspeed > 0)
		return 0
	return maxpower

// The most belt power any engine within reach of A offers.
/// Returns the belt power available from machines within reach of atom A.
/proc/belt_power_near(atom/A, reach = 1)
	. = 0
	var/turf/T = get_turf(A)
	if (!T)
		return
	for (var/obj/structure/engine/E in range(reach, T))
		. = max(., E.belt_power_available())

// ---- The engine and the axis ----

/obj/structure/engine/external/steam/traction
	name = "traction steam engine"
	desc = "A compound steam engine geared to a road locomotive's wheels. It needs a lit furnace beside it. Parked with the engine running, it can drive a belted machine."
	// 15 for each lit furnace beside it (external_combustion.dm), up to two.
	maxpower = 30
	rated_rpm = 150
	peak_torque_rpm = 0
	torque_rise = 2.2

// TRUE when the axis runs on an external steam engine with no fuel tank.
/// Returns TRUE when the vehicle runs on steam. FALSE by default.
/obj/structure/vehicleparts/axis/proc/runs_on_steam()
	return FALSE

// Starts the steam engine from the driver's wheel. TRUE when it already runs
// and the vehicle may shift gear; starting it takes the click.
/// Returns TRUE when the steam engine is ready to run, preparing the vehicle and telling user if needed.
/obj/structure/vehicleparts/axis/proc/steam_ready(mob/user)
	if (!engine || engine.broken)
		return FALSE
	if (engine.on)
		return TRUE
	currentspeed = 0
	if (isemptylist(corners))
		check_corners()
	if (isemptylist(matrix))
		check_matrix()
	engine.turn_on(user)
	return FALSE

/obj/structure/vehicleparts/axis
	var/tmp/obj/structure/closet/crate/cart/hitched_cart = null

/obj/structure/vehicleparts/axis/persistence_runtime_var(key)
	return key == "hitched_cart" || ..(key)

// TRUE when a hand cart may be hitched behind this vehicle.
/// Returns TRUE when the vehicle can hitch carts. FALSE by default.
/obj/structure/vehicleparts/axis/proc/hitches_carts()
	return FALSE

// What a hitched cart adds to the weight the vehicle pulls.
/// Returns the weight of the hitched cart and its load, or 0 if none.
/obj/structure/vehicleparts/axis/proc/hitched_cart_weight()
	if (!hitched_cart || QDELETED(hitched_cart) || hitched_cart.hitched_to != src)
		return 0
	return 30 + hitched_cart.cart_load()

// The tile behind the middle of the vehicle's back row.
/// Returns the turf behind the vehicle where a cart hitches.
/obj/structure/vehicleparts/axis/proc/cart_hitch_turf()
	var/back = OPPOSITE_DIR(dir)
	var/list/rear = list()
	var/rear_score = null
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis != src || !isturf(F.loc))
			continue
		var/score = (back == NORTH) ? F.y : ((back == SOUTH) ? -F.y : ((back == EAST) ? F.x : -F.x))
		if (isnull(rear_score) || score > rear_score)
			rear_score = score
			rear = list(F)
		else if (score == rear_score)
			rear += F
	if (!rear.len)
		return null
	// Across the back row, west to east or south to north.
	var/obj/structure/vehicleparts/frame/middle = rear[1]
	var/list/ordered = list()
	for (var/obj/structure/vehicleparts/frame/F in rear)
		var/i = 1
		while (i <= ordered.len)
			var/obj/structure/vehicleparts/frame/O = ordered[i]
			if ((back & (NORTH | SOUTH)) ? F.x < O.x : F.y < O.y)
				break
			i++
		ordered.Insert(i, F)
	middle = ordered[round((ordered.len + 1) / 2)]
	return get_step(middle, back)

/obj/structure/vehicleparts/axis/car/traction_engine
	name = "steam traction engine"
	desc = "The axis of a steam road locomotive: slow, heavy and strong enough to haul wagons and carts."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	speeds = 3
	maxpower = 1600
	speed_class = "traction"
	turntimer = 12
	body_make = "traction"
	reg_number = ""
	color = "#3A3A3A"

/obj/structure/vehicleparts/axis/car/traction_engine/runs_on_steam()
	return TRUE

/obj/structure/vehicleparts/axis/car/traction_engine/hitches_carts()
	return TRUE

// No tank to run dry: the engine runs while its furnace burns, and stalls
// when the load is more than it can pull.
/obj/structure/vehicleparts/axis/car/traction_engine/check_engine()
	if (!istype(engine, /obj/structure/engine/external) || engine.broken || !engine.on)
		return FALSE
	var/weight = get_weight() + hitched_cart_weight()
	if (weight > engine.maxpower * TRACTION_PULL_FACTOR || weight > maxpower)
		visible_message(SPAN_WARNING("\The [engine] labours and stalls under the load!"))
		return FALSE
	return TRUE

/obj/structure/vehicleparts/axis/car/traction_engine/terrain_speed_factor()
	. = ..()
	if (hitched_cart && on_glaze_surface())
		. *= 1.1

/obj/structure/vehicleparts/axis/car/traction_engine/do_move()
	. = ..()
	if (. && hitched_cart)
		hitched_cart.follow_leader()

/obj/structure/vehicleparts/axis/car/traction_engine/do_matrix(var/olddir = 0, var/newdir = 0, var/tdir = "none", var/mob/user = null)
	. = ..()
	if (. && hitched_cart)
		hitched_cart.follow_leader(null, TRUE)

/obj/structure/vehicleparts/axis/car/traction_engine/Destroy()
	if (hitched_cart)
		hitched_cart.unhitch()
	return ..()

/obj/structure/vehicleparts/axis/car/traction_engine/load_description()
	. = ..()
	var/list/lines = list()
	if (.)
		lines += .
	if (hitched_cart)
		lines += "It pulls \the [hitched_cart]."
	lines += "It has no fuel tank: keep the furnace beside the engine stoked and lit."
	var/turf/T = get_turf(src)
	var/temp_c = T ? weather_precip_temp(T) : null
	if (!isnull(temp_c) && temp_c <= 0)
		lines += "In freezing weather, keep the firebox stoked."
	if (on_glaze_surface())
		lines += "The heavy iron wheels struggle for bite on black ice."
	return jointext(lines, " ")

// ---- A hand cart behind a traction engine (cart_hitch.dm) ----

// Why this cart cannot be hitched behind V, or null.
/// Returns the reason this cart cannot be hitched to V, or null if it can.
/obj/structure/closet/crate/cart/proc/vehicle_hitch_refusal(obj/structure/vehicleparts/axis/V)
	if (QDELETED(V) || !V.hitches_carts())
		return "\The [src] can only be hitched behind a horse, an ox, a carriage or a traction engine."
	if (V.hitched_cart && V.hitched_cart != src)
		return "\The [V] already has a cart behind it."
	if (V.moving && V.currentspeed > 0)
		return "Stop \the [V] first."
	var/turf/T = V.cart_hitch_turf()
	if (!T || z != T.z || get_dist(src, T) > 1)
		return "Bring \the [src] round behind \the [V] first."
	if (loc != T && !cart_hitch_cell_clear(T, src, V))
		return "There is no room behind \the [V]."
	return null

// The cart rolls to its place behind the vehicle after each step or turn.
/// Moves the cart behind vehicle V, unhitching it if it was left behind or blocked. Returns FALSE if unhitched.
/obj/structure/closet/crate/cart/proc/follow_vehicle(obj/structure/vehicleparts/axis/V, swing = FALSE)
	var/turf/T = V.cart_hitch_turf()
	if (!T || T.z != z || (!swing && get_dist(src, T) > 1) || get_dist(src, T) > TRACTION_CART_SLACK)
		unhitch("it was left behind")
		return FALSE
	if (loc != T)
		if (!cart_hitch_cell_clear(T, src, V))
			unhitch("there is no room for it behind \the [V]")
			return FALSE
		forceMove(T)
	set_dir(V.dir)
	return TRUE

// The vehicles near this cart that it could be hitched behind.
/// Returns the nearby vehicles this cart could be hitched to.
/obj/structure/closet/crate/cart/proc/hitchable_vehicles()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in range(3, src))
		var/obj/structure/vehicleparts/axis/V = F.axis
		if (!V || (V in .) || !V.hitches_carts())
			continue
		var/turf/T = V.cart_hitch_turf()
		if (T && get_dist(src, T) <= 1)
			. += V

// A steam traction engine: steering wheels and driven back wheels, the steam
// engine and its furnace amidships and the driver's footplate at the back.
/obj/effects/premadevehicles/traction_engine
	name = "steam traction engine"
	icon_state = "3x3"
	custom_color = "#3F6B48"
	axis = /obj/structure/vehicleparts/axis/car/traction_engine
	tocreate = list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/rf, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/lf, /obj/structure/vehicleparts/movement),

	"1,2" = list(/obj/structure/vehicleparts/frame/car/right, /obj/structure/engine/external/steam/traction),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/left, /obj/structure/heatsource),

	"1,3" = list(/obj/structure/vehicleparts/frame/car/rb, /obj/structure/vehicleparts/movement/reversed),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/lb, /obj/structure/vehicleparts/movement/reversed, /obj/structure/bed/chair/drivers/car),
	)

#undef TRACTION_CART_SLACK
#undef TRACTION_PULL_FACTOR
