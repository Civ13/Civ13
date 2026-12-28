// ============================================================
// Self-sufficiency (space settlement phase 6)
// ------------------------------------------------------------
// Closed loops: a water recycler reclaims the water a module's occupants
// breathe and sweat out, feeding the module's electrolysers first, and an
// oxygen reclaimer scrubs CO2 like the scrubber but returns half of it as
// oxygen. Composting into hydroponics nutrient already works in a module's
// greenhouse trays.
//
// Local propellant: a propellant plant cracks water ice into rocket
// propellant, one piece at a time while powered, so a settlement can fuel a
// lander without mainland chemistry. With propellant on hand, a launch pad
// on a settled world can be pointed back at the mainland (lander.dm).
// Reuses existing sprites; no new art.
// ============================================================

// Water reclaimed per occupant per second of power.
#define SPACE_RECYCLE_WATER_PER_SECOND 0.02
#define SPACE_RECYCLER_CAPACITY 200
#define SPACE_RECLAIM_PER_SECOND 0.1
#define SPACE_RECLAIM_OXYGEN_FRACTION 0.5
#define SPACE_PLANT_PROPELLANT_PER_ICE 5
#define SPACE_PLANT_CAPACITY 300
#define SPACE_PLANT_ICE_MAX 100

// ---------------------------------------------------------------- recycling

/obj/structure/life_support/water_recycler
	name = "water recycler"
	desc = "Condenses and filters the water a module's crew breathe and sweat out. It feeds electrolysers in the module first; draw the rest with a container. Cable it."
	powerneeded = 5
	var/water = 0
	var/reclaim_per_second = SPACE_RECYCLE_WATER_PER_SECOND // per occupant
	var/reclaim_capacity = SPACE_RECYCLER_CAPACITY
	// world.time of the settlement now being credited, and the seconds it has credited (credit_seconds).
	var/tmp/credit_settled_at = -1
	var/tmp/credit_used = 0

/obj/structure/life_support/water_recycler/examine(mob/user)
	..()
	pipe_settle()
	to_chat(user, SPAN_NOTICE("Reclaimed water: [round(water, 0.1)]/[reclaim_capacity] units."))

/// Returns the habitat module the recycler stands in, or null.
/obj/structure/life_support/water_recycler/proc/module_core()
	return habitat_core_of(src)

/obj/structure/life_support/water_recycler/work(datum/habitat_ledger/L, seconds)
	// Work can run inside a pipe network's pass (an electrolyser settles its air as water
	// arrives), so the pipe keeps offering what is left rather than dropping the offer.
	. = recycle(seconds)
	pipe_settle(TRUE)

/obj/structure/life_support/water_recycler/proc/recycle(seconds)
	pipe_settle(TRUE)
	var/obj/structure/habitat_core/C = module_core()
	// In a sealed room (compartments.dm) the room's breathers and electrolysers stand in for the module's.
	var/datum/compartment/R = C ? null : compartment_of(src)
	if ((!C && !R) || !has_power())
		return FALSE
	var/occupants = C ? C.breathers() : R.breathers()
	if (occupants > 0)
		water = min(reclaim_capacity, water + occupants * reclaim_per_second * credit_seconds(seconds))
	var/fed = C ? feed_electrolysers(C) : feed_room_electrolysers(R)
	return fed > 0 || occupants > 0

/// Returns how much of seconds earns water. Occupants are counted when the air is read, so one
/// settlement credits at most HABITAT_CATCH_UP_SECONDS, as a module's does; someone revived or
/// arriving in a long-unread room does not earn water for the time nobody breathed there.
/obj/structure/life_support/water_recycler/proc/credit_seconds(seconds)
	if (credit_settled_at != world.time)
		credit_settled_at = world.time
		credit_used = 0
	. = clamp(HABITAT_CATCH_UP_SECONDS - credit_used, 0, seconds)
	credit_used += .

/// Moves recycled water into the electrolysers working on room R. Returns the amount moved.
/obj/structure/life_support/water_recycler/proc/feed_room_electrolysers(datum/compartment/R)
	. = 0
	for (var/obj/structure/life_support/electrolyser/E in R.room_machines())
		var/give = min(water, E.water_max - E.water)
		if (give > 0)
			E.water += give
			water -= give
			. += give

// Tops up the module's electrolysers from the reclaimed water.
/// Moves recycled water into the electrolysers of module C. Returns the amount moved.
/obj/structure/life_support/water_recycler/proc/feed_electrolysers(obj/structure/habitat_core/C)
	if (!C)
		return 0
	. = 0
	for (var/turf/T in C.interior())
		for (var/obj/structure/life_support/electrolyser/E in storey_contents(T, C))
			var/give = min(water, E.water_max - E.water)
			if (give > 0)
				E.water += give
				water -= give
				. += give

/obj/structure/life_support/water_recycler/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/transfer_hose))
		return // the hose couples itself (afterattack)
	pipe_settle()
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents && W.is_open_container())
		var/amount = min(water, W.reagents.maximum_volume - W.reagents.total_volume)
		if (amount <= 0)
			to_chat(user, SPAN_WARNING(water <= 0 ? "\The [src] has no water to give." : "\The [W] is full."))
			return
		W.reagents.add_reagent("water", amount)
		water -= amount
		to_chat(user, SPAN_NOTICE("You draw [round(amount, 0.1)] units of water from \the [src]."))
		return
	return ..()

/obj/structure/life_support/oxygen_reclaimer
	name = "oxygen reclaimer"
	desc = "Scrubs CO2 from the module's air and cracks half of it back into oxygen. Cable it."
	powerneeded = 15
	var/oxygen_fraction = SPACE_RECLAIM_OXYGEN_FRACTION // of the scrubbed CO2

/obj/structure/life_support/oxygen_reclaimer/work(datum/habitat_ledger/L, seconds)
	var/excess = L.co2 - HABITAT_CO2_TARGET_KPA * L.volume
	if (excess <= 0 || !has_power())
		return FALSE
	var/scrubbed = L.scrub_co2(min(excess, SPACE_RECLAIM_PER_SECOND * seconds))
	L.add_gas(scrubbed * oxygen_fraction)
	return TRUE

// ---------------------------------------------------------------- propellant

/obj/structure/reagent_dispensers/propellant_plant
	name = "propellant plant"
	desc = "Splits water ice into hydrogen and oxygen and chills them into rocket propellant. Load ice, cable it, and draw propellant with a container to fill a lander."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "uranium_refinery"
	anchored = TRUE
	not_movable = FALSE
	max_capacity = SPACE_PLANT_CAPACITY
	powerneeded = 30
	var/ice = 0
	// The reagent it makes, and what to call it.
	var/product = "rocket_propellant"
	var/product_name = "Propellant"

/obj/structure/reagent_dispensers/propellant_plant/New()
	..()
	processing_objects |= src

/obj/structure/reagent_dispensers/propellant_plant/Destroy()
	processing_objects -= src
	return ..()

/obj/structure/reagent_dispensers/propellant_plant/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Ice loaded: [ice]/[SPACE_PLANT_ICE_MAX]. [product_name]: [round(reagents ? reagents.get_reagent_amount(product) : 0)]/[max_capacity] units. [powersource ? "It is cabled." : "Run a cable to it to power it."]"))

/// Returns TRUE when the plant is drawing power from its cable.
/obj/structure/reagent_dispensers/propellant_plant/proc/has_power()
	return draw_cable_power()

// Takes ice from a stack; returns how many pieces it took.
/// Loads ice from stack I into the plant. Returns the number of pieces taken.
/obj/structure/reagent_dispensers/propellant_plant/proc/load_ice(obj/item/stack/ore/ice/I)
	if (!istype(I))
		return 0
	var/pieces = min(I.amount, SPACE_PLANT_ICE_MAX - ice)
	if (pieces <= 0)
		return 0
	ice += pieces
	I.use(pieces)
	return pieces

// Gives the plant's power back to the grid while it has nothing to do.
/// Stops the plant drawing power from its power source.
/obj/structure/reagent_dispensers/propellant_plant/proc/release_power()
	if (powersource && powersource.power_consumers[src])
		powersource.update_power(0, 1, src)

// TRUE when whatever else a batch needs besides ice is at hand (methalox.dm).
/// Returns TRUE when the plant has the extra feedstock it needs. Overridden by subtypes.
/obj/structure/reagent_dispensers/propellant_plant/proc/feedstock_ready()
	return TRUE

// Takes what feedstock_ready() found, for one batch.
/// Uses up the plant's extra feedstock for one batch. Does nothing by default.
/obj/structure/reagent_dispensers/propellant_plant/proc/use_feedstock()
	return

// Cracks one piece of ice while powered and with room. Returns TRUE if it did.
/// Turns one piece of ice into propellant if there is room and power. Returns TRUE on success.
/obj/structure/reagent_dispensers/propellant_plant/proc/crack()
	if (ice <= 0 || !reagents || max_capacity - reagents.total_volume < SPACE_PLANT_PROPELLANT_PER_ICE || !feedstock_ready())
		release_power()
		return FALSE
	if (!has_power())
		return FALSE
	ice--
	use_feedstock()
	reagents.add_reagent(product, SPACE_PLANT_PROPELLANT_PER_ICE)
	return TRUE

/obj/structure/reagent_dispensers/propellant_plant/process()
	if (!people_playing())
		release_power()
		return
	crack()

/obj/structure/reagent_dispensers/propellant_plant/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/stack/ore/ice))
		var/pieces = load_ice(W)
		if (pieces <= 0)
			to_chat(user, SPAN_WARNING("\The [src] is full of ice."))
			return
		to_chat(user, SPAN_NOTICE("You load [pieces] piece\s of ice into \the [src] ([ice]/[SPACE_PLANT_ICE_MAX])."))
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("It is already cabled."))
			return
		connect_cable(user, W)
		return
	return ..()

// ---------------------------------------------------------------- pipes
// A water recycler is a pipe source for the water it holds once its own
// module's electrolysers are full, and an electrolyser is a pipe sink, so one
// recycler, an intake or a tank of melted ice can keep several modules
// breathing. The recycler keeps its water as a number; the network draws
// from a holder refilled from it each step, and what the network took is
// settled back into the number before the water is used again.

/obj/structure/life_support/water_recycler
	var/tmp/datum/reagents/pipe_out = null
	var/tmp/pipe_offered = 0
	/// TRUE while a network holds an offer from the pipe, even an empty one, so a refund still counts.
	var/tmp/pipe_open = FALSE

/obj/structure/life_support/water_recycler/persistence_runtime_var(key)
	return key == "pipe_out" || key == "pipe_offered" || key == "pipe_open" || ..()

/// Settles the water pipe output, taking from the recycler what was drawn (or putting back what a
/// network refunded) and clearing the pipe. With reoffer, a pipe that was offering water offers
/// what the recycler holds now, so a network pass still in flight keeps its accounting.
/obj/structure/life_support/water_recycler/proc/pipe_settle(reoffer = FALSE)
	var/was_offering = pipe_open
	if (pipe_out && was_offering)
		var/taken = pipe_offered - pipe_out.get_reagent_amount("water")
		water = clamp(water - taken, 0, reclaim_capacity)
	pipe_offered = 0
	pipe_open = FALSE
	if (pipe_out)
		pipe_out.clear_reagents()
	// The offer stays open while empty too: a refund arriving later is still put back.
	if (reoffer && was_offering && pipe_out)
		if (water > 0)
			pipe_out.add_reagent("water", water)
		pipe_offered = water
		pipe_open = TRUE

/obj/structure/life_support/water_recycler/fluid_supply_tier()
	return anchored ? FLUID_TIER_SOURCE : 0

/obj/structure/life_support/water_recycler/fluid_supplies(id)
	return id == "water"

/obj/structure/life_support/water_recycler/fluid_supply_holder()
	pipe_settle()
	if (!pipe_out)
		pipe_out = new /datum/reagents(reclaim_capacity, src)
	if (water > 0)
		pipe_out.add_reagent("water", water)
	pipe_offered = water
	pipe_open = TRUE
	return pipe_out

/obj/structure/life_support/electrolyser/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/obj/structure/life_support/electrolyser/fluid_demand(id)
	if (!anchored || id != "water")
		return 0
	return max(0, water_max - water)

/obj/structure/life_support/electrolyser/fluid_receive(id, amount, data)
	var/taken = min(amount, fluid_demand(id))
	if (taken <= 0)
		return 0
	// The time before this water arrived ran on what the electrolyser held then.
	settle_owner_air()
	taken = min(amount, fluid_demand(id))
	if (taken <= 0)
		return 0
	water += taken
	return taken

/obj/structure/life_support/water_recycler/hose_fits()
	return anchored

/obj/structure/life_support/water_recycler/hose_kind()
	pipe_settle()
	return (anchored && water > 0) ? "water" : null

/obj/structure/life_support/water_recycler/hose_level(id)
	pipe_settle()
	return (anchored && id == "water") ? water : 0

/obj/structure/life_support/water_recycler/hose_room(id)
	pipe_settle()
	return (anchored && id == "water") ? max(0, reclaim_capacity - water) : 0

/obj/structure/life_support/water_recycler/hose_move(id, amount)
	if (!anchored || id != "water")
		return
	pipe_settle()
	water = clamp(water + amount, 0, reclaim_capacity)
