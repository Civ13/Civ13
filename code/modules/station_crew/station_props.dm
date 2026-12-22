// ============================================================
// Station props (Station Crew maps)
// ------------------------------------------------------------
// Fixed consoles and plant that dress the station's rooms
// (tests/station_crew/station_kit.py). They do nothing yet: each is a
// stand-in until its own machine is built.
// ============================================================

/obj/structure/station_prop
	name = "control console"
	desc = "A heavy terminal with a dark screen, bolted to the deck."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	density = TRUE
	anchored = TRUE
	flammable = FALSE

/obj/structure/station_prop/map_display
	name = "station map display"
	desc = "A blank wall screen meant to show a map of the decks."
	icon_state = "wallconsole"

/obj/structure/station_prop/attitude
	name = "attitude control station"
	desc = "A locked-out console for the station's attitude thrusters."

/obj/structure/station_prop/radar
	name = "traffic radar console"
	desc = "A traffic radar console with a dark screen."
	icon_state = "computer-retro"

/obj/structure/station_prop/radio
	name = "radio console"
	desc = "A long-range transceiver, switched off, with a dead handset."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "transponder"

/obj/structure/station_prop/reactor_monitor
	name = "reactor monitor"
	desc = "A repeater for the reactor's gauges, its needles resting at zero."
	icon_state = "computer-solgov"

/obj/structure/station_prop/scope
	name = "scope console"
	desc = "A round scope for watching the space around the station, its tube dark."
	icon_state = "computer-retro"

/obj/structure/station_prop/defence
	name = "point-defence console"
	desc = "A point-defence console with no guns wired to it."
	icon_state = "computer-retro"

/obj/structure/station_prop/compartments
	name = "compartment status panel"
	desc = "A compartment status board with every lamp out."

/obj/structure/station_prop/auxiliary
	name = "auxiliary systems console"
	desc = "A panel of unwired switches for minor systems."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "transponder"

/obj/structure/station_prop/galley
	name = "galley food processor"
	desc = "A cold galley range whose burners do not light."
	icon = 'icons/obj/vending.dmi'
	icon_state = "hotfood"

/obj/structure/station_prop/turbine
	name = "turbine generator set"
	desc = "An idle steam turbine coupled to an unconnected generator."
	icon = 'icons/obj/engines64.dmi'
	icon_state = "turbine_double"

/obj/structure/station_prop/pump
	name = "coolant circulation pump"
	desc = "A coolant pump standing unconnected."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"

/obj/structure/station_prop/tank
	name = "storage tank"
	desc = "A sealed tank for fluids."
	icon = 'icons/obj/barrel.dmi'
	icon_state = "htp"

/obj/structure/station_prop/solar_panel
	name = "solar panel"
	desc = "One panel of a solar array. The array feeds the controllers on its mast."
	icon = 'icons/obj/solar_panels.dmi'
	icon_state = "solar_panel"

/obj/structure/station_prop/vent_duct
	name = "ventilation duct"
	desc = "A ventilation duct with still air inside."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "vent"
	density = FALSE

/obj/structure/station_prop/valve
	name = "manifold valve"
	desc = "A heavy valve on a pipe manifold."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "ballast"

/obj/structure/station_prop/sump_pump
	name = "sump pump"
	desc = "A sump pump standing unconnected."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "bilge_pump"

/obj/structure/station_prop/sealant
	name = "breach sealant sprayer"
	desc = "A sealant sprayer with an empty tank."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "sealant"

/obj/structure/station_prop/diesel
	name = "backup diesel generator"
	desc = "A backup diesel generator with a dry tank."
	icon = 'icons/obj/engines64.dmi'
	icon_state = "engine"
