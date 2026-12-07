# Vehicle displays (MFDs)

`code/modules/mfd/mfd.dm` (the frame) and `mfd_page.dm` (the window). An
optional multi-function display for whoever works a vehicle: what its small
HUD panel shows and more, laid out large, with soft keys along the foot of
the screen. Each display is a window of its own, so it can be dragged onto a
second monitor. A player may have two open at once, each on its own page.
Nothing here is saved.

## Offering displays

Any atom offers displays by answering four procs:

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

- Locomotives: DRIVE and LINE, see [Trains](trains.md#cab-displays).
- A person, for themselves alone: see Personal status below.

## Personal status

`code/modules/mfd/personal_mfd.dm`. The IC verb **Status Display** opens a
display of the character's own body: what the health doll, the needs,
temperature and mood icons, examining yourself and examining worn kit say,
gathered in one window that can sit on a second monitor.

- HEALTH: each limb graded as the health doll grades it, with what examining
  yourself tells you (bleeding, broken, dislocated, splinted, bandaged, dead,
  useless, pain, deep ache, dirt), and pain, stamina, warmth
  (`body_temp_step()`, the same steps as the HUD icon), blood, breath and
  sickness as words.
- NEEDS: the Body Status window's figures (`body_status_data()`), water,
  cleanliness with the dirty parts, fleas and mood.
- GEAR: everything worn or held with its condition and dirt in the words of
  its examine text, and the parts of tools and guns that are already tracked
  (reading never sets parts up).
- CONDITIONS: every condition the character has now, worst first, each with
  what helps.

It reads only what the character could already find out: never an illness's
name, stage or other hidden state. Orders: `exam` (examine yourself), `body`
(Body Status window), `mood` (mood details) and `look` (examine a GEAR row).

## Tests

`tests/train_platforms/test_cab_mfd.py` (sources and the page) and the
`cab_mfd/*` checks in `tests/train_platforms/cab_hud.dm`; the personal
display: `tests/train_platforms/test_personal_mfd.py` and the `personal_mfd/*`
checks in the same fixture.
