// Early steam (PR 3 of the nuclear and steam power plan).
//
// Before high-pressure boilers there were two steam machines:
// - the atmospheric engine (Newcomen, 1712): a cylinder over its own low
//   boiler, rocking a great beam that works a mine pump. It drains flooded
//   workings but eats fuel at three times a later steam pump's rate;
// - the beam engine (Watt, 1770s): the first steam engine to turn a shaft. It
//   burns half as much again as a stationary engine, but with a condenser
//   beside open water (Watt's separate condenser) it burns half as much.
// Both open with coke iron (Blast Furnaces & Coke), which first cast the big
// cylinders. Both also take boiler steam once their own fires are out.

#define ATMOSPHERIC_FUEL_PER_MINUTE 3
#define BEAM_BURN_PLAIN 1.5
#define BEAM_BURN_CONDENSING 0.5

/obj/structure/cellar_pump/steam/atmospheric
	name = "atmospheric engine"
	desc = "A great rocking beam over a brick engine house: steam fills the cylinder, a jet of cold water condenses it, and the air presses the piston down to lift the mine pump rods. It drains mines and cellars ashore, never a ship's bilge, but eats fuel three times as fast as a later steam pump. Feed it coal, charcoal or wood and start it by hand."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "atmospheric_engine"
	state_prefix = "atmospheric_engine"
	cellar_reach = 5
	max_fuel = 120

/obj/structure/cellar_pump/steam/atmospheric/cellar_minute()
	if (on)
		if (fuel > 0)
			fuel = max(0, fuel - ATMOSPHERIC_FUEL_PER_MINUTE)
		else if (steam_draw_for(src, 60 * 3) <= 0)
			on = FALSE
			visible_message(SPAN_WARNING("\The [src]'s fire burns out and the beam stops."))
	set_running(on && (fuel > 0 || steam_available_for(src) > 0))

/obj/structure/cellar_pump/steam/atmospheric/attack_hand(mob/living/user)
	if (istype(user) && !on && fuel <= 0 && steam_available_for(src) > 0)
		on = TRUE
		set_running(TRUE)
		user.visible_message(SPAN_NOTICE("[user] opens the steam to \the [src]."), SPAN_NOTICE("You start \the [src] on boiler steam."))
		return
	return ..()

// A brick engine house does not go to sea.
/obj/structure/cellar_pump/steam/atmospheric/bilge_step(datum/hull_ledger/L, seconds)
	set_running(FALSE)
	return 0

/obj/structure/workshop_machine/mover/steam_engine/beam
	name = "beam engine"
	desc = "A rocking iron beam between a steam cylinder and a crank and flywheel: the first steam engine that turns a shaft. Stoke it with coal, charcoal or wood, or pipe it boiler steam. It is hungry for fuel, but set a condenser beside open water next to it and it burns a third as much."
	icon = 'icons/obj/steam_power.dmi'
	icon_state = "beam_engine"
	base_state = "beam_engine"
	drive_factor = 0.45
	drive_capacity = 8
	drive_torque = 5000

// Burns its fuel faster than a later engine, or slower with a condenser.
/obj/structure/workshop_machine/mover/steam_engine/beam/burn()
	var/minutes = last_burn ? (world.time - last_burn) / 600 : 0
	last_burn = world.time
	if (minutes > 0 && fuel > 0)
		var/rate = steam_condenser_for(src) ? BEAM_BURN_CONDENSING : BEAM_BURN_PLAIN
		fuel = max(0, fuel - minutes * rate)

/obj/structure/workshop_machine/mover/steam_engine/beam/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, steam_condenser_for(src) ? SPAN_NOTICE("A condenser beside it saves most of its fuel.") : SPAN_NOTICE("A condenser beside open water next to it would save most of its fuel."))

#undef ATMOSPHERIC_FUEL_PER_MINUTE
#undef BEAM_BURN_PLAIN
#undef BEAM_BURN_CONDENSING
