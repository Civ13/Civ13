# Ground heat

Phase 1b of the underground storeys plan. The earth a few metres down holds the
land's average yearly air temperature all year (`ground_storey_temperature` in
`code/modules/1713/cool_cellars.dm`). Two fittings use it to even out a room
(`code/modules/1713/ground_heat.dm`):

- **Earth tube** (clay, 8; Irrigation node). A fired-clay pipe run through the earth
  under the floor. Each one serves about 20 tiles of room and pulls the room up
  to 70% of the way towards the ground's temperature: cooler in summer, warmer in
  winter, no fuel or power.
- **Ground-source heat pump** (steel, 20; Automation node, 130 industrial). Cable
  powered (3). Holds the room at about 21 C in any season. One serves about 40
  tiles of a well-insulated room; a draughty or poorly insulated room needs more.

Both must stand on the ground floor or lower (not up on a loft or upper storey),
and not on water or lava. They are counted when a room is surveyed
(`building_room_survey` calls `building_room_ground_survey`) and applied in
`get_temp` after the room's own shelter, before its fires. Judge This Room
mentions them.

Sprites: `icons/obj/ground_heat.dmi` (`earth_tube`, `heat_pump`, `heat_pump_on`),
generator `tests/sprites/create_ground_heat.py`.

Tests: `tests/storey_rock/probe.dm` (native) and `tests/storey_rock/test_ground_heat.py`.
