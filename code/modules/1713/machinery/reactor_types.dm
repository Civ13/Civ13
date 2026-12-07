// Gas-cooled and heavy water reactors (PR 5 of the nuclear and steam power
// plan). Both burn natural uranium and refuel while running, one channel at a
// time, like the graphite pile, but at power-station size:
//
// - The gas-cooled graphite reactor (1956) blows carbon dioxide through its
//   core to the boilers beside it. Its gas circulators need grid power: with
//   them stopped, only a little heat leaves the core by itself.
// - The heavy water reactor (1962) needs its calandria filled with heavy water
//   from a heavy water plant before it can run at all; with less, it runs at
//   that share of its power.
//
// The shared core, fuel handling and meltdown live in reactors.dm.

#define HEAVY_WATER_FILL 10 // drums a heavy water reactor's calandria holds
#define HEAVY_WATER_SECONDS 600 // seconds of powered running per drum made
#define HEAVY_WATER_STORE 4 // drums a plant keeps before it stops

//////////////////////////////////////////////////////////////////////////////
// Gas-cooled graphite reactor (1956)

/obj/structure/reactor_core/gas_cooled
	name = "gas-cooled reactor"
	desc = "A steel pressure vessel full of graphite and natural uranium in finned magnesium-alloy cans, inside a thick concrete shield. Carbon dioxide blown through the core carries its heat to the boilers beside it; the gas circulators need grid power. A refuelling machine on the charge face swaps one channel at a time while it runs, pushing the spent element into a spent fuel pool beside it."
	icon_state = "magnox_reactor"
	base_state = "magnox_reactor"
	rated_heat = 400
	slots = 8
	fuel_type = /obj/item/reactor_fuel_element/magnox
	online_refuel = TRUE
	air_cooling = 20 // natural circulation with the blowers stopped
	powerneeded = 40
	var/tmp/circulating = FALSE

/obj/structure/reactor_core/gas_cooled/persistence_runtime_var(key)
	return key == "circulating" || ..()

/obj/structure/reactor_core/gas_cooled/own_cooling()
	circulating = powersource && draw_cable_power()
	return air_cooling

/// With the gas circulators stopped, no gas carries heat to the boilers.
/obj/structure/reactor_core/gas_cooled/heat_sinks()
	if (!circulating)
		return list()
	return ..()

/obj/structure/reactor_core/gas_cooled/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/reactor_core/gas_cooled/examine(mob/user, distance)
	..(user, distance)
	if (!melted)
		to_chat(user, circulating ? SPAN_NOTICE("The gas circulators are running.") : SPAN_WARNING("The gas circulators are stopped[powersource ? "" : ": cable it to the grid"]. Its heat cannot reach the boilers."))

//////////////////////////////////////////////////////////////////////////////
// Heavy water reactor (1962)

/obj/structure/reactor_core/heavy_water
	name = "heavy water reactor"
	desc = "A horizontal steel calandria filled with heavy water and threaded with pressure tubes of natural uranium fuel bundles, in a concrete vault. Heavy water slows the neutrons, so it needs no enriched fuel, but it will not run until the calandria is filled. Set boilers against it to take its heat. A fuelling machine changes bundles while it runs."
	icon_state = "candu_reactor"
	base_state = "candu_reactor"
	rated_heat = 600
	slots = 12
	fuel_type = /obj/item/reactor_fuel_element/candu
	online_refuel = TRUE
	air_cooling = 30 // the moderator's own cooling loop
	var/heavy_water = 0 // drums in the calandria

/obj/structure/reactor_core/heavy_water/after_load()
	. = ..()
	heavy_water = clamp(heavy_water, 0, HEAVY_WATER_FILL)

/obj/structure/reactor_core/heavy_water/target_power()
	return ..() * heavy_water / HEAVY_WATER_FILL

/obj/structure/reactor_core/heavy_water/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/heavy_water_drum))
		if (melted)
			to_chat(user, SPAN_WARNING("The core is ruined."))
			return
		if (heavy_water >= HEAVY_WATER_FILL)
			to_chat(user, SPAN_WARNING("The calandria is full."))
			return
		if (!do_after(user, 30, src) || heavy_water >= HEAVY_WATER_FILL)
			return
		heavy_water++
		qdel(W)
		user.visible_message(SPAN_NOTICE("[user] pumps a drum of heavy water into \the [src]."), SPAN_NOTICE("You pump the drum into the calandria: [heavy_water] of [HEAVY_WATER_FILL]."))
		return
	return ..()

/obj/structure/reactor_core/heavy_water/examine(mob/user, distance)
	..(user, distance)
	if (!melted)
		to_chat(user, SPAN_NOTICE("Calandria: [heavy_water] of [HEAVY_WATER_FILL] drums of heavy water[heavy_water < HEAVY_WATER_FILL ? "; it runs at that share of its power" : ""]."))

//////////////////////////////////////////////////////////////////////////////
// Fuel

/obj/item/reactor_fuel_element/magnox
	name = "magnox fuel element"
	desc = "A rod of natural uranium metal in a finned magnesium-alloy can, for a gas-cooled reactor."
	icon_state = "magnox_element"
	base_state = "magnox_element"
	life = 2419200 // four weeks of full power per channel
	fuel_left = 2419200

/obj/item/reactor_fuel_element/candu
	name = "heavy water reactor fuel bundle"
	desc = "A short bundle of zirconium-clad natural uranium oxide rods, for a heavy water reactor."
	icon_state = "candu_bundle"
	base_state = "candu_bundle"
	life = 864000 // ten days of full power per bundle
	fuel_left = 864000

//////////////////////////////////////////////////////////////////////////////
// Heavy water

/obj/item/heavy_water_drum
	name = "drum of heavy water"
	desc = "A sealed steel drum of heavy water: water whose hydrogen is the heavier deuterium. It looks, and tastes, like water. A heavy water reactor needs ten of them."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "heavy_water"
	w_class = ITEM_SIZE_LARGE
	flammable = FALSE

/obj/structure/heavy_water_plant
	name = "heavy water plant"
	desc = "Tall exchange towers that strip the rare heavy water out of ordinary water, a little at a time. It needs open water beside it and grid power, and makes a drum every ten minutes it runs."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "heavy_water_plant"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 30
	var/progress = 0 // seconds of running toward the next drum
	var/stored = 0 // drums made and waiting
	var/tmp/last_run = 0
	var/tmp/running = FALSE

/obj/structure/heavy_water_plant/New()
	..()
	last_run = world.time
	processing_objects |= src

/obj/structure/heavy_water_plant/Destroy()
	processing_objects -= src
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/heavy_water_plant/persistence_runtime_var(key)
	return (key in list("last_run", "running", "powered")) || ..()

/obj/structure/heavy_water_plant/after_load()
	. = ..()
	progress = clamp(progress, 0, HEAVY_WATER_SECONDS)
	stored = clamp(stored, 0, HEAVY_WATER_STORE)
	last_run = world.time
	processing_objects |= src
	update_icon()

/// Returns the open water tile beside the plant, if any.
/obj/structure/heavy_water_plant/proc/feed_water()
	for (var/d in cardinal)
		var/turf/floor/beach/water/W = get_step(src, d)
		if (istype(W) && !istype(W, /turf/floor/beach/water/ice))
			return W
	return null

/// Returns TRUE when the plant can run now.
/obj/structure/heavy_water_plant/proc/can_run()
	return anchored && stored < HEAVY_WATER_STORE && feed_water() && draw_cable_power()

/// Settles seconds of running.
/obj/structure/heavy_water_plant/proc/settle(seconds)
	running = can_run()
	if (!running || seconds <= 0)
		return
	progress += seconds
	if (progress >= HEAVY_WATER_SECONDS)
		progress -= HEAVY_WATER_SECONDS
		stored++

/obj/structure/heavy_water_plant/process()
	var/seconds = min(5, (world.time - last_run) / 10)
	last_run = world.time
	var/was = running
	settle(seconds)
	if (was != running)
		update_icon()

/obj/structure/heavy_water_plant/update_icon()
	icon_state = running ? "heavy_water_plant_on" : "heavy_water_plant"

/obj/structure/heavy_water_plant/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("[stored] drum\s of heavy water ready, of [HEAVY_WATER_STORE]. The next is [round(100 * progress / HEAVY_WATER_SECONDS)]% done."))
	if (!running)
		var/reason = !anchored ? "fasten it down" : stored >= HEAVY_WATER_STORE ? "take out the drums" : !feed_water() ? "build it beside open water" : "cable it to a powered grid"
		to_chat(user, SPAN_WARNING("It is stopped: [reason]."))

/obj/structure/heavy_water_plant/attack_hand(mob/user)
	if (stored <= 0)
		to_chat(user, SPAN_WARNING("No drum is ready yet."))
		return
	stored--
	var/obj/item/heavy_water_drum/D = new(get_turf(src))
	user.put_in_hands(D)
	to_chat(user, SPAN_NOTICE("You roll out a drum of heavy water."))

/obj/structure/heavy_water_plant/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		timed_toggle_anchor(user)
		return
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

#undef HEAVY_WATER_FILL
#undef HEAVY_WATER_SECONDS
#undef HEAVY_WATER_STORE
