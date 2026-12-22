// Balloons (Val, 2026-11-30): tethered balloons from the Montgolfiers to the
// Second World War.
//
// - Hot-air balloon (Optics & Instruments): a linen envelope over a brazier.
//   Feed the brazier wood or charcoal, climb into the basket and rise on the
//   tether; it comes down when the fuel burns out.
// - Observation balloon (Lighter-than-Air Flight): a hydrogen kite balloon
//   on a winch cable. Fill it with hydrogen or helium from a gasbag or gas
//   cylinder; it stays up until it is wound down.
// - Barrage balloon (Self-Loading Firearms): a hydrogen balloon with no
//   basket whose steel cable stands over its tile: a low-flying aircraft
//   flies into it (aircraft_obstacle_height in aircraft_altitude.dm).
//
// From the basket of a balloon aloft the observer sees far with a spyglass
// that stays in the basket. A hydrogen balloon aloft can be shot down.

#define BALLOON_RISE_TIME 50
#define BALLOON_GAS_NEEDED 120
#define BALLOON_FUEL_PER_UNIT 300 // deciseconds a unit of wood or charcoal burns
#define BALLOON_FUEL_MAX 6000
#define BALLOON_BURN_CHECK 100
#define BALLOON_SHOT_CHANCE 20
#define BARRAGE_CABLE_HEIGHT 12

/obj/structure/balloon
	name = "balloon"
	icon = 'icons/obj/balloons.dmi'
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	pixel_x = -16
	layer = 3.2
	var/grounded_state = ""
	var/aloft_state = ""
	var/has_basket = TRUE
	var/aloft = FALSE
	var/mob/living/human/observer = null
	var/tmp/obj/item/weapon/attachment/scope/adjustable/binoculars/balloon/glass = null // owned
	var/tmp/rising = FALSE

/obj/structure/balloon/New()
	..()
	update_icon()

/obj/structure/balloon/persistence_runtime_var(key)
	return key == "observer" || key == "glass" || key == "rising" || ..()

/obj/structure/balloon/after_load()
	..()
	aloft = FALSE
	observer = null
	update_icon()

/obj/structure/balloon/Destroy()
	let_down_observer()
	return ..()

/obj/structure/balloon/update_icon()
	icon_state = aloft ? aloft_state : grounded_state
	layer = aloft ? 5 : 3.2

// TRUE when it has the lift to rise now (fuel or gas); otherwise says why.
/// Returns a message explaining why the balloon cannot lift off, or null. Overridden by subtypes.
/obj/structure/balloon/proc/lift_problem()
	return null

/// Hook called once the balloon is aloft. Does nothing by default.
/obj/structure/balloon/proc/on_aloft()
	return

/obj/structure/balloon/examine(mob/user)
	. = ..()
	to_chat(user, aloft ? "It is aloft on its tether." : "It is on the ground.")
	if (observer)
		to_chat(user, "[observer] is in the basket.")

// ---- the basket -----------------------------------------------------------

/obj/structure/balloon/MouseDrop_T(atom/movable/M, mob/living/human/user)
	if (M != user || !istype(user) || !has_basket || user.incapacitated() || !Adjacent(user))
		return ..()
	if (aloft)
		to_chat(user, SPAN_WARNING("The basket is up in the air."))
		return
	if (observer)
		to_chat(user, SPAN_WARNING("[observer] is already in the basket."))
		return
	user.visible_message(SPAN_NOTICE("[user] climbs into the basket of \the [src]."), SPAN_NOTICE("You climb into the basket of \the [src]."))
	if (!do_after(user, 20, src) || observer || aloft)
		return
	user.forceMove(loc)
	SET_LAZY_ON(user, buckled, src)
	user.update_canmove()
	observer = user

/obj/structure/balloon/attack_hand(mob/living/human/user)
	if (!istype(user))
		return
	if (user == observer)
		if (aloft)
			descend(user)
		else if (!rise(user))
			climb_out()
		return
	if (!has_basket)
		if (aloft)
			descend(user)
		else
			rise(user)
		return
	if (aloft && Adjacent(user))
		descend(user)
		return
	to_chat(user, SPAN_NOTICE("Drag yourself onto \the [src] to climb into the basket. From the basket, use it to rise or come down."))

/// Lets the observer climb out of the basket when it is on the ground.
/obj/structure/balloon/proc/climb_out()
	if (!observer || aloft)
		return
	var/mob/living/human/H = observer
	let_down_observer()
	to_chat(H, SPAN_NOTICE("You climb out of the basket."))

/// Removes the observer from the basket and takes back the spyglass.
/obj/structure/balloon/proc/let_down_observer()
	take_glass()
	if (observer)
		if (observer.buckled == src)
			SET_LAZY_ON(observer, buckled, null)
			observer.update_canmove()
		observer = null

/// Lifts the balloon off the ground for user if nothing prevents it. Returns TRUE on success.
/obj/structure/balloon/proc/rise(mob/user)
	if (aloft || rising)
		return FALSE
	var/problem = lift_problem()
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return FALSE
	rising = TRUE
	visible_message(SPAN_NOTICE("\The [src] fills and strains at its tether..."))
	if (!do_after(user, BALLOON_RISE_TIME, src))
		rising = FALSE
		return FALSE
	rising = FALSE
	if (aloft || lift_problem())
		return FALSE
	aloft = TRUE
	update_icon()
	visible_message(SPAN_NOTICE("\The [src] rises into the sky on its tether."))
	give_glass()
	on_aloft()
	return TRUE

/// Brings the balloon down, with a delay for user unless quick is set. Returns TRUE when it landed.
/obj/structure/balloon/proc/descend(mob/user = null, quick = FALSE)
	if (!aloft)
		return FALSE
	if (user && !quick)
		to_chat(user, SPAN_NOTICE("You start bringing \the [src] down..."))
		if (!do_after(user, BALLOON_RISE_TIME, src) || !aloft)
			return FALSE
	aloft = FALSE
	take_glass()
	update_icon()
	visible_message(SPAN_NOTICE("\The [src] comes down to the ground."))
	return TRUE

// The observer's long view from the basket: a spyglass that stays aboard.
/// Gives the observer a spyglass to look about from the basket.
/obj/structure/balloon/proc/give_glass()
	if (!observer || glass)
		return
	glass = new(src)
	if (observer.put_in_hands(glass))
		to_chat(observer, SPAN_NOTICE("From the basket you can see for miles. Use the spyglass to look about."))
	else
		qdel(glass)
		glass = null

/// Takes the spyglass back from the observer and deletes it.
/obj/structure/balloon/proc/take_glass()
	if (!glass)
		return
	if (ismob(glass.loc))
		var/mob/M = glass.loc
		M.drop_from_inventory(glass)
	qdel(glass)
	glass = null

/obj/item/weapon/attachment/scope/adjustable/binoculars/balloon
	name = "balloon spyglass"
	desc = "The observer's glass, tied to the basket."
	max_zoom = ZOOM_CONSTANT * 4
	nodrop = TRUE
	nothrow = TRUE

// ---- hot air --------------------------------------------------------------

/obj/structure/balloon/hot_air
	name = "hot-air balloon"
	desc = "A painted linen envelope over a wicker basket and an iron brazier, tethered to a stake. Feed the brazier wood or charcoal, climb into the basket and rise to see the country for miles. It comes down when the fire dies."
	grounded_state = "hot_air_grounded"
	aloft_state = "hot_air_aloft"
	var/fuel = 0
	var/tmp/burn_timer = null

/obj/structure/balloon/hot_air/persistence_runtime_var(key)
	return key == "burn_timer" || ..()

/obj/structure/balloon/hot_air/examine(mob/user)
	. = ..()
	to_chat(user, "Its brazier has fuel for about [round(fuel / 600, 0.5)] minute\s.")

/obj/structure/balloon/hot_air/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/wood) || istype(W, /obj/item/stack/ore/charcoal))
		var/obj/item/stack/S = W
		var/room = round((BALLOON_FUEL_MAX - fuel) / BALLOON_FUEL_PER_UNIT)
		var/units = min(room, S.amount)
		if (units <= 0)
			to_chat(user, SPAN_WARNING("The brazier is full."))
			return TRUE
		S.use(units)
		fuel += units * BALLOON_FUEL_PER_UNIT
		to_chat(user, SPAN_NOTICE("You feed the brazier [units] piece\s of fuel."))
		return TRUE
	return ..()

/obj/structure/balloon/hot_air/lift_problem()
	if (fuel < BALLOON_BURN_CHECK)
		return "The brazier needs wood or charcoal to heat the air."
	return null

/obj/structure/balloon/hot_air/on_aloft()
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), BALLOON_BURN_CHECK, TIMER_STOPPABLE)

/// Burns some fuel while aloft and brings the balloon down when it runs out.
/obj/structure/balloon/hot_air/proc/burn_tick()
	burn_timer = null
	if (QDELETED(src) || !aloft)
		return
	fuel = max(0, fuel - BALLOON_BURN_CHECK)
	if (fuel <= 0)
		visible_message(SPAN_WARNING("The brazier of \the [src] burns out."))
		descend(null, TRUE)
		return
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), BALLOON_BURN_CHECK, TIMER_STOPPABLE)

/obj/structure/balloon/hot_air/descend(mob/user = null, quick = FALSE)
	. = ..()
	if (. && burn_timer)
		deltimer(burn_timer)
		burn_timer = null

// ---- gas balloons ---------------------------------------------------------

/obj/structure/balloon/gas
	var/gas = 0

/obj/structure/balloon/gas/examine(mob/user)
	. = ..()
	to_chat(user, "It holds [round(gas)] of [BALLOON_GAS_NEEDED] units of lifting gas.")

/obj/structure/balloon/gas/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/moved = 0
		for (var/id in lifting_gases)
			var/amount = min(W.reagents.get_reagent_amount(id), BALLOON_GAS_NEEDED - gas)
			if (amount > 0)
				W.reagents.remove_reagent(id, amount)
				gas += amount
				moved += amount
		W.update_icon()
		if (moved)
			to_chat(user, SPAN_NOTICE("You let [round(moved)] units of gas into \the [src]."))
		else
			to_chat(user, SPAN_WARNING(gas >= BALLOON_GAS_NEEDED ? "\The [src] is full." : "That holds no hydrogen or helium."))
		return TRUE
	return ..()

/obj/structure/balloon/gas/lift_problem()
	if (gas < BALLOON_GAS_NEEDED)
		return "\The [src] needs [BALLOON_GAS_NEEDED] units of hydrogen or helium to rise; it holds [round(gas)]."
	return null

// Shot while aloft, the gas may catch: it comes down in flames.
/obj/structure/balloon/gas/bullet_act(obj/item/projectile/P)
	. = ..()
	if (aloft && prob(BALLOON_SHOT_CHANCE))
		shot_down()

/// Sets the gas balloon on fire and brings it down when it is shot.
/obj/structure/balloon/gas/proc/shot_down()
	visible_message(SPAN_DANGER("\The [src] bursts into flame and falls!"))
	gas = 0
	var/mob/living/human/H = observer
	descend(null, TRUE)
	if (H)
		let_down_observer()
		H.adjustBruteLoss(rand(20, 35))
		H.fire_stacks += 2
		H.IgniteMob()
	new /obj/effect/fire(get_turf(src))

/obj/structure/balloon/gas/observation
	name = "observation balloon"
	desc = "A hydrogen kite balloon with a basket, on a steel cable from a hand winch. Fill it with hydrogen or helium, climb into the basket and rise to spot for the guns. A bullet can set it alight."
	grounded_state = "observation_grounded"
	aloft_state = "observation_aloft"

/obj/structure/balloon/gas/barrage
	name = "barrage balloon"
	desc = "A fat hydrogen balloon on a steel cable, raised over a town or harbour to keep low-flying aircraft away: an aircraft that flies low over it hits the cable. Fill it with hydrogen or helium and wind it up by hand."
	grounded_state = "barrage_grounded"
	aloft_state = "barrage_aloft"
	has_basket = FALSE

// How high a barrage balloon's cable over G reaches on the aircraft altitude
// scale, or 0 (aircraft_altitude.dm).
/// Returns the cable height of a raised barrage balloon on turf G, or 0 when none is aloft.
/proc/balloon_cable_height(turf/G)
	for (var/obj/structure/balloon/gas/barrage/B in G) // any storey: the storey is checked below
		if (B.aloft)
			return BARRAGE_CABLE_HEIGHT
	return 0

#undef BALLOON_RISE_TIME
#undef BALLOON_GAS_NEEDED
#undef BALLOON_FUEL_PER_UNIT
#undef BALLOON_FUEL_MAX
#undef BALLOON_BURN_CHECK
#undef BALLOON_SHOT_CHANCE
#undef BARRAGE_CABLE_HEIGHT
