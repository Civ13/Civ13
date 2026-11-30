# Jet fighter

The aircraft hangar builds a jet fighter with Aviation & Rocketry (`code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_jet.dm`). It uses the twin-engine plane's 5 by 4 airframe, with a turbojet under each wing in place of the propellers. Art comes from `tests/sprites/create_jet_fighter.py`.

- **Seats and cost:** the pilot sits alone. It costs 70 aluminium, 40 steel, 6 glass, 2 cloth, 16 cable and 4 wheels, and needs the 5x5 square northeast of the press clear.
- **Fuel:** both turbojets burn diesel, as the Huey's turboshaft does, and use it twice as fast as an aero engine. Each engine has its own tank, and the two run together like the twin's.
- **Takeoff:** a 16-tile runway roll, or 32 tiles of open ground after Climb.
- **Speed:** in the air it steps at 0.6 times a propeller plane's interval.
- **Building:** only the hangar builds it. A hand-built 5-wide airframe is still shaped as a twin-engine plane.
- **Unused art:** the sheet has `jet_exhaust_*` overlay states for the nozzle. They are not wired yet, because a nacelle frame only redraws when an engine stands on its own tile.
