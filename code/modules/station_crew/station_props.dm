// ============================================================
// Station props (Station Crew maps)
// ------------------------------------------------------------
// Fixed consoles and plant that dress the station's rooms
// (tests/station_crew/station_kit.py). They do nothing yet: each is a
// stand-in until its own machine is built.
// ============================================================

/obj/structure/station_prop
	name = "control console"
	desc = "A heavy terminal bolted to the deck."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	density = TRUE
	anchored = TRUE
	flammable = FALSE

/obj/structure/station_prop/map_display
	name = "station map display"
	desc = "A wall screen showing the decks of the station."
	icon_state = "wallconsole"

/obj/structure/station_prop/attitude
	name = "attitude control station"
	desc = "Keeps the station steady and pointed the right way."

/obj/structure/station_prop/radar
	name = "traffic radar console"
	desc = "Shows craft moving near the station."
	icon_state = "computer-retro"

/obj/structure/station_prop/radio
	name = "radio console"
	desc = "A long-range transceiver for talking to ships and Central Command."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "transponder"

/obj/structure/station_prop/reactor_monitor
	name = "reactor monitor"
	desc = "Repeats the reactor's readings away from its control room."
	icon_state = "computer-solgov"

/obj/structure/station_prop/scope
	name = "scope console"
	desc = "A round green scope for watching the space around the station."
	icon_state = "computer-retro"

/obj/structure/station_prop/defence
	name = "point-defence console"
	desc = "Aims the station's point-defence guns at incoming debris."
	icon_state = "computer-retro"

/obj/structure/station_prop/compartments
	name = "compartment status panel"
	desc = "Shows which rooms of the station are sealed and holding air."

/obj/structure/station_prop/auxiliary
	name = "auxiliary systems console"
	desc = "Switches the station's lesser systems on and off."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "transponder"

/obj/structure/station_prop/galley
	name = "galley food processor"
	desc = "Turns stores into hot meals for the crew."
	icon = 'icons/obj/vending.dmi'
	icon_state = "hotfood"

/obj/structure/station_prop/turbine
	name = "turbine generator set"
	desc = "A steam turbine coupled to a generator."
	icon = 'icons/obj/engines64.dmi'
	icon_state = "turbine_double"

/obj/structure/station_prop/pump
	name = "coolant circulation pump"
	desc = "Keeps coolant moving through its loop."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "smes2"

/obj/structure/station_prop/tank
	name = "storage tank"
	desc = "A sealed tank for fluids."
	icon = 'icons/obj/barrel.dmi'
	icon_state = "htp"

/obj/structure/station_prop/vent_duct
	name = "ventilation duct"
	desc = "Carries air between the room and the station's air handlers."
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
	desc = "Pumps out water that collects in the low spaces of the station."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "bilge_pump"

/obj/structure/station_prop/sealant
	name = "breach sealant sprayer"
	desc = "Coats damaged hull with fast-setting sealant."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "sealant"

/obj/structure/station_prop/diesel
	name = "backup diesel generator"
	desc = "A generator for when the reactor and the grid are both down."
	icon = 'icons/obj/engines64.dmi'
	icon_state = "engine"
