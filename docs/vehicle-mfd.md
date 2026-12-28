# Vehicle displays (MFDs)

The frame is the shared core's (`core/core/modules/mfd/mfd.dm`).
`code/modules/mfd/mfd.dm` gives it Civ13's window (`mfd_page.dm`) and the
`vehicle_mfd_*` procs Civ13 calls. An
optional multi-function display for whoever works a vehicle: what its small
HUD panel shows and more, laid out large, with soft keys along the foot of
the screen. Each display is a window of its own, so it can be dragged onto a
second monitor. A player may have two open at once, each on its own page.
Nothing here is saved.

## Offering displays

Any atom offers displays by answering these procs:

| Proc | Answers |
| --- | --- |
| `mfd_pages(user)` | the page ids it offers user, in soft-key order, or null for none |
| `mfd_usable(user)` | TRUE while user may keep a display open (checked before every reading and order) |
| `mfd_reading(page, user, view)` | an associative list the window draws for page |
| `mfd_order(page, order, value, user, view)` | carries out an order pressed on page; returns a refusal text or null |

| `mfd_kind()` | the family of page layouts that draws its pages (`"train"`, `"hull"`, `"aircraft"`, `"vehicle"`, `"airship"`, `"submersible"`); empty by default |

The window finds a page's layout by kind and page (`train/DRIVE`,
`hull/HELM`), so two kinds of vehicle may each have a page of the same name,
and a page's keys and orders work only under its own kind. A kind or page
with no layout is drawn as the table described below.

`mfd_title(user)` names the display (the obj's name by default). `view` is
the `/datum/mfd`; `view.setting(key, default)` and
`view.set_setting(key, value)` keep a page's own settings, such as a range,
while the window stays open.

`vehicle_mfd_open(M, source, slot = 0, page = null)` opens one: slot 0 takes
the first free display, and a page not given is the first one no other open
display of M shows. It returns null when the window opened, or a refusal.

## The frame

- A reading goes to each open display every half second, and at once after a
  page turn or an order. A display closes by itself as soon as
  `mfd_usable()` fails, its viewer passes out or loses their client.
- Five page keys, as on the tiller of a diving hull, close up when the bar
  under a narrow window would not hold them.
- The window sends `?src=REF;mfd=<order>;p=<page>;v=<value>`. `page` turns
  the page, `other` opens the other display; neither is held back. Any other
  order goes to the vehicle, at most one every 0.2 s per display, and only
  for the page it was pressed on.
- The server answers with `mfdData(json)` and `mfdSay(text)`, which shows a
  refusal in red. An order that worked and has something to say returns
  `mfd_done(view, text)`, which shows it in green (`mfdDone(text)`). Players' words
  (names, station boards) reach the first reading with `<` escaped, so they
  cannot close the page's script block.
- A page with no renderer of its own in the window is drawn as a table of
  its names and values, so a new vehicle's pages work before they get a
  layout.

## Vehicles that offer displays

- Locomotives: DRIVE, LINE, STOP and TRAIN in the cab; any train car offers TRAIN to whoever is aboard or beside the train (the guard's journal opens it). See [Trains](trains.md#cab-displays).
- Ships and boats: HELM, HULL, WATCH and CHART, opened from "Helm displays"
  in the tiller menu of a commissioned hull
  (`code/modules/naval/hull_mfd.dm`). HELM and CHART give the tiller menu's
  own orders, so its refusals stand; HULL and WATCH only read. On HELM, W/S
  or up/down move the telegraph a step, Q/E or left/right bring her round to
  port or starboard and A drops or weighs the anchor; on CHART, B makes for
  a berth. HELM also reads how she sails (`course_reckoning.dm`): her pace
  against the best she could make on her heading, a ring of how this wind
  drives her on each heading, the rudder, the swing of her bow and how far she
  is off the line she follows. A press on the CHART plot orders `lay` (or
  `add`) with the place in tiles from her as the page is plotted; it lays a
  draft passage (`sea_passage.dm`, `craft.chart_plan`) that "Follow the line"
  hands to the helm. The clicks, the lines and the helm all go by the middle of
  her hull (`craft.centre()`). She turns about her tiller, so along a leg the
  helm reckons with where her middle lies once she has come about for it
  (`steer_middle()`). The channels between leading marks (`leading_marks.dm`)
  are drawn on it, and "Come in by" one hands the helm the run in
  (`harbour_approach.dm`). "Sail to another land" sets a voyage plan over the
  sea edges (`voyage_plan.dm`), whose way the page's foot line then reads.
- Ships built from frames (kind `hull` too): HELM and CHART, opened from
  "Helm displays" in the window of the ship's wheel
  (`code/modules/naval/wheel_mfd.dm`). Every key goes through
  `wheel_order()`, the same as the window's buttons (`ships/wheels.dm`). HELM
  has the telegraph only with an engine; W/S move it a step, Q/E move the
  rudder a step (or turn her a quarter where she does not steer freely) and A
  drops or weighs the anchor. The reading's `wheel` flag tells the page to
  leave out what only a tiller has. CHART lays and follows a line
  (`axis/ship.chart_plan`), takes a channel and sets a voyage plan. What both
  helms draw comes from the `sea_chart_*` procs in `hull_mfd.dm`; her
  instruments and lookout come from the craft kept for her papers.
- Diving hulls (`code/modules/naval/hull_diving.dm`, `hull_mfd.dm`): DIVE,
  a fifth page on the tiller of a hull with ballast tanks or a diving
  station, where it only reads, and the one page of the diving station
  ("Diving displays" in its menu), where it has the Dive or Surface key. It
  shows SURFACED, DIVED or LOST TRIM; the sea in section from the surface to
  the abyss with the seabed where she lies, the mark of her rating and her
  on the surface, in her zone or on the bottom; the air bank as a bar with
  the mark of what blowing her tanks takes, red when it will not bring her
  up; her ballast against her tiles; the bilge with the most she may carry
  down and the mark where she loses her trim; the air in each sealed
  compartment while she is dived; the deep plating; the station's power;
  and why she cannot dive or surface, in a box of its own. No keyboard.
- Personal submersible (kind `submersible`,
  `code/modules/naval/submersible_mfd.dm`): DIVE, opened from the "Displays"
  verb in the Submersible tab by anyone aboard. It shows SURFACE, SUBMERGED
  or DOCKED; the same section of the sea with the hull's rating; a sonar
  rose, north up, with a beam each way out to the rock the last ping met or
  to the rim over open water; battery, hull and oxygen flask; the cabin air
  (oxygen, CO2, temperature, a lamp for breathable) and a lamp for the
  lamps; the seats with the pilot's marked; a docking bay that is close and
  what stops a dive. The pilot has the keys to dive, surface, dock and
  launch; anyone aboard works the lamps and the sonar. Every key goes
  through the same procs as the Submersible verbs. No keyboard.
- Sonar station of a built hull (kind `hull`,
  `code/modules/naval/hull_sonar.dm`): SONAR, opened from "Sonar display"
  in the station's menu. A round scope, north up, with the boat in the
  middle and rings of range: the contacts of the last sweep as numbered
  marks where they bear (a diamond for a boat, a disc for an animal, a dart
  over a mark that lies above her and under one below) and, after a ping,
  the rock and the bottom as arcs each of the eight ways with their
  distances in figures under the scope. An old sweep dims. Beside it the
  last sweep and its age, the storey she listens at, both ranges, lamps for
  the ping and the breaker, the contacts listed nearest first and the
  Listen, Ping and Reset the breaker keys, which go through the same procs
  as the menu. A refusal stands in place of the scope. No keyboard.
- Reactor desk (kind `reactor`, `code/modules/naval/hull_reactor_desk.dm`):
  REACTOR, opened from "Reactor display" in the desk's menu. How the
  reactor stands (running, shut down, scrammed, ruined) and the desk's
  breaker; the core temperature as a figure, the band it stands in and a
  bar marked at full power (30), the alarm (45), the scram (60) and
  burn-out (80); every other gauge the reactor sends, a bar for one with a
  ceiling and a line for the rest; the notices; and a key for every control
  the desk offers, the scram in red. The page draws whatever
  `crewed_reactor_gauges()` lists, so every crewed reactor shows without a
  layout of its own. A refusal stands in place of the gauges. No keyboard.
- Aircraft: FLIGHT, ILS, AUTO and TRAFFIC (helicopters FLIGHT, ILS and TRAFFIC), see below.
- Airships (kind `airship`, `code/modules/naval/air_hull_mfd.dm`): HELM and
  GAS, opened from "Helm displays" in the helm menu of a commissioned
  airship. HELM gives the helm menu's own orders (telegraph, headings, cast
  off or hold position, lift off or land), so its refusals stand: the
  telegraph and the height block (ALOFT, LANDED, HOLDING) are keys as well as
  lamps, lift is a bar against the mark of her load (red under it, flashing
  when she falls), and W/S or up/down move the telegraph a step and Q/E or
  left/right bring her round. GAS only reads: the gas cells from above, bow
  up, around the helm, with holes, burnt cells and hydrogen marked, the cells
  listed worst first, and lift against load.
- Cars, trucks, APCs and tanks (kind `vehicle`, source the axis,
  `code/modules/1713/machinery/modular_vehicles/vehicle_mfd.dm`): pages by
  crew station (`tank_crew_station()`): driver DRIVE and HULL, gunner GUN and
  HULL, loader GUN, commander CREW, GUN, DRIVE and HULL. Opened from the
  display button on the crew panel or the "Crew displays" verb on a crew
  seat. DRIVE gives the driver the wheel's and direction lever's controls
  (start, gear up/down, stop, turn, forward/reverse); GUN gives the gunner
  traverse, range, weapon, breech and fire and the loader the breech, under
  `vehicle_fitting_refusal`. HULL and CREW only read. No keyboard.

## Design sheets

A train, land vehicle or airship sheet opens the page that draws the built
one, from the button in its designer window: TRAIN, HULL or GAS
(`code/modules/naval/draught_mfd.dm`). The sheet is the display's source and
`draught_display()` makes the reading from the drawing, with the same keys as
`mfd_consist()`, `mfd_hull()` and `mfd_gas()`: change both together. Planes,
ships and submarines have no page that draws them.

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
- TRAFFIC (`aircraft_traffic.dm`): the aircraft in the air within 40 tiles
  that answer her transponder, north up, each with its name, type, heading
  and levels above or below her (`traffic_contacts()`). She needs a
  transponder of her own; aircraft without one show only as rings while a
  running radar station has her in range and passes them on. One within 12
  tiles and 3 levels of her height is TRAFFIC NEAR, within 5 tiles and 1
  level TRAFFIC CLOSE; both also show among the FLIGHT page's warnings and
  are reckoned from every contact, not only the 12 listed. A ring has no
  height, so one within 12 tiles is TRAFFIC NEAR at any height and never
  TRAFFIC CLOSE. The
  TOWER box holds the last call from a control tower console
  (`control_tower.dm`) and the pilot's answers: WILCO, UNABLE, SAY AGAIN and
  REQ LAND (`traffic_answer()`). The first three answer a standing call and
  go to the console that made it; a call stands until that console goes
  dark. REQ LAND also goes to any console that has her on its picture.

  ![The TRAFFIC page with near traffic, a far jet, an unidentified aircraft and a tower call](assets/aircraft-traffic-page.png)

  The picture is the game's page drawn by Chromium from the reading
  `tests/aircraft/radar_scope_scene.dm` writes, not Dream Seeker.

The ILS menu and the flight plan menu still work as before and share these
procs.

A person offers displays too, to themselves alone: see Personal status below.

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

## Building plan

`code/modules/multiz/storey_plan_mfd.dm`. The IC verb **Building Plan** opens a
display of kind `building` of the building the player stands in, one storey at
a time. The source is a `/obj/storey_plan_survey` kept out of the world and held
only by the player's displays, since the character is already the source of the
personal display.

- PLAN: the shown storey as a floor plan in the house planner's symbols, the
  storey under it drawn faint, and the viewer's own tile.
- SUPPORT: each floor tile green (a storey or more to spare), amber (at its
  limit) or red (sagging or held by nothing), from `storey_support_info` and,
  on a building level, `building_slab_info` of the slab under it. Supports are
  drawn with their reach.
- SERVICES: cables, pipes, line shafts, cable risers and gear boxes, each
  riser and gear box marked with the storey it joins (`riser_partners()`,
  `linked_parts()`); one joined to nothing is a fault. A built wall of the
  storey stood on, within 3 tiles, can be fished from the TILE box
  (`storey_plan_fish.dm`): FISH CABLE (C) and FISH PIPE (P) cut the chase
  first if needed, with tools taken from anywhere on the character. The cable
  picks its ends from what waits on each side (a cable end, an outlet or
  switchgear), lays a hidden lead under an outlet or switchgear standing
  there, and joins it; the pipe works the pipe piece beside the wall in.
- WATER: each floor by the water standing on it (`storey_water_share`, and the
  flood depth for the ground floor), in the bands of `storey_water_text`;
  chest-deep or worse is a fault.
- EXITS: stairs, hatches, ladders, landings, doors and steps off onto the hill
  beside; a storey with no way off it toward the ground in the part seen is a
  fault. The storey strip marks the faults of the page shown (`faults_by`).
- SHEET: a house plan sheet held in hand with its site known (pegged out or
  traced) laid over the storey it maps to (`storey_plan_sheet_layers`): each
  planned tile built, partly built or not yet, by the same rule a peg strikes
  off its wants (`build_marker_built`). Clicking a tile names what is built and
  what is still wanted. Taking up, putting down or redrawing the sheet retakes
  the snapshot at once.
- Keys on every page: TRACE (T) runs the sheet's "Trace the storey I stand on"
  (`house_trace_menu`) with a blank sheet or house plan in hand, only on the
  storey stood on; DESIGNER (D) opens the held house plan in the house
  designer at the plan storey shown (`open_house_designer(H, first)`). The
  house designer stays the one editor.

The storeys are the loft storeys of the viewer's level (crawlspace or cellar,
the room, lofts) and those of each building level above, over the same
footprint, bottom up. The footprint is the trace rule of the house planner
(`house_trace_seen`): what the viewer can walk to on their storey and what
stands beside it, capped at 24 by 24 tiles. A shut door stops it, it shows
nobody but the viewer, and a storey under the floor is listed only to someone
down there or where a way down to it is in the footprint.

Nothing runs per tick. The plan is a snapshot taken when a storey piece comes
or goes, a floor sags, supports are checked again (`storey_plan_changed()`) or
10 seconds pass, at most every 2 seconds; the support answers share one memo
between viewers. The rows go to the window only when they change. Orders:
`up`, `down`, `storey` (an index), `here`, and `inspect` ("col,row": what holds
that tile up, or on the other pages what stands, runs or stands in water there).

## Context display

`code/modules/mfd/context_mfd.dm`. The IC verb **Context Display** opens one
display that follows the character instead of the thing it was opened from.
It is a `/datum/mfd/context` kept beside the two ordinary displays
(its own window, never one of their slots), and every half second it asks
`mfd_context_source()` what the character is working now and shows that
source's own pages:

1. a pinned source, while it still answers `mfd_usable()`;
2. a vehicle station: inside a personal submersible, a crew seat of a car or
   tank (`tank_crew_station()`), the pilot's seat or a seat aboard an aircraft,
   a train cab (`train_cab_engine()`), a tiller, helm or diving station the
   character worked and still stands at, clamped to an orbital pod or at an
   orbital helm they worked (the DOCK page), or aboard a train;
3. work in hand, the WORK page (`context_work.dm`);
4. indoors, the ROOM page (`context_room.dm`);
5. elsewhere on the ground, the TRAVEL page (`context_travel.dm`);
6. otherwise (inside something that is no vehicle) the character's own status
   pages.

Tillers, helms and diving stations answer `mfd_usable()` to anyone within a
tile, so walking past one must not take the display: their `attack_hand`
calls `mfd_context_station_used(H, src)`, kept as a weak reference that
`mfd_worked_station()` drops once the station stops answering.

When the source changes, the display gets a new token, its first page and no
settings. The window sends the token with every order (`;t=`), and an order
with an old token is dropped before anything else, so a key pressed for one
vehicle never reaches the next; the frame then checks the source's
`mfd_usable()` again as usual. The reading carries `ctx` (`t`, `status`,
`pinned`, `where`), and the window draws the strip as CONTEXT and two keys,
STATUS (backquote; shows and pins the character's own pages) and PIN (P; holds
the shown source while it lasts). `other` is refused.

ROOM (kind `room`, `code/modules/mfd/context_room.dm`): the room the
character stands in, as Look Around reads it (`room_description_tiles()`,
`room_description_all()`, `room_description_exits()`, on any storey): its name,
description, details, ways out under the builder's names, and its fixtures
(structures and machines standing in the room, not its walls, doors, windows,
storey boards or anything hidden), one row a name, nearest first, at most 20.
The source is one `/obj/context_room_survey` per context display, kept out of
the world; it reads the room again only when the character leaves its tiles,
changes storey or 5 seconds pass. Orders: `exit` (walk to a way out with
`room_description_walk_exit()`), `walk` and `look` (a fixture of this room:
click-to-move and examine), `detail`, `around` (Look Around) and `plan`
(Building Plan). Checks: `room_fixture_context_room()` in
`tests/room_descriptions/probe.dm`.

TRAVEL (kind `travel`, `code/modules/mfd/context_travel.dm`): heading, the
land, the ground underfoot and the kinds of ground in view within 3 tiles
(counted again only after a step), the sky as the almanac reads it
(`weather_instrument_open()`, `weather_look_at()`, `weather_wind_at()`,
`weather_forecast_line()`) with how the air feels, time of day and season;
the character's own marks, their click-to-move walk, and the edges of this
land that lead on (`region_edge_links()`, on the crossing level only).
The page shows only what the character could know (Val 2026-12-08): gear
makes it exact. A compass gives distances (otherwise `rough`: close, near, a
way off, far), a filled thermometer the air temperature (otherwise `feel`),
and a radio the marks other people share and who made them
(`known_marks()`). The reading's `gear` says which are carried. Remembered
places: `remember_place(name, T)` keeps up to 10 named spots (their house, a
camp) newest first, saved on the body and carried in the region travel
condition (`context_places_clean()`); the character can always find the way
back to one in this land. Orders `remember` (the game asks the name),
`goplace` and `unremember` (by index). Finds: `note_field_find(text, T)` keeps what the prospector's kit, a
seismic survey, an oil seep or foraging told the character, newest first, at
most 20, the same find within 3 tiles replacing the older one. They are a
saved var on the body (`field_finds`) and travel in the region travel
condition (`context_finds_clean()`), so a new character starts with none. The
page never reads the oil map or anything else the character has not found.
Orders: `mark` (walk to a rally point), `stop` (cancel the walk), `forget`
(clear the finds; the window asks twice). Checks:
`room_fixture_context_travel()` in `tests/room_descriptions/probe.dm`.

WORK (kind `work`, `code/modules/mfd/context_work.dm`): the character's
timed action, when it runs at least 3 seconds (`/datum/progressbar` records
itself on the mob as `context_work_bar`, with its start and target), and the
work station they last worked and still stand beside. A station takes part by
answering `/atom/proc/mfd_job(user)` with a list (`job`, `progress` 0-1,
`left` seconds, `blocked`, `menu`); its `attack_hand` calls
`mfd_context_work_used(H, src)`, so walking past one never takes the display.
The research bench (`mfd_book_job()` in book mode) and the rendering kettle
answer it so far. Orders: `open` (the station's own menu through
`mfd_job_open()`, refused when `menu` is FALSE). Checks:
`room_fixture_context_work()` in `tests/room_descriptions/probe.dm`.

DOCK (kind `spacecraft`, adapters at the end of
`code/modules/space/docking_view.dm`): an orbital pod or a spacecraft's helm
shows the docking view's own reading (`docking_reading()`): propellant, drift
or pace, the chosen site or port with range and closing speed, the lamps,
warnings and why the thrusters are dead. At a port with a lit docking beacon
it adds the centre-line needle and the closing-speed gauge. Orders: `open`,
which opens the docking view (`docking_view_open()`), and for a spacecraft
`auto`, which starts or ends her docking autopilot. Pods and orbital
helms call `mfd_context_station_used()` from `attack_hand`. Checks: the
context display section of `tests/orbit_world/docking_view_probe.dm`.

TRAFFIC (kind `spacecraft`, `code/modules/space_traffic/space_traffic_page.dm`):
the craft, rocks, satellites, modules and docking corridors round her, north
up, with a warning when one is on a path that meets hers; the traffic
console's last call; and keys for the answers, her transponder and her
autopilot. Orders: `answer`, `xpdr`, `auto`. Checks: `tests/space_traffic/`.

## Evidence display

`code/modules/mfd/evidence_mfd.dm`, kind `evidence`. The IC verb **Evidence
Display** opens what a character knows as an investigator. The source is one
`/obj/evidence_board` per character, kept out of the world, holding its owner
by weakref.

- PEOPLE: everyone the character remembers (`code/modules/recognition`): the
  name they know or how the person looked, each name with when it was learned,
  when and where they were last seen. Orders `forget`, `pin`, `record` (write a
  person record on a blank sheet held in hand).
- THINGS: objects kept with Remember This. Orders `forget`, `pin`.
- RECORDS: person records (`person_records.dm`) carried or within one tile.
  Orders `read`, `copy` (by `\ref`).
- CASE: the case board, saved with the character and carried by region
  travel (`case_board`, cleaned by `case_board_clean()`): up to 20 pins with
  notes and 40 labelled links. Orders `unpin`, `note`, `link` (`idA|idB`),
  `unlink`, `clear`.

It never shows a real name the character has not learned.

## Safehouse

On streamed ground ([streamed-ground.md](streamed-ground.md)) the **Safehouse** verb (IC tab) and the H key of the
ROOM page open this display: kind `home`, page HOME, `code/modules/mfd/home_mfd.dm`.

- THIS BUILDING: its size and whether it is unclaimed, yours or someone's. Outsiders never read whose it is.
  CLAIM (C) takes the whole building, up to 40 tiles a side.
- YOUR SAFEHOUSE: the way there and roughly how far. GIVE IT UP or LEAVE IT (G) goes out on a second press.
- WHO LIVES IN YOUR SAFEHOUSE: character names only, never account names or who is online. The keeper, who claimed it,
  can REMOVE people.
- PEOPLE BESIDE YOU: the keeper asks in someone within 3 tiles. They accept or decline on their own page.

Nobody lives in two safehouses. A map refuses claims of its own in `/obj/map_metadata/proc/home_refusal()`. A
safehouse opens and locks no door.

## Grid control panel

`/obj/structure/grid_panel`, kind `grid`, one page, GRID: a power station's
operator console for one electrical grid. The reading carries `current`
(`AC`, `DC` or empty for a dead grid), `tier` (`LV`, `MV`, `HV`), `supply`,
`demand`, `rating` (the weakest cable, 0 when unknown) and `idle` in kW,
`loss` in percent, `frequency` in Hz (0 on DC or a dead grid), the flags
`sagging` and `overload`, and two lists. `devices` are the fuses, breakers
and isolators on or bordering the grid: `id`, `name`, `kind` (`fuse`,
`breaker`, `isolator`), `open`, `tripped`, `setting` (kW), `switchable`,
`dir`, `dist` and `sync` (null, or `a` and `b` in Hz, `angle` from -180 to
180 and `ok`). `converters` are the machines feeding it or fed by it: `name`,
`side` (`in` feeds this grid, `out` draws from it), `output`, `input`,
`rating`, `status` (empty when running).

The page draws the current, tier and frequency (amber while `sagging`), the
demand against the supply and the cable rating, the warnings, the devices as
one-line symbols with a synchroscope for an open one that has `sync`, and the
converters with their load against their rating. The one order is `toggle`
with a device's `id`, sent by the OPEN or CLOSE key of a `switchable` device;
the source refuses a fuse.

## Tests

`tests/train_platforms/test_cab_mfd.py` (sources and the page) and the
`cab_mfd/*` checks in `tests/train_platforms/cab_hud.dm`. Aircraft:
`tests/train_platforms/test_aircraft_mfd.py` (sources and the page) and the
display checks at the end of `tests/aircraft/ils.dm` (aircraft probe). Ships
and boats: `tests/naval_carrier/hull_mfd_probe.dm`. Cars and tanks:
`tests/vehicle_papers/vehicle_mfd_probe.dm`. Airships:
the airship class in `tests/train_platforms/test_cab_mfd.py` and
`tests/airship_hull/air_mfd_probe.dm`. Diving displays: the diving class in
`tests/train_platforms/test_cab_mfd.py`; `tests/naval_carrier/diving_probe.dm`
(diving hulls) and `tests/submarine/submersible_probe.dm` (the personal
submersible) carry the display checks. The personal display:
`tests/train_platforms/test_personal_mfd.py` and the `personal_mfd/*` checks in
`tests/train_platforms/cab_hud.dm`.
The building plan: `tests/storey_plan/test_sources.py` and the native probe
`tests/storey_plan/run.py`.
The context display: `tests/train_platforms/test_context_mfd.py` and the
`context_mfd/*` checks in `tests/train_platforms/cab_hud.dm`.
The evidence display: `tests/train_platforms/test_evidence_mfd.py` and the
case board checks in `tests/recognition/probe.dm`.

## Assembly displays

An assembly line bay offers `ASSEMBLY_LINE` from its menu (`vehicle_mfd_open(H, src, 0, "ASSEMBLY_LINE")` and `mfd_order()` in `code/modules/assembly/assembly_industrial.dm`). Live assemblies also define `BUS_NET` (internal buses, broken conduits) and `BLUEPRINT_DIFF` (sections that no longer match the plan) through `/datum/mfd_page_provider/assembly_buses` and `/datum/mfd_page_provider/assembly_diff` in `code/modules/assembly/assembly_buses.dm`; no player-facing opener calls those two on vehicles yet. See [assembly-core-civ13.md](assembly-core-civ13.md) and the player guide `Guide_to_Modular_Assemblies.md`.

