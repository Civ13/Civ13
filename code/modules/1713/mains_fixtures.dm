// Household fixtures on the water mains and the sewer (docs/mains-fixtures.md).
//
// On settlement maps (where sewers apply) the sink, toilet, urinal, shower and
// bathtub hold only what the water mains bring them:
// - a wet aqueduct piece or water pipe beside the fixture tops it up once a
//   minute with the aqueduct's flow (a header cistern up a storey pays for it),
// - a pumped pipe network fills it like any other pipe sink,
// - or a bucket poured in by hand.
// A river, a well or another sink beside it no longer counts: nothing comes
// out of a tap that no pipe reaches.
//
// What they use goes down the drain beside or under them (sewers.dm). Every
// GREYWATER_PER_LOAD units of washing water is one load for the sewer: it runs
// to an outfall without fouling it, or fills a cesspit or septic tank like a
// flush does, so a house with a bath fills its septic tank faster. A sink or
// urinal with no drain runs out onto the floor; showers and tubs keep their
// floor drain rules (floor_drains.dm).
//
// Off settlement maps nothing changes: the fixtures run as they always did.

#define MAINS_AQUEDUCT_FILL 200
#define MAINS_SINK_CAPACITY 200
#define MAINS_SINK_WASH 5
#define MAINS_SINK_DRINK 10
#define MAINS_TOILET_FLUSH 10
#define MAINS_TOILET_HALF_FLUSH 4
#define MAINS_URINAL_FLUSH 3
#define MAINS_SHOWER_USE 5
// Units a sink or urinal with no drain spills before it puddles the floor.
#define MAINS_SPILL_UNITS 30
// Units of used water that make one load down the sewer.
#define GREYWATER_PER_LOAD 100

/// Returns TRUE when household fixtures take their water from the mains on this map.
/proc/mains_apply()
	return sewers_apply()

/// Returns TRUE when this structure is a household fixture that takes water from the mains and drains to the sewer.
/obj/structure/proc/is_mains_fixture()
	return FALSE

/// Returns TRUE when this fixture draws only on the mains here.
/obj/structure/proc/on_mains()
	return mains_apply() && is_mains_fixture()

// Washing water drained since the last load went down the sewer, or spilt.
/obj/structure/var/greywater = 0

// ---- supply ---------------------------------------------------------------

/// Returns the units of water the fixture holds from the mains.
/obj/structure/proc/mains_water()
	return water_store

/// Returns the most water the fixture holds from the mains.
/obj/structure/proc/mains_capacity()
	return water_capacity

/// Adds amount of mains water, foul when is_foul. Returns the units taken.
/obj/structure/proc/mains_fill(amount, is_foul = FALSE)
	var/taken = max(0, min(amount, mains_capacity() - mains_water()))
	water_store += taken
	return taken

/// Takes amount of mains water. Returns FALSE, taking nothing, when the fixture holds less.
/obj/structure/proc/mains_draw(amount)
	if (!on_mains())
		return !outbreak_no_water(src) // outbreak/utilities.dm
	if (mains_water() < amount)
		return FALSE
	water_store -= amount
	return TRUE

// Called by aqueduct_feed() for what stands beside a wet piece, once a minute.
/// Tops the fixture up from the aqueduct beside it. Returns TRUE when it took water.
/obj/structure/proc/mains_aqueduct_feed(is_foul)
	if (!on_mains())
		return FALSE
	return mains_fill(MAINS_AQUEDUCT_FILL, is_foul) > 0

/// Tells user how the fixture is supplied and drained.
/obj/structure/proc/mains_examine(mob/user)
	if (!on_mains() || !within_reach(src, user, 2))
		return
	to_chat(user, SPAN_NOTICE("It holds [round(mains_water())] of [mains_capacity()] units of water from the mains."))
	if (mains_water() <= 0)
		to_chat(user, SPAN_WARNING("It is dry. Run an aqueduct channel or water pipe beside it, pipe it to a pumped network, or pour water in."))
	if (!length(sewer_entry_pieces(src)))
		to_chat(user, SPAN_WARNING("No drain runs from it. Lay a drain or floor drain beside it to a river, a lake, a cesspit or a septic tank."))

// ---- drainage ---------------------------------------------------------------

// Sends units of used water down the drain beside or under the fixture. With
// no drain, a sink or urinal spills onto the floor when spill is set.
/// Drains units of used water from the fixture to its sewer, or spills it.
/obj/structure/proc/mains_discharge(units, spill = TRUE)
	if (!on_mains() || units <= 0)
		return
	greywater += units
	if (length(sewer_entry_pieces(src)))
		while (greywater >= GREYWATER_PER_LOAD)
			greywater -= GREYWATER_PER_LOAD
			if (!sewer_carry_waste(src, FALSE))
				greywater = 0
				mains_spill(sewer_last_backflow ? "Floodwater gurgles back up \the [src]: the river has risen over its drain." : "\The [src] gurgles and backs up: its drain has nowhere to go.")
				return
		return
	if (!spill)
		greywater = min(greywater, GREYWATER_PER_LOAD)
		return
	if (greywater >= MAINS_SPILL_UNITS)
		greywater = 0
		mains_spill("Water runs out from under \the [src] onto the floor. A drain beside it would take it away.")

/// Puddles the floor under the fixture with message.
/obj/structure/proc/mains_spill(message)
	if (bath_water_puddle(get_turf(src), 1, storey_of(src)) && message)
		visible_message(SPAN_WARNING(message))

// ---- sinks ----------------------------------------------------------------
// A sink keeps its water in `volume` (watercloset.dm). Wells, puddles,
// fountains and taps are not on the mains.

/obj/structure/sink/is_mains_fixture()
	return type == /obj/structure/sink || type == /obj/structure/sink/kitchen

/obj/structure/sink/mains_water()
	return volume

/obj/structure/sink/mains_capacity()
	return MAINS_SINK_CAPACITY

/obj/structure/sink/mains_fill(amount, is_foul = FALSE)
	var/taken = max(0, min(amount, MAINS_SINK_CAPACITY - volume))
	volume += taken
	if (taken > 0)
		dirty = is_foul
		update_icon()
	return taken

/obj/structure/sink/mains_draw(amount)
	if (!on_mains())
		return TRUE
	if (volume < amount)
		return FALSE
	volume -= amount
	return TRUE

// Uses amount of the sink's water for a wash or a drink, then drains it.
/// Takes amount of water for a use of the sink and sends it down the drain.
/obj/structure/sink/proc/mains_sink_use(amount)
	if (!on_mains())
		outbreak_drawn(amount) // outbreak/utilities.dm
		return
	volume = max(0, volume - amount)
	mains_discharge(amount)

/// Uses the water for washing hands or an item at the sink.
/obj/structure/sink/proc/mains_sink_wash()
	mains_sink_use(MAINS_SINK_WASH)

/// Uses the water for a drink from the sink.
/obj/structure/sink/proc/mains_sink_drink()
	mains_sink_use(MAINS_SINK_DRINK)

/obj/structure/sink/aqueduct_joins()
	return on_mains()

/obj/structure/sink/fluid_demand_tier()
	if (anchored && on_mains())
		return FLUID_TIER_SINK
	return ..()

// Germs an intake drew from a dirty river come down the pipe with the water,
// unless a chlorinator on the network kills them (water_treatment.dm).
/obj/structure/sink/fluid_demand(id)
	if (anchored && on_mains())
		if (id == "water")
			return max(0, MAINS_SINK_CAPACITY - volume)
		if (id == "cholera")
			return volume > 0 ? 1 : 0
	return ..()

/obj/structure/sink/fluid_receive(id, amount, data)
	if (!on_mains())
		return ..()
	if (id == "cholera")
		var/taken = min(amount, fluid_demand(id))
		if (taken > 0)
			dirty = TRUE
		return taken
	if (id != "water")
		return ..()
	// Fresh water into an empty basin starts it clean; germs that come with it say otherwise.
	return mains_fill(amount, volume <= 0 ? FALSE : dirty)

/obj/structure/sink/examine(mob/user, distance = -1)
	. = ..()
	if (.)
		mains_examine(user)
		outbreak_tap_words(user)

// ---- toilets and urinals -------------------------------------------------------

/obj/structure/toilet
	water_capacity = 30
	water_per_use = MAINS_TOILET_FLUSH

// Pits keep their waste in the ground; a grate drops it straight down.
/obj/structure/toilet/pit_latrine
	water_capacity = 0
	water_per_use = 0
/obj/structure/toilet/outhouse
	water_capacity = 0
	water_per_use = 0

/obj/structure/toilet/is_mains_fixture()
	return water_capacity > 0 && is_plumbed()

/obj/structure/toilet/aqueduct_joins()
	return on_mains()

// A plumbed toilet that a person has urinated in takes a half flush.
/// Half flushes the toilet after urine_units of urine, if it has the water.
/obj/structure/toilet/proc/mains_half_flush(urine_units)
	if (!on_mains() || !mains_draw(MAINS_TOILET_HALF_FLUSH))
		return
	mains_discharge(MAINS_TOILET_HALF_FLUSH + urine_units, FALSE)

/obj/structure/urinal
	water_capacity = 12
	water_per_use = MAINS_URINAL_FLUSH

/obj/structure/urinal/is_mains_fixture()
	return water_capacity > 0

/obj/structure/urinal/aqueduct_joins()
	return on_mains()

// Flushes after urine_units of urine. With no drain it runs onto the floor.
/// Takes urine_units of urine down the urinal and flushes it if it has water.
/obj/structure/urinal/proc/urinal_used(urine_units)
	if (!on_mains())
		return
	var/flush = mains_draw(MAINS_URINAL_FLUSH) ? MAINS_URINAL_FLUSH : 0
	if (length(sewer_entry_pieces(src)))
		mains_discharge(urine_units + flush, FALSE)
		return
	var/turf/T = get_turf(src)
	if (T && !(storey_locate(/obj/effect/decal/cleanable/urine, T, src)))
		new /obj/effect/decal/cleanable/urine(T)
		visible_message(SPAN_WARNING("It runs out of \the [src] onto the floor. A drain beside it would take it away."))

/obj/structure/urinal/examine(mob/user, distance = -1)
	. = ..()
	if (.)
		mains_examine(user)

// ---- showers and tubs ------------------------------------------------------

/obj/structure/shower/is_mains_fixture()
	return water_capacity > 0

/obj/structure/shower/aqueduct_joins()
	return on_mains()

// A shower on the mains runs only while it has water, MAINS_SHOWER_USE each
// tick; a tub still takes a tubful when it fills (bathtubs.dm).
/// Returns TRUE when the shower may be turned on by user, taking the water it needs.
/obj/structure/shower/proc/shower_start_water(mob/user)
	if (outbreak_no_water(src)) // outbreak/utilities.dm
		to_chat(user, SPAN_WARNING("Nothing comes out of \the [src]."))
		return FALSE
	if (!on_mains() || istype(src, /obj/structure/shower/bathtub))
		return station_take_water(user)
	if (water_store < MAINS_SHOWER_USE)
		to_chat(user, SPAN_WARNING("Nothing comes out of \the [src]. Run an aqueduct channel or water pipe beside it, pipe it to a pumped network, or pour water in."))
		return FALSE
	return TRUE

// Called by the shower's process() while it runs. FALSE when it ran dry and stopped.
/// Uses this tick's water for a running shower on the mains. Returns FALSE when it ran dry.
/obj/structure/shower/proc/shower_mains_tick()
	if (!on_mains() || istype(src, /obj/structure/shower/bathtub))
		return TRUE
	if (water_store < MAINS_SHOWER_USE)
		on = FALSE
		update_icon()
		visible_message(SPAN_WARNING("\The [src] sputters and runs dry."))
		bath_water_turned_off()
		return FALSE
	water_store -= MAINS_SHOWER_USE
	mains_discharge(MAINS_SHOWER_USE, FALSE)
	return TRUE

#undef MAINS_AQUEDUCT_FILL
#undef MAINS_SINK_CAPACITY
#undef MAINS_SINK_WASH
#undef MAINS_SINK_DRINK
#undef MAINS_TOILET_FLUSH
#undef MAINS_TOILET_HALF_FLUSH
#undef MAINS_URINAL_FLUSH
#undef MAINS_SHOWER_USE
#undef MAINS_SPILL_UNITS
#undef GREYWATER_PER_LOAD
