# Vehicle displays (MFDs)

`code/modules/mfd/mfd.dm` (the frame) and `mfd_page.dm` (the window). An
optional multi-function display for whoever works a vehicle: what its small
HUD panel shows and more, laid out large, with soft keys along the foot of
the screen. Each display is a window of its own, so it can be dragged onto a
second monitor. A player may have two open at once, each on its own page.
Nothing here is saved.

## Offering displays

Any obj offers displays by answering four procs:

| Proc | Answers |
| --- | --- |
| `mfd_pages(user)` | the page ids it offers user, in soft-key order, or null for none |
| `mfd_usable(user)` | TRUE while user may keep a display open (checked before every reading and order) |
| `mfd_reading(page, user, view)` | an associative list the window draws for page |
| `mfd_order(page, order, value, user, view)` | carries out an order pressed on page; returns a refusal text or null |

`mfd_title(user)` names the display (the obj's name by default). `view` is
the `/datum/vehicle_mfd`; `view.setting(key, default)` and
`view.set_setting(key, value)` keep a page's own settings, such as a range,
while the window stays open.

`vehicle_mfd_open(M, source, slot = 0, page = null)` opens one: slot 0 takes
the first free display, and a page not given is the first one no other open
display of M shows. It returns null when the window opened, or a refusal.

## The frame

- A reading goes to each open display every half second, and at once after a
  page turn or an order. A display closes by itself as soon as
  `mfd_usable()` fails, its viewer passes out or loses their client.
- The window sends `?src=REF;mfd=<order>;p=<page>;v=<value>`. `page` turns
  the page, `other` opens the other display; neither is held back. Any other
  order goes to the vehicle, at most one every 0.2 s per display, and only
  for the page it was pressed on.
- The server answers with `mfdData(json)` and `mfdSay(text)`. Players' words
  (names, station boards) reach the first reading with `<` escaped, so they
  cannot close the page's script block.
- A page with no renderer of its own in the window is drawn as a table of
  its names and values, so a new vehicle's pages work before they get a
  layout.

## Vehicles that offer displays

- Locomotives: DRIVE, LINE and STOP, see [Trains](trains.md#cab-displays).
- Aircraft: FLIGHT, ILS and AUTO (helicopters FLIGHT and ILS), see below.

## Aircraft

`code/modules/1713/machinery/modular_vehicles/aircraft/aircraft_mfd.dm`. The
pilot opens a display from the HUD key at 12,15 (the train cab's display
key); anyone aboard can open one with the airframe's "Cockpit display" verb
to watch. Only the pilot at the controls, with the key, works them.

- FLIGHT: an altitude tape (height, target, ground, highest ground ahead,
  ceiling), heading, throttle gear against the stall and landing gears,
  ground speed, fuel and endurance, every warning, and keys for throttle,
  turns, Climb and Descend (W/S, A/D, Q/E). Keys call the control column's
  own procs (`attack_self`, `secondary_attack_self`, `turndir`, `climb`,
  `descend`).
- ILS: the cross-pointer for the tuned approach, distance to touchdown, the
  markers and approach mode's lamps (armed, localizer, glide slope, flare,
  go-arounds). Click an approach in the list to tune it; APPR arms or
  disconnects approach mode (`ils_couple`, `ils_disconnect`), ILS OFF
  switches the receiver off, SEND WORD calls ahead to a land over an edge
  (`edge_call_ahead_send`, same verified-only cooldown).
- AUTO (fixed wing): a plot of the land with her, its runways and the edge
  the plan flies for; the plan's legs; the runways a plan can end on
  (`flight_plan_destinations()`, reckoned again every 15 seconds or on
  REFRESH). Picking one reckons the trip and fuel (`flight_plan_reckon()`);
  SET PLAN sets it (`flight_plan_apply()`), and a plan the tank will not
  cover needs SET ANYWAY, as the menu asks twice. CANCEL drops the plan and
  approach mode.

The ILS menu and the flight plan menu still work as before and share these
procs.

## Tests

`tests/train_platforms/test_cab_mfd.py` (sources and the page) and the
`cab_mfd/*` checks in `tests/train_platforms/cab_hud.dm`. Aircraft:
`tests/train_platforms/test_aircraft_mfd.py` (sources and the page) and the
display checks at the end of `tests/aircraft/ils.dm` (aircraft probe).
