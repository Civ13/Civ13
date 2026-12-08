// Coal liquefaction plant (Val, 2026-11-30): synthetic fuel from coal.
//
// A land with coal and no oil can still run its engines from 1943. Built with
// Industrial Plastics, the plant hydrogenates crushed coal with water (the
// Bergius process) into crude petroleum, which the refinery then makes into
// gasoline, diesel or kerosene. Wire it to a powered cable, feed it coal and
// water, set an empty or petroleum barrel in it and switch it on: every
// COALOIL_TIME it turns COALOIL_COAL coal and COALOIL_WATER units of water into
// COALOIL_OUT units of petroleum in the barrel, drawing COALOIL_POWER while it
// runs. It stops itself when the coal, water, barrel room or power runs out.
//
// Coal, water and whether it runs are saved; the barrel lives in contents.
// The batch timer starts again after a load. Nothing sleeps.

#define COALOIL_POWER 200
#define COALOIL_TIME (1 MINUTE)
#define COALOIL_COAL 2
#define COALOIL_WATER 10
#define COALOIL_OUT 10
#define COALOIL_COAL_MAX 100
#define COALOIL_WATER_MAX 500

/obj/structure/coal_liquefaction
	name = "coal liquefaction plant"
	desc = "Pressure vessels, a coal hopper and a hydrogen column. Wire it to a powered cable, feed it coal and water, set a barrel in it and switch it on: it turns coal into crude petroleum for the refinery."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "refinery"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	flags = CONDUCT
	powerneeded = 0
	var/coal = 0
	var/water = 0
	var/on = FALSE
	var/tmp/batching = FALSE

/obj/structure/coal_liquefaction/Destroy()
	on = FALSE
	if (powersource)
		powerneeded = 0
		draw_cable_power()
	var/turf/T = get_turf(src)
	for (var/obj/item/I in contents)
		I.forceMove(T)
	return ..()

/obj/structure/coal_liquefaction/after_load()
	..()
	if (on)
		on = FALSE
		coaloil_start(null, TRUE)

/// Returns the barrel inside the liquefier, or null.
/obj/structure/coal_liquefaction/proc/coaloil_barrel()
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in contents)
		return B
	return null

// Why a batch cannot run now, or null. Power is checked apart.
/// Returns text explaining why a batch cannot start, or null when it can.
/obj/structure/coal_liquefaction/proc/coaloil_problem()
	if (coal < COALOIL_COAL)
		return "It needs [COALOIL_COAL] coal a batch; the hopper holds [coal]."
	if (water < COALOIL_WATER)
		return "It needs [COALOIL_WATER] units of water a batch; it holds [water]."
	var/obj/item/weapon/reagent_containers/glass/barrel/B = coaloil_barrel()
	if (!B)
		return "Set a barrel in it for the petroleum."
	if (B.reagents.total_volume != B.reagents.get_reagent_amount("petroleum"))
		return "The barrel must be empty or hold only petroleum."
	if (B.reagents.get_free_space() < COALOIL_OUT)
		return "The barrel is full."
	return null

// TRUE when the grid gave it power.
/// Sets the power draw and returns TRUE when the liquefier can draw enough cable power.
/obj/structure/coal_liquefaction/proc/coaloil_powered()
	powerneeded = COALOIL_POWER
	if (draw_cable_power())
		return TRUE
	powerneeded = 0
	draw_cable_power()
	return FALSE

/// Starts the liquefier for user, quietly if quiet is set. Returns TRUE when it is running.
/obj/structure/coal_liquefaction/proc/coaloil_start(mob/user, quiet = FALSE)
	if (on)
		return TRUE
	var/problem = coaloil_problem()
	if (problem)
		if (user)
			to_chat(user, SPAN_WARNING(problem))
		return FALSE
	if (!coaloil_powered())
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] needs a powered cable with [COALOIL_POWER] power to spare."))
		return FALSE
	on = TRUE
	if (user && !quiet)
		user.visible_message(SPAN_NOTICE("[user] starts \the [src]. The vessels begin to hiss."))
	if (!batching)
		batching = TRUE
		addtimer(CALLBACK(src, PROC_REF(coaloil_batch)), COALOIL_TIME)
	return TRUE

/// Stops the liquefier and releases its power draw, telling user the reason.
/obj/structure/coal_liquefaction/proc/coaloil_stop(mob/user, reason)
	if (!on)
		return
	on = FALSE
	powerneeded = 0
	draw_cable_power()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] shuts \the [src] down."))
	else if (reason)
		visible_message(SPAN_WARNING("\The [src] shuts down: [reason]"))

// One batch: coal and water in, petroleum out, then the next.
/// Completes one batch of coal oil, or stops the liquefier if a batch cannot run.
/obj/structure/coal_liquefaction/proc/coaloil_batch()
	batching = FALSE
	if (QDELETED(src) || !on)
		return
	var/problem = coaloil_problem()
	if (problem)
		coaloil_stop(null, problem)
		return
	if (!coaloil_powered())
		coaloil_stop(null, "the power has failed.")
		return
	coal -= COALOIL_COAL
	water -= COALOIL_WATER
	var/obj/item/weapon/reagent_containers/glass/barrel/B = coaloil_barrel()
	B.reagents.add_reagent("petroleum", COALOIL_OUT)
	problem = coaloil_problem()
	if (problem)
		coaloil_stop(null, problem)
		return
	batching = TRUE
	addtimer(CALLBACK(src, PROC_REF(coaloil_batch)), COALOIL_TIME)

/obj/structure/coal_liquefaction/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (on)
		coaloil_stop(H)
		return
	coaloil_start(H)

/obj/structure/coal_liquefaction/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/ore/coal))
		var/obj/item/stack/ore/coal/S = W
		var/take = min(S.amount, COALOIL_COAL_MAX - coal)
		if (take <= 0)
			to_chat(user, SPAN_WARNING("The hopper is full."))
			return
		S.use(take)
		coal += take
		to_chat(user, SPAN_NOTICE("You tip [take] coal into the hopper. It holds [coal]."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel))
		if (coaloil_barrel())
			to_chat(user, SPAN_WARNING("A barrel is already set in \the [src]. Use Take Out Barrel first."))
			return
		if (on)
			to_chat(user, SPAN_WARNING("Shut \the [src] down first."))
			return
		user.drop_from_inventory(W)
		W.forceMove(src)
		to_chat(user, SPAN_NOTICE("You set \the [W] under the outlet."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents && W.reagents.has_reagent("water"))
		var/obj/item/weapon/reagent_containers/C = W
		if (!C.is_open_container())
			to_chat(user, SPAN_WARNING("Open \the [C] first."))
			return
		var/amount = min(C.reagents.get_reagent_amount("water"), COALOIL_WATER_MAX - water)
		if (amount < 1)
			to_chat(user, SPAN_WARNING("\The [src] is full of water."))
			return
		C.reagents.remove_reagent("water", amount)
		water += amount
		to_chat(user, SPAN_NOTICE("You pour [amount] units of water into \the [src]. It holds [water]."))
		return
	return ..()

/obj/structure/coal_liquefaction/verb/take_out_barrel()
	set name = "Take Out Barrel"
	set category = null
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || loft_reach_refused(H, src))
		return
	var/obj/item/weapon/reagent_containers/glass/barrel/B = coaloil_barrel()
	if (!B)
		to_chat(H, SPAN_WARNING("There is no barrel in \the [src]."))
		return
	coaloil_stop(H)
	B.forceMove(get_turf(src))
	to_chat(H, SPAN_NOTICE("You take \the [B] out of \the [src]."))

/obj/structure/coal_liquefaction/examine(mob/user)
	..()
	var/obj/item/weapon/reagent_containers/glass/barrel/B = coaloil_barrel()
	to_chat(user, SPAN_NOTICE("It is [on ? "running, drawing [COALOIL_POWER] power" : "shut down"]. The hopper holds [coal] coal and it holds [water] units of water. [B ? "The barrel holds [round(B.reagents.get_reagent_amount("petroleum"))] units of petroleum." : "No barrel is set in it."]"))
	to_chat(user, SPAN_NOTICE("Each minute it turns [COALOIL_COAL] coal and [COALOIL_WATER] units of water into [COALOIL_OUT] units of crude petroleum."))

#undef COALOIL_POWER
#undef COALOIL_TIME
#undef COALOIL_COAL
#undef COALOIL_WATER
#undef COALOIL_OUT
#undef COALOIL_COAL_MAX
#undef COALOIL_WATER_MAX
