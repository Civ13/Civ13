// ============================================================
// Automated shipboard plumbing & electric seawater desalination
// (PR #10906 backlog item 6)
// ------------------------------------------------------------
// Late-era electric evaporator / reverse-osmosis desalinator
// (/obj/structure/sea_desalinator) + moving-craft plumbing hooks:
//
// - Cabled to a shipboard (or coastal) power grid (powerneeded = 8) behind
//   a flood-short circuit breaker (hull_electrics.dm).
// - Draws raw seawater either directly through a hull sea-chest when bolted
//   aboard a floating craft (or standing beside open water), or from an
//   upstream fluid_pipe intake network.
// - Strips dissolved salt ("sodiumchloride") and waterborne germs ("cholera"),
//   storing up to DESAL_CLEAN_CAPACITY units of pure potable "water" and
//   pumping it directly into connected shipboard fluid_pipe runs (holding
//   tanks, water towers, piped barrels, galley taps, piped showers, and
//   multi-storey risers via floor sleeves) without needing an extra pump.
// - Releases cable power automatically when switched off, dry or topped up
//   with no downstream demand.
// - Preserves on-hull fluid pipe topology and piped-barrel couplings while a
//   commissioned ship translates or comes about, while cleanly severing
//   dockside shore-pipe connections upon departure.
// ============================================================

#define DESAL_RAW_CAPACITY 120
#define DESAL_CLEAN_CAPACITY 250
#define DESAL_MAKE_RATE 15
#define DESAL_PUSH_RATE 20
#define DESAL_SALT_PAN_MAX 40

var/global/list/sea_desalinators = list()

/obj/structure/sea_desalinator
	name = "electric seawater desalinator"
	desc = "A cabled marine reverse-osmosis and flash-evaporator unit with a sea-chest intake and booster pump. Draws seawater from under the hull or an intake pipe and feeds fresh drinking water into the ship's pipes."
	icon = 'icons/obj/water_treatment.dmi'
	icon_state = "chlorinator"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 8
	var/switched_on = TRUE
	// Potable fresh water ready to feed downstream pipes or hand containers.
	var/fresh_water = 0
	// Dry salt accumulated when run from piped brine ashore with no sea overboard discharge.
	var/salt_pan = 0
	// Internal potable water holder exposed to standard fluid_network steps.
	var/tmp/datum/reagents/clean_holder = null

/obj/structure/sea_desalinator/New()
	..()
	create_reagents(DESAL_RAW_CAPACITY)
	clean_holder = new /datum/reagents(DESAL_CLEAN_CAPACITY)
	clean_holder.my_atom = src
	sync_clean_holder()
	sea_desalinators |= src
	fluid_mark_dirty()
	update_icon()

/obj/structure/sea_desalinator/Destroy()
	sea_desalinators -= src
	desal_release_power()
	if (clean_holder)
		qdel(clean_holder)
		clean_holder = null
	fluid_mark_dirty()
	return ..()

/obj/structure/sea_desalinator/persistence_runtime_var(key)
	if (key == "powered" || key == "clean_holder")
		return TRUE
	return ..()

/obj/structure/sea_desalinator/after_load()
	. = ..()
	powered = FALSE
	if (!clean_holder)
		clean_holder = new /datum/reagents(DESAL_CLEAN_CAPACITY)
		clean_holder.my_atom = src
	sync_clean_holder()
	sea_desalinators |= src
	fluid_mark_dirty()
	update_icon()

/// Keeps clean_holder synchronized with durable fresh_water quantity.
/obj/structure/sea_desalinator/proc/sync_clean_holder()
	if (!clean_holder)
		return
	fresh_water = clamp(fresh_water, 0, DESAL_CLEAN_CAPACITY)
	var/cur = clean_holder.get_reagent_amount("water")
	if (abs(cur - fresh_water) > 0.001)
		clean_holder.clear_reagents()
		if (fresh_water > 0)
			clean_holder.add_reagent("water", fresh_water)

/// Pulls durable fresh_water back from clean_holder after standard fluid_network transfers.
/obj/structure/sea_desalinator/proc/pull_clean_holder()
	if (!clean_holder)
		return
	fresh_water = clamp(clean_holder.get_reagent_amount("water"), 0, DESAL_CLEAN_CAPACITY)

/// Releases reserved cable power when idle, tripped, unbolted or topped up.
/obj/structure/sea_desalinator/proc/desal_release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	powered = FALSE
	update_icon()

/obj/structure/sea_desalinator/update_icon()
	icon_state = (switched_on && powered && !breaker_tripped) ? "chlorinator_on" : "chlorinator"

/obj/structure/sea_desalinator/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous != storey_fitting)
		fluid_mark_dirty()

/// Locates an open water turf available via hull sea-chest (under the ship) or adjacent shoreline.
/obj/structure/sea_desalinator/proc/sea_chest_water_turf()
	if (!anchored || !isturf(loc))
		return null
	var/turf/here = get_turf(src)
	// Aboard a commissioned hull afloat: her sea-chest draws from the water under her keel.
	var/datum/craft/C = craft_at(here)
	if (C && C.body && C.body.placed())
		if (is_liquid_water(here))
			return here
		for (var/turf/T in C.body.cells())
			if (is_liquid_water(T))
				return T
	// Coastal or dockside installation standing directly beside open water.
	for (var/d in cardinal)
		var/turf/W = get_step(here, d)
		if (is_liquid_water(W))
			return W
	return null

/// Fills the raw feed chamber from the sea-chest when open water is available.
/obj/structure/sea_desalinator/proc/draw_sea_chest(max_draw = DESAL_MAKE_RATE)
	if (!reagents)
		return 0
	var/room = min(max_draw, reagents.get_free_space())
	if (room <= 0)
		return 0
	var/turf/floor/beach/water/W = sea_chest_water_turf()
	if (!istype(W))
		return 0
	// Irradiated water is rejected by the sea-chest strainer to avoid contaminating potable tanks.
	if (W.radiation > 0)
		return 0
	var/salt = W.salty ? room * 0.04 : 0
	var/water_part = max(0, room - salt)
	if (water_part <= 0)
		return 0
	reagents.add_reagent("water", water_part)
	if (salt > 0)
		reagents.add_reagent("sodiumchloride", salt)
	return water_part

/// Returns TRUE when any connected downstream member on the attached fluid network currently demands potable water.
/obj/structure/sea_desalinator/proc/downstream_wants_water()
	var/datum/fluid_network/N = fluid_network_of(src)
	if (!N)
		return FALSE
	for (var/obj/D in N.members)
		if (D == src || !N.member_ok(D))
			continue
		var/tier = D.fluid_demand_tier()
		if (tier >= FLUID_TIER_BUFFER && D.fluid_demand("water") > 0.01)
			return TRUE
	return FALSE

/// Runs one desalination & power-management cycle during factory_fluids_step().
/obj/structure/sea_desalinator/proc/desal_step()
	pull_clean_holder()
	if (!switched_on || !anchored || !isturf(loc))
		if (powered)
			desal_release_power()
		return
	if (!hull_breaker_closed())
		if (powered)
			desal_release_power()
		return

	var/sea_turf = sea_chest_water_turf()
	var/raw_water = reagents ? reagents.get_reagent_amount("water") : 0
	var/need_make = (fresh_water < DESAL_CLEAN_CAPACITY - 0.01) && (raw_water > 0.01 || sea_turf)
	var/need_push = (fresh_water > 0.01) && downstream_wants_water()

	// Idle power conservation: release cable load when full and nothing downstream wants water, or when dry with nothing to pump.
	if (!need_make && !need_push)
		if (powered)
			desal_release_power()
		return

	var/was_powered = powered
	powered = draw_cable_power() ? TRUE : FALSE
	update_icon()
	if (!powered)
		return
	if (!was_powered)
		var/datum/fluid_network/N = fluid_network_of(src)
		if (N)
			N.idle_steps = 0

	if (need_make)
		if (raw_water < DESAL_MAKE_RATE && sea_turf)
			draw_sea_chest(DESAL_MAKE_RATE - raw_water)
		raw_water = reagents ? reagents.get_reagent_amount("water") : 0
		var/room_clean = DESAL_CLEAN_CAPACITY - fresh_water
		var/process_amt = min(DESAL_MAKE_RATE, raw_water, room_clean)
		if (process_amt > 0)
			reagents.remove_reagent("water", process_amt)
			// Strip proportional dissolved salt and kill any cholera in the evaporated/RO-permeated batch.
			var/raw_salt = reagents.get_reagent_amount("sodiumchloride")
			if (raw_salt > 0)
				var/strip_salt = min(raw_salt, max(process_amt * 0.08, raw_salt * (process_amt / max(process_amt, raw_water))))
				reagents.remove_reagent("sodiumchloride", strip_salt)
				// Overboard brine discharge when afloat or coastal; otherwise crystallize in the salt trap.
				if (!sea_turf)
					salt_pan = min(DESAL_SALT_PAN_MAX, salt_pan + strip_salt)
			var/raw_germs = reagents.get_reagent_amount("cholera")
			if (raw_germs > 0)
				reagents.remove_reagent("cholera", raw_germs)
			fresh_water = min(DESAL_CLEAN_CAPACITY, fresh_water + process_amt)
			sync_clean_holder()
			var/datum/fluid_network/N2 = fluid_network_of(src)
			if (N2)
				N2.idle_steps = 0

/// Steps all live electric seawater desalinators once per fluid tick.
/proc/sea_desalinators_step()
	for (var/obj/structure/sea_desalinator/D in sea_desalinators.Copy())
		if (QDELETED(D))
			sea_desalinators -= D
			continue
		D.desal_step()

/// Actively pushes potable water from powered desalinators into sinks and holding tanks on the network, even without a separate fluid_pump.
/datum/fluid_network/proc/desalinator_network_step()
	. = 0
	for (var/obj/structure/sea_desalinator/S in members)
		if (!member_ok(S) || !S.anchored || !S.switched_on || !S.powered || S.breaker_tripped)
			continue
		S.pull_clean_holder()
		var/budget = min(DESAL_PUSH_RATE, S.fresh_water)
		if (budget <= 0)
			continue
		// Feed direct sinks (taps, showers, cisterns) first, then buffer holding tanks / water towers.
		for (var/tier in list(FLUID_TIER_SINK, FLUID_TIER_BUFFER))
			if (budget <= 0)
				break
			for (var/obj/D in members)
				if (budget <= 0)
					break
				if (D == S || !member_ok(D) || D.fluid_demand_tier() != tier)
					continue
				var/want = min(budget, D.fluid_demand("water"))
				if (want <= 0)
					continue
				S.fresh_water = max(0, S.fresh_water - want)
				var/taken = D.fluid_receive("water", want, null)
				if (taken < want)
					S.fresh_water = min(DESAL_CLEAN_CAPACITY, S.fresh_water + (want - taken))
				budget -= taken
				. += taken
		S.sync_clean_holder()

// ---- Fluid-network member interface (factory_pipes.dm) ---------------------

/obj/structure/sea_desalinator/fluid_supply_tier()
	return anchored ? FLUID_TIER_SOURCE : 0

/obj/structure/sea_desalinator/fluid_supply_holder()
	if (!anchored || !clean_holder)
		return null
	return clean_holder

/obj/structure/sea_desalinator/fluid_supplies(id)
	return id == "water"

/obj/structure/sea_desalinator/fluid_demand_tier()
	return (anchored && switched_on) ? FLUID_TIER_BUFFER : 0

/obj/structure/sea_desalinator/fluid_demand(id)
	if (!anchored || !switched_on || !reagents)
		return 0
	if (id != "water" && id != "sodiumchloride" && id != "cholera")
		return 0
	if (fresh_water >= DESAL_CLEAN_CAPACITY)
		return 0
	return reagents.get_free_space()

/obj/structure/sea_desalinator/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	return fluid_add_to(reagents, id, amount, data)

// ---- Player interaction ----------------------------------------------------

/obj/structure/sea_desalinator/examine(mob/user, distance)
	..(user, distance)
	pull_clean_holder()
	var/breaker = hull_breaker_text()
	if (breaker)
		to_chat(user, SPAN_WARNING(breaker))
	var/turf/W = sea_chest_water_turf()
	to_chat(user, SPAN_NOTICE("It is switched [switched_on ? "on" : "off"][switched_on ? (powered ? " and running" : " (standing by or awaiting power)") : ""]. Potable tank: [round(fresh_water, 0.1)]/[DESAL_CLEAN_CAPACITY]u[W ? ", sea-chest open to water" : ", awaiting piped intake"]."))
	if (salt_pan >= 1)
		to_chat(user, SPAN_NOTICE("Its brine trap holds [round(salt_pan, 0.1)]u of sea salt."))

/obj/structure/sea_desalinator/attack_hand(mob/user)
	if (breaker_tripped)
		var/why = hull_breaker_reset(user)
		if (why)
			to_chat(user, SPAN_WARNING(why))
		update_icon()
		return
	switched_on = !switched_on
	if (!switched_on)
		desal_release_power()
	else
		var/datum/fluid_network/N = fluid_network_of(src)
		if (N)
			N.idle_steps = 0
	update_icon()
	to_chat(user, SPAN_NOTICE("You switch \the [src] [switched_on ? "on" : "off"]."))

/obj/structure/sea_desalinator/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return TRUE
	if (is_tool(W, TOOL_WRENCH))
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		anchored = !anchored
		if (!anchored)
			desal_release_power()
		fluid_mark_dirty()
		to_chat(user, SPAN_NOTICE("You [anchored ? "bolt \the [src] fast and open its sea-chest coupling" : "unbolt \the [src] and shut its sea-chest"]."))
		return TRUE
	var/obj/item/weapon/reagent_containers/C = W
	if (istype(C) && C.is_open_container() && C.reagents)
		pull_clean_holder()
		var/room = C.reagents.get_free_space()
		if (room <= 0)
			to_chat(user, SPAN_WARNING("\The [C] is already full."))
			return TRUE
		if (fresh_water >= 0.5)
			var/take = min(fresh_water, min(room, C.amount_per_transfer_from_this || room))
			fresh_water -= take
			sync_clean_holder()
			C.reagents.add_reagent("water", take)
			to_chat(user, SPAN_NOTICE("You draw [round(take, 0.1)]u of fresh drinking water from \the [src] into \the [C]."))
			return TRUE
		if (salt_pan >= 1)
			var/take_salt = min(salt_pan, room)
			salt_pan -= take_salt
			C.reagents.add_reagent("sodiumchloride", take_salt)
			to_chat(user, SPAN_NOTICE("You scoop [round(take_salt, 0.1)]u of dry sea salt from \the [src]'s brine trap into \the [C]."))
			return TRUE
		to_chat(user, SPAN_WARNING("\The [src] holds no fresh water yet."))
		return TRUE
	return ..()

// ---- Moving-hull plumbing continuity (rigid_move.dm) -----------------------

/obj/structure/fluid_pipe/craft_carried(list/aboard)
	// Mark networks dirty immediately when a ship steps so dockside shore-pipe links sever at once without waiting 60s for fluid_audit_changed().
	fluid_mark_dirty()

/obj/structure/fluid_pump/craft_carried(list/aboard)
	if (powersource && !aboard[powersource])
		pump_stop()
	fluid_mark_dirty()

/obj/structure/fluid_tank/craft_carried(list/aboard)
	fluid_mark_dirty()

/obj/structure/fluid_intake/craft_carried(list/aboard)
	fluid_mark_dirty()

/obj/structure/water_tap/craft_carried(list/aboard)
	fluid_mark_dirty()
	fluid_inlet_refresh()

/obj/structure/shower/piped/craft_carried(list/aboard)
	fluid_mark_dirty()

/obj/structure/water_chlorinator/craft_carried(list/aboard)
	fluid_mark_dirty()

/obj/structure/sea_desalinator/craft_carried(list/aboard)
	if (powersource && !aboard[powersource])
		desal_release_power()
	fluid_mark_dirty()

/obj/item/weapon/reagent_containers/glass/barrel/modern/craft_carried(list/aboard)
	if (!pipe_connected)
		return
	var/obj/structure/fluid_pipe/fitting = pipe_beside()
	if (!fitting || !aboard[fitting])
		pipe_disconnect()
	else
		pipe_fitting_direction = get_dir(loc, fitting.loc)
		fluid_mark_dirty()

/obj/item/weapon/reagent_containers/glass/barrel/modern/craft_turned(datum/craft/C, angle)
	..()
	if (pipe_connected && angle && pipe_fitting_direction)
		pipe_fitting_direction = turn(pipe_fitting_direction, angle)
		fluid_mark_dirty()

#undef DESAL_RAW_CAPACITY
#undef DESAL_CLEAN_CAPACITY
#undef DESAL_MAKE_RATE
#undef DESAL_PUSH_RATE
#undef DESAL_SALT_PAN_MAX
