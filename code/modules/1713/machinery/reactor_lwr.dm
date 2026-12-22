// Light water reactors and uranium enrichment (PR 6 of the nuclear and steam
// power plan).
//
// Ordinary water cannot moderate natural uranium, so the light water reactor
// burns enriched fuel: yellowcake is converted to uranium hexafluoride at a
// conversion plant, spun up to reactor grade in a centrifuge cascade, and
// pressed into fuel assemblies at the fuel fabrication bench. The cascade
// enriches to reactor grade and no further.
//
// The reactor gives 1000 kW of heat to a steam generator beside it. It is
// refuelled only while shut down: each assembly lasts three fuel cycles of
// three months, so an outage replaces about a third of the core. If its steam
// generators boil dry the core heats up; with its residual heat pumps
// unpowered as well, it melts down, bursting its vessel and scattering debris
// further than smaller reactors.

#define CONVERSION_SECONDS 10 // deciseconds x 10 a bag of yellowcake takes to convert
#define CASCADE_FEED_PER_BATCH 2 // hexafluoride cylinders per measure of enriched uranium
#define CASCADE_SECONDS 300 // seconds of running per measure
#define CASCADE_HOLD 6 // cylinders a cascade holds

//////////////////////////////////////////////////////////////////////////////
// Light water reactor (1969)

/obj/structure/reactor_core/light_water
	name = "light water reactor"
	desc = "A thick steel pressure vessel of enriched uranium fuel assemblies under pressurised water, inside a domed concrete containment. Its heat goes to the steam generators beside it; keep their water up. It is refuelled only while shut down and cooled: an outage replaces about a third of the core."
	icon_state = "lwr_reactor"
	base_state = "lwr_reactor"
	rated_heat = 1000
	slots = 9
	fuel_type = /obj/item/reactor_fuel_element/light_water
	online_refuel = FALSE
	air_cooling = 10
	air_cooling_powered = 60 // residual heat removal pumps
	powerneeded = 20
	meltdown_reach = 4
	meltdown_blast = TRUE

/obj/structure/reactor_core/light_water/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/reactor_core/light_water/examine(mob/user, distance)
	..(user, distance)
	if (!melted && !powersource)
		to_chat(user, SPAN_NOTICE("Cable it to the grid to run its residual heat removal pumps."))

/obj/item/reactor_fuel_element/light_water
	name = "light water reactor fuel assembly"
	desc = "A long square bundle of zircaloy rods packed with enriched uranium oxide pellets, for a light water reactor."
	icon_state = "lwr_assembly"
	base_state = "lwr_assembly"
	w_class = ITEM_SIZE_LARGE
	life = 23328000 // three cycles of three months at full power
	fuel_left = 23328000

/obj/item/reactor_fuel_element/light_water/initial_cooling()
	return 7200

//////////////////////////////////////////////////////////////////////////////
// Steam generator: the big boiler a light water reactor heats.

/obj/structure/steam_boiler/steam_generator
	name = "steam generator"
	desc = "A tall steel vessel packed with thousands of tubes. Hot water from a reactor beside it boils its feedwater into a great flow of steam. Its feedwater is treated, so it scales slowly, but it boils off fast: keep its water up and a condenser on its steam line."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "steam_generator"
	base_state = "steam_generator"
	water_max = 1500
	steam_max = 4000
	heat_max = 1100
	efficiency = 1.8
	scale_rate = 0.05

/obj/structure/steam_boiler/steam_generator/update_icon()
	icon_state = (!cracked && last_heat > 0 && water > 0) ? "[base_state]_on" : base_state

//////////////////////////////////////////////////////////////////////////////
// Enrichment

/obj/item/uf6_cylinder
	name = "uranium hexafluoride cylinder"
	desc = "A steel cylinder of uranium hexafluoride, ready to feed a centrifuge cascade."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "uf6_cylinder"
	w_class = ITEM_SIZE_LARGE
	flammable = FALSE

/obj/item/stack/enriched_uranium
	name = "enriched uranium oxide"
	desc = "Uranium oxide enriched to reactor grade, a few per cent of the light isotope: enough for a light water reactor and far too little for anything else."
	singular_name = "measure of enriched uranium oxide"
	icon = 'icons/obj/reactors.dmi'
	icon_state = "enriched_uranium"
	amount = 1
	max_amount = 20
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE

/obj/structure/conversion_plant
	name = "conversion plant"
	desc = "A fluorination reactor and cold traps. It turns each bag of yellowcake into a cylinder of uranium hexafluoride for a centrifuge cascade. It needs grid power."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "conversion_plant"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 20
	var/tmp/working = FALSE

/obj/structure/conversion_plant/persistence_runtime_var(key)
	return (key in list("working", "powered")) || ..()

/obj/structure/conversion_plant/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		timed_toggle_anchor(user)
		return
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (!istype(W, /obj/item/stack/yellowcake))
		return ..()
	var/obj/item/stack/yellowcake/Y = W
	if (working)
		return
	if (!anchored || !draw_cable_power())
		to_chat(user, SPAN_WARNING("\The [src] needs to be fastened down and powered."))
		return
	working = TRUE
	icon_state = "conversion_plant_on"
	if (do_after(user, CONVERSION_SECONDS * 10, src) && anchored && draw_cable_power() && Y.use(1))
		new /obj/item/uf6_cylinder(get_turf(src))
		to_chat(user, SPAN_NOTICE("A cylinder of uranium hexafluoride comes off \the [src]."))
	icon_state = "conversion_plant"
	working = FALSE

/obj/structure/centrifuge_cascade
	name = "centrifuge cascade"
	desc = "Rows of tall gas centrifuges, piped stage to stage. Feed it uranium hexafluoride cylinders: every two give a measure of reactor-grade enriched uranium oxide after five minutes of running. It draws heavy grid power, and its stages are set for reactor grade and cannot go higher."
	icon = 'icons/obj/reactors.dmi'
	icon_state = "centrifuge_cascade"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 100
	var/cylinders = 0
	var/progress = 0 // seconds of running toward the next measure
	var/tmp/last_run = 0
	var/tmp/running = FALSE

/obj/structure/centrifuge_cascade/New()
	..()
	last_run = world.time
	processing_objects |= src

/obj/structure/centrifuge_cascade/Destroy()
	processing_objects -= src
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/centrifuge_cascade/persistence_runtime_var(key)
	return (key in list("last_run", "running", "powered")) || ..()

/obj/structure/centrifuge_cascade/after_load()
	. = ..()
	cylinders = clamp(cylinders, 0, CASCADE_HOLD)
	progress = clamp(progress, 0, CASCADE_SECONDS)
	last_run = world.time
	processing_objects |= src
	update_icon()

/// Settles seconds of spinning.
/obj/structure/centrifuge_cascade/proc/settle(seconds)
	running = anchored && cylinders >= CASCADE_FEED_PER_BATCH && draw_cable_power()
	if (!running || seconds <= 0)
		return
	progress += seconds
	if (progress >= CASCADE_SECONDS)
		progress = 0
		cylinders -= CASCADE_FEED_PER_BATCH
		new /obj/item/stack/enriched_uranium(get_turf(src))
		visible_message(SPAN_NOTICE("\The [src] fills a measure of enriched uranium oxide."))

/obj/structure/centrifuge_cascade/process()
	var/seconds = min(5, (world.time - last_run) / 10)
	last_run = world.time
	var/was = running
	settle(seconds)
	if (was != running)
		update_icon()

/obj/structure/centrifuge_cascade/update_icon()
	icon_state = running ? "centrifuge_cascade_on" : "centrifuge_cascade"

/obj/structure/centrifuge_cascade/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It holds [cylinders] of [CASCADE_HOLD] hexafluoride cylinders. The next measure is [round(100 * progress / CASCADE_SECONDS)]% done."))
	if (!running)
		var/reason = !anchored ? "fasten it down" : cylinders < CASCADE_FEED_PER_BATCH ? "feed it [CASCADE_FEED_PER_BATCH] hexafluoride cylinders" : "cable it to a grid that can carry [powerneeded] kW"
		to_chat(user, SPAN_WARNING("It is stopped: [reason]."))

/obj/structure/centrifuge_cascade/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		timed_toggle_anchor(user)
		return
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (istype(W, /obj/item/uf6_cylinder))
		if (cylinders >= CASCADE_HOLD)
			to_chat(user, SPAN_WARNING("\The [src]'s feed station is full."))
			return
		cylinders++
		qdel(W)
		to_chat(user, SPAN_NOTICE("You couple the cylinder to the feed station: [cylinders] of [CASCADE_HOLD]."))
		return
	return ..()

#undef CONVERSION_SECONDS
#undef CASCADE_FEED_PER_BATCH
#undef CASCADE_SECONDS
#undef CASCADE_HOLD
