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

- Locomotives: DRIVE, LINE, STOP and TRAIN in the cab; any train car offers TRAIN to whoever is aboard or beside the train (the guard's journal opens it). See [Trains](trains.md#cab-displays).

## Tests

`tests/train_platforms/test_cab_mfd.py` (sources and the page) and the
`cab_mfd/*` checks in `tests/train_platforms/cab_hud.dm`.
