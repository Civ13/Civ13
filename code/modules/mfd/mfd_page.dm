// ============================================================
// The multi-function display's window (mfd.dm, docs/vehicle-mfd.md)
// ------------------------------------------------------------
// A glass screen in a bezel. The strip above it names the display ("MFD 1/2")
// and the vehicle; the soft keys under it turn the pages (one key a page, the
// shown one lit, the number keys do the same) and open the other display.
// The bottom line of the screen is the page's status line, where a refusal
// from the server shows for a few seconds.
//
// The context display (context_mfd.dm; its readings carry "ctx") follows the
// character between vehicles and their own status. Its strip reads CONTEXT
// and what it follows (VEHICLE, STATUS, or PINNED in amber) in place of
// "MFD 1/2". Its key bar has no key for a second display: at the right end
// stand STATUS (lit while it shows the character's own status pages) and PIN
// (lit and reading PINNED while the shown source is held as the character
// moves on). The backquote key (`) works STATUS and P works PIN, keys no
// page's own keyboard uses; a held key does not repeat. The ordinary
// displays are untouched by any of this.
//
// A page is drawn by its own renderer when it has one and by the generic one
// when it has none: its reading as a table of names and values, lists
// flattened, so a vehicle's new page shows before it gets art. Renderers are
// kept by the vehicle's kind and the page (PAGES in the script: 'train/DRIVE',
// 'hull/HELM', 'aircraft/FLIGHT', 'vehicle/DRIVE', 'airship/HELM', 'submersible/DIVE', 'hull/SONAR', 'reactor/REACTOR', 'personal/HEALTH', 'train/TRAIN', 'building/PLAN', 'room/ROOM', 'travel/TRAVEL', 'work/WORK', 'spacecraft/DOCK', 'spacecraft/TRAFFIC', 'evidence/PEOPLE', 'grid/GRID', 'home/HOME'), from the reading's kind (/atom/proc/mfd_kind(); "personal" for a character), so two kinds
// of vehicle may each have a page of the same name. A page's keys and orders
// work only under its own kind.
//
// The train (kind "train", code/modules/1713/train_mfd.dm):
//
// - DRIVE: speed dial, regulator, reverser, brake, the gauges for the kind of
//   engine, the train's figures, what the cab reads ahead, every warning and
//   a key for every control at the viewer's station. W/S or up/down work the
//   regulator, space brakes, R reverser, H whistle, L headlamp, B bell, X sand.
// - LINE: a scope of the track ahead, the train at the bottom and its heading
//   up the screen: the path, the legs of switches not taken, switches, signals,
//   station boards, a train in the way, the end of the track or the map's
//   edge, and how far the train runs if the brake goes on now. Beside it the
//   same things listed by distance, and the range keys.
// - STOP: the last tiles up to standing cars, a station board or the end of
//   the track, as the docking view does it for pods. A strip of the rails with
//   the train at its foot, the chosen stop marked across them and the run the
//   brake would need drawn up from the train (red once it passes the mark);
//   the tiles left in large figures, the time to run, the room in hand, a band
//   that says BRAKE NOW, the closing speed against the limit to buffer up, a
//   lamp for each thing the stop asks for with the fault of the first dark one
//   under them, the places to stop at (click one to choose it) and the same
//   control keys and keyboard as DRIVE.
// - TRAIN: the guard's journal, only to read. The train's figures in a strip
//   (vehicles, length, weight against the engines' pull, handbrakes, tail
//   lamp), then what wants attention, the gravest first (seized or hot axle,
//   wrecked, a handbrake on with an engine driving, overloaded, no tail lamp,
//   dry axle boxes), then the train drawn front to the left, a block a
//   vehicle as long as its tiles with the reader's own marked, and a row a
//   vehicle. A train too long for the rows goes to two columns of shorter
//   rows, then to leaves turned in the window alone (the keys under the rows,
//   left and right, or a click on the drawn train): no order is sent.
// - FLIGHT (aircraft_mfd.dm): a height tape with her own height large on it,
//   the ground under her, the highest ground ahead beside it, the height she
//   is set to hold and her ceiling; the flight state and the autopilot as
//   annunciators; a compass with the heading and its runway number; the
//   throttle gears with the stall and landing gears marked and the ground
//   speed; fuel, endurance and the engine; every warning and the pilot's
//   keys. W/S or up/down work the throttle, A/D or left/right turn, Q/E or
//   PageUp/PageDown climb (takeoff on the ground) and descend.
// - ILS: the cross-pointer of the tuned approach, a needle for the beam and
//   one for the glide path with a flag for each that is not received; the
//   lamps of approach mode and the markers; the tuned approach's figures and
//   a band that says what to do; the approaches to tune, nearest first (click
//   one); keys for approach mode, ILS off and sending word ahead.
// - AUTO: what the autopilot is doing, large; a plot of the land, north up,
//   with her, the runways and the way each is landed on, and the edge or
//   runway the plan flies for; the plan's legs; the runways a plan can end on
//   (click one to reckon the trip: fuel needed against fuel held) and the
//   keys to set, force, cancel and refresh.
//   On the aircraft's pages a passenger sees the keys dark: only the pilot
//   works them.
//
// A ship or boat (kind "hull", code/modules/naval/hull_mfd.dm):
//
// - HELM: the engine-order telegraph, full ahead at the top, the step ordered
//   lit and the steps her drives cannot give dashed; lamps for the anchor,
//   running dark, a grapple, the lookout and a berth; her drives with what
//   each pushes and its fuel; a compass rose with the ship on her heading,
//   the wind blowing in from where it comes, the heading she is coming round
//   to and a band outside the ring for how fast this wind drives her on each
//   heading (green and thickest where she is at her best, red where her sails
//   luff); beside it her course, her pace against the best she could make on
//   it, her rudder and how fast her bow swings; the wind, how far off her bow
//   it blows and her point of sail; how far she is off the line she follows;
//   what lies on her course; what the helm refuses; and a key for every order
//   the tiller's menu has.
//   W/S or up/down move the telegraph a step, Q/E or left/right bring her
//   round to port or starboard, A drops or weighs the anchor.
// - HULL: a band for the worst of her state, the bilge as a tank with the
//   mark where she goes awash, holes, patches, seams, seep, fouling and
//   pumps, what holds her, her compartments drawn in profile with the bow to
//   the left and the water in each, her build and the ledger's notes.
// - WATCH: everyone aboard and where they stand (the unfit greyed), the
//   lookout, what is called ahead, a count for each station and the ship's
//   work that is due.
// - CHART: a plot with north up and the ship in the middle on her heading:
//   the square her lookout sees to (the game counts tiles squarely), ships,
//   unknown contacts, boats and aircraft where they lie, harbours green when
//   they would take her and red when not, anything beyond the plot pinned to
//   its edge; the channels between leading marks (harbour_approach.dm) as a
//   dashed line through the two marks, red when she cannot come in by it,
//   faint while the marks are not made out. A press on the plot lays a line there: its legs, amber until
//   she follows it and green then, her outline at each turn, each leg's time,
//   and a fan as wide as she may be off it by the end of each leg. ADD PLACES
//   makes the next presses carry the line on instead of laying a new one.
//   Beside the plot her position, the line's length, time and legs, the
//   contacts, harbours and channels by distance, the keys for the line, the
//   key that makes for a berth (B) and one for each channel near by.
// - DIVE (a diving hull, hull_diving.dm; on the tiller it only reads, at the
//   diving station it has the key): SURFACED, DIVED or LOST TRIM, large; the
//   sea in section from the surface to the abyss with the seabed where she
//   lies, the mark of her rating, red across what her hull is not built for
//   and her on the surface, in her zone or on the bottom; the air bank as a
//   bar with the mark of what blowing her tanks takes (red when it will not
//   bring her up); her ballast against her tiles; the bilge with the most
//   she may carry down and the mark where she loses her trim; the air in
//   each sealed compartment, lowest first; the deep plating; the station and
//   its power; what stops her in a box of its own; and the Dive or Surface
//   key. No keyboard.
// - SONAR (the sonar station of a built hull, hull_sonar.dm): a round scope,
//   north up, the boat in the middle, with rings of range out to the reach
//   of the last sweep; the contacts as numbered marks where they bear (a
//   diamond for a boat, a disc for an animal, a dart over a mark that lies
//   above her and under one below); the rock and the bottom a ping met as
//   arcs each of the eight ways, shaded beyond (amber, red within three
//   tiles), with the eight distances in figures under the scope. An old
//   sweep dims. Beside it the last sweep (LISTEN or PING) and its age, the
//   storey she listens at, both ranges, lamps for the ping and the breaker,
//   the contacts listed nearest first and the keys the board offers. A
//   refusal stands in place of the scope. No keyboard.
//
// A car, truck, APC or tank (kind "vehicle",
// code/modules/1713/machinery/modular_vehicles/vehicle_mfd.dm):
//
// - DRIVE: a speed dial up to the top gear's speed, the gears with the one in
//   lit, forward or reverse, the engine, the tank in litres with the range it
//   gives (a tile is a metre), the fuel gauge's own lines, every warning and
//   a key for each thing the wheel and the lever do (the driver only).
// - HULL: the vehicle from above, nose up: each armour side in the colour of
//   its worst plate, every wheel or track where it runs, the engine and the
//   tank; beside it the sides and the running gear listed, worst first.
// - GUN: a dial with the hull nose up and the gun where it bears from the
//   nose, north marked on its rim; the breech, the weapon, the rounds within
//   reach, the range against the furthest, and the keys of the station. A
//   seat with no turret says so.
// - CREW: a lamp for each station, the hull plan with the gun on it, the gun,
//   the engine, fuel and the range left, and every warning.
//   These pages take no keyboard: the keys on the glass are clicked.
//
// An airship (kind "airship", code/modules/naval/air_hull_mfd.dm):
//
// - HELM: the telegraph as a ship's; a height block that lights ALOFT or
//   LANDED (amber while she changes height, red when she sinks, flashing when
//   she falls) and HOLDING while she holds her position; her lift as a bar
//   against the mark of her load, red under it; the compass with her on her
//   heading, the heading she comes round to and the wind; her engines with
//   their fuel; what the helm has to say; and a key for every other order of
//   the helm's menu. W/S or up/down move the telegraph a step, Q/E or
//   left/right bring her round. No sails: only engines drive her.
// - GAS: her gas cells from above, bow up, each where it hangs from the helm
//   (a diamond), numbered from the bow: the gas stands in a cell from its
//   foot, cyan for helium and amber with a flagged corner for hydrogen, which
//   burns; a red frame and marks for holes, a red cross for a burnt cell.
//   Beside it the cells listed worst first, a band for the worst of her
//   state, lift against load with what is to spare, and the warnings.
//
// The reactor desk (kind "reactor", code/modules/naval/hull_reactor_desk.dm):
//
// - REACTOR: how the reactor stands, large (running, shut down, scrammed,
//   ruined), and the desk's breaker; the core temperature as a figure, the
//   band it stands in and a bar marked where the reactor sends its marks (full power, alarm,
//   scram, burn-out; the naval plant's 30, 45, 60 and 80 otherwise); every other gauge the reactor sends,
//   a bar for one with a ceiling and a line for the rest, amber when it
//   warns; the notices; and a key for every control the desk offers, the
//   scram in red across the foot. The gauges are drawn from the list, so
//   any crewed reactor shows. A refusal stands in place of the gauges. No
//   keyboard.
//
// The personal submersible (kind "submersible", code/modules/naval/submersible_mfd.dm):
//
// - DIVE: SURFACE, SUBMERGED or DOCKED, large; the same section of the sea
//   with its rating; the seats with the pilot's marked; a sonar rose, north
//   up, with a beam each way out to the rock the last ping met (amber, red
//   within three tiles) or to the rim over open water, and the four echoes in
//   figures; the cabin air (oxygen against a fresh cabin, CO2, temperature,
//   a lamp for breathable) and a lamp for the lamps; battery, hull and
//   oxygen flask; what stops a dive, a docking bay that is close and the
//   other notices; and the keys of the seat (the pilot dives, surfaces, docks
//   and launches; anyone aboard works the lamps and the sonar). No keyboard.
//
// - HEALTH, NEEDS, GEAR, CONDITIONS: a character's own display
//   (personal_mfd.dm). HEALTH is the health doll large, every limb with what
//   examining yourself says of it, and the body's vitals. NEEDS is food,
//   water, the toilet, cleanliness and mood. GEAR lists what is worn and held
//   with its condition, dirt and parts; a row looks at the item. CONDITIONS
//   is everything wrong just now as strips, worst first. Their panels are
//   rewritten only when what they show changes, so a click or a scrolled
//   list is not lost to the next reading.
//
// The building plan (kind "building", code/modules/multiz/storey_plan_mfd.dm):
//
// - PLAN: one storey of the building round the viewer as a floor plan, north
//   up, in the house designer's symbols (house_designer.dm) on dark glass:
//   floors by what they are laid of, walls, doors, windows, pillars, braces,
//   stairs and fittings, the storey under it drawn faint (over a storey under
//   the floor, the ground floor's walls), a red frame on a tile at fault and
//   the viewer as an amber mark, only on the storey they stand on. Beside it
//   the storeys from the top down, the shown one lit, the viewer's marked YOU
//   and a red dot with the count where tiles are at fault (click one to show
//   it); the keys UP, DOWN and MY STOREY (PageUp or up, PageDown or down,
//   Home), TRACE (T), which traces the storey stood on onto a blank sheet
//   or house plan in hand and is dim while another storey shows, and
//   DESIGNER (D), which opens the held house plan in the house designer at
//   the storey shown, the server's refusal of either in the status line;
//   the tile last clicked with the server's answer about it (what
//   stands there; on SUPPORT what holds it up); and a key to the symbols on
//   the storey shown.
// - SUPPORT: the same plan with each floor tinted by how it is held (green
//   with a storey or more to spare, amber at its limit, red sagging or held
//   by nothing, teal held by a hull or as laid), the supports that hold the
//   storey drawn brighter than the rest of the storey under it, the tiles
//   they reach between them lit where no floor is laid yet, with a line
//   round them, and a dashed square for each pillar or beam that reaches
//   two tiles or more.
// - SERVICES: the plan with its walls faint and what runs through the storey
//   bright: cables as yellow lines, pipes as blue bars, line shafts as pale
//   bars, a ring for a cable riser and a square for a gear box, each with an
//   arrow for the storey it joins (up, down or both). One that joins nothing
//   is red, with "!" or "?" and a red frame. A built wall of the storey stood
//   on, once clicked, offers FISH CABLE (C) and FISH PIPE (P) in the TILE box
//   (storey_plan_fish.dm): the answer comes back into that box when the work
//   is done, which can take a while when a chase is cut first.
// - WATER: each floor tinted by the water standing on it: dry neutral, then
//   deepening blues for a few inches, knee-deep and chest-deep, and a pale
//   hatched tile with a white frame where it is full to the ceiling. The key
//   is the legend of the five bands.
// - EXITS: the plan faint with the ways off the storey lit in green: ways up
//   and down, where stairs arrive, stairs, ladders, doors and steps onto the
//   hill beside (an arrow out of the house); folded stairs in amber. A storey
//   with no way off it in the part seen says so in a red box in the side
//   column and in the heading.
// - SHEET: the house plan sheet in the viewer's hand (R.d.sheet, pegged out
//   or traced) against what stands: the building faint, and each tile the
//   plan asks something of (the storey's pp and ps rows) drawn with the
//   plan's piece - green where all of it is built, amber where some is, a
//   dashed pale frame where none is yet. The heading names the sheet and the
//   plan storey shown, or says the plan does not reach this storey; with no
//   sheet in hand the page asks for one. The dot of a storey is amber and
//   counts the tiles still to build.
//   The rows of the storeys come only when they change (R.d.storeys,
//   R.d.supports): the window keeps the last it had. The six pages share
//   one body, moved into the page that shows. The red dot of a storey in the
//   list counts the faults of the page shown (R.d.faults_by, else R.d.faults),
//   and a tile clicked asks the server what that page says of it.
//
// The room the character stands in (kind "room", code/modules/mfd/context_room.dm;
// only on the context display, indoors):
//
// - ROOM: the room as Look Around reads it. On the left its name large
//   (UNNAMED ROOM and a word on Describe This Room when nobody described
//   it), the storey and the tiles it covers, the description (it scrolls
//   when it is long), an amber note when renovation left it more than one
//   description, a key for each detail, and the keys LOOK AROUND (L) and
//   BUILDING PLAN (B, dim when there is no plan to show). On the right the
//   ways out, each a key that walks there, with an arrow and the word for
//   where it lies and how far; and the fixtures, nearest first, a row a
//   name with its count, where it stands and how far, and WALK and LOOK.
//   Orders: exit (its key), walk and look (the fixture's id), detail (its
//   name), around, plan. Every name and text here is a player's: it is
//   escaped, and a row's order is found by the row's number in the reading.
//   The panels are rewritten only when what they show changes.
//
// The character out on foot (kind "travel", code/modules/mfd/context_travel.dm;
// only on the context display, outside a closed room):
//
// - TRAVEL: on the left a compass rose, north up, with a dart for the way the
//   character faces, the wind blowing in from where it comes, an amber dashed
//   run for a click-to-move walk and a dot on the inner ring for each mark
//   (green a rally point, red an enemy spotted); under it the land and the
//   ground underfoot and what is CARRIED of the gear that makes the page
//   exact (COMPASS, RADIO, THERMO: lit when carried), then the SKY: the
//   weather, the air, the wind and the outlook, with the time of day and the
//   season. On the right the kinds of ground in sight, most first, with where
//   the nearest lies; the WAYS ON, the edges of this land that lead to
//   another; the walk in progress with STOP (X) and the marks the character
//   knows of, a rally point with a WALK key and an enemy spotted in red with
//   none; then side by side the PLACES the character remembers and their own
//   FINDS, newest first, in lists that scroll. A place in this land is
//   clicked to walk to it; its FORGET asks again as SURE? and REMEMBER (R)
//   has the game ask the name of this spot. FORGET (F) of the finds asks
//   again as FORGET ALL?; both are sent only when pressed a second time
//   within three seconds.
//   The page shows only what the character can know: a distance is in tiles
//   when the reading carries one (dist >= 0, a compass) and otherwise the
//   reading's rough word ("close", "a way off"); the air is a temperature
//   only when the reading has one (a thermometer), else how it feels.
//   Orders: mark (the mark's id), stop, forget, remember, goplace and
//   unremember (the place's number). Land names, the names on the marks, the
//   places and the finds are players' words: escaped, and an order is found
//   by the row's number in the reading.
//
// The character at work (kind "work", code/modules/mfd/context_work.dm; only
// on the context display):
//
// - WORK: IN HAND, the timed action in progress - how far along it is, large,
//   over a bar, the seconds left, and what is worked on and with; and STATION,
//   the station worked while the character stands at it - its name and where
//   it stands, its job, a bar and the time left when it has a measure, and an
//   amber line when something stops it. OPEN (O) calls the station's own menu
//   when it has one; one worked by hand says so and has no key. Either part
//   may be absent; with neither the page reads NO WORK IN HAND. Order: open.
//   Names and jobs are the game's and players' words: escaped.
//
// The orbital pod or the spacecraft's helm (kind "spacecraft",
// code/modules/space/docking_view.dm; only on the context display):
//
// - DOCK: the craft's name, her propellant as a bar out of the tank, her
//   speed and, for a pod, the frame, the heading and how far it is off a
//   square one; for a ship whether she lies docked. Under it the site or
//   port read against: its name, the range and the closing speed (red over
//   the speed a pod may bump at), the offsets small, and the docking lamps
//   as a row, lit or dark, each with what it waits for as its tooltip. Out
//   in the lanes a ship reads NOTHING NEAR TO DOCK WITH. Warnings are amber
//   and a line in red says why the thrusters will not fire. DOCKING VIEW (O)
//   opens the docking view when the reading allows it (can_open). The page
//   only reads: she is flown from the docking view.
//   At a port with a lit docking beacon (guide) a needle shows how far a
//   ship's hatch is off the corridor's centre line and a bar how fast she
//   closes, with the safe speed marked. AUTODOCK (A) hands a ship to her
//   docking autopilot or takes her back. Orders: open, auto.
//   Names, lamps and warnings are the game's and players' words: escaped.
// - TRAFFIC (code/modules/space_traffic/space_traffic_page.dm): what flies and
//   drifts round her on a square plot, north up, in metres: craft that answer
//   her transponder as diamonds with the way they move, the rest as rings,
//   rocks as grey rings, satellites as bars, station modules as squares, the
//   corridors of lit docking beacons dashed, and in the lanes the chart's
//   asteroid fields and storms as shaded squares. Anything on a path that
//   meets hers is amber, and red when it is about to. Beside it the craft near
//   with range and closing speed, and the last call of the station's traffic
//   control with the answers. Orders: answer (wilco, unable, again, dock,
//   depart), xpdr, auto.
//
// The safehouse (kind "home", code/modules/mfd/home_mfd.dm): HOME, the building
// the character stands in and whether it can be claimed, where their safehouse
// lies, who lives there, whom to ask in and who asks them. It keeps no state
// but the order that waits for its second press (HMASK).
//
// The investigator's notebook (kind "evidence", code/modules/mfd/evidence_mfd.dm;
// a display of its own, opened by the Evidence Display verb):
//
// - PEOPLE: everyone the character remembers, the last seen first, in a list
//   that scrolls and keeps its place: a row a person, the name they know
//   with how the person looked beside it, or only the look for a stranger,
//   when and where they were last seen, and tags (STRANGER, FADING, MASKED,
//   PINNED). The row with self set is the character themselves: tagged YOU,
//   no last seen or where ("This is you." on the right), its names without
//   when they were learned, and FORGET dim. The row picked (a click, or up and down) is read out on the
//   right: the name large, the look, last seen and where, each name known
//   with when it was learned, an amber box when the memory is fading and a
//   word when they were seen to mask; under it PIN TO CASE (P), WRITE
//   RECORD (R, dim without a blank sheet in hand, with the hint to hold one)
//   and FORGET (F), which asks again and goes only on a second press within
//   three seconds.
// - THINGS: the objects they chose to remember, a row a thing with where and
//   when it was last seen and its own PIN (PINNED and dim once on the board)
//   and FORGET (SURE? first).
// - RECORDS: the person records carried or within reach, a row a record:
//   who it is about (CANNOT READ in amber when it is in a language they do
//   not know), when it was written, the fingerprint cards clipped to it,
//   whether it has notes, CARRIED or IN REACH, whether they remember the
//   person, and READ and COPY (dim without a blank sheet; the foot says so).
// - CASE: the case board. The pins are cards hung round the edge of the
//   board in the order pinned, clockwise from the top left (a dot for a
//   person, a hollow square for a thing, the note under the label), and
//   the links are strings drawn across the middle on a canvas under them,
//   each with its label; a string between two pins of one side sags inward.
//   A click picks a pin and a second pairs them (a third lets the oldest
//   go, a click on a picked pin or on the board lets go, Esc lets all go);
//   the strings of a picked pin are lit, and two picked pins not yet tied
//   are joined by a dashed line. On the right SELECTED reads the pin picked
//   (label, note, strings) or the pair and what ties them, with LINK (L, two
//   pins: the server asks the label), NOTE (N, one pin: the server asks
//   the note) and UNPIN (U, one pin); STRINGS lists the links, a click picking the two
//   pins and CUT removing the string; CLEAR BOARD asks again as SURE?.
//   Orders: forget, pin, record (the person's or thing's id), read, copy (the
//   record's ref), unpin, note (the pin's id), link ("idA|idB"), unlink (the
//   link's number), clear. Every name, look, label, note and place is a
//   player's word and may arrive html-encoded: it is decoded, then escaped,
//   and never goes into a script (the canvas draws labels as text). What is
//   picked is kept in the window across readings and dropped when its id is
//   gone; the lists are rewritten only when they change and keep their scroll.
//
// The grid control panel (kind "grid", /obj/structure/grid_panel; a display
// of its own at a power station's operator console, one electrical grid):
//
// - GRID: a band across the top, then two lists side by side.
//   The band: the current large (AC, DC, or DEAD for a grid with none) over
//   the tier (LV, MV, HV); the frequency in large figures over a scale from
//   45 to 51 Hz with 50 marked and the band a healthy grid keeps, the figures
//   and the pointer amber with a SAGGING tag while the reading says so (DC
//   and a dead grid read no frequency); and the load: demand against supply
//   in figures over a bar scaled to the largest of supply, demand and the
//   weakest cable's rating, the bar amber past 85% of the rating and red
//   past it, short of supply or overloaded, a green mark at the supply and a
//   red one at the rating, then LOADING (demand as a share of the rating, a
//   dash while the rating is unknown), SPARE or SHORT, LINE LOSS and IDLE.
//   Under the band a line for each warning: the weakest cable overheating
//   (red), demand over supply (red), the frequency sagging (amber), sources
//   idle on the wrong current (amber).
//   SWITCHGEAR, on the left, is the grid's fuses, breakers and isolators, a
//   row a device: its one-line symbol (a square on the line for a breaker,
//   filled when closed; a box with the line through it for a fuse; a blade
//   for an isolator, lifted when open; red when tripped), the name over its
//   kind, CLOSED, OPEN, TRIPPED or BLOWN, the setting in kW, the way to it
//   and the tiles, and for a switchable one a key that says what it will do
//   (OPEN or CLOSE; amber when closing would join two grids out of step).
//   An open device with a sync reading has a second line: a synchroscope, in
//   step at the top, its needle at the angle, green when the reading says ok,
//   with both frequencies, the slip and the angle, and IN STEP or OUT OF STEP.
//   TRANSFORMERS & CONVERTERS, on the right, a block a machine: an arrow
//   into the busbar (IN, green: it feeds this grid) or out of it (OUT), the
//   name, a bar of its output against its rating with the share, what it
//   draws, gives and is rated at, and its status in amber (RUNNING when the
//   status is empty). Both lists scroll, keep their place and say so when
//   they are empty. Order: toggle (the device's id, found by the row's number
//   in the reading). Names and statuses are the game's and players' words:
//   escaped, never into a script.
//
// One block of data where the server puts the first reading: REF, this
// display's ref for the links, and FIRST (mfd.dm reading()). The server calls
// mfdData(json) with each later reading and mfdSay(text) with a refusal.
// Raw string: no DM interpolation inside, and never a double quote followed
// by a closing brace. Plain ES5 for the embedded browser.
// ============================================================

/// Returns the HTML page source of the multi-function display.
/proc/vehicle_mfd_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Display</title><style>
html,body{height:100%}
body{background:#15191c;color:#9fe8f0;font-family:Consolas,'Lucida Console','Courier New',monospace;font-size:12px;margin:0;overflow:hidden;-ms-user-select:none;user-select:none}
#bezel{display:flex;flex-direction:column;height:100%;box-sizing:border-box;padding:0 10px;background:#1b2024;border:1px solid #2e363b;border-bottom-color:#0b0d0f;border-right-color:#0b0d0f}
#top{flex:0 0 26px;height:26px;line-height:26px;display:flex;white-space:nowrap;color:#8d979c;letter-spacing:2px;font-size:11px}
#slot{flex:0 0 auto;color:#c9d2d6}
#slot i{font-style:normal;color:#9fe8f0}
#slot i.pin{color:#ffb53d}
#title{flex:1 1 0;min-width:0;text-align:center;overflow:hidden;text-overflow:ellipsis;color:#c9d2d6;padding:0 12px 0 14px}
#pname{flex:0 0 auto;color:#ffb53d}
#screen{flex:1 1 0;min-height:0;display:flex;flex-direction:column;background:#050b0f;border:2px solid #06090b;border-radius:5px;box-shadow:0 0 0 1px #343d43;overflow:hidden}
#view{flex:1 1 0;min-height:0;position:relative}
.pg{position:absolute;left:0;top:0;right:0;bottom:0;padding:8px 8px 6px 8px;box-sizing:border-box;display:none;overflow:hidden}
#status{flex:0 0 32px;height:32px;box-sizing:border-box;border-top:1px solid #1c4a55;margin:0 8px;padding:2px 2px 0 2px;font-size:11px;line-height:14px;color:#4f8f9a;overflow:hidden}
#status.say{color:#ff8a70}
#keys{flex:0 0 46px;height:46px;display:flex;align-items:center}
.sk{flex:0 0 auto;min-width:92px;height:30px;line-height:28px;box-sizing:border-box;margin-right:8px;padding:0 9px 0 10px;text-align:center;background:#2a3136;border:1px solid #454f55;border-bottom-color:#0c0f11;border-right-color:#0c0f11;border-radius:3px;color:#aab4b9;font-family:inherit;font-size:12px;letter-spacing:1px;cursor:pointer;white-space:nowrap;position:relative}
.sk small{color:#6d787e;font-size:10px;margin-right:6px}
.sk:hover{color:#ffffff;border-color:#7d8a91}
.sk:active{background:#1c2226}
.sk.cur{color:#9fe8f0;background:#1e282d;border-color:#2a7f8f}
.sk.cur:before{content:'';position:absolute;left:8px;right:8px;top:-9px;height:3px;background:#9fe8f0}
.sk.off{color:#596267;cursor:default;border-color:#30383d}
.sk.off:hover{color:#596267;border-color:#30383d}
#kfill{flex:1 1 0}
#brand{flex:0 1 auto;min-width:0;overflow:hidden;white-space:nowrap;color:#596267;font-size:10px;letter-spacing:2px;margin-right:12px}
.col{display:flex;flex-direction:column;height:100%}
.sec{border:1px solid #1c4a55;margin-bottom:6px;background:#07121a}
.sec h2{font-size:11px;font-weight:normal;letter-spacing:2px;margin:0;padding:2px 6px;color:#04090c;background:#2a7f8f;white-space:nowrap;overflow:hidden}
.sec h2 span{float:right;letter-spacing:0}
.sec h2 span span{float:none}
#n_fv:not(:empty){margin-right:8px}
.in{padding:5px 6px}
.k{color:#4f8f9a;letter-spacing:1px;font-size:10px}
.v{color:#e6fdff;font-size:14px}
.v small{color:#4f8f9a;font-size:11px}
.bad{color:#ff7a66!important}
.amb{color:#ffc869!important}
.ok{color:#7be495!important}
.dim{color:#4f8f9a!important}
.g{display:flex;flex-wrap:wrap}
.c{flex:0 0 50%;width:50%;box-sizing:border-box;padding:2px 2px 4px 2px;white-space:nowrap;display:flex;justify-content:space-between;align-items:baseline}
.c.odd{padding-right:12px}
.c.even{padding-left:12px}
.c.wide{flex:0 0 100%;width:100%}
.gr{display:flex;justify-content:space-between;align-items:baseline;white-space:nowrap}
.bar{position:relative;height:11px;border:1px solid #2a7f8f;margin:3px 0 10px 0;background:#04090c}
.bar i{position:absolute;left:0;top:0;bottom:0;background:#9fe8f0}
.bar b{position:absolute;top:-3px;bottom:-3px;width:2px;margin-left:-1px;background:#ff5d4a}
.bar b.g2{background:#7be495}
.lamps{display:flex;flex-wrap:wrap}
.lamp{flex:0 0 auto;margin:0 4px 5px 0;padding:4px 5px 4px 6px;border:1px solid #1c4a55;color:#35626c;font-size:11px;letter-spacing:1px;white-space:nowrap}
.lamp.lit{border-color:#9fe8f0;color:#04090c;background:#9fe8f0}
.lamp.red{border-color:#ff5d4a;color:#04090c;background:#ff5d4a}
.lamp.amber{border-color:#ffb53d;color:#04090c;background:#ffb53d}
.lamp.green{border-color:#7be495;color:#04090c;background:#7be495}
#d_left{flex:0 0 258px;width:258px}
#d_mid{flex:0 0 246px;width:246px;margin-left:8px}
#d_right{flex:1 1 0;min-width:0;margin-left:8px}
#dial{display:block;width:244px;height:226px}
.fill{flex:1 1 0;min-height:0;margin-bottom:0}
#notches{display:flex}
.nt{flex:1 1 0;height:20px;line-height:20px;text-align:center;border:1px solid #1c4a55;margin-right:4px;color:#35626c}
.nt.last{margin-right:0}
.nt.lit{background:#ffb53d;border-color:#ffb53d;color:#04090c}
.nt.zero.lit{background:#7be495;border-color:#7be495}
.two{display:flex}
.two .half{flex:1 1 0;min-width:0}
.big{display:inline-block;min-width:26px;height:26px;line-height:26px;padding:0 6px;text-align:center;border:1px solid #1c4a55;color:#35626c;font-size:15px;margin-right:4px}
.big.lit{background:#9fe8f0;border-color:#9fe8f0;color:#04090c}
.big.amber{background:#ffb53d;border-color:#ffb53d;color:#04090c}
.big.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
.line{padding:3px 2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;display:flex;justify-content:space-between}
#warns{overflow:hidden}
.w{padding:4px 6px;margin-bottom:4px;border-left:4px solid;background:#0b1a22;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.wg{display:flex;flex-wrap:wrap;margin-right:-4px}
.wg .w{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box;margin-right:4px}
#ctl,#sctl,#hctl{display:flex;flex-wrap:wrap;margin-right:-4px}
button{background:#0b1d26;color:#9fe8f0;border:1px solid #2a7f8f;font-family:inherit;font-size:11px;cursor:pointer;margin:0 4px 4px 0;padding:0 5px;height:30px;white-space:nowrap;overflow:hidden;text-align:left}
button:hover{border-color:#e6fdff;color:#e6fdff}
button:active,button.hit{background:#9fe8f0;color:#04090c}
button.on{background:#2a7f8f;color:#04090c}
button.stop{border-color:#ffb53d;color:#ffc869}
button.stop.on{background:#ffb53d;color:#04090c}
#ctl button,#sctl button,#hctl button{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box}
#ctl button u,#sctl button u,#hctl button u,#cctl button u{float:right;margin-top:1px;text-decoration:none;color:#4f8f9a;font-size:10px}
#ctl button:hover u,#ctl button:active u,#sctl button:hover u,#sctl button:active u,#hctl button:hover u,#hctl button:active u,#hctl button.on u,#cctl button:hover u,#cctl button:active u{color:inherit}
#watch,.watch{color:#ffc869;padding:6px 2px;line-height:16px}
#khelp,#skhelp,#hkhelp{color:#4f8f9a;font-size:10px;line-height:13px;margin-top:2px}
#scopebox,#c_box{flex:1 1 0;min-width:0;height:100%;position:relative;border:1px solid #1c4a55;background:#03070a;box-sizing:border-box}
#scope,#plot{display:block;position:absolute;left:0;top:0}
#l_side{flex:0 0 232px;width:232px;margin-left:8px}
#items{overflow:hidden}
.it{display:flex;padding:2px 2px;white-space:nowrap;border-bottom:1px solid #0e2a33}
.it .n{flex:0 0 34px;width:34px;text-align:right;margin-right:8px;color:#e6fdff}
.it .t{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px}
.it.cut{border-bottom:1px dashed;border-top:1px dashed;margin-top:-1px}
#ranges{display:flex}
#ranges button{flex:1 1 0;text-align:center;margin:0 4px 0 0}
#ranges button.last{margin-right:0}
#gen{display:flex;height:100%}
.gcol{flex:1 1 0;min-width:0;margin-right:10px}
.gcol.last{margin-right:0}
.gt{display:flex;padding:2px 4px;border-bottom:1px solid #0e2a33;white-space:nowrap;height:15px;line-height:15px}
.gt .gk{flex:0 0 42%;width:42%;overflow:hidden;text-overflow:ellipsis;color:#4f8f9a;letter-spacing:1px;font-size:11px}
.gt .gv{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;text-align:right}
#none{position:absolute;left:0;right:0;top:45%;text-align:center;color:#4f8f9a;letter-spacing:3px;text-indent:3px}
#s_left{flex:0 0 200px;width:200px}
#s_mid{flex:1 1 0;min-width:0;margin-left:8px}
#s_right{flex:0 0 306px;width:306px;margin-left:8px}
#stripbox{flex:1 1 0;min-height:0;position:relative;background:#03070a}
#strip{display:block;position:absolute;left:0;top:0}
#s_fig{display:flex;align-items:center}
#s_bigbox{flex:0 0 132px;width:132px;text-align:center;overflow:hidden}
#s_big{font-size:92px;line-height:104px;height:104px;margin:-8px 0 -6px 0;color:#e6fdff;letter-spacing:-4px;white-space:nowrap;overflow:hidden}
#s_unit{font-size:10px;letter-spacing:1px;color:#4f8f9a;white-space:nowrap;padding-bottom:2px}
#s_side{flex:1 1 0;min-width:0;margin-left:10px;border-left:1px solid #0e2a33;padding-left:10px}
#s_side .c{padding:9px 0}
#s_alert{flex:0 0 52px;height:52px;box-sizing:border-box;border:1px solid #1c4a55;margin-bottom:6px;padding:0 10px;display:flex;align-items:center;justify-content:space-between;white-space:nowrap;overflow:hidden;color:#4f8f9a;background:#07121a;letter-spacing:1px}
#s_alert b{font-size:21px;letter-spacing:2px}
#s_big.none{font-size:48px;letter-spacing:0;color:#4f8f9a}
#s_alert.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
#s_alert.amber{border-color:#ffb53d;color:#ffc869}
#s_alert.green{border-color:#7be495;color:#7be495}
.sx{position:relative;height:13px;margin-top:-7px;font-size:10px;letter-spacing:1px}
.sx span{position:absolute;top:0;white-space:nowrap}
#s_note{color:#4f8f9a;font-size:11px;line-height:14px;height:28px;overflow:hidden}
.lamp.next{border-color:#ffb53d;color:#ffc869}
#s_lamps .lamp{padding:5px 9px;font-size:12px}
#s_fault{height:32px;line-height:16px;font-size:12px;color:#ffc869;padding:0 2px;overflow:hidden}
#s_targets{overflow:hidden}
.tg{display:flex;align-items:center;height:28px;box-sizing:border-box;padding:0 6px;margin-bottom:4px;border:1px solid #0e2a33;white-space:nowrap;cursor:pointer}
.tg:hover{border-color:#9fe8f0}
.tg.on{background:#1f1a0a;border-color:#ffb53d;color:#ffc869;cursor:default}
.tg .tk{flex:0 0 46px;width:46px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.tg .tn{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px}
.tg .ta{flex:0 0 auto;margin-left:6px;color:#e6fdff;font-size:14px}
.tg.more{cursor:default;border-style:dashed;color:#4f8f9a}
button.now{border-color:#ff5d4a;color:#ff7a66}
#sctl button u{position:relative;background:inherit;padding-left:5px}
#t_sum{display:flex;align-items:center}
.ts{flex:0 0 auto;padding:0 16px;border-left:1px solid #0e2a33;white-space:nowrap}
.ts.first{padding-left:2px;border-left:0}
.ts.last{padding-right:2px}
.ts .k{display:block;margin-bottom:1px}
.ts .v{font-size:18px}
.ts .lamp{display:inline-block;margin:2px 0 0 0;padding:3px 8px}
#t_load{flex:1 1 0;min-width:0}
#t_load .bar{margin:4px 0 1px 0}
#t_iss{display:flex;flex-wrap:wrap;margin-right:-4px}
#t_iss .w{flex:0 0 auto;width:calc(33.33% - 4px);box-sizing:border-box;margin-right:4px}
#t_iss .w small{font-size:11px;letter-spacing:0;margin-left:8px;color:#e6fdff}
#t_box{position:relative;height:104px;background:#03070a}
#consist{display:block;position:absolute;left:0;top:0}
#t_cols{display:flex}
.tcol{flex:1 1 0;min-width:0}
.tcol.tc2{margin-left:10px}
.tr{display:flex;height:18px;line-height:17px;box-sizing:border-box;white-space:nowrap;border-bottom:1px solid #0e2a33;border-left:3px solid transparent;padding:0 4px 0 5px;color:#9fe8f0}
.tr span{flex:0 0 auto;box-sizing:border-box;overflow:hidden;text-overflow:ellipsis;padding-right:8px}
.tr.hd{color:#4f8f9a;font-size:10px;letter-spacing:1px;border-bottom-color:#1c4a55}
.tr.r2{border-left-color:#ff5d4a;background:#1c0d0c}
.tr.r1{border-left-color:#ffb53d}
.tr.here{background:#0d2630}
.tr.r2.here{background:#241512}
.tr .xn{width:28px;text-align:right;color:#e6fdff}
.tr .xy{width:38px;padding-right:6px}
.tr .xv{flex:1 1 0;min-width:0;letter-spacing:1px;color:#e6fdff}
.tr .xw{width:58px;text-align:right;padding-right:14px;color:#e6fdff}
.tr .xe{width:104px}
.tr .xb{width:56px}
.tr .xa{width:66px}
.tr .xd{width:78px}
.tr .xl{width:136px}
.tr .xc{width:112px;padding-right:0;color:#e6fdff}
.tr .xo{flex:1.25 1 0;min-width:0;padding-right:0}
.tr.hd span{color:#4f8f9a}
.tr.hd .xn{letter-spacing:0}
.tr small{font-size:10px;color:#4f8f9a}
.tr u{text-decoration:none;display:inline-block;height:13px;line-height:13px;padding:0 4px;margin-right:6px;background:#e6fdff;color:#04090c;font-size:10px;letter-spacing:1px;vertical-align:1px}
#t_pgr{display:flex;align-items:center;height:26px;margin-top:4px}
#t_pgr button{flex:0 0 auto;height:22px;margin:0 4px 0 0;text-align:center;padding:0 10px}
#t_pgr .dim{margin-left:8px;font-size:10px;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#h_left{flex:0 0 258px;width:258px}
#h_mid{flex:0 0 246px;width:246px;margin-left:8px}
#h_right{flex:1 1 0;min-width:0;margin-left:8px}
#h_way{display:flex;align-items:stretch}
#h_way #rose{flex:0 0 232px}
#h_gauges{flex:1 1 0;min-width:0;padding:4px 2px 2px 10px;display:flex;flex-direction:column;justify-content:space-between}
#h_gauges .gbig{font-size:22px;line-height:24px;color:#e6fdff;letter-spacing:0;white-space:nowrap}
#h_gauges .gbig small{font-size:11px;letter-spacing:1px;color:#4f8f9a}
#h_gauges .bar{margin:2px 0 0 0}
.rud{position:relative;height:14px;margin:2px 6px 0 6px;border-bottom:1px solid #2a7f8f}
.rud u{position:absolute;bottom:0;width:1px;height:5px;background:#2a7f8f}
.rud u.m{height:10px;background:#9fe8f0}
.rud b{position:absolute;bottom:-1px;width:9px;height:12px;margin-left:-4px;background:#ffb53d}
.rud b.mid{background:#7be495}
#hctl button{padding-left:3px;padding-right:3px;font-size:11px;letter-spacing:-0.4px}
#plot{cursor:crosshair}
#cctl{display:flex;flex-wrap:wrap;margin-right:-4px}
#c_legs .it .n{min-width:20px}
#rose{display:block;width:232px;height:204px}
.tl{height:27px;line-height:25px;box-sizing:border-box;border:1px solid #1c4a55;margin-bottom:4px;padding:0 8px;color:#4f8f9a;letter-spacing:2px;display:flex;justify-content:space-between;white-space:nowrap;cursor:pointer}
.tl small{font-size:10px;letter-spacing:1px}
.tl:hover{border-color:#9fe8f0;color:#9fe8f0}
.tl.last{margin-bottom:0}
.tl.off,.tl.no,.tl.lit{cursor:default}
.tl.off:hover{border-color:#1c4a55;color:#4f8f9a}
.tl.no,.tl.no:hover{border-style:dashed;border-color:#1c4a55;color:#35626c}
.tl.lit,.tl.lit:hover{background:#ffb53d;border-color:#ffb53d;color:#04090c}
.tl.zero.lit,.tl.zero.lit:hover{background:#7be495;border-color:#7be495}
.dv{padding:4px 2px 4px 2px;border-top:1px solid #0e2a33}
.dn{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px;color:#e6fdff;margin-right:8px}
.bar.thin{height:5px;margin:4px 0 2px 0}
.ah{display:flex;align-items:center}
.ahn{flex:0 0 auto;font-size:46px;line-height:50px;color:#ffc869;letter-spacing:-2px;margin-right:10px}
.aht{flex:1 1 0;min-width:0}
.ahw{color:#e6fdff;font-size:14px;line-height:17px;max-height:51px;overflow:hidden;letter-spacing:1px}
.w.wr{white-space:normal;line-height:15px;max-height:45px;letter-spacing:0}
.txt{line-height:16px;color:#9fe8f0;overflow:hidden}
.band{flex:0 0 46px;height:46px;box-sizing:border-box;border:1px solid #1c4a55;margin-bottom:6px;padding:0 10px;display:flex;align-items:center;justify-content:space-between;white-space:nowrap;overflow:hidden;color:#4f8f9a;background:#07121a;letter-spacing:1px}
.band b{font-size:21px;letter-spacing:2px;margin-right:10px}
.band span{overflow:hidden;text-overflow:ellipsis}
.band.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
.band.amber{border-color:#ffb53d;color:#ffc869}
.band.green{border-color:#7be495;color:#7be495}
.band.lit{border-color:#9fe8f0;color:#9fe8f0}
#u_left{flex:0 0 268px;width:268px}
#u_right{flex:1 1 0;min-width:0;margin-left:8px}
#u_bilge{display:flex}
#u_tank{flex:0 0 62px;width:62px;height:132px;position:relative;border:1px solid #2a7f8f;border-top-style:dashed;background:#04090c;margin:2px 14px 2px 2px}
#u_tank i{position:absolute;left:0;right:0;bottom:0;background:#9fe8f0}
#u_tank b{position:absolute;left:-4px;right:-4px;height:2px;margin-bottom:-1px;background:#ff5d4a}
#u_tank u{position:absolute;left:0;right:0;text-align:center;font-size:9px;letter-spacing:1px;text-decoration:none;color:#ff7a66;margin-bottom:3px}
#u_figs{flex:1 1 0;min-width:0}
#u_figs .c{padding:5px 0 5px 0}
#u_baybox{position:relative;height:186px;background:#03070a}
#bays{display:block;position:absolute;left:0;top:0}
#u_low{flex:1 1 0;min-height:0;display:flex}
#u_build{flex:0 0 220px;width:220px;margin-right:8px}
#u_notesec{flex:1 1 0;min-width:0;display:flex;flex-direction:column}
#u_notes{flex:1 1 0;min-height:0;overflow:hidden}
.note{padding:3px 6px;margin-bottom:5px;border-left:3px solid #2a7f8f;background:#0b1a22;line-height:15px;color:#9fe8f0}
#w_left{flex:1 1 0;min-width:0}
#w_right{flex:0 0 300px;width:300px;margin-left:8px}
#w_crew{display:flex}
.wcol{flex:1 1 0;min-width:0;margin-right:8px}
.wcol.last{margin-right:0}
.cw{display:flex;align-items:center;height:30px;box-sizing:border-box;padding:0 8px;margin-bottom:4px;border:1px solid #0e2a33;white-space:nowrap}
.cw .cn{flex:0 0 22px;width:22px;font-size:10px;color:#4f8f9a}
.cw .cm{flex:0 1 auto;max-width:58%;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;letter-spacing:1px}
.cw .cs{flex:1 1 0;min-width:0;text-align:right;overflow:hidden;text-overflow:ellipsis;margin-left:8px;font-size:11px;letter-spacing:1px;color:#9fe8f0}
.cw.key{border-color:#2a7f8f}
.cw.unfit .cm,.cw.unfit .cs{color:#4f8f9a}
.cw .cu{flex:0 0 auto;margin-left:8px;font-size:10px;letter-spacing:1px;color:#ff7a66}
.ev{overflow:hidden;text-overflow:ellipsis;min-width:0;margin-left:8px}
#w_who{padding:1px 2px 2px 2px;line-height:16px}
#c_side{flex:0 0 252px;width:252px;margin-left:8px}
.it .b{flex:0 0 auto;margin-left:6px;color:#4f8f9a;font-size:10px;letter-spacing:1px}
.it .t small{color:#4f8f9a;font-size:10px;margin-left:6px}
.lst{flex:1 1 0;min-height:0;overflow:hidden}
.lst .it{align-items:baseline}
#cctl button{flex:1 1 calc(50% - 4px);box-sizing:border-box;margin:0 4px 4px 0;padding-left:3px;padding-right:3px;font-size:11px;letter-spacing:-0.2px}
#cctl button.wide{flex:1 1 calc(100% - 4px)}
#cctl button.on{background:#2a7f8f;color:#04090c}
#f_left{flex:0 0 214px;width:214px}
#f_mid{flex:1 1 0;min-width:0;margin-left:8px}
#f_right{flex:0 0 270px;width:270px;margin-left:8px}
#i_left{flex:0 0 300px;width:300px}
#i_mid{flex:1 1 0;min-width:0;margin-left:8px}
#i_right{flex:0 0 262px;width:262px;margin-left:8px}
#a_left{flex:1 1 0;min-width:0}
#a_right{flex:0 0 318px;width:318px;margin-left:8px}
#tf_left{flex:1 1 0;min-width:0}
#tf_right{flex:0 0 318px;width:318px;margin-left:8px}
#tf_words{color:#e6fdff;font-size:13px;line-height:17px;padding-bottom:4px;overflow:hidden;text-overflow:ellipsis}
.cvbox{flex:1 1 0;min-height:0;position:relative;background:#03070a}
.cvbox canvas{display:block;position:absolute;left:0;top:0}
.secf{display:flex;flex-direction:column}
.anrow{flex:0 0 52px;height:52px;display:flex;margin-bottom:6px}
.an{flex:1 1 0;min-width:0;box-sizing:border-box;border:1px solid #1c4a55;background:#07121a;padding:5px 10px 0 10px;white-space:nowrap;overflow:hidden;color:#4f8f9a;letter-spacing:1px;font-size:10px;line-height:13px}
.an.fix{flex:0 0 150px;width:150px}
.an.r{margin-left:6px}
.an b{display:block;font-size:21px;line-height:26px;letter-spacing:2px;color:#e6fdff;overflow:hidden;text-overflow:ellipsis}
.an.cyan{border-color:#9fe8f0}
.an.cyan b{color:#9fe8f0}
.an.green{border-color:#7be495}
.an.green b{color:#7be495}
.an.amber{border-color:#ffb53d}
.an.amber b{color:#ffc869}
.an.red{background:#ff5d4a;border-color:#ff5d4a;color:#04090c}
.an.red b{color:#04090c}
.an.off b{color:#4f8f9a}
#f_hd{display:flex;align-items:center}
#f_rose{flex:0 0 108px;display:block;width:108px;height:108px}
#f_hside{flex:1 1 0;min-width:0;margin-left:12px;border-left:1px solid #0e2a33;padding-left:12px}
#f_hw{font-size:30px;line-height:34px;color:#e6fdff;letter-spacing:2px;white-space:nowrap;overflow:hidden}
#f_notches{display:flex}
.nt.fst{box-shadow:inset 0 -3px 0 #ff5d4a}
.nt.fld{box-shadow:inset 0 3px 0 #7be495}
.nt.fst.fld{box-shadow:inset 0 -3px 0 #ff5d4a,inset 0 3px 0 #7be495}
.nt.low.lit{background:#ff5d4a;border-color:#ff5d4a}
.fm{display:flex;justify-content:space-between;white-space:nowrap;font-size:10px;letter-spacing:1px;line-height:13px;margin-top:3px;overflow:hidden}
.fts{display:flex;margin-top:6px}
.ft{flex:1 1 0;min-width:0;box-sizing:border-box;border:1px solid #0e2a33;padding:4px 8px 3px 8px;white-space:nowrap;overflow:hidden}
.ft.r{margin-left:6px}
.ft b{display:block;font-weight:normal;font-size:24px;line-height:28px;color:#e6fdff}
.ft b small{font-size:11px;color:#4f8f9a}
.pad{display:flex;flex-wrap:wrap;margin-right:-4px}
.pad button{flex:0 0 auto;width:calc(50% - 4px);box-sizing:border-box}
.pad button.wide{width:calc(100% - 4px)}
.pad button.tall{height:42px;line-height:15px;white-space:normal}
.pad button u{float:right;text-decoration:none;color:#4f8f9a;font-size:10px}
.pad button:hover u,.pad button:active u{color:inherit}
.pad button small{display:block;font-size:10px;color:#4f8f9a;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
button.dis,button.dis:hover,button.dis:active{background:#07121a;color:#35626c;border-color:#1c4a55;cursor:default}
button.dis u,button.dis:hover u{color:#35626c}
.khelp{color:#4f8f9a;font-size:10px;line-height:13px;margin-top:2px}
.tg.dark{color:#35626c}
.tg.dark .ta{color:#35626c}
.tg.ro,.tg.ro:hover{cursor:default;border-color:#0e2a33}
.tg.on.ro,.tg.on.ro:hover{border-color:#ffb53d}
.tg .tw{flex:0 0 auto;margin-left:6px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
#i_name{font-size:22px;line-height:26px;color:#e6fdff;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:2px}
#i_edge{padding:3px 2px 0 2px;border-top:1px solid #0e2a33;margin-top:2px}
.lk{font-size:10px;letter-spacing:1px;color:#4f8f9a;margin:1px 0 4px 0}
#i_list,#a_dests{overflow:hidden}
.it.now{background:#1f1a0a;color:#ffc869}
.it.now .n{color:#ffc869}
#a_sum{color:#4f8f9a;font-size:11px;line-height:14px;height:42px;overflow:hidden}
#a_legs{overflow:hidden}
.an b small{font-size:11px;letter-spacing:1px}
.tg.sm{height:24px;margin-bottom:3px}
.pad.fk button{height:38px}
.pad.four button{width:calc(25% - 4px);text-align:center}
#wp_modes button{height:28px;padding-top:0;padding-bottom:0;line-height:26px}
.pad.three button{width:calc(33.33% - 4px);text-align:center}
#f_warns .w{white-space:normal;line-height:15px}
#i_edge .v{display:block;font-size:12px;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding-top:1px}
.vc{flex:1 1 0;min-width:0;margin-left:8px}
.vc.first{margin-left:0}
.vc.wide{flex:1.15 1 0}
.vnone{position:absolute;left:0;right:0;top:38%;text-align:center;color:#4f8f9a;letter-spacing:3px;font-size:18px;display:none}
.vnone small{display:block;font-size:11px;letter-spacing:1px;margin-top:10px}
.vw{display:flex;align-items:baseline;height:21px;line-height:21px;box-sizing:border-box;padding:0 2px;white-space:nowrap;border-bottom:1px solid #0e2a33;overflow:hidden}
.vw .q{flex:0 0 16px;width:16px;font-size:10px;color:#4f8f9a}
.vw .t{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px;color:#e6fdff}
.vw .t small{color:#4f8f9a;font-size:10px;margin-left:4px}
.vw .s{flex:0 0 auto;font-size:10px;letter-spacing:1px;margin-left:6px}
.vw .p{flex:0 0 40px;width:40px;text-align:right}
.vd{flex:0 0 10px;width:10px;height:10px;margin-right:10px;box-sizing:border-box;border:1px solid #35626c}
.vd.g{background:#7be495;border-color:#7be495}
.vd.r{background:#ff5d4a;border-color:#ff5d4a}
.vd.e{background:#35626c}
.cw.vdn{border-color:#ff5d4a}
.cw.vno{border-style:dashed}
.vname{font-size:19px;line-height:24px;color:#e6fdff;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:3px}
.vfig .ft{padding-left:6px;padding-right:4px}
.vfig .ft b{font-size:21px}
.an b.bad{color:#ff7a66}
.wg.vt .w{letter-spacing:0;font-size:11px;padding-left:5px;padding-right:2px}
.vs .vname{font-size:14px;line-height:20px}
.vs .ft b{font-size:19px}
.vs .vfig .ft b{font-size:17px}
.vs .an.r{margin-left:4px}
.vs .an.vh{padding:5px 6px 0 6px}
.vs .an.vh b{font-size:13px;letter-spacing:1px}
#vs_list{padding:6px 2px 1px 6px}
#vs_cols{column-count:2;column-gap:6px}
.vs #vs_cols{column-count:1}
.vst{break-inside:avoid;page-break-inside:avoid;box-sizing:border-box;margin:0 0 6px 0;border:1px solid #1c4a55;background:#04090c}
.vst.vlk{border-color:#6b5524}
.vsh{display:flex;align-items:center;height:24px;box-sizing:border-box;padding:0 6px 0 5px;white-space:nowrap;border-bottom:1px solid #0e2a33;background:#0b1a22}
.vsh .tag{flex:0 0 auto;margin:0 6px 0 0}
.vsh .t{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px;color:#e6fdff}
.vsn .tag{margin:0 7px 0 0;vertical-align:middle}
.vsh .p{flex:0 0 auto;margin-left:8px;color:#e6fdff;font-size:14px}
.vsh .p small{color:#4f8f9a;font-size:10px;letter-spacing:1px;margin-right:5px}
.vsb{padding:3px 6px 4px 6px}
.vsb .gr{margin-top:1px}
.vsb .bar.thin{margin:3px 0 4px 0}
.vsi{display:flex;align-items:baseline;height:17px;line-height:17px;white-space:nowrap;overflow:hidden}
.vsi .q{flex:0 0 38px;width:38px;box-sizing:border-box;padding-right:6px;text-align:right;color:#e6fdff}
.vsi .q small{color:#4f8f9a;font-size:10px;margin-left:3px}
.vsi .t{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis}
.vsi.o .t,.vsi.o .q{color:#4f8f9a}
.vsn{height:17px;line-height:17px;color:#4f8f9a;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#vs_loose{padding:4px 2px 2px 4px}
.tl.hit{background:#9fe8f0;border-color:#9fe8f0;color:#04090c}
.tl.asc.lit,.tl.asc.lit:hover{background:#9fe8f0;border-color:#9fe8f0}
.tl.asr.lit,.tl.asr.lit:hover{background:#ff5d4a;border-color:#ff5d4a}
@keyframes asfall{0%{background:#ff5d4a}50%{background:#ffd9d2}100%{background:#ff5d4a}}
.tl.asf.lit,.band.asf,.aslb.fall i,.w.asf{animation:asfall 0.8s steps(1,end) infinite}
.aslb{margin-top:2px}
.aslb i{background:#7be495}
.aslb b{background:#e6fdff}
.aslb.low{border-color:#ff5d4a}
.aslb.low i{background:#ff5d4a}
.w.asf{background:#ff5d4a;color:#04090c!important;border-left-color:#ff5d4a!important}
#ash_ctl button.q4{width:calc(25% - 4px);text-align:center;padding:0}
.ass .band b{font-size:17px;letter-spacing:1px}
.ass .tl{letter-spacing:1px;padding:0 6px}
.aslg{flex:0 0 auto;padding:3px 6px 2px 6px;font-size:10px;letter-spacing:1px;line-height:15px;color:#4f8f9a;border-top:1px solid #0e2a33;overflow:hidden}
.aslg span{display:inline-block;white-space:nowrap;margin-right:10px}
.aslg i{display:inline-block;width:8px;height:8px;box-sizing:border-box;margin-right:5px;border:1px solid #2a7f8f}
.aslg i.he{background:#9fe8f0;border-color:#9fe8f0}
.aslg i.h2{background:#ffb53d;border-color:#ffb53d}
.aslg i.ho{border:2px solid #ff5d4a}
.aslg i.bu{border:1px dashed #ff5d4a;background:#1d0b09}
.aslg i.hm{border:2px solid #e6fdff;transform:rotate(45deg);-ms-transform:rotate(45deg)}
.vw .asq{flex:0 0 20px;width:20px}
.vw .asgt{flex:0 0 16px;width:16px;margin:0 6px 0 0}
.vw.asd .t{color:#4f8f9a;text-decoration:line-through}
.ass .vw .t{letter-spacing:0;font-size:11px}
#keys.tight .sk{min-width:0;padding-left:7px;padding-right:7px;margin-right:5px}
#keys.tight #brand{display:none}
.dvref{padding:5px 7px;margin-bottom:4px;border:1px solid #ffb53d;border-left-width:4px;color:#ffc869;background:#1f1a0a;line-height:15px;font-size:12px;overflow:hidden}
.dvref b{display:block;font-size:10px;line-height:14px;letter-spacing:2px;font-weight:normal}
.dvref.red{border-color:#ff5d4a;color:#ff7a66;background:#1d0b09}
.dvb{margin-top:2px}
.dvb b{background:#e6fdff}
.dvb.ok i{background:#7be495}
.dvb.amb i{background:#ffb53d}
.dvb.low{border-color:#ff5d4a}
.dvb.low i{background:#ff5d4a}
.dvrm{display:flex;flex-wrap:wrap;margin-right:-4px}
.dvrm div{flex:0 0 auto;width:calc(25% - 4px);height:22px;line-height:20px;box-sizing:border-box;margin:0 4px 4px 0;border:1px solid #2a7f8f;position:relative;text-align:center;color:#e6fdff;background:#04090c;overflow:hidden;white-space:nowrap}
.dvrm div i{position:absolute;left:0;top:0;bottom:0;background:#1c4a55}
.dvrm div span{position:relative}
.dvrm div.amb{border-color:#ffb53d}
.dvrm div.amb i{background:#5a4010}
.dvrm div.bad{border-color:#ff5d4a}
.dvrm div.bad i{background:#6b2018}
.dvrm div.more{border-style:dashed;border-color:#1c4a55;color:#4f8f9a}
.pad button.dvkey{font-size:13px;letter-spacing:2px;line-height:17px}
.pad button.dvkey small{letter-spacing:0}
.ft b.sbo{font-size:13px}
.cw.sbc .cm{flex:1 1 0;max-width:none}
.cw.sbc .cs{flex:0 0 auto}
.dvs .band b{font-size:17px;letter-spacing:1px}
.dvs .an b{font-size:17px;letter-spacing:1px}
.dvs .ft{padding:4px 3px 3px 5px}
.dvs .ft.r{margin-left:4px}
.dvs .ft b{font-size:17px}
.dvs .ft b.sbo{font-size:11px}
.dvs .lamp{padding:4px 5px}
.dvs .cw{padding:0 6px}
.dvs .cw .vd{margin-right:6px}
.scr{overflow-y:auto;overflow-x:hidden}
.scr::-webkit-scrollbar{width:8px}
.scr::-webkit-scrollbar-track{background:#07121a}
.scr::-webkit-scrollbar-thumb{background:#2a7f8f}
.secf{flex:1 1 0;min-height:0;display:flex;flex-direction:column;margin-bottom:0}
.secf>.in{flex:1 1 0;min-height:0}
.tag{display:inline-block;height:14px;line-height:14px;padding:0 4px 0 5px;margin:0 4px 3px 0;border:1px solid;font-size:10px;letter-spacing:1px;white-space:nowrap}
.pkeys{display:flex;margin-right:-4px}
.pkeys button{flex:1 1 0;text-align:center;margin-bottom:0}
.hint{color:#4f8f9a;font-size:10px;line-height:13px;margin-top:5px}
.bar.tall{height:15px}
.mk{position:relative;height:13px;margin:-7px 0 6px 0;font-size:9px;letter-spacing:1px;color:#4f8f9a}
.mk span{position:absolute;top:0;white-space:nowrap;-ms-transform:translateX(-50%);transform:translateX(-50%)}
#h_left{flex:0 0 216px;width:216px}
#h_mid{flex:1 1 0;min-width:0;margin-left:8px}
#h_right{flex:0 0 240px;width:240px;margin-left:8px}
#h_doll{position:relative;width:200px;height:358px;margin:8px auto 0 auto}
.dp{position:absolute;box-sizing:border-box;line-height:0;border:2px solid #2a7f8f;background:#0b1d26;border-radius:3px;text-align:center;overflow:hidden}
.dp.gone{border:1px dashed #4f8f9a;background:none}
.dp b{display:inline-block;position:relative;vertical-align:top;width:12px;height:12px;margin:3px 1px 0 1px;background:#04090c;font-size:0;border-radius:6px;overflow:hidden}
.dp b:before,.ky b:before{content:'';position:absolute;left:4px;top:4px;width:4px;height:4px;border-radius:2px;background:#ff5d4a}
.dp b.bk,.ky b.bk{border-radius:0}
.dp b.bk:before,.dp b.bk:after,.ky b.bk:before,.ky b.bk:after{content:'';position:absolute;left:2px;top:5px;width:8px;height:2px;border-radius:0;background:#e6fdff;-ms-transform:rotate(45deg);transform:rotate(45deg)}
.dp b.bk:after,.ky b.bk:after{-ms-transform:rotate(-45deg);transform:rotate(-45deg)}
.dside{position:absolute;top:0;color:#4f8f9a;font-size:10px;letter-spacing:1px}
#h_key{margin:14px 0 0 4px;display:flex;flex-wrap:wrap}
.ky{flex:0 0 50%;width:50%;white-space:nowrap;font-size:10px;letter-spacing:1px;color:#4f8f9a;line-height:18px}
.ky i,.ky b{display:inline-block;width:11px;height:11px;box-sizing:border-box;border:2px solid;margin-right:6px;vertical-align:-2px}
.ky b{position:relative;overflow:hidden;border:0;background:#04090c;font-size:0;border-radius:6px;box-shadow:0 0 0 1px #1c4a55}
.ky b:before{left:3px;top:3px;width:5px;height:5px;border-radius:3px}
.ky b.bk:before,.ky b.bk:after{left:1px;top:4.5px;width:9px;height:2px;border-radius:0}
.hl{display:flex;min-height:40px;box-sizing:border-box;padding:4px 2px 0 2px;border-bottom:1px solid #0e2a33}
.hn{flex:0 0 112px;width:112px;white-space:nowrap}
.hname{color:#e6fdff;letter-spacing:1px}
.hg{font-size:10px;letter-spacing:1px;margin-top:3px}
.pip{display:inline-block;width:6px;height:8px;margin-right:2px;background:#0e2a33;vertical-align:-1px}
.hm{flex:1 1 0;min-width:0;padding-top:1px}
#h_temp,.stg,#n_tiers{display:flex;margin:3px 0 6px 0}
.tc{flex:1 1 0;height:20px;line-height:20px;text-align:center;border:1px solid #1c4a55;margin-right:2px;color:#35626c;font-size:10px}
.tc.last,.tier.last{margin-right:0}
.tc.z{border-color:#2a7f8f}
#n_left{flex:1 1 0;min-width:0}
#n_right{flex:0 0 330px;width:330px;margin-left:8px}
.tier{flex:1 1 0;height:24px;line-height:24px;text-align:center;border:1px solid #1c4a55;margin-right:4px;color:#35626c;font-size:11px;letter-spacing:1px;text-indent:1px}
.dr{display:flex;justify-content:space-between;padding:3px 2px;border-bottom:1px solid #0e2a33;white-space:nowrap}
#q_head,.qm{display:flex;align-items:center;white-space:nowrap}
#q_head{padding:4px 20px 3px 8px;color:#4f8f9a;font-size:10px;letter-spacing:1px;border-bottom:1px solid #1c4a55}
#q_head span{color:#4f8f9a!important;font-size:10px!important}
#q_list{overflow-y:scroll;padding:0 4px 0 6px}
.qi{border-bottom:1px solid #0e2a33;cursor:pointer;padding:0 2px}
.qi:hover{background:#0b1d26}
.qm{height:24px}
.q1{flex:0 0 100px;width:100px;color:#4f8f9a;letter-spacing:1px;font-size:11px}
.q2{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;padding-right:8px}
.q3{flex:0 0 112px;width:112px}
.q4{flex:0 0 46px;width:46px;text-align:right}
.q5{flex:0 0 126px;width:126px;box-sizing:border-box;padding-left:10px;letter-spacing:1px;font-size:11px}
.q6{flex:0 0 146px;width:146px;letter-spacing:1px;font-size:11px}
.q7{flex:0 0 52px;width:52px;text-align:right}
.q7 .tag{margin:0}
.mb{display:inline-block;position:relative;height:8px;border:1px solid #2a7f8f;background:#04090c;vertical-align:middle}
.mb i{position:absolute;left:0;top:0;bottom:0}
.qs{padding:0 0 5px 100px;display:flex;flex-wrap:wrap}
.qp{flex:0 0 auto;margin:0 18px 2px 0;white-space:nowrap;font-size:11px}
.cs{display:flex;align-items:center;height:24px;margin-bottom:3px;padding-right:8px;border-left:4px solid;background:#0b1a22;white-space:nowrap}
.cl{flex:0 0 76px;width:76px;box-sizing:border-box;padding-left:8px;font-size:10px;letter-spacing:2px}
.ct{flex:0 0 auto;max-width:60%;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;font-size:13px;letter-spacing:1px}
.ch{flex:1 1 0;min-width:0;padding-left:12px;text-align:right;overflow:hidden;text-overflow:ellipsis;color:#7fb9c2;font-size:11px}
.ccols{display:flex}
.ccol{flex:1 1 0;min-width:0;margin-right:6px}
.ccol.last{margin-right:0}
.cs.c2{display:block;height:36px;box-sizing:border-box;padding:3px 8px 0 0;overflow:hidden}
.c2 .cl,.c2 .ct{display:inline-block;vertical-align:top;height:16px;line-height:16px}
.c2 .ct{max-width:330px}
.c2 .cl{flex:none;width:68px}
.c2 .ch{display:block;height:14px;line-height:14px;padding-left:68px;text-align:left}
#c_clear{text-align:center;padding-top:140px;color:#4f8f9a;letter-spacing:2px;text-indent:2px}
#c_clear .cbig{font-size:40px;color:#7be495;letter-spacing:8px;text-indent:8px;margin-bottom:12px}
#c_foot{display:flex;align-items:center;margin-top:6px}
#c_foot button{flex:0 0 200px;width:200px;text-align:center;margin:0 12px 0 0}
#bp_main{flex:1 1 0;min-width:0}
#bp_side{flex:0 0 204px;width:204px;margin-left:8px}
#bp_cv{cursor:pointer}
.bs{display:flex;align-items:center;height:21px;box-sizing:border-box;padding:0 6px;margin-bottom:2px;border:1px solid #0e2a33;border-left:3px solid #1c4a55;white-space:nowrap;cursor:pointer}
.bs:hover{border-color:#9fe8f0}
.bs.on{background:#0d2630;border-color:#2a7f8f;border-left-color:#9fe8f0;color:#e6fdff;cursor:default}
.bs .bn{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:1px}
.bs .bu{flex:0 0 auto;margin-left:6px;font-size:10px;letter-spacing:1px;color:#ffb53d}
.bs .bf{flex:0 0 auto;margin-left:6px;font-size:10px;color:#ff7a66}
.bs .bf i{display:inline-block;width:7px;height:7px;border-radius:4px;background:#ff5d4a;margin-right:4px}
#bp_list{margin-bottom:6px}
#bp_keys button.dimk,#bp_keys button.dimk:hover{color:#35626c;border-color:#1c4a55;cursor:default}
#bp_keys button.dimk u{color:#35626c}
#bp_warn{flex:0 0 auto;margin-bottom:6px;padding:5px 7px 6px 7px;border:1px solid #ff5d4a;border-left-width:3px;background:#1d0b09;color:#ff9c8e;font-size:11px;line-height:14px}
#bp_warn b{display:block;font-weight:normal;letter-spacing:2px;color:#ff5d4a;margin-bottom:2px}
#bp_tile{height:108px;overflow:hidden}
.bt1{color:#e6fdff;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.bt1 small{color:#4f8f9a;font-size:10px}
.bt2{font-size:10px;letter-spacing:1px;margin-top:2px;white-space:nowrap;overflow:hidden}
.bt3{font-size:11px;line-height:13px;margin-top:4px;color:#9fe8f0}
.bfk{display:flex;margin:5px -4px 0 0}
.bfk button{flex:1 1 0;display:flex;align-items:center;box-sizing:border-box;height:26px;padding:0 6px;margin:0 4px 0 0;font-size:10px;letter-spacing:1px}
.bfk button u{order:2;margin-left:auto;text-decoration:none;color:#4f8f9a}
#bp_ksec{overflow:hidden}
.bl{display:flex;align-items:center;height:17px;white-space:nowrap;font-size:10px;letter-spacing:1px;color:#4f8f9a;overflow:hidden}
.bl canvas{flex:0 0 16px;width:16px;height:16px;margin-right:7px}
#rm_left{flex:0 0 348px;width:348px}
#rm_right{flex:1 1 0;min-width:0;margin-left:8px}
#rm_in{display:flex;flex-direction:column;padding:8px 8px 7px 8px}
#rm_name{flex:0 0 auto;font-size:22px;line-height:26px;max-height:52px;overflow:hidden;color:#e6fdff;letter-spacing:1px;word-wrap:break-word}
#rm_name.un{color:#4f8f9a;letter-spacing:3px}
#rm_name.lg{font-size:17px;line-height:22px;max-height:44px}
#rm_keys{margin-right:0}
#rm_keys button.last{margin-right:0}
#rm_meta{flex:0 0 auto;margin:7px 0 9px 0;padding-bottom:7px;border-bottom:1px solid #0e2a33;white-space:nowrap;overflow:hidden;color:#e6fdff;letter-spacing:1px}
#rm_meta .k{margin-right:6px}
#rm_meta span.s{margin-right:18px}
#rm_text{flex:1 1 0;min-height:0}
#rm_text div{font-size:13px;line-height:18px;color:#c9f3f7;border-left:2px solid #2a7f8f;padding:0 6px 0 9px;word-wrap:break-word}
#rm_text.un div{color:#4f8f9a;border-left-color:#1c4a55;font-size:12px;line-height:17px}
#rm_text b{font-weight:normal;color:#ffc869}
#rm_more{flex:0 0 auto;margin-top:7px;padding:4px 6px 4px 7px;border-left:3px solid #ffb53d;background:#1c1508;color:#ffc869;font-size:10px;line-height:13px;letter-spacing:1px}
#rm_det{max-height:84px;padding:5px 2px 1px 6px}
.rk{height:22px;font-size:11px;letter-spacing:1px}
#rm_det .rk{max-width:100%;text-overflow:ellipsis}
#rm_keys button small{color:#4f8f9a;font-size:10px;margin-right:8px}
#rm_keys button:hover small,#rm_keys button:active small,#rm_keys button.hit small{color:inherit}
#rm_keys button.dis small{color:#35626c}
#rm_exits{max-height:115px;padding:3px 2px 1px 6px}
#rm_fix{padding:1px 2px 0 6px}
.rx,.rf{display:flex;align-items:center;height:24px;box-sizing:border-box;white-space:nowrap}
.rx{padding:0 6px 0 7px;margin-bottom:2px;border:1px solid #0e2a33;border-left:3px solid #2a7f8f;cursor:pointer}
.rx:hover{border-color:#9fe8f0;color:#e6fdff}
.rx:active{background:#0d2630}
.rf{padding:0 0 0 2px;border-bottom:1px solid #0e2a33}
.rn{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;padding-right:8px}
.rc{flex:0 0 34px;width:34px;color:#ffc869;font-size:11px}
.ra{flex:0 0 14px;width:14px;height:14px;position:relative;margin-right:6px;font-size:0}
.ra:before{content:'';position:absolute;left:6px;top:4px;width:2px;height:9px;background:#9fe8f0}
.ra:after{content:'';position:absolute;left:3px;top:1px;border:4px solid transparent;border-top-width:0;border-bottom:5px solid #9fe8f0}
.ra.at:before{left:4px;top:4px;width:6px;height:6px;border-radius:3px;background:#ffb53d}
.ra.at:after{display:none}
.rdw{flex:0 0 74px;width:74px;font-size:10px;letter-spacing:1px}
.rdd{flex:0 0 58px;width:58px;text-align:right;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.rx .rgo{flex:0 0 auto;margin-left:12px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.rx:hover .rgo{color:inherit}
.rf .rk{flex:0 0 50px;width:50px;margin:0 0 0 4px;padding-left:0;padding-right:0;text-align:center}
.rf .rk.first{margin-left:10px}
.rnone{color:#4f8f9a;padding:6px 2px 7px 2px}
#rm_home{width:100%;text-align:center;margin:4px 0 0 0}
#rm_home small{color:#4f8f9a;font-size:10px;margin-right:8px}
#rm_home:hover small,#rm_home:active small,#rm_home.hit small{color:inherit}
#hm_left{flex:0 0 348px;width:348px}
#hm_right{flex:1 1 0;min-width:0;margin-left:8px}
#hm_here{flex:0 0 auto;font-size:20px;line-height:25px;color:#e6fdff;letter-spacing:1px}
#hm_here.un{color:#4f8f9a}
#hm_here.ok{color:#7be495}
#hm_here.no{color:#ffc869}
#hm_size{margin:6px 0 0 0;color:#e6fdff;letter-spacing:1px}
#hm_size .k,#hm_way .k{margin-right:6px}
.hmt{margin-top:7px;font-size:12px;line-height:17px;color:#9fe8f0}
#hm_in button,#hm_mine button{width:100%;text-align:center;margin:9px 0 0 0}
#hm_in button small,#hm_mine button small{color:#4f8f9a;font-size:10px;margin-right:8px}
#hm_in button:hover small,#hm_in button.hit small,#hm_mine button:hover small,#hm_mine button.hit small{color:inherit}
#hm_in button.dis small{color:#35626c}
#p_home_HOME button.ask{border-color:#ff5d4a;color:#ff7a66}
#p_home_HOME button.ask small{color:#ff7a66}
#hm_way{display:flex;align-items:center;height:24px;white-space:nowrap}
.hmr{display:flex;align-items:center;height:28px;box-sizing:border-box;border-bottom:1px solid #0e2a33;white-space:nowrap;padding:0 0 0 2px}
.hmr .rk{flex:0 0 74px;width:74px;margin:0 0 0 6px;padding-left:0;padding-right:0;text-align:center}
.hmr .tag{margin:0 0 0 6px}
#hm_ask{border-color:#ffb53d}
#hm_ask .hmr{height:32px}
@media (max-width:760px){#hm_left{flex:0 0 250px;width:250px}#hm_ask .rdw{display:none}}
#tv_left{flex:0 0 264px;width:264px}
#tv_right{flex:1 1 0;min-width:0;margin-left:8px}
#tv_rose{display:block;margin:0 auto;width:248px;height:190px}
#tv_at{padding:5px 8px 6px 8px;border-top:1px solid #0e2a33}
#tv_at div,.tvs{display:flex;align-items:baseline;height:19px;white-space:nowrap}
#tv_at .k,.tvs .k{flex:0 0 78px;width:78px}
#tv_at span.n,.tvs span.n{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;letter-spacing:1px}
#tv_sky{display:flex;flex-direction:column;padding:7px 8px 6px 8px}
#tv_wx{flex:0 0 auto;font-size:18px;line-height:22px;height:22px;color:#e6fdff;letter-spacing:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-bottom:5px;padding-bottom:6px;border-bottom:1px solid #0e2a33}
#tv_wx.un{color:#4f8f9a;letter-spacing:3px}
#tv_skv{flex:0 0 auto}
.tvs .ra{align-self:center;margin-left:0}
.tvs .rdw{flex:0 0 auto;width:auto;color:#e6fdff;font-size:12px}
#tv_out{flex:1 1 0;min-height:0;margin-top:6px}
#tv_out div{font-size:12px;line-height:16px;color:#c9f3f7;border-left:2px solid #2a7f8f;padding:0 6px 0 9px;word-wrap:break-word}
#tv_out.un div{color:#4f8f9a;border-left-color:#1c4a55}
#tv_top{flex:0 0 auto;display:flex}
#tv_top .sec{flex:1 1 0;min-width:0}
#tv_gsec{margin-right:6px}
#tv_ground,#tv_edges{height:98px;padding:1px 2px 0 6px}
.tvb{flex:0 0 38px;width:38px;height:7px;margin-right:8px;border:1px solid #1c4a55;background:#04090c;position:relative;font-size:0}
.tvb i{position:absolute;left:0;top:0;bottom:0;background:#2a7f8f}
.tvc{flex:0 0 26px;width:26px;text-align:right;margin-right:10px;color:#ffc869;font-size:11px}
#tv_ground .rdw,#tv_edges .rdw{flex:0 0 68px;width:68px}
#tv_edges .rdd{flex:0 0 74px;width:74px;padding-right:6px}
#tv_msec{flex:0 0 auto}
#tv_route{display:flex;align-items:center;height:30px;box-sizing:border-box;margin:4px 6px 2px 6px;padding:0 3px 0 7px;border:1px solid #0e2a33;border-left:3px solid #1c4a55;white-space:nowrap}
#tv_route.on{border-left-color:#ffb53d;background:#1c1508}
#tv_rt{flex:1 1 0;min-width:0;height:20px;display:flex;align-items:center;overflow:hidden}
#tv_rt .k{flex:0 0 auto;margin-right:10px}
#tv_rt .rdw{flex:0 0 auto;width:auto;margin-right:14px;color:#e6fdff}
#tv_rt .rdd{flex:0 0 auto;width:auto;margin-right:14px;color:#ffc869}
#tv_stop{flex:0 0 auto;height:22px;margin:0;text-align:center;padding:0 9px}
#tv_stop small,#tv_forget small{font-size:10px;margin-right:7px;color:#4f8f9a}
#tv_stop:hover small,#tv_stop:active small,#tv_stop.hit small,#tv_forget:hover small,#tv_forget:active small,#tv_forget.hit small{color:inherit}
#tv_stop.dis small,#tv_forget.dis small{color:#35626c}
#tv_marks{max-height:96px;padding:0 2px 1px 6px}
.tvk{flex:0 0 48px;width:48px;font-size:10px;letter-spacing:1px;color:#7be495}
.tvl{flex:0 0 46px;width:46px;text-align:right;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.tvm .rk{flex:0 0 50px;width:50px;margin:0 0 0 10px;padding-left:0;padding-right:0;text-align:center}
.tvm .nok{flex:0 0 60px;width:60px}
.tvm .rdd{flex:0 0 66px;width:66px}
.tvm .rn small{color:#4f8f9a;font-size:10px;letter-spacing:1px;margin-right:6px}
.tvm.spot .tvk,.tvm.spot .rn,.tvm.spot .rdw,.tvm.spot .rdd{color:#ff7a66}
.tvm.spot .ra:before{background:#ff5d4a}
.tvm.spot .ra:after{border-bottom-color:#ff5d4a}
.tvm.spot{border-bottom-color:#3a1a16}
#tv_finds{padding:0 2px 0 6px}
.tvf{padding:3px 0 4px 2px;border-bottom:1px solid #0e2a33}
.tvf .w0,.tvp .w0{display:flex;align-items:center;height:18px;white-space:nowrap;overflow:hidden}
.tvf .w0 .rdw,.tvp .w0 .rdw{flex:0 0 auto;width:auto;margin-right:10px}
.tvf .w0 .rdd,.tvp .w0 .rdd{flex:0 1 auto;width:auto;min-width:0;text-align:left;overflow:hidden;text-overflow:ellipsis}
.tvf .far,.tvp .far{flex:0 1 auto;min-width:0;font-size:10px;letter-spacing:1px;color:#ffc869;overflow:hidden;text-overflow:ellipsis}
.tvf .tx{display:block;line-height:16px;color:#c9f3f7;word-wrap:break-word;padding-right:6px}
#tv_ffoot,#tv_pfoot{flex:0 0 auto;display:flex;align-items:center;height:30px;box-sizing:border-box;padding:0 4px 0 8px;border-top:1px solid #0e2a33;white-space:nowrap}
#tv_ffoot span,#tv_pfoot span{flex:1 1 0;min-width:0;margin-right:8px;overflow:hidden;text-overflow:ellipsis;font-size:10px;letter-spacing:1px;color:#4f8f9a}
#tv_forget,#tv_rem{flex:0 0 auto;height:22px;margin:0;text-align:center;padding:0 10px}
#tv_rem small{font-size:10px;margin-right:7px;color:#4f8f9a}
#tv_rem:hover small,#tv_rem:active small,#tv_rem.hit small{color:inherit}
#tv_bot{flex:1 1 0;min-height:0;display:flex}
#tv_psec{flex:1 1 0;min-width:0;margin-right:6px}
#tv_fsec{flex:1.2 1 0;min-width:0}
#tv_places{flex:1 1 0;min-height:0;padding:0 2px 0 6px}
.tvp{display:flex;align-items:center;height:38px;box-sizing:border-box;border-bottom:1px solid #0e2a33;white-space:nowrap}
.tvp .pm{flex:1 1 0;min-width:0;padding:0 4px 0 6px;border-left:2px solid #0e2a33}
.tvp .pm.go{border-left-color:#2a7f8f;cursor:pointer}
.tvp .pm.go:hover{border-left-color:#9fe8f0;background:#0d2630}
.tvp .pn{display:block;height:16px;line-height:16px;overflow:hidden;text-overflow:ellipsis;color:#e6fdff}
.tvp .rk{flex:0 0 54px;width:54px;margin:0 0 0 4px;padding-left:0;padding-right:0;text-align:center;font-size:10px}
.tvp .rk.ask{border-color:#ff5d4a;color:#ff7a66}
.tvg{flex:0 0 auto;font-size:10px;letter-spacing:1px;margin-right:9px;color:#35626c}
.tvg.on{color:#7be495}
#tv_forget.ask{border-color:#ff5d4a;color:#ff7a66}
#tv_forget.ask small{color:#ff7a66}
#wk_act{padding:9px 10px 8px 10px}
#wk_ahead,#wk_shead{display:flex;align-items:baseline;white-space:nowrap}
#wk_pct{flex:1 1 0;min-width:0;font-size:34px;line-height:38px;color:#e6fdff;letter-spacing:1px}
#wk_pct small{font-size:11px;letter-spacing:2px;color:#4f8f9a;margin-left:10px}
#wk_left{flex:0 0 auto;font-size:18px;color:#e6fdff;letter-spacing:1px}
#wk_left .k,.wkt .k{margin-left:7px}
#wk_act .bar,#wk_st .bar{margin:6px 0 9px 0}
#wk_act .bar{height:22px}
#wk_act .tvs .k,#wk_st .tvs .k{flex:0 0 78px;width:78px}
#wk_st{display:flex;flex-direction:column;padding:9px 10px 8px 10px}
#wk_name{flex:1 1 0;min-width:0;font-size:22px;line-height:26px;color:#e6fdff;letter-spacing:1px;overflow:hidden;text-overflow:ellipsis}
#wk_shead .ra{align-self:center;margin-left:12px}
#wk_shead .rdw{flex:0 0 auto;width:auto}
#wk_job{flex:0 0 auto;margin:7px 0 0 0;padding-top:7px;border-top:1px solid #0e2a33}
#wk_job .tvs{height:20px}
#wk_job .tvs span.n{font-size:13px}
.wkm{display:flex;align-items:center;white-space:nowrap;margin-top:4px}
.wkm .bar{flex:1 1 0;min-width:0;margin:0!important}
.wkt{flex:0 0 auto;margin-left:12px;color:#e6fdff;letter-spacing:1px}
#wk_blk{flex:0 0 auto;margin-top:9px;padding:6px 8px 6px 9px;border:1px solid #6b4a14;border-left:3px solid #ffb53d;background:#1c1508;color:#ffc869;font-size:13px;line-height:17px;word-wrap:break-word}
#wk_blk b{display:block;font-weight:normal;font-size:10px;line-height:13px;letter-spacing:2px;color:#ffb53d;margin-bottom:2px}
#wk_gap{flex:0 0 10px;height:10px}
#wk_foot{flex:0 0 auto;display:flex;align-items:center;white-space:nowrap}
#wk_open{flex:0 0 190px;width:190px;margin:0;text-align:center}
#wk_open small{color:#4f8f9a;font-size:10px;margin-right:8px}
#wk_open:hover small,#wk_open:active small,#wk_open.hit small{color:inherit}
#wk_foot .hint{margin:0 0 0 12px;overflow:hidden;text-overflow:ellipsis}
#wk_foot .hint.lone{margin-left:0;font-size:11px;letter-spacing:1px}
#wk_none{display:none;padding:22px 4px;text-align:center;color:#4f8f9a;letter-spacing:3px}
#dk_cr,#dk_tg{padding:8px 10px 7px 10px}
#dk_head,#dk_thead{display:flex;align-items:baseline;white-space:nowrap}
#dk_name,#dk_tname{flex:1 1 0;min-width:0;font-size:22px;line-height:26px;color:#e6fdff;letter-spacing:1px;overflow:hidden;text-overflow:ellipsis}
#dk_tname{font-size:18px;line-height:22px}
.dks .tag{margin:0;vertical-align:middle}
#dk_head .dks,#dk_thead .dks{flex:0 0 auto;margin:0 0 0 12px;align-self:center}
.dkp{display:flex;align-items:center;white-space:nowrap;margin:7px 0 0 0}
.dkp .k{flex:0 0 96px;width:96px}
.dkp .bar{flex:1 1 0;min-width:0;margin:0}
.dkp .wkt{flex:0 0 auto}
.dkp .wkt small,.dkc .v small{font-size:10px;letter-spacing:1px;color:#4f8f9a;margin-left:4px}
.dkr{display:flex;margin:8px 0 0 0;padding-top:7px;border-top:1px solid #0e2a33;white-space:nowrap}
.dkc{flex:1 1 0;min-width:0;overflow:hidden}
.dkc .k{display:block;line-height:13px}
.dkc .v{display:block;font-size:18px;line-height:22px;letter-spacing:1px;overflow:hidden;text-overflow:ellipsis}
.dkc .v.sm{font-size:13px}
#dk_lamps{margin:9px 0 -5px 0}
.dkn{display:flex;align-items:center;margin:8px 0 0 0;white-space:nowrap}
.dkn .k{flex:0 0 96px;width:96px}
.dkn .wkt{flex:0 0 116px;width:116px;text-align:right}
.dkn .wkt small{margin-left:6px;font-size:10px;letter-spacing:1px}
.dkn .nb{flex:1 1 0;min-width:0;height:12px;position:relative;border:1px solid #1c4a55;background:#03070a}
.nb i{position:absolute;top:0;bottom:0;display:block}
#xt_left{flex:1 1 0;min-width:0}
#xt_right{flex:0 0 318px;width:318px;margin-left:8px}
#xt_words{color:#e6fdff;font-size:13px;line-height:17px;padding-bottom:4px;overflow:hidden;text-overflow:ellipsis}
#dk_lamps .lamp{cursor:default}
#dk_quiet{padding:14px 4px;text-align:center;color:#4f8f9a;letter-spacing:3px}
#dk_msgs{flex:0 0 auto}
#dk_msgs div{margin-bottom:6px;padding:5px 8px 5px 9px;border:1px solid #6b4a14;border-left:3px solid #ffb53d;background:#1c1508;color:#ffc869;font-size:13px;line-height:17px;word-wrap:break-word}
#dk_msgs div.dead{border-color:#6b231c;border-left-color:#ff5d4a;background:#1c0b08;color:#ff7a66}
#dk_msgs b{display:block;font-weight:normal;font-size:10px;line-height:13px;letter-spacing:2px;margin-bottom:1px}
#dk_foot{flex:0 0 auto;display:flex;align-items:center;white-space:nowrap;margin-top:2px}
#dk_open,#dk_auto{flex:0 0 190px;width:190px;height:30px;margin:0 6px 0 0;text-align:center}
#dk_open small,#dk_auto small{color:#4f8f9a;font-size:10px;margin-right:8px}
#dk_open:hover small,#dk_open:active small,#dk_open.hit small,#dk_auto:hover small,#dk_auto:active small,#dk_auto.hit small{color:inherit}
#dk_open.dis small{color:#35626c}
#dk_foot .hint{margin:0 0 0 12px;overflow:hidden;text-overflow:ellipsis}
#ev_pl,#ev_cb{flex:1 1 0;min-width:0}
#ev_pr,#ev_cs{flex:0 0 292px;width:292px;margin-left:8px}
#ev_plist,#ev_tlist,#ev_rlist{overflow-y:scroll;padding:0 4px 0 6px;position:relative}
.evr{display:flex;align-items:center;height:42px;box-sizing:border-box;margin-top:2px;padding:0 6px 0 8px;border:1px solid #0e2a33;border-left:3px solid #2a7f8f;cursor:pointer;white-space:nowrap}
.evr:hover{border-color:#2a7f8f;background:#0b1d26}
.evr.un{border-left-color:#35626c}
.evr.me{border-left-color:#b3a4e8}
.evr.sel,.evr.sel:hover{background:#0d2630;border-color:#9fe8f0;border-left-color:#e6fdff}
.evm{flex:1 1 0;min-width:0}
.evm>span{display:block;height:17px;line-height:17px;overflow:hidden;text-overflow:ellipsis}
.evn{color:#e6fdff;font-size:13px}
.evn em{font-style:normal;font-size:12px;color:#7fbfc9;margin-left:10px}
.evr.un .evn{color:#c9f3f7}
.evs{font-size:11px;color:#9fe8f0}
.evs .k{margin-right:5px}
.evs .k.at{margin-left:12px}
.evg{flex:0 0 auto;margin-left:8px}
.evg .tag{margin:0 0 0 4px;vertical-align:middle}
.evnone{padding:26px 10px;text-align:center;color:#4f8f9a;letter-spacing:3px}
.evnone small{display:block;margin-top:8px;font-size:11px;line-height:15px;letter-spacing:0}
#ev_pbody{display:flex;flex-direction:column;padding:8px 8px 7px 8px}
#ev_pd{flex:1 1 0;min-height:0;overflow:hidden}
#ev_pname{font-size:20px;line-height:24px;max-height:48px;overflow:hidden;color:#e6fdff;letter-spacing:1px;word-wrap:break-word}
#ev_pname.un{color:#4f8f9a;letter-spacing:3px}
#ev_plook{margin:6px 0 0 0;font-size:13px;line-height:17px;max-height:51px;overflow:hidden;color:#c9f3f7;border-left:2px solid #2a7f8f;padding:0 6px 0 9px;word-wrap:break-word}
.evk{display:flex;align-items:baseline;min-height:19px;line-height:19px;white-space:nowrap}
.evk .k{flex:0 0 84px;width:84px}
.evk .v{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;font-size:13px}
.evme{color:#b3a4e8;font-size:13px;line-height:19px}
.evk .t{flex:0 0 auto;margin-left:8px;font-size:10px;letter-spacing:1px;color:#4f8f9a}
.evb{margin:8px 0 0 0;padding-top:7px;border-top:1px solid #0e2a33}
.evh{display:block;margin-bottom:3px;color:#2a7f8f}
.evw{margin-top:7px;padding:4px 7px 5px 8px;border:1px solid #6b4a14;border-left:3px solid #ffb53d;background:#1c1508;color:#ffc869;font-size:11px;line-height:14px;word-wrap:break-word}
.evw b{display:block;font-weight:normal;font-size:10px;line-height:13px;letter-spacing:2px;color:#ffb53d}
.evw.cy{border-color:#1c4a55;border-left-color:#9fe8f0;background:#0b1a22;color:#9fe8f0}
.evw.cy b{color:#e6fdff}
#ev_pkeys{flex:0 0 auto;margin-top:8px}
#ev_pkeys .pkeys{margin:0 0 4px 0}
#ev_pkeys button{margin-right:4px}
#ev_pkeys button.last{margin-right:0}
#ev_pkeys button small,#ev_ckeys button small,#ev_clear small{color:#4f8f9a;font-size:10px;margin-right:7px}
#ev_pkeys button:hover small,#ev_pkeys button:active small,#ev_pkeys button.hit small,#ev_ckeys button:hover small,#ev_ckeys button:active small,#ev_ckeys button.hit small{color:inherit}
#ev_pkeys button.dis small,#ev_ckeys button.dis small{color:#35626c}
#ev_pkeys button.ask,.evt .rk.ask,#ev_clear.ask{border-color:#ff5d4a;color:#ff7a66}
#ev_pkeys button.ask small{color:#ff7a66}
#ev_phint{min-height:26px;margin-top:2px}
.evhd,.evt{display:flex;align-items:center;white-space:nowrap}
.evhd{flex:0 0 auto;overflow-y:scroll;padding:4px 4px 3px 8px;color:#4f8f9a;font-size:10px;letter-spacing:1px;border-bottom:1px solid #1c4a55}
.evt{height:28px;box-sizing:border-box;padding:0 0 0 2px;border-bottom:1px solid #0e2a33}
.evt:hover{background:#0b1d26}
.evhd span,.evt>span{overflow:hidden;text-overflow:ellipsis;box-sizing:border-box;padding-right:8px}
.evt .e1,.evhd .e1{flex:1 1 0;min-width:0}
.evt .e1{color:#e6fdff}
.evt .e1 .tag{margin:0 8px 0 0;vertical-align:middle}
.e2{flex:0 0 230px;width:230px}
.e3{flex:0 0 132px;width:132px}
.e4{flex:0 0 132px;width:132px}
.e5{flex:0 0 82px;width:82px}
.e6{flex:0 0 62px;width:62px}
.e7{flex:0 0 96px;width:96px}
.e8{flex:0 0 62px;width:62px}
.evt .e2,.evt .e3,.evt .e4,.evt .e5,.evt .e6,.evt .e7,.evt .e8{font-size:11px}
.evt .e3,.evt .e4{color:#7fbfc9}
.evhd .e9{flex:0 0 136px;width:136px;padding:0}
.evt .rk{flex:0 0 64px;width:64px;margin:0 0 0 4px;padding-left:0;padding-right:0;text-align:center}
.evt.nr .e1{color:#7fbfc9}
.evfoot{flex:0 0 auto;display:flex;align-items:center;height:30px;box-sizing:border-box;padding:0 6px 0 8px;border-top:1px solid #0e2a33;white-space:nowrap}
.evfoot .tvg{font-size:10px;margin-right:12px}
.evfoot .hint{flex:1 1 0;min-width:0;margin:0;overflow:hidden;text-overflow:ellipsis}
#ev_box{overflow:hidden;cursor:default}
#ev_pins{position:absolute;left:0;top:0;width:0;height:0}
.evc{position:absolute;box-sizing:border-box;height:40px;padding:3px 6px 0 7px;background:#07121a;border:1px solid #2a7f8f;cursor:pointer;white-space:nowrap}
.evc:hover{border-color:#9fe8f0;background:#0b1d26}
.evc span{display:block;height:16px;line-height:16px;overflow:hidden;text-overflow:ellipsis}
.evc .a{color:#e6fdff}
.evc .b{font-size:11px;color:#7fbfc9}
.evc .b.no{font-size:10px;letter-spacing:1px;color:#35626c}
.evc i,.evsl i{display:inline-block;width:7px;height:7px;margin-right:6px;box-sizing:border-box;border:1px solid #9fe8f0;background:#9fe8f0;vertical-align:baseline}
.evc i.p,.evsl i.p{border-radius:4px}
.evc i.t,.evsl i.t{background:none;border-color:#ffc869}
.evc.s,.evc.s:hover{background:#0d2630;border-color:#e6fdff;box-shadow:0 0 0 1px #e6fdff}
.evc b{position:absolute;right:-1px;top:-9px;width:15px;height:15px;line-height:15px;text-align:center;font-size:10px;font-weight:normal;background:#e6fdff;color:#04090c}
#ev_empty{position:absolute;left:0;right:0;top:38%;display:none}
#ev_sel{height:128px;box-sizing:border-box;padding:7px 8px 0 8px;overflow:hidden}
#ev_sel .evnone{padding:20px 4px 0 4px}
.evsl{display:flex;align-items:baseline;white-space:nowrap}
.evsl .n{flex:0 0 auto;width:15px;height:15px;line-height:15px;margin-right:7px;text-align:center;font-size:10px;background:#e6fdff;color:#04090c}
.evsl .l{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#e6fdff;font-size:14px;line-height:20px}
.evsl .k{flex:0 0 auto;margin-left:8px}
#ev_snote{margin-top:5px;height:51px;line-height:17px;overflow:hidden;color:#c9f3f7;border-left:2px solid #2a7f8f;padding:0 6px 0 9px;word-wrap:break-word}
#ev_snote.no{color:#4f8f9a;border-left-color:#1c4a55;font-size:11px}
#ev_sfoot{margin-top:6px;font-size:10px;letter-spacing:1px;color:#4f8f9a;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#ev_spair{margin-top:7px;padding-top:6px;border-top:1px solid #0e2a33;line-height:17px;max-height:51px;overflow:hidden;word-wrap:break-word;color:#c9f3f7}
#ev_spair .k{margin-right:7px}
#ev_ckeys{margin:6px 4px 6px 8px}
#ev_ckeys button.last{margin-right:0}
#ev_links{flex:1 1 0;min-height:0;padding:0 2px 0 6px}
.evl{display:flex;align-items:center;height:40px;box-sizing:border-box;border-bottom:1px solid #0e2a33;white-space:nowrap}
.evl .pm{flex:1 1 0;min-width:0;padding:0 4px 0 6px;border-left:2px solid #0e2a33;cursor:pointer}
.evl .pm:hover{background:#0d2630;border-left-color:#9fe8f0}
.evl.tch .pm{border-left-color:#9fe8f0}
.evl.sel .pm{border-left-color:#e6fdff;background:#0d2630}
.evl .pn,.evl .pl{display:block;height:17px;line-height:17px;overflow:hidden;text-overflow:ellipsis}
.evl .pn{color:#e6fdff}
.evl .pn u{text-decoration:none;color:#2a7f8f;margin:0 6px}
.evl .pl{font-size:11px;color:#9fe8f0}
.evl .pl.no{font-size:10px;letter-spacing:1px;color:#35626c}
.evl .rk{flex:0 0 44px;width:44px;margin:0 0 0 4px;padding-left:0;padding-right:0;text-align:center;font-size:10px}
#ev_cfoot{flex:0 0 auto;display:flex;align-items:center;height:30px;box-sizing:border-box;padding:0 4px 0 8px;border-top:1px solid #0e2a33;white-space:nowrap}
#ev_cft{flex:1 1 0;min-width:0;margin-right:8px;overflow:hidden;text-overflow:ellipsis;font-size:10px;letter-spacing:1px;color:#4f8f9a}
#ev_clear{flex:0 0 auto;height:22px;margin:0;text-align:center;padding:0 10px}
#gd_band{display:flex;padding:7px 8px 6px 8px;white-space:nowrap}
.gdb{flex:0 0 auto;box-sizing:border-box;min-width:0;overflow:hidden}
#gd_b1{width:150px;padding-right:10px}
#gd_b2{width:262px;padding:0 14px;border-left:1px solid #0e2a33;border-right:1px solid #0e2a33}
#gd_b3{flex:1 1 0;padding-left:14px}
#gd_cur{font-size:34px;line-height:36px;letter-spacing:3px;color:#e6fdff}
#gd_cur.dead{color:#4f8f9a}
#gd_b1 .k{display:block;line-height:14px;margin-top:2px}
#gd_tier{margin-top:8px;font-size:11px;letter-spacing:1px;color:#7fbfc9}
#gd_tier .tag{margin:0 7px 0 0;color:#e6fdff;vertical-align:middle}
#gd_hzh{display:flex;align-items:center;height:14px}
#gd_hzh .k{flex:1 1 0}
#gd_hzh .tag{margin:0;color:#ffc869}
#gd_hz{font-size:28px;line-height:32px;letter-spacing:2px;color:#e6fdff}
#gd_hz small{font-size:11px;letter-spacing:1px;color:#4f8f9a;margin-left:6px}
#gd_hz.no{font-size:16px;letter-spacing:3px;color:#4f8f9a}
.gdfs{position:relative;height:26px;margin:2px 10px 0 10px}
.gdfs:before{content:'';position:absolute;left:0;right:0;top:13px;height:1px;background:#1c4a55}
.gdfs i{position:absolute;top:8px;width:1px;height:5px;background:#2a7f8f}
.gdfs i.n{top:5px;height:8px;background:#9fe8f0}
.gdfs u{position:absolute;top:10px;height:3px;background:#2f7a4a}
.gdfs em{position:absolute;top:15px;width:20px;margin-left:-10px;text-align:center;font-style:normal;font-size:9px;line-height:11px;color:#4f8f9a}
.gdfs b{position:absolute;top:0;width:0;height:0;margin-left:-5px;border:5px solid transparent;border-bottom-width:0;border-top:8px solid #e6fdff}
.gdfs.sag b{border-top-color:#ffb53d}
#gd_b3 .gr .v small{margin-left:4px}
#gd_b3 .bar{height:15px;margin:3px 0 4px 0}
#gd_leg{display:flex;font-size:10px;letter-spacing:1px;color:#4f8f9a;height:13px;line-height:13px}
#gd_leg span{margin-right:16px}
#gd_leg i{display:inline-block;width:2px;height:9px;margin-right:6px;vertical-align:-1px;background:#7be495}
#gd_leg i.r{background:#ff5d4a}
.gdcs{display:flex;margin-top:5px;padding-top:5px;border-top:1px solid #0e2a33}
.gdc{flex:1 1 0;min-width:0;overflow:hidden}
.gdc .k{display:block;line-height:13px}
.gdc .v{display:block;font-size:17px;line-height:21px;letter-spacing:1px}
.gdc .v small{font-size:10px;letter-spacing:1px;margin-left:4px}
#gd_msgs{flex:0 0 auto}
#gd_msgs .w{margin-bottom:6px}
#gd_low{flex:1 1 0;min-height:0;display:flex}
#gd_dsec{flex:1 1 0;min-width:0}
#gd_csec{flex:0 0 318px;width:318px;margin-left:8px}
#gd_dev,#gd_conv{flex:1 1 0;min-height:0;overflow-y:scroll;padding:0 4px 0 6px}
.gdnone{padding:26px 10px;text-align:center;color:#4f8f9a;letter-spacing:3px}
.gdnone small{display:block;margin-top:8px;font-size:11px;line-height:15px;letter-spacing:0}
.gdd{border-bottom:1px solid #0e2a33}
.gdr{display:flex;align-items:center;height:36px;white-space:nowrap}
.gsy{flex:0 0 46px;width:46px;height:18px;position:relative;margin-right:9px;color:#9fe8f0;font-size:0}
.gsy.o{color:#4d93a1}
.gsy.t{color:#ff5d4a}
.gsy:before,.gsy:after{content:'';position:absolute;top:8px;width:13px;height:2px;background:currentColor}
.gsy:before{left:0}
.gsy:after{right:0}
.gsy u{position:absolute;box-sizing:border-box;border:1px solid currentColor;background:#07121a}
.gsy b{position:absolute;left:13px;top:8px;width:20px;height:2px;background:currentColor;-ms-transform-origin:0 50%;transform-origin:0 50%}
.gsy.breaker u{left:17px;top:3px;width:12px;height:12px}
.gsy.breaker.c u{background:currentColor}
.gsy.breaker.o b,.gsy.fuse.o b{display:none}
.gsy.breaker.t u:after{content:'';position:absolute;left:-3px;right:-3px;top:4px;height:2px;background:currentColor;-ms-transform:rotate(-45deg);transform:rotate(-45deg)}
.gsy.fuse u{left:13px;top:5px;width:20px;height:8px}
.gsy.fuse.o u{border-style:dashed}
.gsy.isolator u{left:11px;top:7px;width:4px;height:4px;border-radius:2px;background:currentColor}
.gsy.isolator.o b{width:19px;-ms-transform:rotate(-32deg);transform:rotate(-32deg)}
.gdn{flex:1 1 0;min-width:0;padding-right:8px}
.gdn span{display:block;overflow:hidden;text-overflow:ellipsis}
.gdn .a{color:#e6fdff;height:16px;line-height:16px}
.gdn .b{font-size:10px;letter-spacing:1px;color:#4f8f9a;height:13px;line-height:13px}
.gdst{flex:0 0 68px;width:68px}
.gdst .tag{margin:0}
.gdset{flex:0 0 70px;width:70px;text-align:right;color:#e6fdff}
.gdset small,.gdy small{font-size:10px;letter-spacing:1px;color:#4f8f9a;margin-left:3px}
.gdr .ra{margin:0 5px 0 14px}
.gdw{flex:0 0 50px;width:50px;font-size:10px;letter-spacing:1px}
.gdr .rk{flex:0 0 58px;width:58px;margin:0 0 0 4px;padding-left:0;padding-right:0;text-align:center}
.gdr .rk.warn{border-color:#ffb53d;color:#ffc869}
.gdr .gdh{flex:0 0 58px;width:58px;margin-left:4px;text-align:center;font-size:10px;letter-spacing:1px;color:#35626c}
.gdy{display:flex;align-items:center;height:32px;margin:-2px 0 4px 55px;padding:0 6px 0 5px;border-left:2px solid #ffb53d;background:#0b1a22;white-space:nowrap;color:#ffc869}
.gdy.ok{border-left-color:#7be495;color:#7be495}
.gdsc{flex:0 0 26px;width:26px;height:26px;box-sizing:border-box;position:relative;margin-right:9px;border:1px solid currentColor;border-radius:13px;background:#04090c}
.gdsc:before{content:'';position:absolute;left:11px;top:-4px;width:2px;height:6px;background:currentColor}
.gdsc b{position:absolute;left:11px;top:2px;width:2px;height:10px;background:currentColor;-ms-transform-origin:50% 100%;transform-origin:50% 100%}
.gdsc:after{content:'';position:absolute;left:10px;top:10px;width:4px;height:4px;border-radius:2px;background:currentColor}
.gdy .k{margin-right:6px}
.gdy .f{color:#e6fdff;margin-right:12px}
.gdy .gdg{flex:1 1 0;min-width:0;overflow:hidden;text-overflow:ellipsis}
.gdy .tag{margin:0 0 0 8px}
.gdv{padding:6px 2px 7px 0;border-bottom:1px solid #0e2a33}
.gdvh{display:flex;align-items:center;height:18px;white-space:nowrap}
.gda{flex:0 0 26px;width:26px;height:14px;position:relative;margin-right:6px;color:#9fe8f0;font-size:0}
.gda.fi{color:#7be495}
.gda u{position:absolute;top:0;width:2px;height:14px;background:currentColor}
.gda b{position:absolute;top:6px;width:14px;height:2px;background:currentColor}
.gda:after{content:'';position:absolute;top:2px;border:5px solid transparent;border-right-width:0;border-left:6px solid currentColor}
.gda.fi u{right:0}
.gda.fi b{left:0}
.gda.fi:after{left:14px}
.gda.fo u{left:0}
.gda.fo b{left:5px}
.gda.fo:after{left:19px}
.gdvd{flex:0 0 30px;width:30px;font-size:10px;letter-spacing:1px;color:#9fe8f0}
.gdvd.fi{color:#7be495}
.gdvh .rn{padding-right:0}
.gdvm{display:flex;align-items:center;white-space:nowrap;margin-top:4px}
.gdvm .bar{flex:1 1 0;min-width:0;height:7px;margin:0}
.gdvm span{flex:0 0 40px;width:40px;text-align:right;color:#e6fdff}
.gdvf{display:flex;white-space:nowrap;margin-top:4px;font-size:11px;color:#c9f3f7}
.gdvf span{flex:1 1 0;min-width:0}
.gdvf .k{margin-right:5px}
.gdvs{margin-top:3px;font-size:11px;line-height:14px;max-height:28px;overflow:hidden;word-wrap:break-word;color:#ffc869}
.gdvs.run{font-size:10px;letter-spacing:1px;color:#2f7a4a}
@supports (text-box-trim:trim-both) and (height:1cap){
#top span,#brand,.sec h2,.sk,.lamp,.nt,.big,.w,.tag,.tc,.tier,button,.cs>span{text-box-trim:trim-both;text-box-edge:cap alphabetic;line-height:normal;height:auto}
#top{align-items:center}
.sec h2 span,#ctl button u{height:0}
#top span,.cs>span{padding-top:5px;padding-bottom:5px}
.sec h2{padding-top:calc((16px - 1cap)/2);padding-bottom:calc((16px - 1cap)/2)}
.sk{padding-top:calc((28px - 1cap)/2);padding-bottom:calc((28px - 1cap)/2)}
.lamp,.nt,.tc{padding-top:calc((20px - 1cap)/2);padding-bottom:calc((20px - 1cap)/2)}
.big{padding-top:calc((26px - 1cap)/2);padding-bottom:calc((26px - 1cap)/2)}
.w{padding-top:calc((22px - 1cap)/2);padding-bottom:calc((22px - 1cap)/2)}
.tag{padding-top:calc((14px - 1cap)/2);padding-bottom:calc((14px - 1cap)/2)}
.tier{padding-top:calc((24px - 1cap)/2);padding-bottom:calc((24px - 1cap)/2)}
button{box-sizing:border-box;padding-top:calc((28px - 1cap)/2);padding-bottom:calc((28px - 1cap)/2)}
.rk{padding-top:calc((20px - 1cap)/2);padding-bottom:calc((20px - 1cap)/2)}
.c2>span{text-box-trim:none;padding-top:0;padding-bottom:0}
.c2 .cl,.c2 .ct{height:16px;line-height:16px}
.c2 .ch{height:14px;line-height:14px}
}
#sn_scope{flex:1.75 1 0}
#sn_dark{position:absolute;left:0;top:0;right:0;bottom:0;display:none;flex-direction:column;align-items:center;justify-content:center;background:#03070a;padding:0 18px}
#sn_dark.on{display:flex}
.sndt{color:#4f8f9a;letter-spacing:3px;font-size:18px;margin-bottom:10px;text-align:center}
#sn_dark .dvref,#rp_dead .dvref{max-width:360px;box-sizing:border-box}
.sne{display:flex;padding:5px 6px}
.sne div{flex:1 1 0;min-width:0;box-sizing:border-box;border:1px solid #0e2a33;margin-left:4px;padding:3px 0 2px 0;text-align:center;white-space:nowrap;overflow:hidden}
.sne div.first{margin-left:0}
.sne .k{display:block}
.sne b{display:block;font-weight:normal;font-size:15px;line-height:18px;color:#e6fdff}
.sne b.sno{font-size:10px;letter-spacing:1px}
.snr{display:flex;align-items:center;padding:3px 2px 3px 4px;border-bottom:1px solid #0e2a33;white-space:nowrap}
.snr .n{flex:0 0 16px;width:16px;color:#e6fdff;font-weight:bold}
.sng{flex:0 0 9px;width:9px;height:9px;margin:0 9px 0 2px;box-sizing:border-box}
.sng.b{background:#ffb53d;-ms-transform:rotate(45deg);transform:rotate(45deg)}
.sng.a{background:#7be495;border-radius:50%}
.snr .t{flex:1 1 0;min-width:0;overflow:hidden}
.snr .t b{display:block;font-weight:normal;color:#e6fdff;letter-spacing:1px;font-size:11px;overflow:hidden;text-overflow:ellipsis}
.snr .t small{display:block;color:#4f8f9a;font-size:10px;letter-spacing:1px;overflow:hidden;text-overflow:ellipsis}
.snr .l{flex:0 0 auto;margin-left:6px;font-size:10px;letter-spacing:1px;color:#9fe8f0}
.snn{color:#4f8f9a;padding:5px 2px;line-height:15px}
#sn_ksec{margin:6px 0 0 0}
#rp_main{flex:1.45 1 0}
#rp_dead{display:none;height:100%;flex-direction:column;align-items:center;justify-content:center}
#rp_dead.on{display:flex}
#rp_dead .lamps{margin-top:8px}
.rpf{display:flex;align-items:center;justify-content:space-between;white-space:nowrap}
.rpv{font-size:38px;line-height:40px;color:#e6fdff}
.rpv small{font-size:13px;color:#4f8f9a;margin-left:6px}
.rpf .lamp{margin:0;padding:6px 12px;font-size:14px;letter-spacing:2px}
.rpm{position:relative;height:12px;font-size:9px;line-height:12px;letter-spacing:1px;color:#4f8f9a}
.rpm span{position:absolute;top:0;white-space:nowrap;-ms-transform:translateX(-50%);transform:translateX(-50%)}
.rpt{position:relative;height:30px;border:1px solid #2a7f8f;background:#04090c;margin:1px 0 2px 0}
.rpt s{position:absolute;top:0;bottom:0;text-decoration:none}
.rpt s.a{background:#3a2c0c}
.rpt s.s{background:#3f1410}
.rpt s.b{background:#6b2018}
.rpt i{position:absolute;left:0;top:8px;bottom:8px;background:#9fe8f0}
.rpt b{position:absolute;top:0;bottom:0;width:1px;background:#04090c}
.rpt b.g{top:-3px;bottom:-3px;width:2px;margin-left:-1px;background:#7be495}
.rpt u{position:absolute;top:-4px;bottom:-4px;width:3px;margin-left:-1px;background:#e6fdff;text-decoration:none}
.rpb{margin-top:1px}
.rpb.wn{border-color:#ffb53d}
.rpb.wn i{background:#ffb53d}
#rp_gauges .gr{margin-top:1px}
#rp_gauges .bar{margin-bottom:8px}
#rp_cells{margin-top:2px;border-top:1px solid #0e2a33;padding-top:4px}
#rp_cells .c{padding:3px 2px 4px 2px}
.rpk button.rps{width:calc(100% - 4px);height:38px;text-align:center;font-size:14px;letter-spacing:3px;border-color:#ff5d4a;color:#ff7a66}
.rpk button.rps:hover{border-color:#e6fdff;color:#e6fdff}
.rpk button.rps:active{background:#ff5d4a;color:#04090c}
.dvs .rpk button{width:calc(100% - 4px)}
.dvs .rpv{font-size:30px}
.dvs .rpf .lamp{padding:5px 8px;font-size:12px;letter-spacing:1px}
.rpc .bar{height:7px;margin:1px 0 4px 0}
.rpc #rp_cells .c{flex:0 0 50%;width:50%;padding:1px 6px 2px 2px}
.rpc #rp_cells .v{font-size:12px}
.dvs #sn_lamps .lamp{font-size:10px;letter-spacing:0}
.dvs .snr .t b{letter-spacing:0}
.dvs .snr .t small{letter-spacing:0}
#sn_dark .dvref,#rp_dead .dvref{padding:8px 10px;font-size:13px;line-height:17px}
</style></head><body><div id='bezel'>
<div id='top'><span id='slot'></span><span id='title'></span><span id='pname'></span></div>
<div id='screen'><div id='view'>
<div class='pg' id='p_train_DRIVE'><div style='display:flex;height:100%'>
<div class='col' id='d_left'>
<div class='sec'><h2>SPEED <span id='d_on'></span></h2><div class='in' style='padding:2px 6px'><canvas id='dial' width='244' height='226'></canvas></div></div>
<div class='sec'><h2>REGULATOR <span id='d_notch'></span></h2><div class='in'><div id='notches'></div></div></div>
<div class='sec'><h2>REVERSER AND BRAKE</h2><div class='in'><div class='two'><div class='half' id='d_rev'></div><div class='half' id='d_brake' style='text-align:right'></div></div></div></div>
<div class='sec fill'><h2>LAMPS</h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='d_lamps'></div></div></div>
</div>
<div class='col' id='d_mid'>
<div class='sec'><h2 id='d_gh'>GAUGES</h2><div class='in' id='d_gauges'></div></div>
<div class='sec'><h2>TRAIN</h2><div class='in'><div class='g' id='d_train'></div></div></div>
<div class='sec fill'><h2>AHEAD</h2><div class='in' id='d_ahead'></div></div>
</div>
<div class='col' id='d_right'>
<div class='sec'><h2>WARNINGS <span id='d_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='warns'></div></div></div>
<div class='sec fill'><h2>CONTROLS <span id='d_st'></span></h2><div class='in'><div id='ctl'></div><div id='khelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_train_LINE'><div style='display:flex;height:100%'>
<div id='scopebox'><canvas id='scope' width='10' height='10'></canvas></div>
<div class='col' id='l_side'>
<div class='sec'><h2>RUNNING</h2><div class='in'><div class='g' id='l_run'></div></div></div>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>AHEAD <span>tiles</span></h2><div class='in' id='items' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>RANGE <span>tiles</span></h2><div class='in'><div id='ranges'></div></div></div>
</div></div></div>
<div class='pg' id='p_train_STOP'><div style='display:flex;height:100%'>
<div class='col' id='s_left'><div class='sec fill' style='display:flex;flex-direction:column'><h2>APPROACH <span id='s_scale'></span></h2><div id='stripbox'><canvas id='strip' width='10' height='10'></canvas></div></div></div>
<div class='col' id='s_mid'>
<div class='sec'><h2>TO THE STOP <span id='s_name'></span></h2><div class='in' style='padding:8px 6px'><div id='s_fig'><div id='s_bigbox'><div id='s_big'></div><div id='s_unit'></div></div><div id='s_side'></div></div></div></div>
<div id='s_alert'></div>
<div class='sec'><h2>CLOSING <span id='s_kmh'></span></h2><div class='in' id='s_close'></div></div>
<div class='sec'><h2>STOP LAMPS <span id='s_ready'></span></h2><div class='in' style='padding-bottom:3px'><div class='lamps' id='s_lamps'></div><div id='s_fault'></div><div class='g' id='s_cars'></div></div></div>
<div class='sec fill'><h2>REVERSER, REGULATOR AND BRAKE</h2><div class='in'><div class='two'><div class='half' id='s_rev'></div><div class='half' id='s_brake' style='text-align:right'></div></div></div></div>
</div>
<div class='col' id='s_right'>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>STOP AT <span>tiles</span></h2><div class='in' id='s_targets' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>CONTROLS <span id='s_st'></span></h2><div class='in'><div id='sctl'></div><div id='skhelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_train_TRAIN'><div class='col'>
<div class='sec'><h2>THE TRAIN <span id='t_tail'></span></h2><div class='in'><div id='t_sum'></div></div></div>
<div class='sec'><h2>ATTENTION <span id='t_in'></span></h2><div class='in' style='padding-bottom:1px'><div id='t_iss'></div></div></div>
<div class='sec'><h2>CONSIST <span>the front to the left</span></h2><div id='t_box'><canvas id='consist' width='10' height='10'></canvas></div></div>
<div class='sec fill' style='display:flex;flex-direction:column'><h2>VEHICLES <span id='t_cnt'></span></h2><div class='in' id='t_tab' style='flex:1 1 0;min-height:0;overflow:hidden;padding:3px 6px 0 6px'></div></div>
</div></div>
<div class='pg' id='p_hull_HELM'><div style='display:flex;height:100%'>
<div class='col' id='h_left'>
<div class='sec'><h2>TELEGRAPH <span id='h_best'></span></h2><div class='in'><div id='h_tel'></div></div></div>
<div class='sec'><h2>LAMPS</h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='h_lamps'></div></div></div>
<div class='sec fill' style='display:flex;flex-direction:column'><h2>DRIVES <span id='h_dn'></span></h2><div class='in' id='h_drives' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>
</div>
<div class='col' id='h_mid'>
<div class='sec'><h2>HEADING <span id='h_hd'></span></h2><div class='in' style='padding:2px 6px'><div id='h_way'><canvas id='rose' width='232' height='204'></canvas><div id='h_gauges'></div></div></div></div>
<div class='sec'><h2>WIND AND SAIL</h2><div class='in'><div class='g' id='h_wind'></div></div></div>
<div class='sec' id='h_linesec'><h2>THE LINE <span id='h_ln'></span></h2><div class='in'><div class='g' id='h_line'></div></div></div>
<div class='sec fill'><h2>AHEAD <span id='h_lk'></span></h2><div class='in' id='h_ahead'></div></div>
</div>
<div class='col' id='h_right'>
<div class='sec'><h2>NOTICES <span id='h_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='h_warns'></div></div></div>
<div class='sec fill'><h2>ORDERS <span id='h_os'></span></h2><div class='in'><div id='hctl'></div><div id='hkhelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_hull_HULL'><div style='display:flex;height:100%'>
<div class='col' id='u_left'>
<div class='band' id='u_alert'></div>
<div class='sec'><h2>BILGE <span id='u_depth'></span></h2><div class='in'><div id='u_bilge'></div></div></div>
<div class='sec'><h2>PLANKING AND PUMPS</h2><div class='in'><div class='g' id='u_dmg'></div></div></div>
<div class='sec fill'><h2>WHAT HOLDS HER</h2><div class='in txt' id='u_anchor'></div></div>
</div>
<div class='col' id='u_right'>
<div class='sec'><h2>COMPARTMENTS <span id='u_bn'></span></h2><div id='u_baybox'><canvas id='bays' width='10' height='10'></canvas></div></div>
<div id='u_low'>
<div class='sec fill' id='u_build'><h2>HER BUILD</h2><div class='in'><div class='g' id='u_fig'></div><div class='txt dim' id='u_arm' style='padding:4px 2px 0 2px'></div></div></div>
<div class='sec fill' id='u_notesec'><h2>NOTES <span id='u_nn'></span></h2><div class='in' id='u_notes'></div></div>
</div></div></div></div>
<div class='pg' id='p_hull_WATCH'><div style='display:flex;height:100%'>
<div class='col' id='w_left'><div class='sec fill' style='display:flex;flex-direction:column'><h2>ABOARD <span id='w_n'></span></h2><div class='in' id='w_crew' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div></div>
<div class='col' id='w_right'>
<div class='sec'><h2>LOOKOUT</h2><div class='in' style='padding-bottom:3px'><div class='lamps' id='w_lamps'></div><div id='w_who'></div></div></div>
<div class='sec'><h2>AHEAD</h2><div class='in' id='w_ahead'></div></div>
<div class='sec'><h2>STATIONS <span>hands</span></h2><div class='in' id='w_st'></div></div>
<div class='sec fill'><h2>THE WORK OF THE SHIP</h2><div class='in txt' id='w_duty'></div></div>
</div></div></div>
<div class='pg' id='p_hull_CHART'><div style='display:flex;height:100%'>
<div id='c_box'><canvas id='plot' width='10' height='10'></canvas></div>
<div class='col' id='c_side'>
<div class='sec'><h2>POSITION <span id='c_sq'></span></h2><div class='in'><div class='g' id='c_pos'></div></div></div>
<div class='sec' id='c_linesec'><h2>THE LINE <span id='c_ln'></span></h2><div class='in'><div class='g' id='c_line'></div><div id='c_legs'></div></div></div>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>CONTACTS <span>tiles</span></h2><div class='in lst' id='c_con'></div></div>
<div class='sec' style='flex:1 1 0;min-height:0;display:flex;flex-direction:column'><h2>HARBOURS AND CHANNELS <span>tiles</span></h2><div class='in lst' id='c_har'></div></div>
<div class='sec' style='margin-bottom:0'><h2>ORDERS</h2><div class='in'><div id='cctl'></div></div></div>
</div></div></div>
<div class='pg' id='p_aircraft_FLIGHT'><div style='display:flex;height:100%'>
<div class='col' id='f_left'>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>ALTITUDE <span id='f_clr'></span></h2><div class='cvbox' id='f_tapebox'><canvas id='f_tape' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>HEIGHTS</h2><div class='in' style='padding-bottom:1px'><div class='g' id='f_hts'></div></div></div>
</div>
<div class='col' id='f_mid'>
<div class='anrow'><div class='an' id='f_state'></div><div class='an r' id='f_auto'></div></div>
<div class='sec'><h2>HEADING <span id='f_rwy'></span></h2><div class='in'><div id='f_hd'><canvas id='f_rose' width='108' height='108'></canvas><div id='f_hside'><div id='f_hw'></div><div id='f_hc'></div></div></div></div></div>
<div class='sec'><h2>THROTTLE <span id='f_gear'></span></h2><div class='in'><div id='f_notches'></div><div class='fm' id='f_marks'></div><div class='fts' id='f_spd'></div></div></div>
<div class='sec fill'><h2>ENGINE AND FUEL <span id='f_eng'></span></h2><div class='in' id='f_fuel'></div></div>
</div>
<div class='col' id='f_right'>
<div class='sec'><h2>WARNINGS <span id='f_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='f_warns'></div></div></div>
<div class='sec fill'><h2>CONTROLS <span id='f_who'></span></h2><div class='in'><div class='pad fk' id='f_ctl'></div><div id='f_note'></div><div class='khelp' id='f_help'></div></div></div>
</div></div></div>
<div class='pg' id='p_aircraft_ILS'><div style='display:flex;height:100%'>
<div class='col' id='i_left'>
<div class='sec secf' style='flex:0 0 310px;height:310px;box-sizing:border-box'><h2>CROSS-POINTER <span id='i_sig'></span></h2><div class='cvbox' id='i_xpbox'><canvas id='i_xp' width='10' height='10'></canvas></div></div>
<div class='sec fill'><h2>APPROACH MODE <span id='i_ga'></span></h2><div class='in' style='padding-bottom:0'><div class='lamps' id='i_mode'></div><div class='lk'>MARKERS</div><div class='lamps' id='i_mk'></div><div class='g' id='i_slow'></div><div id='i_edge'></div></div></div>
</div>
<div class='col' id='i_mid'>
<div class='sec'><h2>TUNED <span id='i_land'></span></h2><div class='in'><div id='i_name'></div><div class='g' id='i_figs'></div></div></div>
<div class='anrow'><div class='an' id='i_band'></div></div>
<div class='sec fill'><h2>RECEIVER <span id='i_who'></span></h2><div class='in'><div class='pad' id='i_ctl'></div><div id='i_note'></div></div></div>
</div>
<div class='col' id='i_right'>
<div class='sec fill secf'><h2>APPROACHES <span>tiles</span></h2><div class='in' id='i_list' style='flex:1 1 0;min-height:0'></div></div>
</div></div></div>
<div class='pg' id='p_aircraft_AUTO'><div style='display:flex;height:100%'>
<div class='col' id='a_left'>
<div class='anrow'><div class='an' id='a_stat'></div><div class='an fix r' id='a_fuel'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>THE LAND <span id='a_size'></span></h2><div class='cvbox' id='a_plotbox'><canvas id='a_plot' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>AUTOPILOT <span id='a_who'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad four' id='a_ctl'></div><div id='a_note'></div></div></div>
</div>
<div class='col' id='a_right'>
<div class='sec'><h2>FLIGHT PLAN <span id='a_pl'></span></h2><div class='in' id='a_legs'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>RUNWAYS TO FLY TO <span>crossings</span></h2><div class='in' id='a_dests' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>THE TRIP <span id='a_trip'></span></h2><div class='in' id='a_pick' style='padding-bottom:3px'></div></div>
</div></div></div>
<div class='pg' id='p_aircraft_TRAFFIC'><div style='display:flex;height:100%'>
<div class='col' id='tf_left'>
<div class='anrow'><div class='an' id='tf_stat'></div><div class='an fix r' id='tf_own'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>TRAFFIC <span id='tf_rng'></span></h2><div class='cvbox' id='tf_plotbox'><canvas id='tf_plot' width='10' height='10'></canvas></div></div>
</div>
<div class='col' id='tf_right'>
<div class='sec secf' style='flex:1 1 0;min-height:0;margin-bottom:6px'><h2>AIRCRAFT NEAR <span>tiles</span></h2><div class='in' id='tf_list' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>TOWER <span id='tf_who'></span></h2><div class='in' style='padding-bottom:1px'><div id='tf_call'></div><div class='pad four' id='tf_ctl'></div><div id='tf_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_aircraft_WEAPONS'><div style='display:flex;height:100%'>
<div class='col' id='wp_left' style='flex:1 1 0;min-width:0'>
<div class='sec fill secf' style='margin-bottom:0'><h2>RACKS <span>places taken</span></h2><div class='in lst' id='wp_racks'></div></div>
</div>
<div class='col' id='wp_mid' style='flex:1 1 0;min-width:0'>
<div class='sec'><h2>DROP <span id='wp_next'></span></h2><div class='in' style='padding-bottom:1px'><div id='wp_kinds'></div></div></div>
<div class='sec'><h2>ONE PRESS DROPS</h2><div class='in' style='padding-bottom:1px'><div class='pad four' id='wp_modes'></div></div></div>
<div class='sec fill' style='margin-bottom:0'><h2>NEXT BOMB <span id='wp_sight'></span></h2><div class='in'><div class='g' id='wp_aim'></div></div></div>
</div>
<div class='col' id='wp_right' style='flex:1 1 0;min-width:0'>
<div class='sec'><h2>LEFT TO FIRE</h2><div class='in' style='padding-bottom:1px'><div class='g' id='wp_left_g'></div></div></div>
<div class='sec fill' style='margin-bottom:0'><h2>CONTROLS <span id='wp_who'></span></h2><div class='in'><div class='pad fk' id='wp_ctl'></div><div id='wp_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_vehicle_DRIVE'><div style='display:flex;height:100%'>
<div class='col vc first'>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>SPEED <span id='vd_on'></span></h2><div class='cvbox' id='vd_dialbox'><canvas id='vd_dial' width='10' height='10'></canvas></div></div>
<div class='sec'><h2>GEAR <span id='vd_gear'></span></h2><div class='in'><div id='vd_notches' style='display:flex'></div></div></div>
<div class='sec' style='margin-bottom:0'><h2>DIRECTION <span id='vd_way'></span></h2><div class='in' id='vd_dir'></div></div>
</div>
<div class='col vc'>
<div class='anrow'><div class='an' id='vd_eng'></div></div>
<div class='sec'><h2>FUEL <span id='vd_fp'></span></h2><div class='in' id='vd_fuel'></div></div>
<div class='sec fill secf'><h2>FUEL GAUGE</h2><div class='in' id='vd_lines' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>
</div>
<div class='col vc'>
<div class='sec'><h2>WARNINGS <span id='vd_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='vd_warns'></div></div></div>
<div class='sec fill'><h2>CONTROLS <span id='vd_who'></span></h2><div class='in'><div class='pad fk' id='vd_ctl'></div><div id='vd_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_vehicle_HULL'><div style='display:flex;height:100%'>
<div class='col vc first wide'><div class='sec fill secf'><h2>FROM ABOVE <span id='vh_hd'></span></h2><div class='cvbox' id='vh_planbox'><canvas id='vh_plan' width='10' height='10'></canvas></div></div></div>
<div class='col vc'>
<div class='sec'><h2>ARMOUR <span>worst plate</span></h2><div class='in' style='padding-bottom:1px'><div class='g' id='vh_sides'></div></div></div>
<div class='sec fill secf'><h2>RUNNING GEAR <span id='vh_wn'></span></h2><div class='in' id='vh_wheels' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>
</div>
<div class='col vc'>
<div class='band' id='vh_alert'></div>
<div class='sec'><h2>ENGINE AND TANK</h2><div class='in' style='padding-bottom:1px'><div class='g' id='vh_eng'></div></div></div>
<div class='sec fill'><h2>WARNINGS <span id='vh_an'></span></h2><div class='in' style='padding-bottom:2px'><div id='vh_warns'></div></div></div>
</div></div></div>
<div class='pg' id='p_vehicle_GUN'><div class='vnone' id='vg_none'>NO TURRET<small>This seat works no gun.</small></div><div id='vg_main' style='display:flex;height:100%'>
<div class='col vc first wide'>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>BEARING <span id='vg_brg'></span></h2><div class='cvbox' id='vg_dialbox'><canvas id='vg_dial' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>DEGREES</h2><div class='in'><div class='fts vfig' id='vg_figs' style='margin-top:0'></div></div></div>
</div>
<div class='col vc'>
<div class='anrow'><div class='an' id='vg_breech'></div></div>
<div class='sec'><h2>WEAPON <span id='vg_wn'></span></h2><div class='in' style='padding-bottom:1px'><div class='vname' id='vg_wname'></div><div class='g' id='vg_weapon'></div></div></div>
<div class='sec'><h2>RANGE <span>tiles</span></h2><div class='in' id='vg_range'></div></div>
<div class='sec fill'><h2>THE VEHICLE</h2><div class='in'><div class='lamps' id='vg_lamps'></div><div class='g' id='vg_veh'></div></div></div>
</div>
<div class='col vc'>
<div class='sec fill'><h2>CONTROLS <span id='vg_who'></span></h2><div class='in'><div class='pad fk' id='vg_ctl'></div><div id='vg_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_vehicle_CREW'><div style='display:flex;height:100%'>
<div class='col vc first'>
<div class='sec'><h2>STATIONS <span id='vc_n'></span></h2><div class='in' style='padding-bottom:1px' id='vc_crew'></div></div>
<div class='sec fill'><h2>THE GUN <span id='vc_gh'></span></h2><div class='in'><div class='vname' id='vc_wname'></div><div class='g' id='vc_gun'></div></div></div>
</div>
<div class='col vc wide'><div class='sec fill secf'><h2>FROM ABOVE <span id='vc_ph'></span></h2><div class='cvbox' id='vc_planbox'><canvas id='vc_plan' width='10' height='10'></canvas></div></div></div>
<div class='col vc'>
<div class='anrow'><div class='an' id='vc_eng'></div><div class='an r' id='vc_way'></div></div>
<div class='sec'><h2>FUEL <span id='vc_fp'></span></h2><div class='in' id='vc_fuel'></div></div>
<div class='sec fill'><h2>WARNINGS <span id='vc_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='vc_warns'></div></div></div>
</div></div></div>
<div class='pg' id='p_vehicle_STORES'><div class='vnone' id='vs_none'>NOTHING STOWED<small>No crate, locker, hold or barrel is aboard and nothing lies loose on the deck.</small></div><div id='vs_main' style='display:flex;height:100%'>
<div class='col vc first'>
<div class='sec'><h2>STOWED <span id='vs_pc'></span></h2><div class='in' style='padding-bottom:1px'><div id='vs_load'></div><div class='g' id='vs_figs'></div></div></div>
<div class='sec fill secf'><h2>LOOSE ON DECK <span id='vs_ln'></span></h2><div class='in scr' id='vs_loose'></div></div>
</div>
<div class='col vc' style='flex:2.15 1 0'><div class='sec secf'><h2>STORES <span id='vs_n'></span></h2><div class='in scr' id='vs_list'></div></div></div>
</div></div>
<div class='pg' id='p_airship_HELM'><div style='display:flex;height:100%'>
<div class='col vc first'>
<div class='sec'><h2>TELEGRAPH <span id='ash_best'></span></h2><div class='in'><div id='ash_tel'></div></div></div>
<div class='sec fill secf'><h2>ENGINES <span id='ash_dn'></span></h2><div class='in' id='ash_drives' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div>
</div>
<div class='col vc wide'>
<div class='sec'><h2>HEIGHT <span id='ash_hs'></span></h2><div class='in'><div id='ash_state'></div></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>HEADING <span id='ash_hd'></span></h2><div class='cvbox' id='ash_rosebox'><canvas id='ash_rose' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>WIND</h2><div class='in' style='padding-bottom:1px'><div class='g' id='ash_wind'></div></div></div>
</div>
<div class='col vc'>
<div class='sec'><h2>LIFT AND LOAD <span id='ash_lw'></span></h2><div class='in' style='padding-bottom:1px' id='ash_lift'></div></div>
<div class='sec'><h2>NOTICES <span id='ash_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='ash_warns'></div></div></div>
<div class='sec fill' id='ash_osec'><h2>ORDERS <span id='ash_os'></span></h2><div class='in'><div class='pad' id='ash_ctl'></div><div class='khelp' id='ash_khelp'></div></div></div>
</div></div></div>
<div class='pg' id='p_airship_GAS'><div style='display:flex;height:100%'>
<div class='col vc first wide'><div class='sec fill secf'><h2>FROM ABOVE <span>BOW UP</span></h2><div class='cvbox' id='asg_planbox'><canvas id='asg_plan' width='10' height='10'></canvas></div><div class='aslg' id='asg_leg'></div></div></div>
<div class='col vc'><div class='sec fill secf'><h2>GAS CELLS <span id='asg_cn'></span></h2><div class='in' id='asg_cells' style='flex:1 1 0;min-height:0;overflow:hidden'></div></div></div>
<div class='col vc'>
<div class='band' id='asg_alert'></div>
<div class='sec'><h2>LIFT AND LOAD <span id='asg_lw'></span></h2><div class='in' style='padding-bottom:1px' id='asg_lift'></div></div>
<div class='sec fill' id='asg_wsec'><h2>WARNINGS <span id='asg_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='asg_warns'></div></div></div>
</div></div></div>
<div class='pg' id='p_hull_DIVE'><div style='display:flex;height:100%'>
<div class='col vc first'><div class='sec fill secf'><h2>DEPTH <span id='dv_rt'></span></h2><div class='cvbox' id='dv_colbox'><canvas id='dv_col' width='10' height='10'></canvas></div></div></div>
<div class='col vc wide'>
<div class='band' id='dv_state'></div>
<div class='sec'><h2>AIR BANK <span id='dv_an'></span></h2><div class='in' style='padding-bottom:1px' id='dv_air'></div></div>
<div class='sec'><h2>BALLAST TRIM <span id='dv_bn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_trim'></div></div>
<div class='sec fill'><h2>BILGE <span id='dv_fn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_bilge'></div></div>
</div>
<div class='col vc'>
<div class='sec'><h2>DIVING BOARD <span id='dv_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='dv_ref'></div><div id='dv_warns'></div></div></div>
<div class='sec'><h2>COMPARTMENTS <span id='dv_rn'></span></h2><div class='in' style='padding-bottom:2px' id='dv_rooms'></div></div>
<div class='sec' id='dv_psec'><h2>HULL PLATING <span id='dv_pn'></span></h2><div class='in' style='padding-bottom:1px' id='dv_plate'></div></div>
<div class='sec fill' id='dv_osec'><h2>STATION <span id='dv_sn'></span></h2><div class='in' style='padding-bottom:1px'><div class='lamps' id='dv_lamps'></div><div class='pad' id='dv_ctl'></div><div id='dv_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_submersible_DIVE'><div style='display:flex;height:100%'>
<div class='col vc first'>
<div class='anrow'><div class='an' id='sbm_state'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>DEPTH <span id='sbm_rt'></span></h2><div class='cvbox' id='sbm_colbox'><canvas id='sbm_col' width='10' height='10'></canvas></div></div>
<div class='sec' style='margin-bottom:0'><h2>SEATS <span id='sbm_cn'></span></h2><div class='in' style='padding-bottom:1px' id='sbm_crew'></div></div>
</div>
<div class='col vc wide'>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>SONAR <span id='sbm_sn'></span></h2><div class='cvbox' id='sbm_rosebox'><canvas id='sbm_rose' width='10' height='10'></canvas></div><div class='in' style='flex:0 0 auto'><div class='fts' id='sbm_echo' style='margin-top:0'></div></div></div>
<div class='sec' style='margin-bottom:0'><h2>CABIN AIR <span id='sbm_an'></span></h2><div class='in' style='padding-bottom:0'><div id='sbm_air'></div><div class='lamps' id='sbm_lamps'></div></div></div>
</div>
<div class='col vc'>
<div class='sec'><h2>GAUGES <span id='sbm_gn'></span></h2><div class='in' style='padding-bottom:0' id='sbm_gauges'></div></div>
<div class='sec'><h2>NOTICES <span id='sbm_wn'></span></h2><div class='in' style='padding-bottom:2px'><div id='sbm_ref'></div><div id='sbm_warns'></div></div></div>
<div class='sec fill' id='sbm_osec'><h2>CONTROLS <span id='sbm_who'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad' id='sbm_ctl'></div><div id='sbm_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_personal_HEALTH'><div style='display:flex;height:100%'>
<div class='col' id='h_left'>
<div class='sec secf'><h2>BODY <span id='h_hurt'></span></h2><div class='in'><div id='h_doll'></div><div id='h_key'></div></div></div>
</div>
<div class='col' id='h_mid'>
<div class='sec secf'><h2>LIMBS <span id='h_ln'></span></h2><div class='in scr' id='h_limbs' style='padding-top:1px;padding-bottom:0'></div></div>
</div>
<div class='col' id='h_right'>
<div class='sec'><h2>VITALS</h2><div class='in'><div class='g' id='h_vit'></div></div></div>
<div class='sec'><h2>STAMINA</h2><div class='in' id='h_sta' style='padding-bottom:2px'></div></div>
<div class='sec'><h2>WARMTH</h2><div class='in' id='h_warm'></div></div>
<div class='sec fill'><h2>LOOK YOURSELF OVER</h2><div class='in'><div class='pkeys'><button onclick="go('exam')" title='Examine yourself: what you can tell of your own body, in the chat'>EXAMINE YOURSELF</button></div><div class='hint'>Tells you in the chat what you can make out of your own body.</div></div></div>
</div></div></div>
<div class='pg' id='p_personal_NEEDS'><div style='display:flex;height:100%'>
<div class='col' id='n_left'>
<div class='sec'><h2>ENERGY <span id='n_cw'></span></h2><div class='in' id='n_cal'></div></div>
<div class='sec'><h2>WATER AND STOMACH</h2><div class='in' id='n_ws' style='padding-bottom:0'></div></div>
<div class='sec'><h2>NOURISHMENT <span id='n_mw'></span></h2><div class='in' id='n_mal'></div></div>
<div class='sec fill'><h2>MOOD <span><span id='n_fv'></span><span id='n_mv'></span></span></h2><div class='in'><div id='n_tiers'></div><div class='pkeys' style='margin-top:8px'><button onclick="go('mood')" title='Prints what is lifting and lowering your mood to the chat'>MOOD DETAILS</button><button onclick="go('body')" title='Opens the Body Status window: diet, meals and more'>BODY STATUS</button><button onclick="go('exam')" title='Examine yourself, in the chat'>EXAMINE YOURSELF</button></div><div class='hint'>Mood details and examining yourself answer in the chat. Body Status opens its own window: diet, food groups and recent meals.</div></div></div>
</div>
<div class='col' id='n_right'>
<div class='sec'><h2>TOILET</h2><div class='in' id='n_toilet' style='padding-bottom:0'></div></div>
<div class='sec secf'><h2>CLEANLINESS <span id='n_hw'></span></h2><div class='in' style='display:flex;flex-direction:column'><div id='n_hyg' style='flex:0 0 auto'></div><div class='k' style='flex:0 0 auto;margin:2px 0 3px 0'>DIRTY PARTS</div><div class='scr' id='n_dirty' style='flex:1 1 0;min-height:0'></div></div></div>
</div></div></div>
<div class='pg' id='p_personal_GEAR'><div class='col'>
<div class='sec secf'><h2>WORN AND HELD <span id='q_n'></span></h2><div id='q_head'><span class='q1'>WHERE</span><span class='q2'>ITEM</span><span class='q3'>CONDITION</span><span class='q4'></span><span class='q5'></span><span class='q6'>DIRT</span><span class='q7'></span></div><div class='in scr' id='q_list'></div></div>
</div></div>
<div class='pg' id='p_personal_CONDITIONS'><div class='col'>
<div class='sec secf'><h2>CONDITIONS <span id='c_n'></span></h2><div class='in scr' id='c_list' style='padding-bottom:2px'></div></div>
<div id='c_foot'><button onclick="go('exam')" title='Examine yourself, in the chat'>EXAMINE YOURSELF</button><div class='hint' style='margin:0'>Everything wrong with you just now, the worst first, and what helps.</div></div>
</div></div>
<div class='pg' id='p_building_PLAN'><div id='bp_body' style='display:flex;height:100%'>
<div class='col' id='bp_main'>
<div class='sec secf'><h2 id='bp_h'>PLAN</h2><div class='cvbox' id='bp_box'><canvas id='bp_cv' width='10' height='10' onclick='bClick(event)' title='Click a tile to ask about it'></canvas></div></div>
</div>
<div class='col' id='bp_side'>
<div class='sec' id='bp_ssec'><h2>STOREYS <span id='bp_sn'></span></h2><div class='in' style='padding-bottom:1px'><div class='scr' id='bp_list'></div><div class='pad' id='bp_keys'><button id='bp_up' onclick="bGo('up')" title='Show the storey above: PageUp or the up arrow'><u>PGUP</u>UP</button><button id='bp_down' onclick="bGo('down')" title='Show the storey below: PageDown or the down arrow'><u>PGDN</u>DOWN</button><button class='wide' id='bp_here' onclick="bGo('here')" title='Back to the storey you stand on: Home'><u>HOME</u>MY STOREY</button><button id='bp_trace' onclick="bGo('trace')" title='Trace the storey you stand on onto a blank sheet or house plan in hand: T'><u>T</u>TRACE</button><button id='bp_designer' onclick="bGo('designer')" title='Open the held house plan in the house designer at this storey: D'><u>D</u>DESIGNER</button></div></div></div>
<div id='bp_warn' style='display:none'><b>NO WAY OFF</b>No way off this storey in the part you can see.</div>
<div class='sec' id='bp_tsec'><h2>TILE <span id='bp_tn'></span></h2><div class='in' id='bp_tile'></div></div>
<div class='sec fill' id='bp_ksec'><h2>KEY</h2><div class='in' id='bp_key' style='padding-top:3px;padding-bottom:0'></div></div>
</div></div></div>
<div class='pg' id='p_building_SUPPORT'></div>
<div class='pg' id='p_building_SERVICES'></div>
<div class='pg' id='p_building_WATER'></div>
<div class='pg' id='p_building_EXITS'></div>
<div class='pg' id='p_building_SHEET'></div>
<div class='pg' id='p_travel_TRAVEL'><div style='display:flex;height:100%'>
<div class='col' id='tv_left'>
<div class='sec'><h2>HEADING <span id='tv_hn'></span></h2><canvas id='tv_rose' width='248' height='190'></canvas><div id='tv_at'></div></div>
<div class='sec secf'><h2>SKY <span id='tv_sn'></span></h2><div class='in' id='tv_sky'><div id='tv_wx'></div><div id='tv_skv'></div><div class='scr' id='tv_out'></div></div></div>
</div>
<div class='col' id='tv_right'>
<div id='tv_top'><div class='sec' id='tv_gsec'><h2>GROUND IN SIGHT <span id='tv_gn'></span></h2><div id='tv_ground'></div></div><div class='sec'><h2>WAYS ON <span id='tv_en'></span></h2><div class='scr' id='tv_edges'></div></div></div>
<div class='sec' id='tv_msec'><h2>MARKS &amp; ROUTE <span id='tv_mn'></span></h2><div id='tv_route'><div id='tv_rt'></div><button id='tv_stop' onclick="tvStop()" title='Stop walking: X'><small>X</small>STOP</button></div><div class='scr' id='tv_marks'></div></div>
<div id='tv_bot'><div class='sec secf' id='tv_psec'><h2>PLACES <span id='tv_pn'></span></h2><div class='scr' id='tv_places'></div><div id='tv_pfoot'><span>CLICK ONE TO WALK</span><button id='tv_rem' onclick="tvRemember()" title='Remember this spot under a name: R'><small>R</small>REMEMBER</button></div></div>
<div class='sec secf' id='tv_fsec'><h2>FINDS <span id='tv_fn'></span></h2><div class='scr' id='tv_finds' style='flex:1 1 0;min-height:0'></div><div id='tv_ffoot'><span>YOUR OWN, NEWEST FIRST</span><button id='tv_forget' onclick="tvForget()" title='Forget every find: F, then F again'><small>F</small>FORGET</button></div></div></div>
</div></div></div>
<div class='pg' id='p_work_WORK'><div class='col'>
<div class='sec' id='wk_asec'><h2>IN HAND <span id='wk_an'></span></h2><div id='wk_act'></div></div>
<div class='sec secf' id='wk_ssec'><h2>STATION <span id='wk_sn'></span></h2><div id='wk_st'></div></div>
<div id='wk_none'>NO WORK IN HAND</div>
</div></div>
<div class='pg' id='p_spacecraft_DOCK'><div class='col'>
<div class='sec'><h2>CRAFT <span id='dk_cn'></span></h2><div id='dk_cr'></div></div>
<div class='sec'><h2 id='dk_th'>DOCK AT <span id='dk_tn'></span></h2><div id='dk_tg'></div></div>
<div id='dk_msgs'></div>
<div id='dk_foot'></div>
</div></div>
<div class='pg' id='p_spacecraft_TRAFFIC'><div style='display:flex;height:100%'>
<div class='col' id='xt_left'>
<div class='anrow'><div class='an' id='xt_stat'></div><div class='an fix r' id='xt_xp'></div></div>
<div class='sec secf' style='flex:1 1 0;min-height:0'><h2>TRAFFIC <span id='xt_rng'></span></h2><div class='cvbox' id='xt_plotbox'><canvas id='xt_plot' width='10' height='10'></canvas></div></div>
</div>
<div class='col' id='xt_right'>
<div class='sec secf' style='flex:1 1 0;min-height:0;margin-bottom:6px'><h2>CRAFT NEAR <span>m, closing m/s</span></h2><div class='in' id='xt_list' style='flex:1 1 0;min-height:0'></div></div>
<div class='sec' style='margin-bottom:0'><h2>TRAFFIC CONTROL <span id='xt_who'></span></h2><div class='in' style='padding-bottom:1px'><div id='xt_call'></div><div class='pad three' id='xt_ctl'></div><div class='pad' id='xt_sys'></div></div></div>
</div></div></div>
<div class='pg' id='p_room_ROOM'><div style='display:flex;height:100%'>
<div class='col' id='rm_left'>
<div class='sec secf' style='margin-bottom:6px'><h2>THIS ROOM <span id='rm_hn'></span></h2><div class='in' id='rm_in'><div id='rm_name'></div><div id='rm_meta'></div><div class='scr' id='rm_text'></div><div id='rm_more' style='display:none'></div></div></div>
<div class='sec' id='rm_dsec'><h2>DETAILS <span id='rm_dn'></span></h2><div class='scr' id='rm_det'></div></div>
<div class='pkeys' id='rm_keys'><button id='rm_around' onclick="rmKey('around')" title='Open Look Around for this room: L'><small>L</small>LOOK AROUND</button><button class='last' id='rm_plan' onclick="rmKey('plan')" title='Open the building plan: B'><small>B</small>BUILDING PLAN</button></div>
<button id='rm_home' onclick="rmKey('home')" title='Open the safehouse display: H' style='display:none'><small>H</small>SAFEHOUSE</button>
</div>
<div class='col' id='rm_right'>
<div class='sec'><h2>WAYS OUT <span id='rm_xn'></span></h2><div class='scr' id='rm_exits'></div></div>
<div class='sec secf'><h2>FIXTURES <span id='rm_fn'></span></h2><div class='in scr' id='rm_fix'></div></div>
</div></div></div>
<div class='pg' id='p_home_HOME'><div style='display:flex;height:100%'>
<div class='col' id='hm_left'>
<div class='sec'><h2>THIS BUILDING</h2><div class='in' id='hm_in'><div id='hm_here'></div><div id='hm_size'></div><div class='hmt' id='hm_text'></div><button id='hm_claim' onclick="hmClaim()"><small>C</small>CLAIM AS SAFEHOUSE</button><div class='hmt' id='hm_ft'></div><button id='hm_fight' onclick="hmFight()"></button></div></div>
<div class='sec secf'><h2>YOUR SAFEHOUSE</h2><div class='in' id='hm_mine'><div id='hm_way'></div><div class='hmt' id='hm_mt'></div><button id='hm_go' onclick="hmGo()"></button></div></div>
</div>
<div class='col' id='hm_right'>
<div class='sec' id='hm_ask'><h2>YOU ARE ASKED IN BY <span id='hm_an'></span></h2><div class='in scr' id='hm_asks' style='max-height:100px'></div></div>
<div class='sec secf' style='margin-bottom:6px'><h2>WHO LIVES IN YOUR SAFEHOUSE <span id='hm_pn'></span></h2><div class='in scr' id='hm_people'></div></div>
<div class='sec' id='hm_nsec'><h2>PEOPLE BESIDE YOU <span id='hm_nn'></span></h2><div class='in scr' id='hm_near' style='max-height:116px'></div></div>
</div></div></div>
<div class='pg' id='p_evidence_PEOPLE'><div style='display:flex;height:100%'>
<div class='col' id='ev_pl'>
<div class='sec secf'><h2>PEOPLE YOU REMEMBER <span id='ev_pn'></span></h2><div class='in scr' id='ev_plist'></div></div>
</div>
<div class='col' id='ev_pr'>
<div class='sec secf'><h2>PERSON <span id='ev_pk'></span></h2><div class='in' id='ev_pbody'><div id='ev_pd'></div><div id='ev_pkeys'><div class='pkeys'><button id='ev_ppin' onclick="evPin()"><small>P</small>PIN TO CASE</button><button class='last' id='ev_prec' onclick="evRec()"><small>R</small>WRITE RECORD</button></div><div class='pkeys'><button class='last' id='ev_pfor' onclick="evForget()"><small>F</small>FORGET</button></div><div class='hint' id='ev_phint'></div></div></div></div>
</div></div></div>
<div class='pg' id='p_evidence_THINGS'><div class='col'>
<div class='sec secf'><h2>THINGS YOU REMEMBER <span id='ev_tn'></span></h2><div class='evhd scr'><span class='e1'>THING</span><span class='e2'>WHERE</span><span class='e3'>LAST SEEN</span><span class='e9'></span></div><div class='in scr' id='ev_tlist'></div><div class='evfoot'><div class='hint'>PIN puts a thing on your case board. FORGET asks again as SURE? before it lets it go.</div></div></div>
</div></div>
<div class='pg' id='p_evidence_RECORDS'><div class='col'>
<div class='sec secf'><h2>PERSON RECORDS AT HAND <span id='ev_rn'></span></h2><div class='evhd scr'><span class='e1'>SUBJECT</span><span class='e4'>WRITTEN</span><span class='e5'>PRINTS</span><span class='e6'>NOTES</span><span class='e7'>WHERE</span><span class='e8'>KNOWN</span><span class='e9'></span></div><div class='in scr' id='ev_rlist'></div><div class='evfoot' id='ev_rfoot'></div></div>
</div></div>
<div class='pg' id='p_evidence_CASE'><div style='display:flex;height:100%'>
<div class='col' id='ev_cb'><div class='sec fill secf'><h2>CASE BOARD <span id='ev_cn'></span></h2><div class='cvbox' id='ev_box'><canvas id='ev_cv' width='10' height='10' onclick='evNone()'></canvas><div id='ev_pins'></div><div class='evnone' id='ev_empty'>NOTHING PINNED<small>PIN a person on PEOPLE or a thing on THINGS to start a case.</small></div></div></div></div>
<div class='col' id='ev_cs'>
<div class='sec'><h2>SELECTED <span id='ev_sn'></span></h2><div id='ev_sel'></div><div class='pkeys' id='ev_ckeys'><button id='ev_klink' onclick="evLink()"><small>L</small>LINK</button><button id='ev_knote' onclick="evNote()"><small>N</small>NOTE</button><button class='last' id='ev_kunpin' onclick="evUnpin()"><small>U</small>UNPIN</button></div></div>
<div class='sec secf'><h2>STRINGS <span id='ev_ln'></span></h2><div class='scr' id='ev_links'></div><div id='ev_cfoot'><span id='ev_cft'></span><button id='ev_clear' onclick="evClear()">CLEAR BOARD</button></div></div>
</div></div></div>
<div class='pg' id='p_grid_GRID'><div class='col'>
<div class='sec'><h2>GRID <span id='gd_bn'></span></h2><div id='gd_band'><div class='gdb' id='gd_b1'></div><div class='gdb' id='gd_b2'></div><div class='gdb' id='gd_b3'></div></div></div>
<div id='gd_msgs'></div>
<div id='gd_low'>
<div class='sec secf' id='gd_dsec'><h2>SWITCHGEAR <span id='gd_dn'></span></h2><div class='scr' id='gd_dev'></div></div>
<div class='sec secf' id='gd_csec'><h2>TRANSFORMERS &amp; CONVERTERS <span id='gd_cn'></span></h2><div class='scr' id='gd_conv'></div></div>
</div></div></div>
<div class='pg' id='p_hull_SONAR'><div style='display:flex;height:100%'>
<div class='col vc first' id='sn_scope'><div class='sec fill secf'><h2>SONAR <span id='sn_sh'></span></h2><div class='cvbox' id='sn_box'><canvas id='sn_cv' width='10' height='10'></canvas><div id='sn_dark'></div></div><h2>ROCK AND BOTTOM <span id='sn_en'></span></h2><div class='sne' id='sn_echo'></div></div></div>
<div class='col vc'>
<div class='anrow'><div class='an' id='sn_mode'></div></div>
<div class='sec'><h2>STATION</h2><div class='in' style='padding-bottom:1px'><div class='g' id='sn_figs'></div><div class='lamps' id='sn_lamps' style='margin-top:4px'></div></div></div>
<div class='sec secf'><h2>CONTACTS <span id='sn_cn'></span></h2><div class='in scr' style='padding-top:2px' id='sn_list'></div></div>
<div class='sec' id='sn_ksec'><h2>KEYS</h2><div class='in' style='padding-bottom:1px'><div class='pad' id='sn_ctl'></div><div id='sn_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_reactor_REACTOR'><div style='display:flex;height:100%'>
<div class='col vc first' id='rp_main'>
<div id='rp_dead'></div>
<div class='col' id='rp_live'>
<div class='anrow'><div class='an' id='rp_state'></div><div class='an fix r' id='rp_brk'></div></div>
<div class='sec' id='rp_tsec'><h2><span id='rp_tn'></span><b id='rp_tname' style='font-weight:normal'></b></h2><div class='in' style='padding-bottom:3px' id='rp_temp'></div></div>
<div class='sec fill secf' id='rp_gsec'><h2>GAUGES <span id='rp_gn'></span></h2><div class='in scr' id='rp_gin' style='padding-bottom:1px'><div id='rp_gauges'></div><div class='g' id='rp_cells'></div></div></div>
</div></div>
<div class='col vc'>
<div class='sec' id='rp_wsec'><h2>NOTICES <span id='rp_wn'></span></h2><div class='in' style='padding-bottom:2px' id='rp_warns'></div></div>
<div class='sec fill'><h2>DESK KEYS <span id='rp_kn'></span></h2><div class='in' style='padding-bottom:1px'><div class='pad rpk' id='rp_ctl'></div><div id='rp_note'></div></div></div>
</div></div></div>
<div class='pg' id='p_GEN'><div id='gen'></div></div>
<div class='pg' id='p_NONE'><div id='none'>NO PAGE TO SHOW</div></div>
</div><div id='status'></div></div>
<div id='keys'></div>
</div>
<script>
var DATA=@@DATA@@;var REF=DATA.REF;var R=DATA.FIRST||{};var SAID='',saidAt=0,keysSig='',SHOWN='';
var C={bg:'#03070a',grid:'#0e2a33',ring:'#1c4a55',mid:'#2a7f8f',dim:'#4f8f9a',fg:'#9fe8f0',hot:'#e6fdff',amber:'#ffb53d',red:'#ff5d4a',green:'#7be495',bed:'#0d2630',stub:'#4d93a1'};
var FONT='Consolas,\'Lucida Console\',\'Courier New\',monospace';
function $(i){return document.getElementById(i);}
function esc(t){return String(t).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/'/g,'&#39;');}
function num(n,d){n=Number(n);if(isNaN(n))return '-';return n.toFixed(d||0);}
function pct(n){return Math.round(Math.max(0,Math.min(1,Number(n)||0))*100);}
function go(order,v){location.href='byond://?src='+REF+';mfd='+order+';p='+encodeURIComponent(R.page||'')+(R.ctx?';t='+encodeURIComponent(R.ctx.t):'')+(v===undefined||v===null||v===''?'':';v='+encodeURIComponent(v));}
function mfdData(j){try{R=JSON.parse(j)||{};}catch(e){return;}render();}
function mfdSay(t){SAID=String(t||'');saidAt=new Date().getTime();bSaid(SAID);status();}
function flash(id){var e=$(id);if(!e)return;e.className+=' hit';setTimeout(function(){e.className=e.className.replace(' hit','');},120);}
function colour(c,or){return /^#[0-9a-fA-F]{3,8}$/.test(String(c))?c:or;}

// ---- the frame
function frame(){
var ps=R.pages||[],i,h='',other=R.slot==1?2:1,kb=$('keys'),cx=R.ctx,sig=ps.join('|')+'#'+R.page+'#'+R.other+'#'+R.slot+(cx?'#ctx'+(cx.status?1:0)+(cx.pinned?1:0):'')+'#'+kb.clientWidth;
// the context display names what it follows where the others give their number
$('slot').innerHTML=cx?'CONTEXT &middot; <i'+(cx.pinned?' class="pin"':'')+'>'+esc(cx.where||'')+'</i>':'MFD '+(R.slot||1)+'/'+(R.slots||2);
$('title').innerHTML=esc(R.title||'').toUpperCase();
$('pname').innerHTML=esc(R.page||'');
if(sig==keysSig)return;keysSig=sig;
for(i=0;i<ps.length;i++)h+='<div class="sk'+(ps[i]==R.page?' cur':'')+'" onclick="turn('+i+')"><small>'+(i+1)+'</small>'+esc(ps[i])+'</div>';
h+='<div id="kfill"></div><div id="brand">MULTI-FUNCTION DISPLAY</div>';
// the context display has no second window: its own two keys stand there, STATUS and PIN
if(cx)h+='<div class="sk'+(cx.status?' cur':'')+'" onclick="go(\'status\')" title="Show your own status pages, or go back to following what you work: the backquote key"><small>&#96;</small>STATUS</div><div class="sk'+(cx.pinned?' cur':'')+'" style="margin-right:0" onclick="go(\'pin\')" title="'+(cx.pinned?'Let the display follow you again: P':'Keep the display on what it shows now while you move on: P')+'"><small>P</small>'+(cx.pinned?'PINNED':'PIN')+'</div>';
else if((R.slots||2)>1)h+=R.other?'<div class="sk off" style="margin-right:0">MFD '+other+' IS OPEN</div>':'<div class="sk" style="margin-right:0" onclick="go(\'other\')" title="Open a second display window">OPEN MFD '+other+'</div>';
// when they would run off the bar, as five pages do in a narrow window, the keys close up
kb.className='';kb.innerHTML=h;if(kb.scrollWidth>kb.clientWidth)kb.className='tight';
}
function turn(i){var ps=R.pages||[];if(i>=0&&i<ps.length&&ps[i]!=R.page)go('page',ps[i]);}
function status(){
var now=new Date().getTime(),e=$('status');
if(SAID&&now-saidAt<5000){e.className='say';e.innerHTML=esc(SAID);return;}
SAID='';e.className='';
var d=R.d||{},t='',key=(R.kind||'')+'/'+R.page;
if(key=='train/DRIVE')t=d.summary||'';
else if(key=='train/LINE')t='The track ahead the way the reverser is set, the train at the foot of the scope. The bright run from the train is where it would stop if the brake went on now.';
else if(key=='train/STOP')t='The last tiles up to the stop chosen on the right, the train at the foot of the strip. The bright run from the train is what the brake needs if it goes on now: keep it short of the mark.';
else if(key=='train/TRAIN')t='The train from the front, as the guard\'s journal lists it. It is only to read: nothing is worked from this page.'+(d.tail?' '+d.tail:'');
else if(key=='hull/HELM')t=d.summary||'';
else if(key=='hull/HULL')t='The water in her bilge against what she holds, with the mark where she goes awash. Her compartments are drawn in profile, the bow to the left, with the water standing in each.';
else if(key=='hull/WATCH')t='Everyone aboard and where they stand. A lookout stands in her bow, clear of the helm and the oars, and calls what lies on her course.';
else if(key=='hull/CHART')t=(d.voyage?d.voyage+'. ':'')+(d.horizon||(d.lays?'Click the chart to lay a line there. ':'')+(d.relative?'Her bow':'North')+' is up. The dashed square is as far as her lookout sees; whatever lies beyond the plot is pinned to its edge.');
else if(key=='aircraft/FLIGHT')t='The tape reads her height against the ground under her, the highest ground ahead, the height she is set to hold and her ceiling.'+(d.heli?'':' In the air she stalls under gear '+fig(d.stall)+'; she lands at gear '+fig(d.land)+' or under.');
else if(key=='aircraft/ILS')t='The needles show where the beam and the glide path lie from her: fly toward them. Each dot is a tile off the centreline or a level off the path.';
else if(key=='aircraft/AUTO')t=d.pick&&d.pick.summary?d.pick.summary:'The land from above, north up: her, the runways with the way each is landed on, and the edge or runway the plan flies for. Pick a runway to reckon the trip, then set the plan.';
else if(key=='aircraft/TRAFFIC')t='North up. Diamonds answer her transponder and show levels above or below her; rings are seen only by ground radar. The warning starts inside the dashed square.';
else if(key=='aircraft/WEAPONS')t=d.sight?'The red ring on the ground is where the next bomb lands. Click the ground with the control column to mark a target for a guided bomb.':'Bombs land ahead of her, further the higher and faster she flies. A bombsight shows where. Click the ground with the control column to mark a target for a guided bomb.';
else if(key=='vehicle/DRIVE')t='Speed against the top gear\'s, the gear that is in, and the fuel in litres with how far it takes the vehicle in top gear. A tile is a metre.';
else if(key=='vehicle/HULL')t='The vehicle from above, nose up. Each side shows its worst plate and each wheel or track is drawn where it runs: green is good, amber worn, red critical, a dashed outline gone.';
else if(key=='vehicle/GUN')t=!d.turret?'This seat has no turret to report on.':'The hull is drawn nose up and the gun lies where it bears from the nose; N on the rim is north. The range is in tiles, a metre each.';
else if(key=='vehicle/CREW')t='A lamp for each station, the vehicle from above, nose up, with the gun where it bears, and what is left to run on.';
else if(key=='vehicle/STORES')t='Every crate, locker, hold and barrel aboard with its weight and what it holds, and what lies loose on the deck. A locked store shows only its weight.';
else if(key=='airship/HELM')t=d.summary||'';
else if(key=='airship/GAS')t='Her gas cells from above, the bow up, each where it hangs from the helm, its gas standing in it from the foot. She sinks with her lift under her load and falls with it under half.';
else if(key=='hull/DIVE')t='She dives with her tanks trimming every tile of her hull, sealed, patched and pumped dry. Blowing her tanks to surface takes a breath of air for every tile of hull.';
else if(key=='hull/SONAR')t='North is up and the boat is in the middle. A diamond is a boat, a disc an animal. A dart over or under a mark means it lies above or below her.';
else if(key=='reactor/REACTOR')t='The core temperature bar is marked where the alarm sounds, where the rods drop in and where the core burns out, as this reactor sets them. The green mark, where there is one, is full power.';
else if(key=='submersible/DIVE')t='The rose is the last sonar ping, north up: each beam runs out to the rock it met, or to the rim over open water. A hull under half its strength is rated a zone shallower.';
else if(R.kind=='building'&&key.indexOf('building/')==0)t=bSay(d);
else if(key=='room/ROOM')t=roomSay(d);
else if(key=='travel/TRAVEL')t=travelSay(d);
else if(key=='home/HOME')t='What runs in a safehouse goes on running while anyone who lives there is online, and nothing in it is restocked. It keeps nobody out: fit locks for that.';
else if(key=='work/WORK')t=workSay(d);
else if(key=='spacecraft/DOCK')t=dockSay(d);
else if(key=='spacecraft/TRAFFIC')t='North up, in metres. Diamonds answer her transponder, rings are seen by radar alone, and the line from each is where it goes in five seconds. Amber and red mark what is on a path that meets hers.';
else if(R.kind=='evidence'&&key.indexOf('evidence/')==0)t=evSay(d);
else if(key=='grid/GRID')t=gridSay(d);
else if(R.kind=='personal'&&typeof own(PSTAT,String(R.page))=='function')t=PSTAT[R.page](d);
e.innerHTML=esc(t);
}
function render(){
var key=(R.kind||'')+'/'+R.page,id=!R.page?'NONE':PAGES.hasOwnProperty(key)?key:'GEN',k;
for(k in PAGES)if(PAGES.hasOwnProperty(k))$('p_'+k.replace('/','_')).style.display=k==id?'block':'none';
$('p_GEN').style.display=id=='GEN'?'block':'none';$('p_NONE').style.display=id=='NONE'?'block':'none';
SHOWN=id;frame();
try{if(id=='GEN')generic(R.d||{});else if(id!='NONE')PAGES[id](R.d||{});}catch(e){}
status();
}

// ---- any page without a renderer of its own: names and values
function word(v){if(v===null||v===undefined)return '-';if(v===true)return 'YES';if(v===false)return 'NO';return String(v);}
function plain(v){return v===null||typeof v!='object';}
function flat(o,pre,out){
var k,v,i,all;
for(k in o){if(!Object.prototype.hasOwnProperty.call(o,k))continue;v=o[k];
var name=(o instanceof Array)?pre+'['+(Number(k)+1)+']':(pre?pre+'.':'')+k;
if(plain(v)){out.push([name,word(v)]);continue;}
if(v instanceof Array){all=true;for(i=0;i<v.length;i++)if(!plain(v[i]))all=false;
if(all){out.push([name,v.length?v.join(', '):'-']);continue;}
if(v.length>12){flat(v.slice(0,12),name,out);out.push([name,'... '+(v.length-12)+' more']);continue;}}
flat(v,name,out);}
}
function generic(d){
var rows=[],i,c,h='',box=$('p_GEN'),per=Math.max(4,Math.floor((box.clientHeight-10)/20)),cols=2;
flat(d,'',rows);
if(rows.length>per*2)cols=3;
if(!rows.length){$('gen').innerHTML='<div class="dim" style="padding:6px">This page reads nothing just now.</div>';return;}
var cap=per*cols,more=rows.length-cap;if(more>0)rows=rows.slice(0,cap-1);
for(c=0;c<cols;c++){h+='<div class="gcol'+(c==cols-1?' last':'')+'">';
for(i=c*per;i<Math.min(rows.length,(c+1)*per);i++)h+='<div class="gt"><span class="gk" title="'+esc(rows[i][0])+'">'+esc(rows[i][0].replace(/_/g,' ')).toUpperCase()+'</span><span class="gv" title="'+esc(rows[i][1])+'">'+esc(rows[i][1])+'</span></div>';
if(c==cols-1&&more>0)h+='<div class="gt"><span class="gk">...</span><span class="gv dim">'+(more+1)+' more not shown</span></div>';
h+='</div>';}
$('gen').innerHTML=h;
}

// ---- DRIVE
var SHORT=[['reverser',/^Reverser to /],['whistle',/^Sound the /],['headlamp',/^(Light|Put out) the headlamp$/],['injector',/^Injector (on|off)$/]];
var KEYS=[[87,'Throttle up','W'],[38,'Throttle up','W'],[83,'Throttle down','S'],[40,'Throttle down','S'],[32,'Brake','SPACE'],[82,'reverser','R'],[72,'whistle','H'],[76,'headlamp','L'],[66,'Ring the bell','B'],[88,'Sand the rails','X']];
function ctlIndex(name){
var cs=(R.d&&R.d.controls)||[],i,j;
for(j=0;j<SHORT.length;j++)if(SHORT[j][0]==name){for(i=0;i<cs.length;i++)if(SHORT[j][1].test(cs[i]))return i;return -1;}
for(i=0;i<cs.length;i++)if(cs[i]==name)return i;return -1;
}
function keyOf(text){
var i,j,name=text;
for(j=0;j<SHORT.length;j++)if(SHORT[j][1].test(text))name=SHORT[j][0];
for(i=0;i<KEYS.length;i++)if(KEYS[i][1]==name)return KEYS[i][2];return '';
}
function ctl(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='train'&&(R.page=='DRIVE'||R.page=='STOP')&&i>=0&&i<cs.length)go('control',cs[i]);}
function bar(label,share,right,marks,low){
var p=pct(share),i,h='<div class="gr"><span class="k">'+label+'</span><span class="v'+(low!==undefined&&share<low?' bad':'')+'">'+right+'</span></div><div class="bar"><i style="width:'+p+'%;background:'+(low!==undefined&&share<low?C.red:C.fg)+'"></i>';
for(i=0;marks&&i<marks.length;i++)h+='<b'+(marks[i][1]?' class="g2"':'')+' style="left:'+(marks[i][0]*100)+'%"></b>';
return h+'</div>';
}
function cell(k,v,cls,pos){return '<div class="c'+(pos?' '+pos:'')+'"><span class="k">'+k+'</span><span class="v'+(cls?' '+cls:'')+'">'+v+'</span></div>';}
function lampH(t,cls){return '<div class="lamp'+(cls?' '+cls:'')+'">'+t+'</div>';}
function dial(d){
var cv=$('dial'),g=cv.getContext('2d'),W=cv.width,H=cv.height,cx=W/2,cy=116,r=104,top=Number(d.top)||0,sp=Number(d.speed)||0,i;
if(top<=0)top=Math.max(10,sp);
var share=Math.max(0,Math.min(1,sp/top)),steps=[5,10,20,25,50,100,200,500],step=steps[steps.length-1];
for(i=0;i<steps.length;i++)if(top/steps[i]<=8){step=steps[i];break;}
function ang(s){return (-120+240*s)*Math.PI/180;}
function pt(s,rad){var a=ang(s);return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);
// the scale: a dim arc, lit as far as the needle
g.lineWidth=7;g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(1)-Math.PI/2);g.stroke();
if(share>0){g.strokeStyle=C.mid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(share)-Math.PI/2);g.stroke();}
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
var minor=step/((step==25||step==5)?5:2),v,a,b;
for(v=0;v<=top+0.001;v+=minor){var major=Math.abs(v/step-Math.round(v/step))<0.001;
a=pt(v/top,r-4);b=pt(v/top,r-(major?14:9));g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();
if(major){b=pt(v/top,r-27);g.fillStyle=C.dim;g.fillText(String(Math.round(v)),b[0],b[1]);}}
// the needle
a=pt(share,r-16);b=pt(share,-14);g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(b[0],b[1]);g.lineTo(a[0],a[1]);g.stroke();
g.fillStyle=C.amber;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();
// the figure
g.fillStyle=C.hot;g.font='bold 44px '+FONT;g.textBaseline='alphabetic';g.fillText(String(Math.round(sp)),cx,cy+76);
g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText('km/h',cx,cy+94);
}
function drive(d){
var i,h='',kind=d.kind||'motor',steam=kind=='steam',n=Number(d.notches)||0,th=Number(d.throttle)||0;
dial(d);
$('d_on').innerHTML=d.on?(steam?'IN STEAM':kind=='electric'?'COLLECTOR UP':'ENGINE RUNNING'):(steam?'FIRE OUT':kind=='electric'?'COLLECTOR DOWN':'ENGINE OFF');
$('d_notch').innerHTML=th?'NOTCH '+th+' OF '+n:'CLOSED';
for(i=0;i<=n;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==n?' last':'')+(i<=th&&(i>0||th==0)?' lit':'')+'">'+(i==0?'SHUT':i)+'</div>';
$('notches').innerHTML=h;
$('d_rev').innerHTML='<span class="big'+(d.reverser>0?' lit':'')+'">F</span><span class="big'+(d.reverser>0?'':' amber')+'">R</span> <span class="k">'+(d.reverser>0?'FORWARD':'BACKWARD')+'</span>';
$('d_brake').innerHTML='<span class="k">BRAKE</span> <span class="big'+(d.braking?' red':'')+'" style="margin:0 0 0 4px">'+(d.braking?'ON':'OFF')+'</span>';
$('d_lamps').innerHTML=lampH('HEADLAMP',d.headlamp?'amber':'')+lampH('SANDING',d.sanding?'amber':'')+lampH('WHEEL SLIP',d.slip?'red':'')+(steam?lampH('INJECTOR',d.injector?'green':''):'')+(kind=='electric'?lampH('LINE LIVE',d.line?'green':''):'');
// the gauges for the kind of engine
h='';var store=d.fuel_store?esc(d.fuel_store).toUpperCase():'FUEL',left=(d.fuel_left!==undefined&&d.fuel_left!==null&&d.fuel_max)?num(d.fuel_left,d.fuel_left<100?1:0)+' <small>/ '+num(d.fuel_max)+'</small>':pct(d.fuel)+' <small>%</small>';
if(steam){$('d_gh').innerHTML='BOILER';
h+=bar('PRESSURE',d.pressure,pct(d.pressure)+' <small>%</small>',[[0.15,0],[0.6,1]],0.15);
h+=bar('BOILER GLASS',d.glass,pct(d.glass)+' <small>%</small>',[[0.25,0]],0.25);
h+=bar('TANK',d.tank,pct(d.tank)+' <small>%</small>',null,0.1);
h+=bar('FIRE &middot; '+store,d.fuel,left,[[0.15,0]],0.15);
h+='<div class="gr" style="margin-top:-2px"><span class="k">INJECTOR</span><span class="v '+(d.injector?'ok':'amb')+'">'+(d.injector?'FEEDING':'OFF')+'</span></div>';}
else if(kind=='electric'){$('d_gh').innerHTML='LINE';
h+='<div class="gr"><span class="k">LINE POWER</span><span class="v '+(d.line?'ok':'bad')+'">'+(d.line?'LIVE':'DEAD')+'</span></div><div class="bar"><i style="width:'+(d.line?100:0)+'%;background:'+C.green+'"></i><b style="left:15%"></b><b class="g2" style="left:70%"></b></div>';
if(d.fuel_max)h+=bar(store,d.fuel,left,[[0.15,0]],0.15);}
else{$('d_gh').innerHTML=kind=='diesel'?'DIESEL':'MOTOR';
h+=bar(store,d.fuel,left,[[0.15,0]],0.15);
h+='<div class="gr" style="margin-top:-2px"><span class="k">FUEL LEFT</span><span class="v'+(d.fuel<0.15?' bad':'')+'">'+pct(d.fuel)+' <small>%</small></span></div>';}
$('d_gauges').innerHTML=h;
// the train
var stop=d.stop,pull=d.pull;
h=cell('SAND',d.sand>0?num(d.sand,d.sand%1?1:0):'NONE',d.sand>0?'':'dim','wide')+cell('HANDBRAKES',d.handbrakes?d.handbrakes+' <small>ON</small>':'OFF',d.handbrakes?'amb':'','wide');
h+=cell('WEIGHT',num(d.weight),'','wide')+cell('PULL TO LOAD',pull===null||pull===undefined?'<small>- -</small>':'&times;'+num(pull,2),pull!==null&&pull!==undefined&&pull<1?'bad':'','wide');
h+=cell('STOPS IN',stop===null||stop===undefined?'<small>WILL NOT HOLD</small>':stop>0?num(stop,stop<10?1:0)+' <small>tiles</small>':'<small>'+(d.speed>0?'- -':'STANDING')+'</small>',stop===null||stop===undefined?'bad':'','wide');
$('d_train').innerHTML=h;
// what the cab reads ahead
h='';var ah=[];
if(d.signal)ah.push([d.signal.tiles,'SIGNAL '+(d.signal.clear?'CLEAR':'DANGER'),d.signal.clear?'ok':'bad']);
if(d.station&&typeof d.station=='object')ah.push([d.station.tiles,'STATION '+esc(d.station.name).toUpperCase(),'']);
if(d['switch'])ah.push([d['switch'].tiles,'SWITCH '+esc(d['switch'].set).toUpperCase(),d['switch'].set=='straight'?'':'amb']);
if(d.end!==undefined&&d.end!==null)ah.push([d.end,'TRACK ENDS','bad']);
if(d.border)ah.push([Math.round(d.border.tiles),esc(d.border.place).toUpperCase()+' '+borderWord(d.border),d.border.state=='READY'?'ok':d.border.state=='CLOSED'?'bad':'amb']);
ah.sort(function(a,b){return a[0]-b[0];});
for(i=0;i<ah.length&&i<5;i++)h+='<div class="line '+ah[i][2]+'"><span>'+ah[i][1]+'</span><span>'+ah[i][0]+'</span></div>';
$('d_ahead').innerHTML=h||'<div class="line dim"><span>Nothing in sight.</span></div>';
// every warning
var ws=d.warn||[];h='';$('d_wn').innerHTML=ws.length?String(ws.length):'';
for(i=0;i<ws.length;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'">'+esc(ws[i][0])+'</div>';}
$('warns').className=ws.length>5?'wg':'';
$('warns').innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
// a key for every control at this station
var cs=d.controls||[],names={all:'ALL TO HAND',driver:'DRIVER\'S STAND',fire:'FIREBOX DOOR',fireman:'FIREMAN\'S SIDE'};
$('d_st').innerHTML=typeof d.stand=='string'&&cs.length?(names[d.stand]||esc(d.stand).toUpperCase()):'';
h='';var any=false;
for(i=0;i<cs.length;i++){var key=keyOf(cs[i]),cls=cs[i]=='Brake'?'stop'+(d.braking?' on':''):(cs[i]=='Sand the rails'&&d.sanding)?'on':'';if(key)any=true;
h+='<button id="cb'+i+'" class="'+cls+'" onclick="ctl('+i+')" title="'+esc(cs[i])+'">'+(key?'<u>'+key+'</u>':'')+esc(cs[i])+'</button>';}
$('ctl').innerHTML=h||'<div id="watch">Watching only - the controls are at the driver\'s stand</div>';
$('khelp').innerHTML=any?'Keys work while this window has the focus. W S or up down: regulator.':'';
}
function borderWord(b){return b.state=='WAKING'?'WAKING'+(b.eta>0?' '+Math.round(b.eta)+'S':''):String(b.state||'');}

// ---- LINE
function line(d){
var i,h='',rs=d.ranges||[];
h=cell('SPEED',num(d.speed)+' <small>km/h</small>','','wide')+cell('REVERSER',d.reverser>0?'FORWARD':'BACKWARD',d.reverser>0?'':'amb','wide');
$('l_run').innerHTML=h;
h='';for(i=0;i<rs.length;i++)h+='<button id="rg'+i+'" class="'+(rs[i]==d.range?'on':'')+(i==rs.length-1?' last':'')+'" onclick="go(\'range\','+Number(rs[i])+')">'+Number(rs[i])+'</button>';
$('ranges').innerHTML=h;
var path=d.path&&d.path.length?d.path:[[0,0]],last=path.length-1,stop=d.stop;
// what the train must stop short of
var hazard=null,haz=function(n){if(n!==null&&n!==undefined&&(hazard===null||n<hazard))hazard=n;};
var posts=d.posts||[],sws=d.switches||[],its=[];
for(i=0;i<posts.length;i++){if(posts[i].kind=='signal'){its.push([posts[i].at,'SIGNAL '+(posts[i].clear?'CLEAR':'DANGER'),posts[i].clear?C.green:C.red]);if(!posts[i].clear)haz(posts[i].at);}
else its.push([posts[i].at,'STATION '+String(posts[i].name||'').toUpperCase(),C.hot]);}
for(i=0;i<sws.length;i++)its.push([sws[i].at,sws[i].facing?'SWITCH '+String(sws[i].set).toUpperCase():'TRAILING SWITCH',sws[i].facing?(sws[i].set=='straight'?C.fg:C.amber):C.dim]);
if(d.block!==null&&d.block!==undefined){its.push([d.block,'TRAIN ON THE LINE',C.red]);haz(d.block);}
if(d.end){its.push([d.end.at,d.end.edge?'EDGE OF THE MAP':'TRACK ENDS',d.end.edge?C.amber:C.red]);if(!d.end.edge||(d.border&&d.border.state=='CLOSED')||!d.border)haz(d.end.at);}
if(d.border)its.push([Math.round(d.border.tiles),String(d.border.place).toUpperCase()+' '+borderWord(d.border),d.border.state=='READY'?C.green:d.border.state=='CLOSED'?C.red:C.amber]);
var over=stop>0&&hazard!==null&&stop>=hazard,stopC=stop===null?C.red:over?C.red:C.hot;
if(stop>0)its.push([stop,'- STOPS HERE -',stopC,1]);
its.sort(function(a,b){return a[0]-b[0]||(a[3]?1:0)-(b[3]?1:0);});
h='';var room=Math.max(3,Math.floor(($('items').clientHeight-2)/20));
if(d.derailed)h='<div class="it" style="color:'+C.red+'"><span class="t">DERAILED</span></div>';
else{if(stop===null)h+='<div class="it cut" style="color:'+C.red+'"><span class="t">THE BRAKE WILL NOT HOLD HER</span></div>';
for(i=0;i<its.length&&i<room;i++)h+='<div class="it'+(its[i][3]?' cut':'')+'" style="color:'+its[i][2]+'"><span class="n"'+(its[i][3]?' style="color:'+its[i][2]+'"':'')+'>'+num(its[i][0])+'</span><span class="t">'+esc(its[i][1])+'</span></div>';
if(!its.length&&stop!==null)h='<div class="it dim"><span class="t">'+(last>0?'A clear road.':'No track ahead.')+'</span></div>';}
$('items').innerHTML=h;
scope(d,path,stop,stopC);
}
function scope(d,path,stop,stopC){
var box=$('scopebox'),cv=$('scope'),W=box.clientWidth,H=box.clientHeight,i,j;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='round';g.lineCap='round';g.textBaseline='alphabetic';
if(d.derailed){g.fillStyle=C.red;g.textAlign='center';g.font='bold 54px '+FONT;g.fillText('DERAILED',W/2,H/2);
g.font='13px '+FONT;g.fillStyle=C.amber;g.fillText('She is off the rails. Nothing ahead can be read.',W/2,H/2+30);
g.strokeStyle=C.red;g.lineWidth=3;g.strokeRect(W/2-215,H/2-62,430,110);return;}
var range=Number(d.range)||40,up=d.up||1,fx=((up&4)?1:0)-((up&8)?1:0),fy=((up&1)?1:0)-((up&2)?1:0),fl=Math.sqrt(fx*fx+fy*fy);
if(!fl){fx=0;fy=1;fl=1;}fx/=fl;fy/=fl;
function rot(p){return [p[0]*fy-p[1]*fx,p[0]*fx+p[1]*fy];}
// fit: the range up the screen, and the whole path in sight when it bends away
var x0=0,x1=0,y0=0,y1=0,stubs=d.stubs||[],posts=d.posts||[],sws=d.switches||[];
function grow(p){var r=rot(p);if(r[0]<x0)x0=r[0];if(r[0]>x1)x1=r[0];if(r[1]<y0)y0=r[1];if(r[1]>y1)y1=r[1];}
for(i=0;i<path.length;i++)grow(path[i]);
for(i=0;i<stubs.length;i++)for(j=0;j<stubs[i].length;j++)grow(stubs[i][j]);
for(i=0;i<posts.length;i++)grow([posts[i].x,posts[i].y]);
var pl=44,pr=16,pt=30,pb=46,S=Math.min((H-pt-pb)/Math.max(range,y1-y0),(W-pl-pr-24)/Math.max(1,x1-x0+2));
var oy=H-pb+y0*S,mid=pl+(W-pl-pr)/2,ox=Math.max(pl+12+S-x0*S,Math.min(W-pr-12-S-x1*S,mid));
if(pl+12+S-x0*S>W-pr-12-S-x1*S)ox=mid-(x0+x1)/2*S;
function P(p){var r=rot(p);return [ox+r[0]*S,oy-r[1]*S];}
var pts=[];for(i=0;i<path.length;i++)pts.push(P(path[i]));
var last=pts.length-1;
function at(n){n=Math.max(0,Math.min(last,n));var a=Math.floor(n),b=Math.min(last,a+1),t=n-a;return [pts[a][0]+(pts[b][0]-pts[a][0])*t,pts[a][1]+(pts[b][1]-pts[a][1])*t];}
function tan(n){var a=Math.max(0,Math.min(last-1,Math.floor(n-0.001)));if(last<1)return [0,-1];var dx=pts[a+1][0]-pts[a][0],dy=pts[a+1][1]-pts[a][1],l=Math.sqrt(dx*dx+dy*dy)||1;return [dx/l,dy/l];}
function trace(list,from,to){g.beginPath();for(var q=from;q<=to;q++){if(q==from)g.moveTo(list[q][0],list[q][1]);else g.lineTo(list[q][0],list[q][1]);}}
// labels keep clear of one another
var taken=[];
function label(text,x,y,col,side,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var w=g.measureText(text).width+6,lx=side<0?x-w:x,k,m,hit;
if(lx+w>W-4){lx=x-w-(side>0?20:0);}if(lx<pl-6)lx=pl-6;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+w>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,w]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// distance lines
var step=range<=20?5:range<=40?10:20,v;
g.font='10px '+FONT;g.textAlign='right';g.lineWidth=1;
for(v=step;v<=Math.max(range,y1);v+=step){var gy=Math.round(oy-v*S)+0.5;if(gy<14)break;g.strokeStyle=C.grid;g.beginPath();g.moveTo(pl-6,gy);g.lineTo(W-6,gy);g.stroke();g.fillStyle=C.dim;g.fillText(String(v),pl-10,gy+3);}
g.strokeStyle=C.ring;g.beginPath();g.moveTo(pl-6.5,14);g.lineTo(pl-6.5,H-10);g.stroke();
// the legs the switches do not take
var bedW=Math.max(6,Math.min(16,S*0.7));
for(i=0;i<stubs.length;i++){var sp=[],best=-1,bd=1e9;for(j=0;j<stubs[i].length;j++)sp.push(P(stubs[i][j]));if(!sp.length)continue;
for(j=0;j<=last;j++){var ddx=stubs[i][0][0]-path[j][0],ddy=stubs[i][0][1]-path[j][1],dd=ddx*ddx+ddy*ddy;if(dd<bd){bd=dd;best=j;}}
if(best>=0&&bd<=2.01)sp.unshift(pts[best]);
g.strokeStyle=C.bed;g.lineWidth=bedW*0.7;trace(sp,0,sp.length-1);g.stroke();
g.strokeStyle=C.stub;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([5,4]);trace(sp,0,sp.length-1);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// the road she will take
if(last>0){g.strokeStyle=C.bed;g.lineWidth=bedW;trace(pts,0,last);g.stroke();
g.strokeStyle=C.fg;g.lineWidth=2;trace(pts,0,last);g.stroke();
if(!d.end){var e=pts[last],et=tan(last);g.strokeStyle=C.dim;g.lineWidth=2;if(g.setLineDash)g.setLineDash([2,5]);g.beginPath();g.moveTo(e[0],e[1]);g.lineTo(e[0]+et[0]*18,e[1]+et[1]*18);g.stroke();if(g.setLineDash)g.setLineDash([]);}}
// where she stops if the brake goes on now
if(stop>0&&last>0){var sn=Math.min(stop,last),se=at(sn),st=tan(sn),full=Math.floor(sn);
g.strokeStyle=stopC;g.globalAlpha=0.9;g.lineWidth=5;g.beginPath();g.moveTo(pts[0][0],pts[0][1]);for(j=1;j<=full;j++)g.lineTo(pts[j][0],pts[j][1]);g.lineTo(se[0],se[1]);g.stroke();g.globalAlpha=1;
if(stop<=last){g.lineWidth=3;g.beginPath();g.moveTo(se[0]-st[1]*11,se[1]+st[0]*11);g.lineTo(se[0]+st[1]*11,se[1]-st[0]*11);g.stroke();}}
// trailing switches small, facing ones marked with how they lie
for(i=0;i<sws.length;i++){var sw=sws[i],sp2=at(sw.at);
if(!sw.facing){g.fillStyle=C.bg;g.strokeStyle=C.dim;g.lineWidth=1.5;g.beginPath();g.arc(sp2[0],sp2[1],3.5,0,Math.PI*2);g.fill();g.stroke();continue;}
var sc=sw.set=='straight'?C.fg:C.amber,tt=tan(sw.at+1),sd=sw.set=='left'?-1:sw.set=='right'?1:0;
g.fillStyle=C.bg;g.strokeStyle=sc;g.lineWidth=2;g.beginPath();g.moveTo(sp2[0],sp2[1]-8);g.lineTo(sp2[0]+8,sp2[1]);g.lineTo(sp2[0],sp2[1]+8);g.lineTo(sp2[0]-8,sp2[1]);g.closePath();g.fill();g.stroke();
g.fillStyle=sc;g.beginPath();g.arc(sp2[0],sp2[1],2.5,0,Math.PI*2);g.fill();
label('SW '+String(sw.set).toUpperCase()+' '+sw.at,sp2[0]+(sd<0?-14:14),sp2[1]+4,sc,sd<0?-1:1,1);}
// signals and station boards
for(i=0;i<posts.length;i++){var po=posts[i],pp=P([po.x,po.y]),pa=at(po.at),side=pp[0]<pa[0]-1?-1:1;
if(Math.abs(pp[0]-pa[0])<10&&Math.abs(pp[1]-pa[1])<10){pp=[pa[0]+side*14,pa[1]];}
g.strokeStyle=C.dim;g.lineWidth=1;g.beginPath();g.moveTo(pa[0],pa[1]);g.lineTo(pp[0],pp[1]);g.stroke();
if(po.kind=='signal'){var lc=po.clear?C.green:C.red;g.fillStyle=C.bg;g.beginPath();g.arc(pp[0],pp[1],8,0,Math.PI*2);g.fill();
g.strokeStyle=lc;g.lineWidth=1.5;g.beginPath();g.arc(pp[0],pp[1],7.5,0,Math.PI*2);g.stroke();g.fillStyle=lc;g.beginPath();g.arc(pp[0],pp[1],4.5,0,Math.PI*2);g.fill();
label((po.clear?'CLEAR ':'DANGER ')+po.at,pp[0]+side*12,pp[1]+4,lc,side,!po.clear);}
else{g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=1.5;g.fillRect(pp[0]-7,pp[1]-5,14,10);g.strokeRect(pp[0]-7,pp[1]-5,14,10);g.beginPath();g.moveTo(pp[0]-4,pp[1]);g.lineTo(pp[0]+4,pp[1]);g.stroke();
label(String(po.name||'STATION').toUpperCase()+' '+po.at,pp[0]+side*12,pp[1]+4,C.hot,side);}}
// a train in the way
if(d.block!==null&&d.block!==undefined){var bp=at(d.block),bs=Math.max(8,Math.min(13,S*0.6));
g.fillStyle=C.bg;g.strokeStyle=C.red;g.lineWidth=2;g.fillRect(bp[0]-bs,bp[1]-bs,bs*2,bs*2);g.strokeRect(bp[0]-bs,bp[1]-bs,bs*2,bs*2);
g.beginPath();g.moveTo(bp[0]-bs,bp[1]-bs);g.lineTo(bp[0]+bs,bp[1]+bs);g.moveTo(bp[0]+bs,bp[1]-bs);g.lineTo(bp[0]-bs,bp[1]+bs);g.stroke();
label('TRAIN '+d.block,bp[0]+bs+6,bp[1]+4,C.red,1,1);}
// the end of the track, or the edge of the map
if(d.end){var ep=at(d.end.at),tn=last>0?tan(last):[0,-1],ec=d.end.edge?C.amber:C.red,hx=ep[0]+tn[0]*Math.max(6,S*0.5),hy=ep[1]+tn[1]*Math.max(6,S*0.5);
g.strokeStyle=ec;g.lineWidth=4;
if(d.end.edge){if(g.setLineDash)g.setLineDash([6,5]);g.lineWidth=2;g.beginPath();g.moveTo(hx-tn[1]*60,hy+tn[0]*60);g.lineTo(hx+tn[1]*60,hy-tn[0]*60);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.fillStyle=ec;g.beginPath();g.moveTo(hx+tn[0]*12,hy+tn[1]*12);g.lineTo(hx-tn[1]*6+tn[0]*2,hy+tn[0]*6+tn[1]*2);g.lineTo(hx+tn[1]*6+tn[0]*2,hy-tn[0]*6+tn[1]*2);g.closePath();g.fill();
label(d.border?String(d.border.place).toUpperCase()+' '+borderWord(d.border):'EDGE '+d.end.at,hx+16,hy+(tn[1]<-0.5?-8:16),d.border?(d.border.state=='READY'?C.green:d.border.state=='CLOSED'?C.red:C.amber):ec,1,1);}
else{g.beginPath();g.moveTo(hx-tn[1]*10,hy+tn[0]*10);g.lineTo(hx+tn[1]*10,hy-tn[0]*10);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(hx-tn[1]*10,hy+tn[0]*10);g.lineTo(hx-tn[1]*10-tn[0]*6,hy+tn[0]*10-tn[1]*6);g.moveTo(hx+tn[1]*10,hy-tn[0]*10);g.lineTo(hx+tn[1]*10-tn[0]*6,hy-tn[0]*10-tn[1]*6);g.stroke();
label('END '+d.end.at,hx+16,hy+4,ec,1,1);}}
if(stop>0&&last>0){var sl=at(Math.min(stop,last)),sx2=tan(Math.min(stop,last));
label('STOP '+num(stop)+(stop>last?' >':''),sl[0]-16,sl[1]+(Math.abs(sx2[1])>0.5?4:-14),stopC,-1,1);}
// the train
var tw=Math.max(7,Math.min(11,S*0.42)),tl=Math.max(16,Math.min(30,S*1.6)),o=pts[0];
g.fillStyle=C.hot;g.beginPath();g.moveTo(o[0],o[1]-tw);g.lineTo(o[0]+tw,o[1]+2);g.lineTo(o[0]+tw,o[1]+tl);g.lineTo(o[0]-tw,o[1]+tl);g.lineTo(o[0]-tw,o[1]+2);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(o[0]-tw+3,o[1]+5,tw*2-6,4);
if(last<1&&!d.end){g.fillStyle=C.amber;g.textAlign='center';g.font='13px '+FONT;g.fillText('NO TRACK AHEAD',o[0],o[1]-40);}
// the scope's own legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;g.fillText('TILES',6,12);
g.textAlign='right';g.fillText(d.reverser>0?'RUNNING FORWARD':'RUNNING BACKWARD',W-44,H-8);
// north
var nv=rot([0,1]),nx=W-22,ny=24;g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(nx,ny,14,0,Math.PI*2);g.stroke();
g.fillStyle=C.fg;g.beginPath();g.moveTo(nx+nv[0]*12,ny-nv[1]*12);g.lineTo(nx-nv[1]*4-nv[0]*3,ny-nv[0]*4+nv[1]*3);g.lineTo(nx+nv[1]*4-nv[0]*3,ny+nv[0]*4+nv[1]*3);g.closePath();g.fill();
g.textAlign='center';g.fillStyle=C.dim;g.fillText('N',nx,ny+27);
}

// ---- STOP
function sname(t){return t.kind=='cars'?'CARS':t.kind=='end'?'TRACK ENDS':String(t.name||'').toUpperCase();}
function tname(t){var n=String(t.name||'').toUpperCase();return t.kind=='station'?'STATION '+n:n;}
function secs(s){s=Number(s);if(isNaN(s))return '<small>- -</small>';if(s<10)return num(s,1)+' <small>s</small>';if(s<100)return num(s)+' <small>s</small>';if(s>=3600)return '<small>OVER AN HOUR</small>';
var m=Math.floor(s/60),r=Math.round(s-m*60);if(r==60){m++;r=0;}return m+':'+(r<10?'0':'')+r+' <small>min</small>';}
function rate(n){return num(n,n%1?1:0)+(n==1?' tile':' tiles')+' a second';}
function pick(i){var ts=(R.d&&R.d.targets)||[];if(R.kind=='train'&&R.page=='STOP'&&i>=0&&i<ts.length&&ts[i].id!=R.d.target)go('target',ts[i].id);}
function stopPage(d){
var ts=d.targets||[],T=null,cur=-1,i,h='';
for(i=0;i<ts.length;i++)if(d.target!==undefined&&d.target!==null&&ts[i].id==d.target){T=ts[i];cur=i;}
var kind=T?T.kind:'',tiles=T?Number(d.tiles)||0:0,sp=Number(d.tps)||0,st=d.stop,moving=sp>0;
var noHold=!d.derailed&&moving&&(st===null||st===undefined),over=!!T&&moving&&!noHold&&st>tiles,hand=T&&moving&&!noHold?tiles-st:null;
// the tiles left, large
var where=kind=='cars'?'BUFFERS':kind=='station'?'THE BOARD':'THE END';
$('s_name').innerHTML=T?esc(tname(T)):'';
$('s_big').innerHTML=d.derailed||!T?'- -':num(tiles);
$('s_big').className=d.derailed||!T?'none':over||noHold?'bad':!moving&&tiles==0?'ok':'';
$('s_unit').innerHTML=d.derailed?'OFF THE RAILS':!T?'NOTHING TO STOP AT':(tiles==1?'TILE':'TILES')+' TO '+where;
h=cell('TIME',d.derailed||!T?'<small>- -</small>':!moving?'<small>STANDING</small>':d.eta===null||d.eta===undefined?'<small>- -</small>':secs(d.eta),'','wide');
h+=cell('STOPS IN',d.derailed?'<small>- -</small>':noHold?'<small>WILL NOT HOLD</small>':st>0?num(st,st<10?1:0)+' <small>tiles</small>':'<small>'+(moving?'- -':'STANDING')+'</small>',noHold||over?'bad':'','wide');
h+=cell('IN HAND',hand===null?'<small>- -</small>':hand<0?'<small>OVER BY</small> '+num(-hand,1):num(hand,hand<10?1:0)+' <small>tiles</small>',hand===null?'':hand<0?'bad':hand<1?'amb':'ok','wide');
$('s_side').innerHTML=h;
// the band: brake now, or the room there is
var a=$('s_alert'),ac='',al='',ar='';
if(d.derailed){ac='red';al='<b>DERAILED</b>';ar='off the rails';}
else if(!T){al=moving?'RUNNING':'STANDING';ar='no stop chosen';}
else if(noHold){ac='red';al='<b>WILL NOT HOLD</b>';ar=d.braking?'sand the rails':'brake and sand';}
else if(d.brake_now&&!d.braking){ac='red';al='<b>BRAKE NOW</b>';ar=over?'overruns by '+num(st-tiles,1)+' tiles':'or she overruns';}
else if(d.brake_now&&over){ac='red';al='<b>OVERRUNNING</b>';ar='by '+num(st-tiles,1)+' tiles';}
else if(d.brake_now){ac='amber';al='<b>BRAKE ON</b>';ar='stopping at the mark';}
else if(!moving){ac=tiles==0?'green':'';al=tiles==0?'<b>AT THE MARK</b>':'STANDING';ar=tiles==0?'standing':num(tiles)+(tiles==1?' tile':' tiles')+' short';}
else{al=d.braking?'BRAKE ON':'ROOM TO STOP';ar=num(hand,hand<10?1:0)+' tiles in hand';}
a.className=ac;a.innerHTML='<span>'+al+'</span><span>'+ar+'</span>';
// how fast the gap closes, against what the buffers bear
var buf=Number(d.buffer_tps)||0,cpl=Number(d.couple_tps)||0,auto=kind=='cars'&&d.coupler=='auto',lim=(kind=='cars'||kind=='end')&&buf>0,cl=T?Number(d.closing)||0:sp;
var full=Math.max(1,buf,cpl)*2,fast=lim&&cl>buf,share=Math.max(0,Math.min(1,cl/full));
$('s_kmh').innerHTML=num(d.speed)+' km/h';
h='<div class="gr"><span class="k">CLOSING SPEED</span><span class="v'+(fast?' bad':'')+'">'+num(cl,2)+' <small>tiles/s</small></span></div>';
h+='<div class="bar"><i style="width:'+(share*100)+'%;background:'+(fast?C.red:lim&&cl>0?C.green:C.fg)+'"></i>';
if(lim)h+='<b style="left:'+(buf/full*100)+'%"></b>';
if(auto&&cpl>0)h+='<b class="g2" style="left:'+(cpl/full*100)+'%"></b>';
h+='</div><div class="sx"><span class="dim" style="left:0">0</span>';
if(lim)h+='<span class="bad" style="left:'+(buf/full*100)+'%;margin-left:-3px">'+num(buf,buf%1?1:0)+'</span>';
if(auto&&cpl>0)h+='<span class="ok" style="left:'+(cpl/full*100)+'%;margin-left:-9px">'+num(cpl,cpl%1?1:0)+'</span>';
h+='<span class="dim" style="right:0">'+num(full,full%1?1:0)+'</span></div>';
h+='<div id="s_note">'+(d.derailed||!T?'&nbsp;':kind=='station'?'No buffers to meet: bring her to a stand by the board.':kind=='end'?'Come up to the end of the track under '+rate(buf)+'.':auto?'Buffer up under '+rate(buf)+'; the couplers lock up to '+num(cpl,cpl%1?1:0)+'.':'Buffer up under '+rate(buf)+', or the cars are struck.')+'</div>';
$('s_close').innerHTML=h;
// a lamp for each thing the stop asks for
var ls=d.lamps||[],all=ls.length>0,first=-1;
for(i=0;i<ls.length;i++)if(!ls[i][1]){all=false;if(first<0)first=i;}
h='';for(i=0;i<ls.length;i++)h+=lampH(esc(ls[i][0]),ls[i][1]?(all?'green':'lit'):i==first?'next':'');
$('s_lamps').innerHTML=h||lampH(d.derailed?'DERAILED':'NO STOP',d.derailed?'red':'');
$('s_ready').innerHTML=all?'READY':'';
var ready=kind=='cars'?(d.coupler=='auto'?'Ready: ease her on and the couplers will lock.':'Ready: ease her on to buffer up, then couple by hand.'):kind=='station'?'Standing at the board.':'Ready: slow enough, and the brake will hold her short of the end.';
$('s_fault').innerHTML=d.derailed?'<span class="bad">She is off the rails.</span>':all?'<span class="ok">'+ready+'</span>':esc(d.fault||'');
h='';
if(kind=='cars'){var hb=Number(d.their_handbrakes)||0;
h=cell('COUPLER',d.coupler=='auto'?'AUTOMATIC':'BY HAND',d.coupler=='auto'?'ok':'amb','odd')+cell('THEIR BRAKES',hb?hb+' <small>ON</small>':'OFF',hb?'':'amb','even');}
$('s_cars').innerHTML=h;
// how she is set
var th=Number(d.throttle)||0;
$('s_rev').innerHTML='<span class="big'+(d.reverser>0?' lit':'')+'">F</span><span class="big'+(d.reverser>0?'':' amber')+'">R</span> <span class="k">'+(th?'NOTCH '+th:'SHUT')+'</span>';
$('s_brake').innerHTML='<span class="k">BRAKE</span> <span class="big'+(d.braking?' red':'')+'" style="margin:0 0 0 4px">'+(d.braking?'ON':'OFF')+'</span>';
// the same keys as DRIVE
var cs=d.controls||[],names={all:'ALL TO HAND',driver:'DRIVER\'S STAND',fire:'FIREBOX DOOR',fireman:'FIREMAN\'S SIDE'},any=false;
$('s_st').innerHTML=typeof d.stand=='string'&&cs.length?(names[d.stand]||esc(d.stand).toUpperCase()):'';
h='';for(i=0;i<cs.length;i++){var key=keyOf(cs[i]),cls=cs[i]=='Brake'?'stop'+(d.braking?' on':(d.brake_now||noHold)?' now':''):(cs[i]=='Sand the rails'&&d.sanding)?'on':'';if(key)any=true;
h+='<button id="sb'+i+'" class="'+cls+'" onclick="ctl('+i+')" title="'+esc(cs[i])+'">'+(key?'<u>'+key+'</u>':'')+esc(cs[i])+'</button>';}
$('sctl').innerHTML=h||'<div class="watch">Watching only - the controls are at the driver\'s stand</div>';
$('skhelp').innerHTML=any?'Keys work while this window has the focus. W S or up down: regulator. Space: brake.':'';
// what there is to stop at
var room=Math.max(2,Math.floor(($('s_targets').clientHeight-8)/32)),show=[],tag={cars:'CARS',station:'BOARD',end:'END'};
for(i=0;i<ts.length;i++)show.push(i);
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(cur>=room-1){show[room-2]=cur;}}
h='';for(i=0;i<show.length;i++){var t=ts[show[i]];h+='<div class="tg'+(show[i]==cur?' on':'')+'" onclick="pick('+show[i]+')" title="'+esc(tname(t))+'"><span class="tk">'+(tag[t.kind]||'')+'</span><span class="tn">'+esc(String(t.name||'')).toUpperCase()+'</span><span class="ta">'+num(t.at)+'</span></div>';}
if(more>0)h+='<div class="tg more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('s_targets').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">'+(d.derailed?'She is off the rails.':esc(d.fault||'Nothing to stop at.'))+'</div>';
strip(d,T,tiles,st,moving,over,noHold);
}
function strip(d,T,tiles,st,moving,over,noHold){
var box=$('stripbox'),cv=$('strip'),W=box.clientWidth,H=box.clientHeight,i,v;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';
if(d.derailed){$('s_scale').innerHTML='';g.fillStyle=C.red;g.textAlign='center';g.font='bold 30px '+FONT;g.fillText('DERAILED',W/2,H/2);
g.font='11px '+FONT;g.fillStyle=C.amber;g.fillText('Nothing ahead is read.',W/2,H/2+24);
g.strokeStyle=C.red;g.lineWidth=3;g.strokeRect(14,H/2-44,W-28,84);return;}
var ts=d.targets||[],need=T?tiles:10,sc=[5,10,20,40],scale=40;
if(T&&moving&&st>0)need=Math.max(need,Math.min(st,tiles*2+2));
for(i=0;i<sc.length;i++)if(need<=sc[i]){scale=sc[i];break;}
$('s_scale').innerHTML=scale+' tiles';
var pt=50,pb=62,cx=66,lx=cx+30,S=(H-pt-pb)/scale,y0=H-pb,kind=T?T.kind:'';
function Y(n){return y0-n*S;}
function fit(text,max){text=String(text);while(text.length>3&&g.measureText(text).width>max)text=text.slice(0,-3)+'..';return text;}
function tagAt(text,x,y,col,bold){g.font=(bold?'bold ':'')+'11px '+FONT;text=fit(text,W-x-8);var w=g.measureText(text).width+6;
g.fillStyle='rgba(3,7,10,0.86)';g.fillRect(x-3,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,x,y);}
// the tiles up the strip
var step=scale<=5?1:scale<=10?2:scale<=20?5:10;
g.font='10px '+FONT;g.textAlign='right';g.lineWidth=1;
for(v=0;v<=scale;v+=step){var gy=Math.round(Y(v))+0.5;g.strokeStyle=C.grid;g.beginPath();g.moveTo(34,gy);g.lineTo(W-6,gy);g.stroke();g.fillStyle=C.dim;g.fillText(String(v),28,gy+3);}
g.strokeStyle=C.ring;g.beginPath();g.moveTo(33.5,14);g.lineTo(33.5,H-10);g.stroke();
// the rails: on past a board, no further than cars or the end of the track
var yt=T?Y(tiles):0,ytop=T&&kind!='station'?yt:14,ybot=H-20;
g.fillStyle=C.bed;g.fillRect(cx-11,ytop,22,ybot-ytop);
if(S>=7){g.strokeStyle=C.ring;g.lineWidth=2;for(v=-1;v<=scale+6;v++){var sy=Math.round(Y(v+0.5));if(sy<ytop+2||sy>ybot-2)continue;g.beginPath();g.moveTo(cx-11,sy);g.lineTo(cx+11,sy);g.stroke();}}
g.strokeStyle=C.mid;g.lineWidth=2;g.beginPath();g.moveTo(cx-6,ytop);g.lineTo(cx-6,ybot);g.moveTo(cx+6,ytop);g.lineTo(cx+6,ybot);g.stroke();
// the other places to stop at
for(i=0;i<ts.length;i++){if(ts[i]===T||ts[i].at>scale)continue;var oy=Math.round(Y(ts[i].at))+0.5;
if(T&&Math.abs(oy-yt)<16)continue;
g.strokeStyle=C.dim;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,3]);g.beginPath();g.moveTo(cx-18,oy);g.lineTo(cx+22,oy);g.stroke();if(g.setLineDash)g.setLineDash([]);
tagAt(sname(ts[i])+' '+num(ts[i].at),lx,oy+4,C.dim);}
// what the brake needs, drawn up from the train
var stopC=noHold||over?C.red:C.hot,by=null;
if(moving&&(noHold||st>0)){var sn=noHold?scale+1:st,off=sn>scale,ye=off?20:Y(sn);
g.strokeStyle=stopC;g.globalAlpha=0.9;g.lineWidth=5;g.beginPath();g.moveTo(cx,y0);g.lineTo(cx,ye);g.stroke();g.globalAlpha=1;
if(off){g.fillStyle=stopC;g.beginPath();g.moveTo(cx,10);g.lineTo(cx-8,22);g.lineTo(cx+8,22);g.closePath();g.fill();}
else{g.lineWidth=3;g.beginPath();g.moveTo(cx-13,ye);g.lineTo(cx+13,ye);g.stroke();}
by=off?26:ye+4;}
// the stop itself
if(T){var hot=C.amber;
if(kind=='cars'){var ch=Math.max(18,Math.min(40,S-4)),cy=yt-3-ch,n;
for(n=0;n<2;n++){if(cy<8)break;g.fillStyle=C.bg;g.strokeStyle=C.red;g.lineWidth=2;g.fillRect(cx-11,cy,22,ch);g.strokeRect(cx-11,cy,22,ch);
g.beginPath();g.moveTo(cx-11,cy);g.lineTo(cx+11,cy+ch);g.moveTo(cx+11,cy);g.lineTo(cx-11,cy+ch);g.stroke();cy-=ch+4;}}
else if(kind=='end'){g.strokeStyle=C.red;g.lineWidth=4;g.beginPath();g.moveTo(cx-14,yt-5);g.lineTo(cx+14,yt-5);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(cx-13,yt-5);g.lineTo(cx-13,yt-13);g.moveTo(cx+13,yt-5);g.lineTo(cx+13,yt-13);g.stroke();}
else{g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=1.5;g.fillRect(cx+26,yt-22,16,11);g.strokeRect(cx+26,yt-22,16,11);g.beginPath();g.moveTo(cx+30,yt-16.5);g.lineTo(cx+38,yt-16.5);g.moveTo(cx+34,yt-11);g.lineTo(cx+34,yt);g.stroke();}
g.strokeStyle=hot;g.lineWidth=3;g.beginPath();g.moveTo(cx-22,yt);g.lineTo(cx+22,yt);g.stroke();
g.fillStyle=hot;g.beginPath();g.moveTo(cx-22,yt);g.lineTo(cx-30,yt-5);g.lineTo(cx-30,yt+5);g.closePath();g.fill();
var ty=kind=='station'?yt+15:yt+4;
tagAt(sname(T),lx,ty,hot,1);
if(by!==null&&Math.abs(by-ty)<15)by=by>=ty&&by<y0-6?ty+15:ty-15;}
else{tagAt('NO STOP',lx,pt+18,C.amber,1);tagAt('in sight',lx,pt+33,C.dim);}
if(by!==null)tagAt(noHold?'WILL NOT HOLD':'BRAKE '+num(st,st<10?1:0)+(st>scale?' >':''),lx,by,stopC,1);
// the train, her nose on the tile count
var tw=9,tl=28;
g.fillStyle=C.hot;g.beginPath();g.moveTo(cx,y0);g.lineTo(cx+tw,y0+tw+2);g.lineTo(cx+tw,y0+tw+tl);g.lineTo(cx-tw,y0+tw+tl);g.lineTo(cx-tw,y0+tw+2);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(cx-tw+3,y0+tw+5,tw*2-6,4);
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;g.fillText('TILES',6,12);
g.textAlign='right';g.fillText(d.reverser>0?'RUNNING FORWARD':'RUNNING BACKWARD',W-8,H-7);
}
// ---- TRAIN
var TPG=0,TPGS=1,TPER=0,THIT=[];
function nos(a,room){var i,h='No. '+a[0],t;room=room||24;for(i=1;i<a.length;i++){t=h+', '+a[i];if(t.length+(i<a.length-1?4:0)>room)break;h=t;}if(i<a.length)h+=' +'+(a.length-i);return h;}
// 2: wants seeing to now, 1: worth a look, 0: in order
function carIssue(c,drv){
if(c.axle=='seized'||c.axle=='hot'||c.wrecked||c.engine=='wrecked'||(c.brake&&drv))return 2;
return c.axle=='dry'?1:0;
}
function tpage(i){if(i<0||i>=TPGS||i==TPG)return;TPG=i;if(SHOWN=='train/TRAIN')trainPage(R.d||{});}
function tclick(e){e=e||window.event;var r=$('consist').getBoundingClientRect(),x=e.clientX-r.left,i;
if(TPGS<2||TPER<1)return;for(i=0;i<THIT.length;i++)if(x>=THIT[i][0]&&x<THIT[i][1]){tpage(Math.floor(THIT[i][2]/TPER));return;}}
function trow(c,drv,wide){
var lvl=carIssue(c,drv),h='<div class="tr'+(lvl==2?' r2':lvl==1?' r1':'')+(c.here?' here':'')+'">',name=esc(String(c.name||'')).toUpperCase();
var eng=!c.engine?'':c.engine=='wrecked'?'<b class="bad">WRECKED</b>':c.engine=='running'?'<b class="ok" style="font-weight:normal">RUNNING</b>':'STOPPED';
if(c.engine&&c.driving)eng+=' <small>PACE</small>';
if(c.wrecked&&c.engine!='wrecked')eng+=(eng?' ':'')+'<b class="bad">WRECKED</b>';
var ax=c.axle=='seized'?'<b class="bad">SEIZED</b>':c.axle=='hot'?'<b class="bad">HOT</b>':c.axle=='dry'?'<b class="amb" style="font-weight:normal">DRY</b>':'';
var load=c.load?esc(String(c.load)).toUpperCase():'',card=c.card?esc(String(c.card)):'',lk=Number(c.locked)||0;
h+='<span class="xn'+(lvl==2?' bad':'')+'">'+esc(c.n)+'</span>';
if(wide){h+='<span class="xy">'+(c.here?'<u>YOU</u>':'')+'</span><span class="xv" title="'+name+'">'+name+'</span><span class="xw">'+num(c.weight,1)+'</span>';
h+='<span class="xe">'+(eng||'<i class="dim">-</i>')+'</span>';
h+='<span class="xb">'+(c.brake?'<b class="'+(drv?'bad':'amb')+'">ON</b>':'<i class="dim">-</i>')+'</span>';
h+='<span class="xa">'+(ax||'<i class="dim" style="font-style:normal">OILED</i>')+'</span>';
h+='<span class="xd">'+(lk?lk+' <small>LOCKED</small>':'<i class="dim">-</i>')+'</span>';
h+='<span class="xl" title="'+load+'">'+(load||'<i class="dim">-</i>')+'</span><span class="xc" title="'+card+'">'+(card||'<i class="dim">-</i>')+'</span>';}
else{var ns=[];if(eng)ns.push(eng);if(c.brake)ns.push('<b class="'+(drv?'bad':'amb')+'">BRAKE ON</b>');
if(ax)ns.push(c.axle=='seized'?'<b class="bad">AXLE SEIZED</b>':c.axle=='hot'?'<b class="bad">HOT AXLE</b>':'<b class="amb" style="font-weight:normal">AXLES DRY</b>');
if(lk)ns.push(lk+' <small>LOCKED</small>');if(load)ns.push(load);if(card)ns.push('&quot;'+card+'&quot;');
h+='<span class="xv" title="'+name+'">'+name+'</span><span class="xw">'+num(c.weight,1)+'</span><span class="xo" title="'+ns.join(', ').replace(/<[^>]+>/g,'')+'">'+(c.here?'<u>YOU</u>':'')+(ns.join(', ')||'<i class="dim">-</i>')+'</span>';}
return h+'</div>';
}
function trainPage(d){
var cars=d.cars||[],n=cars.length,i,c,h='',drv=false;
var seized=[],hot=[],dry=[],wreck=[],ewreck=[],hb=[];
for(i=0;i<n;i++)if(cars[i].driving)drv=true;
for(i=0;i<n;i++){c=cars[i];if(c.axle=='seized')seized.push(c.n);else if(c.axle=='hot')hot.push(c.n);else if(c.axle=='dry')dry.push(c.n);
if(c.engine=='wrecked')ewreck.push(c.n);else if(c.wrecked)wreck.push(c.n);if(c.brake)hb.push(c.n);}
// the train's figures
var wt=Number(d.weight)||0,pull=Number(d.pull)||0,full=Math.max(wt,pull)*1.15||1,braked=Number(d.braked)||0;
$('t_tail').innerHTML=n?esc(d.tail||''):'';
h='<div class="ts first"><span class="k">VEHICLES</span><span class="v">'+num(d.vehicles===undefined?n:d.vehicles)+'</span></div>';
h+='<div class="ts"><span class="k">LENGTH</span><span class="v">'+num(d.tiles)+' <small>tiles</small></span></div>';
h+='<div class="ts" id="t_load"><div class="gr"><span><span class="k" style="display:inline">WEIGHT</span> <span class="v'+(d.overloaded?' bad':'')+'">'+num(wt,1)+'</span></span>';
h+='<span class="v '+(pull<=0?'amb':d.overloaded?'bad':'ok')+'" style="font-size:12px;letter-spacing:1px">'+(pull<=0?'NO WORKING ENGINE':d.overloaded?'OVERLOADED BY '+num(wt-pull,1):num(pull-wt,1)+' IN HAND')+'</span>';
h+='<span><span class="k" style="display:inline">ENGINES PULL</span> <span class="v'+(pull<=0?' dim':'')+'">'+(pull>0?num(pull,1):'- -')+'</span></span></div>';
h+='<div class="bar"><i style="width:'+(Math.min(1,wt/full)*100)+'%;background:'+(d.overloaded?C.red:pull>0?C.fg:C.dim)+'"></i>'+(pull>0?'<b'+(d.overloaded?'':' class="g2"')+' style="left:'+(pull/full*100)+'%"></b>':'')+'</div></div>';
h+='<div class="ts"><span class="k">HANDBRAKES</span><span class="v'+(braked?(drv?' bad':' amb'):'')+'">'+(braked?braked+' <small>ON</small>':'OFF')+'</span></div>';
h+='<div class="ts last"><span class="k">TAIL LAMP</span><div class="lamp '+(d.tail_lit?'green':'amber')+'" title="'+esc(d.tail||'')+'">'+(d.tail_lit?'SHOWING':'NONE')+'</div></div>';
$('t_sum').innerHTML=n?h:'<div class="dim" style="padding:4px 2px">No train to list here.</div>';
// what wants attention, the gravest first
var is=[];
function iss(t,a,l){is.push([t,nos(a,Math.floor((258-t.length*8.3)/6.7)),l]);}
if(seized.length)iss('AXLE SEIZED',seized,2);
if(hot.length)iss('HOT AXLE BOX',hot,2);
if(wreck.length)iss('WRECKED',wreck,2);
if(ewreck.length)iss('ENGINE WRECKED',ewreck,2);
if(drv&&hb.length)iss('HANDBRAKE ON, DRIVING',hb,2);
if(d.overloaded)is.push(['OVERLOADED','by '+num(wt-pull,1),2]);
if(n&&!d.tail_lit)is.push(['NO TAIL LAMP','last vehicle',1]);
if(n&&pull<=0)is.push(['NO WORKING ENGINE','',1]);
if(dry.length)iss('AXLE BOXES DRY',dry,1);
h='';for(i=0;i<is.length;i++){var ic=is[i][2]==2?'#ff7a66':'#ffc869';h+='<div class="w" style="color:'+ic+';border-left-color:'+ic+'" title="'+esc(is[i][0]+' '+is[i][1])+'">'+is[i][0]+(is[i][1]?'<small>'+esc(is[i][1])+'</small>':'')+'</div>';}
$('t_in').innerHTML=is.length?String(is.length):'';
$('t_iss').innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">'+(n?'ALL IN ORDER':'NOTHING TO REPORT')+'</div>';
// a row a vehicle: wide rows, then two columns of short ones, then leaves
var room=$('t_tab').clientHeight-3,per=Math.max(3,Math.floor((room-18)/18)),wide=n<=per,from=0,to=n;
TPGS=1;TPER=n;
if(!wide&&n>per*2){per=Math.max(3,Math.floor((room-18-30)/18));TPER=per*2;TPGS=Math.ceil(n/TPER);if(TPG>=TPGS)TPG=TPGS-1;if(TPG<0)TPG=0;from=TPG*TPER;to=Math.min(n,from+TPER);}
else TPG=0;
var hd=wide?'<div class="tr hd"><span class="xn">NO</span><span class="xy"></span><span class="xv">VEHICLE</span><span class="xw">WEIGHT</span><span class="xe">STATE</span><span class="xb">BRAKE</span><span class="xa">AXLES</span><span class="xd">DOORS</span><span class="xl">LOAD</span><span class="xc">CARD</span></div>':'<div class="tr hd"><span class="xn">NO</span><span class="xv">VEHICLE</span><span class="xw">WEIGHT</span><span class="xo">NOTES</span></div>';
h='<div id="t_cols"><div class="tcol">'+hd;
for(i=from;i<to;i++){if(!wide&&i==from+per)h+='</div><div class="tcol tc2">'+hd;h+=trow(cars[i],drv,wide);}
h+='</div>';if(!wide&&to-from<=per)h+='<div class="tcol tc2"></div>';h+='</div>';
if(TPGS>1){h+='<div id="t_pgr">';for(i=0;i<TPGS;i++)h+='<button class="'+(i==TPG?'on':'')+'" onclick="tpage('+i+')">No. '+(i*TPER+1)+' - '+Math.min(n,(i+1)*TPER)+'</button>';
h+='<span class="dim">LEFT AND RIGHT KEYS, OR CLICK THE TRAIN ABOVE</span></div>';}
$('t_tab').innerHTML=n?h:'<div class="dim" style="padding:4px 2px">Stand aboard or beside a train to list it.</div>';
$('t_cnt').innerHTML=!n?'':TPGS>1?'No. '+(from+1)+' - '+to+' OF '+n:'from the front';
consist(d,cars,drv,from,to,TPGS>1);
}
function consist(d,cars,drv,from,to,paged){
var box=$('t_box'),cv=$('consist'),W=box.clientWidth,H=box.clientHeight,i,c,n=cars.length,tiles=0;
THIT=[];
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
cv.onclick=tclick;cv.style.cursor=paged?'pointer':'default';
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';
if(!n){g.fillStyle=C.dim;g.textAlign='center';g.font='12px '+FONT;g.fillText('NO TRAIN',W/2,H/2+4);return;}
for(i=0;i<n;i++)tiles+=Math.max(1,Number(cars[i].tiles)||1);
var pl=54,pr=74,gap=n>24?2:4,S=Math.max(2,Math.min(46,(W-pl-pr-gap*(n-1))/tiles));
var total=0,ws=[];for(i=0;i<n;i++){ws.push(Math.max(2,Math.round(S*Math.max(1,Number(cars[i].tiles)||1))));total+=ws[i]+(i?gap:0);}
var x0=Math.round(pl+(W-pl-pr-total)/2),x=x0,top=26,bh=30,by=top+bh,xs=[];
// the rails
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(Math.max(4,x0-48),by+10.5);g.lineTo(Math.min(W-4,x0+total+68),by+10.5);g.stroke();
for(i=0;i<n;i++){c=cars[i];var w=ws[i],lvl=carIssue(c,drv),dead=c.wrecked||c.engine=='wrecked',oc=lvl==2?C.red:lvl==1?C.amber:C.fg,mx=x+w/2;
xs.push(x);THIT.push([x-gap/2,x+w+gap/2,i]);
// the body: an engine solid, a car a box with its load
var body=c.engine&&!dead?(c.driving?C.hot:c.engine=='running'?C.fg:C.ring):'#07121a';
g.fillStyle=body;g.fillRect(x,top,w,bh);
if(!c.engine&&c.load){var m=/^([0-9.]+) of ([0-9.]+)/.exec(String(c.load)),sh=m&&Number(m[2])>0?Math.max(0.08,Math.min(1,Number(m[1])/Number(m[2]))):0.5,lh=Math.round((bh-2)*sh);g.fillStyle=C.bed;g.fillRect(x+1,by-1-lh,w-2,lh);g.fillStyle=C.mid;g.fillRect(x+1,by-1-lh,w-2,2);}
if(c.engine&&!lvl&&!dead){g.strokeStyle=body;g.lineWidth=1;}else{g.strokeStyle=dead?C.red:oc;g.lineWidth=lvl?2:1;}
var half=g.lineWidth/2;g.strokeRect(x+half,top+half,w-g.lineWidth,bh-g.lineWidth);
if(dead){g.strokeStyle=C.red;g.lineWidth=2;g.beginPath();g.moveTo(x+1,top+1);g.lineTo(x+w-1,by-1);g.moveTo(x+w-1,top+1);g.lineTo(x+1,by-1);g.stroke();}
if(c.engine&&w>=14){g.fillStyle=dead?C.red:c.engine=='stopped'&&!c.driving?C.fg:C.bg;g.font='bold 13px '+FONT;g.textAlign='center';g.fillText('E',mx,top+(dead?13:20));}
if(c.locked&&w>=10&&!c.engine){g.fillStyle=C.hot;g.fillRect(mx-3,top+8,7,5);g.strokeStyle=C.hot;g.lineWidth=1.5;g.beginPath();g.arc(mx+0.5,top+8,2.2,Math.PI,0);g.stroke();}
if(c.brake){g.fillStyle=drv?C.red:C.amber;g.fillRect(x+1,by-5,w-2,4);g.fillStyle=C.bg;g.fillRect(x+1,by-6,w-2,1);}
// the axle boxes
var wr=w>=14?4:w>=8?3:2,wy=by+6,wxs=w>=22?[x+6,x+w-6]:[mx],k;
for(k=0;k<wxs.length;k++){
if(c.axle=='seized'){g.fillStyle=C.red;g.fillRect(wxs[k]-wr,wy-wr,wr*2,wr*2);}
else if(c.axle=='hot'){g.fillStyle=C.red;g.beginPath();g.arc(wxs[k],wy,wr,0,Math.PI*2);g.fill();}
else{g.fillStyle=C.bg;g.strokeStyle=c.axle=='dry'?C.amber:C.dim;g.lineWidth=c.axle=='dry'?2:1.5;g.beginPath();g.arc(wxs[k],wy,wr-0.75,0,Math.PI*2);g.fill();g.stroke();}}
// the reader's own
if(c.here){g.strokeStyle=C.hot;g.lineWidth=1;g.strokeRect(x-2.5,top-2.5,w+5,bh+5);
g.fillStyle=C.hot;g.beginPath();g.moveTo(mx-5,14);g.lineTo(mx+5,14);g.lineTo(mx,21);g.closePath();g.fill();
g.font='bold 10px '+FONT;g.textAlign='center';var yw=g.measureText('YOU ARE HERE').width/2+4;g.fillText('YOU ARE HERE',Math.max(yw,Math.min(W-yw,mx)),10);}
x+=w+gap;}
// the ends
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='right';g.fillText('FRONT',x0-9,top+19);
var tx=x0+total+11,ty=top+bh/2;
if(d.tail_lit){g.fillStyle=C.red;g.beginPath();g.arc(tx,ty,4.5,0,Math.PI*2);g.fill();g.strokeStyle=C.red;g.lineWidth=1;g.globalAlpha=0.5;g.beginPath();g.arc(tx,ty,7.5,0,Math.PI*2);g.stroke();g.globalAlpha=1;}
else{g.strokeStyle=C.amber;g.lineWidth=1.5;g.beginPath();g.arc(tx,ty,5,0,Math.PI*2);g.moveTo(tx-6,ty+6);g.lineTo(tx+6,ty-6);g.stroke();}
g.textAlign='left';g.fillStyle=d.tail_lit?C.dim:C.amber;g.fillText(d.tail_lit?'TAIL':'NO LAMP',tx+12,top+19);
// the numbers, the ones that matter first, none over another
var order=[],seen={},put=[],j;function want(q){if(q>=0&&q<n&&!seen[q]){seen[q]=1;order.push(q);}}
for(i=0;i<n;i++)if(carIssue(cars[i],drv)==2)want(i);
for(i=0;i<n;i++)if(cars[i].here)want(i);
want(0);want(n-1);
for(i=0;i<n;i++)if(carIssue(cars[i],drv)==1)want(i);
for(i=4;i<n;i+=5)want(i);
for(i=0;i<n;i++)want(i);
g.textAlign='center';
for(j=0;j<order.length;j++){i=order[j];c=cars[i];var lv=carIssue(c,drv),t=String(c.n===undefined?i+1:c.n);g.font=(lv==2||c.here?'bold ':'')+'10px '+FONT;
var tw=g.measureText(t).width/2+3,cx=xs[i]+ws[i]/2,hit=false,q;for(q=0;q<put.length;q++)if(cx-tw<put[q][1]&&cx+tw>put[q][0]){hit=true;break;}
if(hit)continue;put.push([cx-tw,cx+tw]);g.fillStyle=lv==2?C.red:lv==1?C.amber:c.here?C.hot:C.dim;g.fillText(t,cx,by+22);}
// the rows on show below
if(paged&&to>from){var b0=xs[from]+0.5,b1=xs[to-1]+ws[to-1]-0.5;g.strokeStyle=C.mid;g.lineWidth=1.5;g.beginPath();g.moveTo(b0,by+24);g.lineTo(b0,by+27.5);g.lineTo(b1,by+27.5);g.lineTo(b1,by+24);g.stroke();}
// the key
var kx=8,ky=H-6;
function kt(t){g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;g.fillText(t,kx,ky);kx+=g.measureText(t).width+7;}
function kg(col,kind){var a=kx,b=ky-8;g.fillStyle=col;g.strokeStyle=col;g.lineWidth=1.5;
if(kind=='f')g.fillRect(a,b,8,8);
else if(kind=='b'){g.fillRect(a,b+4,9,4);}
else if(kind=='o'){g.beginPath();g.arc(a+4,b+4,3.2,0,Math.PI*2);g.stroke();}
else if(kind=='d'){g.beginPath();g.arc(a+4,b+4,4,0,Math.PI*2);g.fill();}
else if(kind=='x'){g.lineWidth=1;g.strokeRect(a+0.5,b+0.5,8,8);g.beginPath();g.moveTo(a,b);g.lineTo(a+9,b+9);g.moveTo(a+9,b);g.lineTo(a,b+9);g.stroke();}
else if(kind=='l'){g.fillRect(a+1,b+4,7,5);g.beginPath();g.arc(a+4.5,b+4,2.2,Math.PI,0);g.stroke();}
else if(kind=='h'){g.lineWidth=1;g.fillStyle=C.bed;g.fillRect(a,b+4,9,5);g.fillStyle=C.mid;g.fillRect(a,b+3,9,2);g.strokeStyle=C.fg;g.strokeRect(a+0.5,b+0.5,8,8);}
kx+=13;}
kt('ENGINE');kg(C.hot,'f');kt('SETS THE PACE');kg(C.fg,'f');kt('RUNNING');kg(C.ring,'f');kt('STOPPED');kx+=8;
kg(drv?C.red:C.amber,'b');kt('HANDBRAKE');kx+=8;
kt('AXLE');kg(C.amber,'o');kt('DRY');kg(C.red,'d');kt('HOT');kg(C.red,'f');kt('SEIZED');kx+=8;
kg(C.red,'x');kt('WRECKED');kx+=8;kg(C.hot,'l');kt('DOORS LOCKED');kx+=8;kg(C.ring,'h');kt('LOAD');
}

// ---- a ship or boat (kind hull): what the four pages share
var TEL=['All stop','Slow ahead','Half ahead','Full ahead'],TELW=['ALL STOP','SLOW AHEAD','HALF AHEAD','FULL AHEAD'];
var BRG={north:0,northeast:45,east:90,southeast:135,south:180,southwest:225,west:270,northwest:315};
var BRGS={north:'N',northeast:'NE',east:'E',southeast:'SE',south:'S',southwest:'SW',west:'W',northwest:'NW'};
var CARD=['north','east','south','west'];
function up(t){return esc(String(t===null||t===undefined?'':t).toUpperCase());}
function cap(t){t=String(t===null||t===undefined?'':t).replace(/^\s+/,'');return t.charAt(0).toUpperCase()+t.slice(1);}
function known(v){return v!==null&&v!==undefined;}
function hasCtl(name){var cs=(R.d&&R.d.controls)||[],i;for(i=0;i<cs.length;i++)if(cs[i]==name)return i;return -1;}
function ord(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&(R.page=='HELM'||R.page=='CHART')&&i>=0&&i<cs.length)go('control',cs[i]);}
function tel(n){var i=hasCtl(TEL[n]);if(i>=0)ord(i);}
// the rudder orders of a ship's wheel, port to starboard
var RUD=['Hard to port','Port rudder','Rudder amidships','Starboard rudder','Hard to starboard'];
function comeRound(h,by){var i,at=-1;for(i=0;i<4;i++)if(CARD[i]==h)at=i;return at<0?'':'Head '+CARD[(at+by+4)%4];}
// the order a key gives at the helm now: its menu words, '' when there is none to give, null when the key is not the helm's
function helmOrder(k){
var d=R.d||{},t=Number(d.telegraph)||0,cs=d.controls||[],i;
if(k==87||k==38)return t<3?TEL[t+1]:'';
if(k==83||k==40)return t>0?TEL[t-1]:'';
if(d.wheel&&(k==81||k==37))return hasCtl(RUD[2])<0?'Turn left':RUD[(Number(d.rudder_set)||0)+1]||'';
if(d.wheel&&(k==69||k==39))return hasCtl(RUD[2])<0?'Turn right':RUD[(Number(d.rudder_set)||0)+3]||'';
if(k==81||k==37)return comeRound(d.turning||d.heading,-1);
if(k==69||k==39)return comeRound(d.turning||d.heading,1);
if(k==65){for(i=0;i<cs.length;i++)if(/^(Drop|Weigh) anchor$/.test(cs[i]))return cs[i];return '';}
return null;
}
function helmKeyOf(text){var ks=[[87,'W'],[83,'S'],[81,'Q'],[69,'E'],[65,'A']],i;for(i=0;i<ks.length;i++)if(helmOrder(ks[i][0])==text)return ks[i][1];return '';}
function aheadH(a,none){
if(!a)return '<div class="line dim"><span>'+none+'</span></div>';
var n=Number(a.tiles)||0;
return '<div class="ah"><div class="ahn'+(n<=3?' bad':'')+'">'+num(n)+'</div><div class="aht"><div class="k">'+(n==1?'TILE':'TILES')+' AHEAD</div><div class="ahw" title="'+esc(a.what)+'">'+up(a.what)+'</div></div></div>';
}
// what will not fit a list is counted in its last line
function trimTo(box,word){
var cut=0,e;
while(box.scrollHeight>box.clientHeight+1&&box.children.length>1){box.removeChild(box.lastChild);cut++;}
if(cut){e=document.createElement('div');e.className='line dim';e.innerHTML='<span>'+(cut+1)+' more '+word+'</span>';box.removeChild(box.lastChild);box.appendChild(e);
while(box.scrollHeight>box.clientHeight+1&&box.children.length>1){box.removeChild(box.children[box.children.length-2]);cut++;e.innerHTML='<span>'+(cut+1)+' more '+word+'</span>';}}
}

// ---- HELM
function rose(d){
var cv=$('rose'),g=cv.getContext('2d'),W=cv.width,H=cv.height,cx=W/2,cy=H/2-2,r=76,i,p,q;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);g.lineCap='butt';g.lineJoin='miter';if(g.setLineDash)g.setLineDash([]);
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=d.relative?['BOW','STBD','AFT','PORT']:['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,i%2&&d.relative?r+24:r+16);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=known(d.course)?Number(d.course):BRG[d.heading],tn=d.turning?BRG[d.turning]:undefined,wf=d.wind_from?BRG[d.wind_from]:undefined,blows=wf!==undefined&&Number(d.wind)>0;
// how fast this wind drives her on each heading
var rg=d.ring||[],rs=rg.length?Math.PI*2/rg.length:0;
for(i=0;i<rg.length;i++){var sh=Number(rg[i])||0,wd=sh<0.15?2:sh<0.75?3:6;g.strokeStyle=sh<0.15?C.red:sh<0.75?C.mid:C.green;g.lineWidth=wd;g.beginPath();g.arc(cx,cy,r+2+wd/2,(i-0.5)*rs-Math.PI/2,(i+0.5)*rs-Math.PI/2);g.stroke();}
// the bearing of the line she follows
if(d.line&&known(d.line.steer)){g.fillStyle=C.green;head(Number(d.line.steer),r-3,8,true);}
// the heading she is coming round to
if(tn!==undefined&&hd!==undefined&&tn!=hd){var way=((tn-hd+540)%360)-180,a0=(hd-90)*Math.PI/180,a1=(tn-90)*Math.PI/180;
g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);g.beginPath();g.arc(cx,cy,r*0.55,a0,a1,way<0);g.stroke();seg(pt(tn,r*0.55),pt(tn,r-12));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.amber;head(tn,r-3,9,true);}
// her heading
if(hd!==undefined){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(hd,34),pt(hd,r-12));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.hot;head(hd,r-11,7,false);}
// the wind, blowing in from where it comes
if(blows){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,r*0.55+11);
var off=(hd!==undefined&&(wf==hd||wf==tn))?7:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,r*0.55+12,9,true);
g.restore();}
// the ship
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-30);g.quadraticCurveTo(10,-18,10,-4);g.lineTo(9,24);g.quadraticCurveTo(0,29,-9,24);g.lineTo(-10,-4);g.quadraticCurveTo(-10,-18,0,-30);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(-5,10,10,3);g.beginPath();g.arc(0,-6,2.5,0,Math.PI*2);g.fill();g.restore();
// the legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=blows?C.fg:C.dim;g.fillText(blows?'WIND':'NO WIND',2,H-3);
if(rg.length&&tn===undefined){g.textAlign='right';g.fillStyle=C.green;g.fillText('BEST HEADINGS',W-2,H-3);}
if(tn!==undefined&&tn!=hd){g.textAlign='right';g.fillStyle=C.amber;g.fillText('COMING TO '+String(d.turning).toUpperCase(),W-2,H-3);}
}
// three figures of a bearing
function deg3(v){v=((Math.round(Number(v)||0)%360)+360)%360;return (v<100?'0':'')+(v<10?'0':'')+v;}
function sideW(v){return v<0?'PORT':'STBD';}
// her course, pace, rudder and the swing of her bow
function gauges(d){
if(!known(d.pace))return '<div class="dim">She sails by quarter turns.</div>';
var pc=Number(d.pace)||0,best=Number(d.pace_best)||0,ru=Math.max(-2,Math.min(2,Number(d.rudder_at)||0)),sw=Number(d.swing)||0,h,i,sh=best>0?pc/best:0;
h='<div><div class="k">COURSE</div><div class="gbig">'+(d.relative?'<small>BY THE BOW</small>':deg3(d.course)+'&deg;')+(d.astern?' <small class="amb">ASTERN</small>':'')+'</div></div>';
h+='<div title="Tiles a minute, against the best she could make on this heading"><div class="k">PACE, TILES/MIN</div><div class="gbig">'+num(pc,1)+' <small>OF '+num(best,1)+'</small></div><div class="bar thin"><i style="width:'+pct(sh)+'%;background:'+(d.luffing?C.red:C.fg)+'"></i></div></div>';
h+='<div><div class="k">RUDDER</div><div class="rud">';for(i=-2;i<=2;i++)h+='<u'+(i?'':' class="m"')+' style="left:'+(50+i*25)+'%"></u>';
h+='<b'+(ru?'':' class="mid"')+' style="left:'+(50+ru*25)+'%"></b></div><div class="gr" style="margin-top:3px"><span class="k">PORT</span><span class="k">STBD</span></div></div>';
h+='<div><div class="k">BOW SWING /SECOND</div><div class="gbig">'+(Math.abs(sw)<0.05?'<small>STEADY</small>':num(Math.abs(sw),1)+'&deg; <small>TO '+sideW(sw)+'</small>')+'</div></div>';
return h;
}
function helm(d){
var i,h='',t=Number(d.telegraph)||0,best=Number(d.best)||0,cs=d.controls||[];
// the telegraph, full ahead at the top
for(i=3;i>=0;i--){var can=hasCtl(TEL[i])>=0,lit=i==t,no=i>best,key=helmKeyOf(TEL[i]);
h+='<div id="ht'+i+'" class="tl'+(i==0?' zero last':'')+(lit?' lit':no?' no':can?'':' off')+'"'+(can&&!lit?' onclick="tel('+i+')" title="'+esc(TEL[i])+'"':'')+'><span>'+TELW[i]+'</span><small>'+(lit?'ORDERED':no?'NOT TO BE HAD':key)+'</small></div>';}
// under sail alone she has no telegraph
if(d.telegraph===null)h='<div class="txt dim">Under sail she has no telegraph: the sails and the wind drive her.</div>';
$('h_tel').innerHTML=h;
$('h_best').innerHTML=d.telegraph===null?'':best>0?'UP TO '+TELW[Math.min(3,best)]:'NO WAY TO BE HAD';
$('h_lamps').innerHTML=lampH('ANCHOR DOWN',d.anchored?'amber':'')+(d.wheel?lampH('ASTERN',d.astern?'amber':'')+lampH('ON A LINE',d.line?'green':''):lampH('RUNNING DARK',d.dark?'amber':'')+lampH('GRAPPLED',d.grappled?'red':'')+lampH('LOOKOUT',d.lookout?'green':'')+lampH('AT A BERTH',d.berth?'green':''));
// her drives
var ds=d.drives||[],box=$('h_drives'),room=box.clientHeight-12,used=26,shown=0,ready=0;
for(i=0;i<ds.length;i++)if(ds[i].ready)ready++;
$('h_dn').innerHTML=ds.length?ready+' OF '+ds.length+' READY':'';
h=known(d.mass)?'<div class="g">'+cell('THRUST',num(d.thrust),Number(d.thrust)>0?'':'dim','odd')+cell('MASS',num(d.mass),'','even')+'</div>':'';
for(i=0;i<ds.length;i++){var D=ds[i],eng=known(D.fuel),need=eng?52:40;
if(used+need>room-(i<ds.length-1?22:0))break;used+=need;shown++;
h+='<div class="dv"><div class="gr"><span class="dn" title="'+esc(D.name)+'">'+up(D.name)+'</span><span class="'+(D.ready?'ok':'bad')+'">'+(D.ready?'READY':'NOT READY')+'</span></div>';
h+='<div class="gr"><span class="k">'+up(D.kind)+(eng?' &middot; FUEL <span class="'+(D.fuel<0.15?'bad':'')+'">'+pct(D.fuel)+' %</span>':'')+'</span><span class="k">'+(known(D.push)?'PUSH <span class="v'+(D.ready?'':' dim')+'">'+num(D.push)+'</span>':'')+'</span></div>';
if(eng)h+='<div class="bar thin"><i style="width:'+pct(D.fuel)+'%;background:'+(D.fuel<0.15?C.red:C.fg)+'"></i><b style="left:15%"></b></div>';
h+='</div>';}
if(shown<ds.length)h+='<div class="dv dim">'+(ds.length-shown)+' more not shown</div>';
if(!ds.length)h+='<div class="dv dim">No sail, oar or engine is rigged.</div>';
box.innerHTML=h;
// the rose, the wind and her point of sail
rose(d);
$('h_gauges').innerHTML=gauges(d);
$('h_hd').innerHTML=d.relative?'NO COMPASS ABOARD':up(d.heading)+(d.turning&&d.turning!=d.heading?' &rarr; '+up(d.turning):'');
var blows=d.wind_from&&Number(d.wind)>0;
h=cell('WIND',d.wind_word?up(d.wind_word):'<small>- -</small>','','wide');
h+=cell('FROM',blows?up(d.wind_side||d.wind_from)+' <small>FORCE '+num(d.wind)+'</small>':'<small>- -</small>','','wide');
if(blows&&known(d.wind_off)&&!d.relative){var wo=Math.round(Number(d.wind_off)||0),wa=Math.abs(wo);h+=cell('OFF HER BOW',wa<3?'DEAD AHEAD':wa>177?'DEAD ASTERN':wa+'&deg; <small>TO '+sideW(wo)+'</small>','','wide');}
h+=cell('SAILS',d.sail_point?up(d.sail_point):'<small>NONE RIGGED</small>',d.luffing||/^luffing/.test(String(d.sail_point))?'bad':'','wide');
$('h_wind').innerHTML=h;
// the line she follows
var ln=d.line;$('h_linesec').style.display=ln?'':'none';
if(ln){var lo=Number(ln.off)||0;$('h_ln').innerHTML=ln.channel?'INTO '+up(ln.channel):num(ln.legs)+(Number(ln.legs)==1?' LEG LEFT':' LEGS LEFT');
$('h_line').innerHTML=cell('OFF THE LINE',Math.abs(lo)<0.5?'<span class="ok">ON IT</span>':num(Math.abs(lo),1)+' <small>TILES TO '+sideW(lo)+'</small>',Math.abs(lo)>=3?'amb':'','wide')+cell(Number(ln.legs)==1?'THE END IN':'NEXT TURN IN',num(ln.left)+' <small>TILES</small>','','wide');}
// what lies on her course
$('h_ahead').parentNode.style.display=d.wheel?'none':'';
$('h_lk').innerHTML=d.lookout?'LOOKOUT POSTED':'NO LOOKOUT';
$('h_ahead').innerHTML=aheadH(d.ahead,'Nothing called on her course.');
// what the helm has to say
var ws=[];
if(d.away)ws.push([d.away,C.red]);
if(d.refusal)ws.push(['Refused: '+d.refusal,C.amber]);
if(d.grappled)ws.push(['She is grappled.',C.amber]);
if(best<=0&&!d.away)ws.push(['Nothing is ready to drive her.',C.amber]);
if(d.berth)ws.push(['At a berth: '+d.berth,C.green]);
h='';for(i=0;i<ws.length&&i<4;i++)h+='<div class="w wr" style="color:'+ws[i][1]+';border-left-color:'+ws[i][1]+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';
$('h_wn').innerHTML=ws.length?String(ws.length):'';
$('h_warns').innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
// a key for every order of the tiller
h='';var any=false,hdg=d.turning||d.heading;
for(i=0;i<cs.length;i++){var k2=helmKeyOf(cs[i]),on=cs[i]==TEL[t]&&d.telegraph!==null||cs[i]=='Head '+hdg||(d.wheel&&cs[i]==RUD[(Number(d.rudder_set)||0)+2]),anc=/anchor/.test(cs[i]);if(k2)any=true;if(d.wheel&&/udder|^Hard to/.test(cs[i]))k2='';
h+='<button id="hb'+i+'" class="'+(on?'on':anc?'stop':'')+'"'+(cs[i].length>20?' style="width:calc(100% - 4px)"':'')+' onclick="ord('+i+')" title="'+esc(cs[i])+'">'+(k2?'<u>'+k2+'</u>':'')+esc(cs[i])+'</button>';}
$('h_os').innerHTML=cs.length?(d.wheel?'AT THE WHEEL':'AT THE TILLER'):'';
$('hctl').innerHTML=h||'<div class="watch">No order can be given from here just now.</div>';
$('hkhelp').innerHTML=any?'Keys work while this window has the focus. '+(d.telegraph===null?'':'W S or up down: the telegraph, a step at a time. ')+'Q E or left right: '+(d.wheel?'the rudder':'bring her round')+' to port or starboard. A: the anchor.':'';
}

// ---- HULL
function bayShort(nm){nm=String(nm||'');if(/^forward/.test(nm))return 'FORWARD';if(/^after/.test(nm))return 'AFTER';var m=/^compartment (\d+)/.exec(nm);return m?'NO. '+m[1]:nm.toUpperCase();}
function bayDraw(d){
var box=$('u_baybox'),cv=$('bays'),W=box.clientWidth,H=box.clientHeight,i;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='round';g.lineCap='butt';g.textBaseline='alphabetic';if(g.setLineDash)g.setLineDash([]);
var bs=d.bays||[],one=!bs.length,read=known(d.capacity);
if(one)bs=[{name:'',water:d.water,fill:d.fill,flooded:false}];
var n=bs.length,L=36,Rr=W-40,top=34,bot=H-48,stem=64,x0=L+stem*0.62,x1=Rr-12,bw=(x1-x0)/n,dh=bot-top;
function fit(text,max){text=String(text);while(text.length>3&&g.measureText(text).width>max)text=text.slice(0,-3)+'..';return text;}
function shape(){g.beginPath();g.moveTo(L,top);g.quadraticCurveTo(L+stem*0.3,bot,L+stem,bot);g.lineTo(Rr-26,bot);g.quadraticCurveTo(Rr-2,bot,Rr,top+dh*0.35);g.lineTo(Rr,top);g.closePath();}
// the sea she sits in
var sea=Math.round(top+dh*0.4)+0.5;g.strokeStyle=C.ring;g.lineWidth=1;if(g.setLineDash)g.setLineDash([7,5]);g.beginPath();g.moveTo(0,sea);g.lineTo(W,sea);g.stroke();if(g.setLineDash)g.setLineDash([]);
shape();g.fillStyle='#050d12';g.fill();
// the water standing in each
g.save();shape();g.clip();
for(i=0;i<n;i++){var xa=i==0?L:x0+i*bw,xb=i==n-1?Rr:x0+(i+1)*bw,f=Math.max(0,Math.min(1,Number(bs[i].fill)||0)),wy=bot-dh*f;
if(f>0){g.fillStyle=bs[i].flooded?'#7a2c24':'#1d5a66';g.fillRect(xa,wy,xb-xa,bot-wy);g.fillStyle=bs[i].flooded?C.red:C.fg;g.fillRect(xa,wy,xb-xa,2);}}
g.strokeStyle=C.fg;g.lineWidth=2;for(i=1;i<n;i++){g.beginPath();g.moveTo(Math.round(x0+i*bw),top);g.lineTo(Math.round(x0+i*bw),bot);g.stroke();}
g.restore();
shape();g.strokeStyle=C.fg;g.lineWidth=2;g.stroke();
g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(L-4,top);g.lineTo(Rr+3,top);g.stroke();
// what each holds
g.textAlign='center';
for(i=0;i<n;i++){var ca=i==0?L+stem*0.5:x0+i*bw,cb=i==n-1?Rr-8:x0+(i+1)*bw,mx=(ca+cb)/2,room=cb-ca-8,B=bs[i],col=B.flooded?C.red:C.dim;
if(read){g.font='bold '+(room<54?13:18)+'px '+FONT;g.fillStyle=C.hot;g.fillText(pct(B.fill)+'%',mx,top+dh*0.5+6);}
g.font='11px '+FONT;g.fillStyle=B.flooded?C.red:C.fg;
g.fillText(fit(one?(read?'ONE OPEN HULL':'NO BILGE TO READ'):bayShort(B.name),room),mx,bot+17);
g.font=(B.flooded?'bold ':'')+'10px '+FONT;g.fillStyle=col;
if(read)g.fillText(fit(B.flooded?'FLOODED':num(B.water,Number(B.water)%1?1:0)+(room<76?'':' in her'),room),mx,bot+31);}
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';g.fillText('BOW',L-4,top-12);g.textAlign='right';g.fillText('STERN',Rr+3,top-12);
g.textAlign='right';g.fillStyle=C.ring;g.fillText('SEA',W-4,sea-4);
}
function hullPage(d){
var read=known(d.capacity),water=Number(d.water)||0,capy=Number(d.capacity)||0,aw=Number(d.awash_at)||0,h='',i,holes=Number(d.holes)||0;
var over=read&&aw>0&&water>=aw,bs=d.bays||[],wet=0;
for(i=0;i<bs.length;i++)if(bs[i].flooded)wet++;
// the worst of her state
var a=$('u_alert'),ac='green',al='AFLOAT',ar=String(d['class']||'');
if(d.sinking){ac='red';al='SINKING';ar='going down';}
else if(d.dived){ac='lit';al='DIVED';ar='under the surface';}
else if(d.disabled){ac='red';al='DISABLED';ar='out of action';}
else if(d.grounded){ac='amber';al='AGROUND';ar='on the bottom';}
else if(over){ac='red';al='AWASH';ar='bail or pump her';}
else if(wet){ac='red';al='FLOODING';ar=wet+' flooded';}
else if(holes>0){ac='amber';al='HOLED';ar=holes+(holes==1?' hole open':' holes open');}
a.className='band '+ac;a.innerHTML='<b>'+al+'</b><span>'+esc(ar)+'</span>';
// the bilge against what she holds
$('u_depth').innerHTML=read?up(d.depth):'';
if(!read)h='<div class="txt dim" style="padding:2px">A craft this small keeps no bilge to read.</div>';
else{var share=capy>0?Math.max(0,Math.min(1,water/capy)):0,mark=capy>0?Math.max(0,Math.min(1,aw/capy)):0,left=aw-water;
h='<div id="u_tank"><i style="height:'+(share*100)+'%;background:'+(over?C.red:C.fg)+'"></i>'+(mark>0&&mark<1?'<b style="bottom:'+(mark*100)+'%"></b><u style="bottom:'+(mark*100)+'%'+(share>mark+0.1?';color:#04090c':'')+'">AWASH</u>':'')+'</div>';
h+='<div id="u_figs">'+cell('WATER',num(water,water%1?1:0)+' <small>/ '+num(capy)+'</small>',over?'bad':'','wide')+cell('FULL',pct(d.fill)+' <small>%</small>',over?'bad':'','wide')+cell('AWASH AT',num(aw),'','wide')+cell(left>0?'ROOM LEFT':'OVER BY',num(Math.abs(left),Math.abs(left)%1?1:0),left>0?(left<aw*0.25?'amb':'ok'):'bad','wide')+'</div>';}
$('u_bilge').innerHTML=h;
// her planking
var seam=String(d.seams||''),sc=seam=='open'?'bad':seam=='working loose'?'amb':(seam=='tight'||seam=='sound')?'ok':'',seep=Number(d.seep)||0,foul=d.fouling;
h=cell('HOLES',read?num(holes):'<small>- -</small>',holes>0?'bad':'','odd')+cell('PATCHES',read?num(d.patches):'<small>- -</small>','','even');
h+=cell('SEAMS',seam?up(seam):'<small>- -</small>',sc,'wide');
h+=cell('SEEP',read?(seep>0?num(seep,1)+' <small>a minute</small>':'<small>NONE</small>'):'<small>- -</small>','','wide');
h+=cell('FOULING',foul?up(foul):'<small>'+(read?'CLEAN':'- -')+'</small>',foul=='foul'?'bad':foul?'amb':'','wide');
h+=cell('PUMPS',read?(Number(d.pumps)>0?num(d.pumps):'<small>NONE</small>'):'<small>- -</small>','','wide');
$('u_dmg').innerHTML=h;
$('u_anchor').innerHTML=d.anchor?esc(cap(d.anchor)):'<span class="dim">Nothing is read of her anchor.</span>';
// her compartments, bow to stern
$('u_bn').innerHTML=bs.length?bs.length+' &middot; BOW TO THE LEFT':'NOT DIVIDED';
bayDraw(d);
// her build
h=cell('CLASS',up(d['class']||'-'),'','wide')+cell('HULL',num(d.tiles)+' <small>tiles</small>','','wide')+cell('UPPER DECK',Number(d.upper)>0?num(d.upper)+' <small>tiles</small>':'<small>NONE</small>','','wide')+cell('HOLD',Number(d.hold)>0?num(d.hold)+' <small>tiles</small>':'<small>NONE</small>','','wide');
$('u_fig').innerHTML=h;
var arm=cap(d.armour);$('u_arm').innerHTML=arm?esc(arm):'She carries no belt armour.';
// the notes of her ledger
var ns=d.notes||[],nb=$('u_notes');h='';
for(i=0;i<ns.length;i++)h+='<div class="note">'+esc(cap(ns[i]))+'</div>';
$('u_nn').innerHTML=ns.length?String(ns.length):'';
nb.innerHTML=h||'<div class="line dim"><span>Nothing more is written of her.</span></div>';
trimTo(nb,'in her ledger');
}

// ---- WATCH
function watch(d){
var cr=d.crew||[],i,c,h='',box=$('w_crew'),per=Math.max(3,Math.floor((box.clientHeight-6)/34)),cols=cr.length>per?2:1,room=per*cols,more=cr.length-room,unfit=0,st={},order=[];
for(i=0;i<cr.length;i++){if(!cr[i].fit)unfit++;var s=String(cr[i].station||'');if(!st.hasOwnProperty(s)){st[s]=0;order.push(s);}st[s]++;}
$('w_n').innerHTML=cr.length?cr.length+(unfit?' &middot; '+unfit+' UNFIT':' &middot; ALL FIT'):'';
var show=more>0?room-1:cr.length;
for(c=0;c<cols;c++){h+='<div class="wcol'+(c==cols-1?' last':'')+'">';
for(i=c*per;i<Math.min(show,(c+1)*per);i++){var m=cr[i],post=/helm|lookout/.test(String(m.station));
h+='<div class="cw'+(m.fit?'':' unfit')+(post&&m.fit?' key':'')+'" title="'+esc(m.name)+', '+esc(m.station)+'"><span class="cn">'+(i+1)+'</span><span class="cm">'+esc(m.name)+'</span><span class="cs">'+up(m.station)+'</span>'+(m.fit?'':'<span class="cu">UNFIT</span>')+'</div>';}
if(c==cols-1&&more>0)h+='<div class="cw unfit"><span class="cn"></span><span class="cm">'+(more+1)+' more aboard</span></div>';
h+='</div>';}
box.innerHTML=cr.length?h:'<div class="dim" style="padding:4px 2px">Nobody is counted aboard her.</div>';
// the lookout and what is called
var keeps=!!d.keeps_lookout;
$('w_lamps').innerHTML=lampH('POSTED',d.lookout?'green':'')+lampH('BOW EMPTY',keeps&&!d.lookout?'amber':'')+lampH('NONE KEPT',keeps?'':'lit');
$('w_who').innerHTML=d.lookout?'<span class="v">'+esc(d.lookout)+'</span> keeps the lookout in her bow.':keeps?'<span class="amb">Nobody stands in her bow to call what lies ahead.</span>':'<span class="dim">A craft this small keeps no lookout.</span>';
$('w_ahead').innerHTML=aheadH(d.ahead,d.lookout?'Clear water is called ahead.':'Nothing is called without a lookout.');
h='';for(i=0;i<order.length&&i<6;i++)h+='<div class="line"><span>'+up(order[i])+'</span><span class="v">'+st[order[i]]+'</span></div>';
if(order.length>6)h+='<div class="line dim"><span>'+(order.length-6)+' more stations</span></div>';
$('w_st').innerHTML=h||'<div class="line dim"><span>No hands at any station.</span></div>';
var duty=String(d.duties||'').replace(/^\s*The ship's work:\s*/i,'');
$('w_duty').innerHTML=duty?esc(cap(duty)):'<span class="dim">No work of the ship is read.</span>';
}

// ---- CHART
function sym(g,kind,x,y,deg,col,own){
g.save();g.translate(x,y);g.lineWidth=1.5;g.strokeStyle=col;g.fillStyle=col;g.lineJoin='miter';
if(kind=='unknown'){g.beginPath();g.moveTo(0,-8);g.lineTo(8,0);g.lineTo(0,8);g.lineTo(-8,0);g.closePath();g.fillStyle=C.bg;g.fill();g.stroke();g.fillStyle=col;g.font='bold 10px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillText('?',0,1);}
else if(kind=='harbour'){g.fillStyle=C.bg;g.fillRect(-6,-6,12,12);g.strokeRect(-6,-6,12,12);g.fillStyle=col;g.fillRect(-2.5,-2.5,5,5);}
else{g.rotate((deg||0)*Math.PI/180);
if(kind=='aircraft'){g.lineWidth=2;g.beginPath();g.moveTo(0,-9);g.lineTo(0,8);g.moveTo(-9,-2);g.lineTo(9,-2);g.moveTo(-4,7);g.lineTo(4,7);g.stroke();}
else if(kind=='boat'){g.beginPath();g.moveTo(0,-7);g.lineTo(5,5);g.lineTo(-5,5);g.closePath();g.fill();}
else{var s=own?1.5:1;g.beginPath();g.moveTo(0,-10*s);g.lineTo(5*s,-3*s);g.lineTo(5*s,8*s);g.lineTo(-5*s,8*s);g.lineTo(-5*s,-3*s);g.closePath();if(own)g.fill();else{g.fillStyle=C.bg;g.fill();g.stroke();}}}
g.restore();
}
function conCol(m){return m.kind=='unknown'?C.amber:m.kind=='aircraft'?C.hot:m.dark?C.stub:C.fg;}
function chart(d){
var i,h='',cs=d.contacts||[],hs=d.harbours||[],ct=cs.slice(0),ht=hs.slice(0),byTiles=function(a,b){return (Number(a.tiles)||0)-(Number(b.tiles)||0);};
ct.sort(byTiles);ht.sort(byTiles);
$('c_sq').innerHTML=d.square?'SQUARE '+up(d.square):'';
if(!d.afloat)h='<div class="txt dim" style="width:100%">No sea chart is kept of these waters.</div>';
else{h=cell('AT',num(d.x)+', '+num(d.y),'','wide')+cell('HEADING',up(d.heading),'','wide');
h+=cell('LOOKOUT SEES',num(d.sees)+' <small>tiles</small>',d.murk?'amb':'','wide');
if(d.murk)h+='<div class="c wide"><span class="k">MURK</span><span class="v amb ev">'+up(d.murk)+'</span></div>';
if(d.berth)h+='<div class="c wide"><span class="k">BERTH</span><span class="v ok ev" title="'+esc(d.berth)+'">'+up(d.berth)+'</span></div>';
if(d.dark)h+=cell('LIGHTS','DOUSED','amb','wide');}
$('c_pos').innerHTML=h;
lineH(d);
var os=d.controls||[];h=d.line?'<button class="'+(ADDING?'on wide':'')+'" onclick="adding()" title="The next places pressed carry this line on">'+(ADDING?'Adding places: click the chart':'Add places')+'</button>':'';
for(i=0;i<os.length;i++)h+='<button id="cb_h'+i+'"'+(/^(Come|Sail) /.test(os[i])?' class="wide"':'')+' onclick="ord('+i+')" title="'+esc(os[i])+'">'+(os[i]=='Make for a berth'?'<u>B</u>':'')+esc(os[i])+'</button>';
$('cctl').innerHTML=h||'<div class="watch">No order to give from the chart.</div>';
var cb=$('c_con'),hb=$('c_har');
h='';for(i=0;i<ct.length;i++){var m=ct[i],what=m.kind=='ship'?String(m.state||''):m.kind=='unknown'?'':String(m.kind)+(m.state?', '+m.state:'');
h+='<div class="it" style="color:'+conCol(m)+'" title="'+esc(m.name)+(what?', '+esc(what):'')+(m.heading?', heading '+esc(m.heading):'')+', '+esc(m.bearing)+'"><span class="n">'+num(m.tiles)+'</span><span class="t">'+up(m.name)+(what?'<small>'+up(what)+'</small>':'')+'</span><span class="b">'+(BRGS[m.bearing]||up(m.bearing))+'</span></div>';}
cb.innerHTML=h||'<div class="it dim"><span class="t">'+(d.afloat?'Nothing in sight.':'-')+'</span></div>';trimTo(cb,'in sight');
h='';for(i=0;i<ht.length;i++){var q=ht[i],fr=Number(q.freight)||0;
h+='<div class="it" style="color:'+harCol(q)+'" title="'+esc(q.name)+(q.takes===null?'':q.takes?', would take her':', '+esc(q.why||'would not take her'))+', '+esc(q.bearing)+'"><span class="n">'+num(q.tiles)+'</span><span class="t">'+up(q.name)+(fr?'<small>'+fr+' FREIGHT</small>':'')+'</span><span class="b">'+(BRGS[q.bearing]||up(q.bearing))+'</span></div>';}
var ch=d.channels||[];
for(i=0;i<ch.length;i++){var w=ch[i],st=w.why?'SHUT TO HER':w.seen?'MARKS SEEN':'';
h+='<div class="it" style="color:'+chCol(w)+'" title="The channel '+esc(w.name)+(w.why?': '+esc(w.why):'')+'"><span class="n">'+num(w.tiles)+'</span><span class="t">'+up(w.name)+(st?'<small>'+st+'</small>':'')+'</span><span class="b">'+(d.relative?'':'IN '+deg3(w.steer)+'&deg;')+'</span></div>';}
hb.innerHTML=h||'<div class="it dim"><span class="t">'+(d.afloat?'No harbour on this sea.':'-')+'</span></div>';trimTo(hb,'harbours or channels');
plot(d,ct,ht);
}
function harCol(q){return q.takes===null?C.fg:q.takes?C.green:C.red;}
function chCol(w){return w.why?C.red:C.hot;}
// the channels: the line through the two marks out to the seaward end, a bar at each mark
function drawChannels(g,d,cx,cy,S,label){
var ch=d.channels||[],i,k;
for(i=0;i<ch.length;i++){var w=ch[i],f=w.front,r=w.rear,o=w.start||f;if(!f||!r)continue;
var a=[cx+r[0]*S,cy-r[1]*S],b=[cx+o[0]*S,cy-o[1]*S],m=[cx+f[0]*S,cy-f[1]*S],th=Number(w.steer)*Math.PI/180,nx=Math.cos(th),ny=Math.sin(th),col=chCol(w);
g.strokeStyle=col;g.lineWidth=1.5;g.globalAlpha=w.seen||w.why?0.9:0.5;if(g.setLineDash)g.setLineDash([10,4]);g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.lineWidth=3;for(k=0;k<2;k++){var q=k?a:m,l=k?8:5;g.beginPath();g.moveTo(q[0]-nx*l,q[1]-ny*l);g.lineTo(q[0]+nx*l,q[1]+ny*l);g.stroke();}
if(w.end){g.lineWidth=1.5;g.beginPath();g.moveTo(cx+w.end[0]*S-nx*5,cy-w.end[1]*S-ny*5);g.lineTo(cx+w.end[0]*S+nx*5,cy-w.end[1]*S+ny*5);g.stroke();}
g.globalAlpha=1;label(up(w.name),m[0]+4,m[1]+4,col);}
}
// minutes and seconds in plain figures
function mins(s){if(!known(s))return '- -';s=Math.max(0,Math.round(Number(s)||0));var m=Math.floor(s/60),q=s%60;return m>=600?'OVER 10 H':m+':'+(q<10?'0':'')+q;}
var PLOT=null,ADDING=false;
// a press on the plot lays the line there, or carries it on
function lay(e){e=e||window.event;var d=R.d||{},b;if(!PLOT||R.kind!='hull'||R.page!='CHART'||!d.lays)return;
b=$('plot').getBoundingClientRect();var x=(e.clientX-b.left-PLOT[0])/PLOT[2],y=(PLOT[1]-(e.clientY-b.top))/PLOT[2];
if(e.clientY-b.top>PLOT[3])return;
go(d.line&&(ADDING||e.shiftKey)?'add':'lay',Math.round(x)+','+Math.round(y));}
function adding(){ADDING=!ADDING;render();}
function lineH(d){
var ln=d.line,i,h;$('c_linesec').style.display=ln?'':'none';if(!ln){ADDING=false;return;}
var ls=ln.legs||[];
$('c_ln').innerHTML=ln.channel?'INTO '+up(ln.channel):ln.draft?(d.followed?'NEW, NOT FOLLOWED YET':'NOT FOLLOWED YET'):'SHE FOLLOWS IT';
h=cell('TILES',num(ln.tiles),'','odd')+cell('MINUTES',mins(ln.seconds),known(ln.seconds)?'':'bad','even');
h+=cell('HEADING SURE TO','&plusmn;'+num(ln.doubt,Number(ln.doubt)%1?1:0)+'&deg;'+(ln.by_eye?' <small>BY EYE</small>':''),ln.by_eye?'amb':'','wide');
$('c_line').innerHTML=h;
h='';for(i=0;i<ls.length&&i<4;i++){if(i==3&&ls.length>4){h+='<div class="it dim"><span class="t">'+(ls.length-3)+' more legs</span></div>';break;}
h+='<div class="it"><span class="n">'+(i+1)+'</span><span class="t">'+(d.relative?'':deg3(ls[i].steer)+'&deg; ')+num(ls[i].tiles)+'<small>'+(ls[i].close?'TACK':'TILES')+'</small>'+(i==ls.length-1?'<small>'+(ln.anchor?'ANCHORS':'STOPS')+'</small>':'')+'</span><span class="b">'+mins(ls[i].seconds)+'</span></div>';}
$('c_legs').innerHTML=h;
}
// the line on the plot, under the marks: the fan she may lie in, the legs, her outline at each turn
function drawLine(g,d,cx,cy,S,label){
var ln=d.line,ls=ln&&ln.legs||[],i,w0=0,col=ln&&ln.draft?C.amber:C.green;if(!ls.length)return;
function P(x,y){return [cx+Number(x)*S,cy-Number(y)*S];}
var old=d.followed||[];if(old.length>1){g.strokeStyle=C.green;g.lineWidth=2;g.beginPath();for(i=0;i<old.length;i++){var o=P(old[i][0],old[i][1]);if(i)g.lineTo(o[0],o[1]);else g.moveTo(o[0],o[1]);}g.stroke();}
g.fillStyle=ln.draft?'rgba(255,181,61,0.12)':'rgba(123,228,149,0.12)';g.beginPath();
for(i=0;i<ls.length;i++){var a=P(ls[i].fx,ls[i].fy),b=P(ls[i].dx,ls[i].dy),th=Number(ls[i].steer)*Math.PI/180,nx=Math.cos(th),ny=Math.sin(th),w1=(Number(ls[i].off)||0)*S;
g.moveTo(a[0]-nx*w0,a[1]-ny*w0);g.lineTo(b[0]-nx*w1,b[1]-ny*w1);g.lineTo(b[0]+nx*w1,b[1]+ny*w1);g.lineTo(a[0]+nx*w0,a[1]+ny*w0);g.closePath();g.moveTo(b[0]+w1,b[1]);g.arc(b[0],b[1],w1,0,Math.PI*2);g.closePath();w0=w1;}
g.fill();
g.strokeStyle=col;g.lineWidth=2;if(ln.draft&&g.setLineDash)g.setLineDash([7,5]);g.beginPath();
for(i=0;i<ls.length;i++){a=P(ls[i].fx,ls[i].fy);b=P(ls[i].dx,ls[i].dy);if(!i)g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);}
g.stroke();if(g.setLineDash)g.setLineDash([]);
for(i=0;i<ls.length;i++){b=P(ls[i].dx,ls[i].dy);a=P(ls[i].fx,ls[i].fy);var next=ls[i+1]||ls[i],L=Math.max(10,(Number(ln.length)||0)*S),B=Math.max(5,(Number(ln.beam)||0)*S);
g.save();g.translate(b[0],b[1]);g.rotate(Number(next.steer)*Math.PI/180);g.globalAlpha=0.55;g.strokeStyle=col;g.lineWidth=1;g.beginPath();g.moveTo(0,-L/2);g.lineTo(B/2,-L/5);g.lineTo(B/2,L/2);g.lineTo(-B/2,L/2);g.lineTo(-B/2,-L/5);g.closePath();g.stroke();g.restore();
if(i==ls.length-1){g.fillStyle=C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.arc(b[0],b[1],5,0,Math.PI*2);g.fill();g.stroke();}
else{g.fillStyle=col;g.fillRect(b[0]-2.5,b[1]-2.5,5,5);}
var dx=b[0]-a[0],dy=b[1]-a[1];var dl=Math.sqrt(dx*dx+dy*dy);if(dl>34)label(mins(ls[i].seconds),(a[0]+b[0])/2-dy/dl*14,(a[1]+b[1])/2+dx/dl*14+4,col);}
}
function plot(d,ct,ht){
var box=$('c_box'),cv=$('plot'),W=box.clientWidth,H=box.clientHeight,i,v;
if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';if(g.setLineDash)g.setLineDash([]);
PLOT=null;cv.onclick=lay;
if(!d.afloat){g.fillStyle=C.dim;g.textAlign='center';g.font='13px '+FONT;g.fillText('NO SEA CHART OF THESE WATERS',W/2,H/2);return;}
var sees=Math.max(0,Number(d.sees)||0),range=Math.max(10,Math.ceil((sees||30)*1.16/5)*5),cx=Math.round(W/2),cy=Math.round((H-22)/2)+2,S=(Math.min(W,H-22)/2-20)/range;
var bx0=18,bx1=W-18,by0=28,by1=H-40;PLOT=[cx,cy,S,H-22];
// the squares of the plot
var step=range<=25?5:range<=60?10:range<=120?20:50;
g.font='10px '+FONT;g.lineWidth=1;
for(v=-Math.floor(W/2/S/step)*step;v*S<W/2;v+=step){var gx=Math.round(cx+v*S)+0.5;g.strokeStyle=v==0?C.ring:C.grid;g.beginPath();g.moveTo(gx,16);g.lineTo(gx,H-24);g.stroke();
if(v!=0){g.fillStyle=C.dim;g.textAlign='center';g.fillText(String(Math.abs(v)),gx,11);}}
for(v=-Math.floor((cy-16)/S/step)*step;cy-v*S>16;v+=step){var gy=Math.round(cy-v*S)+0.5;if(gy>H-24)continue;g.strokeStyle=v==0?C.ring:C.grid;g.beginPath();g.moveTo(22,gy);g.lineTo(W,gy);g.stroke();
if(v!=0){g.fillStyle=C.dim;g.textAlign='left';g.fillText(String(Math.abs(v)),3,gy+3);}}
var rl=d.relative;g.font='bold 12px '+FONT;g.textAlign='center';g.fillStyle=C.hot;g.fillText(rl?'BOW':'N',cx,12);
g.fillStyle=C.dim;g.fillText(rl?'AFT':'S',cx,H-28);g.textAlign='left';g.fillText(rl?'PORT':'W',5,cy+4);g.textAlign='right';g.fillText(rl?'STBD':'E',W-5,cy-5);
// as far as her lookout sees: the game counts tiles squarely
if(sees>0){var q=sees*S;g.strokeStyle=C.mid;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([7,5]);g.strokeRect(Math.round(cx-q)+0.5,Math.round(cy-q)+0.5,Math.round(q*2),Math.round(q*2));if(g.setLineDash)g.setLineDash([]);
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.bg;g.fillRect(cx-q+6,cy-q-6,g.measureText('LOOKOUT '+num(sees)).width+8,12);g.fillStyle=C.mid;g.fillText('LOOKOUT '+num(sees),cx-q+10,cy-q+4);}
// labels keep clear of one another and of the marks
var taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var w=g.measureText(text).width+6,lx=x+12,k,m,hit;
if(lx+w>W-4)lx=x-12-w;if(lx<4)lx=4;
for(k=0;k<10;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+w>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,w]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,w,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
function clip(t,n){t=String(t||'').toUpperCase();return t.length>n?t.slice(0,n-2)+'..':t;}
// where a mark lies; whatever is beyond the plot is pinned to its edge
function place(m){var vx=(Number(m.dx)||0)*S,vy=-(Number(m.dy)||0)*S,t=1;
if(vx>0&&cx+vx>bx1)t=Math.min(t,(bx1-cx)/vx);if(vx<0&&cx+vx<bx0)t=Math.min(t,(bx0-cx)/vx);
if(vy>0&&cy+vy>by1)t=Math.min(t,(by1-cy)/vy);if(vy<0&&cy+vy<by0)t=Math.min(t,(by0-cy)/vy);
return [cx+vx*t,cy+vy*t,t<1,vx,vy];}
function pin(p,col){var l=Math.sqrt(p[3]*p[3]+p[4]*p[4])||1,ux=p[3]/l,uy=p[4]/l,x=p[0]+ux*10,y=p[1]+uy*10;
g.fillStyle=col;g.beginPath();g.moveTo(x+ux*7,y+uy*7);g.lineTo(x-uy*4,y+ux*4);g.lineTo(x+uy*4,y-ux*4);g.closePath();g.fill();}
var marks=[],p;
for(i=0;i<ht.length;i++){p=place(ht[i]);marks.push([p,'harbour',0,harCol(ht[i]),clip(ht[i].name,22)+' '+num(ht[i].tiles),false]);}
for(i=0;i<ct.length;i++){p=place(ct[i]);marks.push([p,ct[i].kind,BRG[ct[i].heading]||0,conCol(ct[i]),clip(ct[i].name,20)+' '+num(ct[i].tiles),ct[i].kind=='unknown']);}
for(i=0;i<marks.length;i++){taken.push([marks[i][0][0]-9,marks[i][0][1],18]);taken.push([marks[i][0][0]-9,marks[i][0][1]+9,18]);}
taken.push([cx-12,cy+14,24]);taken.push([cx-12,cy,24]);
// her heading, out to where she sees
var hd=known(d.course)?Number(d.course):BRG[d.heading];
if(hd!==undefined){var ha=hd*Math.PI/180,hl=Math.max(40,(sees||range)*S);g.strokeStyle=C.dim;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,5]);g.beginPath();g.moveTo(cx,cy);g.lineTo(cx+Math.sin(ha)*hl,cy-Math.cos(ha)*hl);g.stroke();if(g.setLineDash)g.setLineDash([]);}
drawChannels(g,d,cx,cy,S,label);
drawLine(g,d,cx,cy,S,label);
for(i=0;i<marks.length;i++){var M=marks[i];if(M[0][2])pin(M[0],M[3]);sym(g,M[1],M[0][0],M[0][1],M[2],M[3]);}
sym(g,'ship',cx,cy,hd||0,C.hot,true);
for(i=0;i<marks.length;i++)label(marks[i][4],marks[i][0][0],marks[i][0][1]+4,marks[i][3],marks[i][5]);
// the key to the marks
g.fillStyle=C.bg;g.fillRect(0,H-22,W,22);g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.moveTo(0,H-22.5);g.lineTo(W,H-22.5);g.stroke();
var ks=[['ship',C.fg,'SHIP'],['unknown',C.amber,'UNKNOWN'],['boat',C.fg,'BOAT'],['aircraft',C.hot,'AIRCRAFT'],['harbour',C.green,'TAKES HER'],['harbour',C.red,'REFUSES HER']],kx=14;
for(i=0;i<ks.length;i++){g.save();g.translate(kx,H-11);g.scale(0.72,0.72);sym(g,ks[i][0],0,0,0,ks[i][1]);g.restore();
g.font='10px '+FONT;g.textAlign='left';g.textBaseline='alphabetic';g.fillStyle=C.dim;g.fillText(ks[i][2],kx+11,H-7);kx+=11+g.measureText(ks[i][2]).width+16;if(kx>W-70)break;}
}
// ---- the aircraft's pages: FLIGHT, ILS and AUTO
var FKEYS=[[87,'throttle_up'],[38,'throttle_up'],[83,'throttle_down'],[40,'throttle_down'],[65,'left'],[37,'left'],[68,'right'],[39,'right'],[81,'climb'],[33,'climb'],[69,'descend'],[34,'descend']];
function dirv(w){w=String(w||'').toUpperCase();return w=='NORTH'?[0,1]:w=='SOUTH'?[0,-1]:w=='EAST'?[1,0]:w=='WEST'?[-1,0]:null;}
function clock(s){s=Math.max(0,Math.round(Number(s)||0));if(s>=6000)return '<small>OVER</small> 99 <small>min</small>';var m=Math.floor(s/60),r=s%60;return m+':'+(r<10?'0':'')+r+' <small>min</small>';}
function fig(n){n=Number(n)||0;return num(n,n%1?1:0);}
function key(id,label,k,act,on,cls){return '<button id="'+id+'" class="'+(cls||'')+(on?'':' dis')+'"'+(on?' onclick="'+act+'"':'')+'>'+(k?'<u>'+k+'</u>':'')+label+'</button>';}
function watching(d){return d.pilot?'':'<div class="watch">WATCHING - only the pilot works the controls</div>';}
function canvasIn(box,cv){
var W=box.clientWidth,H=box.clientHeight;if(W<50||H<50)return null;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.globalAlpha=1;if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.bg;g.fillRect(0,0,W,H);g.lineJoin='miter';g.lineCap='butt';g.textBaseline='alphabetic';return g;
}
function dart(g,x,y,v,s,col){
var fx=v[0],fy=-v[1],qx=-fy,qy=fx;
g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(x+fx*s*1.5,y+fy*s*1.5);g.lineTo(x-fx*s+qx*s,y-fy*s+qy*s);g.lineTo(x-fx*s*0.4,y-fy*s*0.4);g.lineTo(x-fx*s-qx*s,y-fy*s-qy*s);g.closePath();g.stroke();g.fill();
}
function warnsH(ws){
var i,h='';
for(i=0;i<ws.length;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';}
return h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}

// ---- FLIGHT
function fly(name){if(R.kind=='aircraft'&&R.page=='FLIGHT'&&R.d&&R.d.pilot)go('control',name);}
function flight(d){
var h='',i,up=!!d.airborne,heli=!!d.heli,p=!!d.pilot,gear=Number(d.gear)||0,top=Math.max(1,Number(d.top)||0,gear),stall=Number(d.stall)||0,land=Number(d.land)||0;
var st=String(d.state||''),alt=Number(d.alt)||0,clr=Number(d.clear)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain);
tape(d);
$('f_clr').innerHTML=up?'CLEAR '+num(clr):'ON THE GROUND';
h=cell('HEIGHT',num(alt),'','odd')+cell('TARGET',num(d.target),up&&Number(d.target)!=alt?'amb':'','even');
h+=cell('GROUND',num(d.ground),'','odd')+cell('CLEAR',up?num(clr):'<small>- -</small>',up&&clr<=1?'bad':up&&clr<=2?'amb':'','even');
h+=cell('AHEAD',ter===null?'<small>- -</small>':num(ter),ter!==null&&ter>=alt?'bad':'','odd')+cell('CEILING',num(d.ceiling),up&&alt>=Number(d.ceiling)?'amb':'','even');
$('f_hts').innerHTML=h;
// the state she flies in, and who flies her
$('f_state').className='an '+(st=='HIGH'||st=='LOW'?'cyan':st=='TAKEOFF'?'amber':st=='TAXI'?'':'off');
$('f_state').innerHTML='FLIGHT STATE<b>'+(esc(st)||'- -')+'</b>';
$('f_auto').className='an r '+(d.auto?'green':'off');
$('f_auto').innerHTML='AUTOPILOT<b>'+(d.auto?esc(d.auto):'OFF')+'</b>';
// heading
arose(d.heading);
$('f_rwy').innerHTML='RUNWAY NUMBER '+esc(d.hdg_rwy||'- -');
$('f_hw').innerHTML=esc(d.heading||'- -');
$('f_hc').innerHTML=cell('AS A RUNWAY',esc(d.hdg_rwy||'- -'),'','wide')+cell('THRUST',d.reverse?'REVERSE':'FORWARD',d.reverse?'amb':'','wide');
// throttle against the stall and the landing gears
$('f_gear').innerHTML=gear?'GEAR '+gear+' OF '+top:'IDLE';
var low=up&&gear<stall;h='';
for(i=0;i<=top;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==top?' last':'')+(i<stall?' fst':'')+(i>0&&i<=land?' fld':'')+(low?' low':'')+(i<=gear&&(i>0||gear==0)?' lit':'')+'">'+(i==0?'IDLE':i)+'</div>';
$('f_notches').innerHTML=h;
$('f_marks').innerHTML='<span class="bad">'+(stall>0?'STALLS UNDER '+stall:'')+'</span><span class="ok">LANDS AT '+land+' OR UNDER</span>';
$('f_spd').innerHTML='<div class="ft"><span class="k">THROTTLE</span><b'+(low?' class="bad"':up&&gear>land?'':up?' class="ok"':'')+'>'+gear+' <small>OF '+top+(d.reverse?' REVERSE':'')+'</small></b></div><div class="ft r"><span class="k">GROUND SPEED</span><b>'+num(d.tps,1)+' <small>tiles/s</small></b></div>';
// engine and fuel
var tank=Number(d.tank)||0,fuel=Number(d.fuel)||0,share=tank>0?fuel/tank:0,en=d.endurance;
$('f_eng').innerHTML=tank>0?pct(share)+' %':'';
h=bar('FUEL',share,num(fuel,fuel<100&&fuel%1?1:0)+' <small>/ '+fig(tank)+' units</small>',[[0.2,0]],0.2);
h+='<div class="fts" style="margin-top:0"><div class="ft"><span class="k">ENDURANCE</span><b'+(en!==null&&en!==undefined&&en<60?' class="bad"':'')+'>'+(en===null||en===undefined?'<small>'+(up?'ENGINE OFF':'ON THE GROUND')+'</small>':clock(en))+'</b></div>';
h+='<div class="ft r"><span class="k">ENGINE</span><b class="'+(d.engine?'ok':up?'bad':'dim')+'">'+(d.engine?'RUNNING':'OFF')+'</b></div></div>';
if(d.aero){var ar=d.aero,wd=Number(ar.wind)||0;
h+='<div class="fts"><div class="ft"><span class="k">GLIDES</span><b'+(ar.gliding?' class="bad"':'')+'>'+(ar.reach!==null&&ar.reach!==undefined?num(ar.reach)+' <small>tiles</small>':num(ar.glide)+' <small>tiles a level</small>')+'</b></div>';
h+='<div class="ft r"><span class="k">'+(wd<0?'TAILWIND':'HEADWIND')+'</span><b>'+(wd?num(Math.abs(wd))+' <small>m/s</small>':'<small>NONE</small>')+'</b></div></div>';}
$('f_fuel').innerHTML=h;
// every warning
var ws=d.warn||[];$('f_wn').innerHTML=ws.length?String(ws.length):'';
$('f_warns').innerHTML=warnsH(ws);
// the pilot's keys
h=key('fk_throttle_up','THROTTLE UP','W','fly(\'throttle_up\')',p,'wide');
h+=key('fk_left','TURN LEFT','A','fly(\'left\')',p)+key('fk_right','TURN RIGHT','D','fly(\'right\')',p);
h+=key('fk_throttle_down','THROTTLE DOWN','S','fly(\'throttle_down\')',p,'wide');
h+=key('fk_climb',up||heli?'CLIMB':'TAKEOFF','Q','fly(\'climb\')',p,!up&&st=='TAKEOFF'?'on':'')+key('fk_descend','DESCEND','E','fly(\'descend\')',p);
var ae=d.aero;if(ae&&ae.flaps!==null&&ae.flaps!==undefined)h+=key('fk_flaps',ae.flaps?'FLAPS DOWN':'FLAPS UP','','fly(\'flaps\')',p,'wide'+(ae.flaps?' on':''));
if(d.jump)h+=key('fk_jump',(d.jump[1]?'STOP JUMP':'JUMP')+' ('+num(d.jump[0])+')','','fly(\'jump\')',p,'wide'+(d.jump[1]?' on':''));
$('f_ctl').innerHTML=h;$('f_who').innerHTML=p?'PILOT':'WATCHING';$('f_note').innerHTML=watching(d);
$('f_help').innerHTML=p?'Keys work while this window has the focus. W S or up down: throttle. A D or left right: turn. Q E or PageUp PageDown: '+(up||heli?'climb':'takeoff')+' and descend.':'';
}
function arose(word){
var cv=$('f_rose'),g=cv.getContext('2d'),W=cv.width,cx=W/2,cy=W/2,r=36,v=dirv(word),i,names=[['N',0,1],['E',1,0],['S',0,-1],['W',-1,0]];
g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,W);
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<8;i++){var a=i*Math.PI/4,m=i%2==0;g.strokeStyle=m?C.fg:C.dim;g.lineWidth=m?2:1;g.beginPath();g.moveTo(cx+Math.sin(a)*(r-1),cy-Math.cos(a)*(r-1));g.lineTo(cx+Math.sin(a)*(r-(m?7:4)),cy-Math.cos(a)*(r-(m?7:4)));g.stroke();}
for(i=0;i<4;i++){var on=v&&v[0]==names[i][1]&&v[1]==names[i][2];g.fillStyle=on?C.amber:C.dim;g.font=(on?'bold ':'')+'11px '+FONT;g.fillText(names[i][0],cx+names[i][1]*(r+10),cy-names[i][2]*(r+10));}
if(v)dart(g,cx,cy,v,13,C.hot);else{g.fillStyle=C.dim;g.fillText('?',cx,cy);}
}
function tape(d){
var box=$('f_tapebox'),cv=$('f_tape'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,up=!!d.airborne,alt=Number(d.alt)||0,tgt=Number(d.target)||0,gnd=Number(d.ground)||0,ceil=Number(d.ceiling)||0,ter=d.terrain===undefined||d.terrain===null?null:Number(d.terrain),v;
var top=Math.max(20,ceil,alt,tgt,ter||0),pt=22,pb=22,ax=40,x1=W-8,S=(H-pt-pb)/top,hw=58;
function Y(n){return Math.round(H-pb-n*S)+0.5;}
// over her ceiling
if(ceil>0&&ceil<top){g.fillStyle='rgba(255,93,74,0.10)';g.fillRect(ax+1,pt,x1-ax-1,Y(ceil)-pt);}
// the ground under her, and the highest ground ahead beside it
g.fillStyle=C.bed;g.fillRect(ax+1,Y(gnd),x1-ax-1,Y(0)-Y(gnd)+4);
if(ter!==null&&ter>gnd){var tc=ter>=alt?C.red:C.amber;g.fillStyle=ter>=alt?'rgba(255,93,74,0.22)':'rgba(255,181,61,0.14)';g.fillRect(x1-hw,Y(ter),hw,Y(gnd)-Y(ter));
g.strokeStyle=tc;g.lineWidth=2;g.beginPath();g.moveTo(x1-hw,Y(gnd));g.lineTo(x1-hw,Y(ter));g.lineTo(x1,Y(ter));g.stroke();
g.font='bold 10px '+FONT;g.textAlign='right';g.fillStyle=tc;g.fillText('AHEAD '+num(ter),x1-3,Y(ter)-5);}
g.strokeStyle=C.mid;g.lineWidth=2;g.beginPath();g.moveTo(ax+1,Y(gnd));g.lineTo(ter!==null&&ter>gnd?x1-hw:x1,Y(gnd));g.stroke();
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=C.dim;
if(Y(0)-Y(gnd)>=15)g.fillText('GROUND '+num(gnd),ax+8,Y(0)-2);
// the ceiling
if(ceil>0){g.strokeStyle=C.red;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,4]);g.beginPath();g.moveTo(ax+1,Y(ceil));g.lineTo(x1,Y(ceil));g.stroke();if(g.setLineDash)g.setLineDash([]);
g.textAlign='right';g.fillStyle=C.red;g.fillText('CEILING '+num(ceil),x1-3,Y(ceil)-5);}
// the scale
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(ax+0.5,pt-8);g.lineTo(ax+0.5,H-pb+8);g.stroke();
g.textAlign='right';
for(v=0;v<=top;v++){var major=v%5==0,ty=Y(v);g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(ax-(major?9:5),ty);g.lineTo(ax,ty);g.stroke();
if(major){g.fillStyle=C.dim;g.fillText(String(v),ax-13,ty+3.5);}}
g.textAlign='left';g.fillStyle=C.dim;g.fillText('LEVELS',4,11);
if(!up){g.textAlign='center';g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText('ON THE GROUND',ax+(x1-ax)/2,pt+(H-pt-pb)/2);}
// how far she clears the ground
var ya=Y(alt),bx=ax+104;
if(up&&alt>gnd&&Y(gnd)-ya>10){g.strokeStyle=C.dim;g.lineWidth=1;g.beginPath();g.moveTo(bx,ya);g.lineTo(bx,Y(gnd)-2);g.moveTo(bx-4,ya);g.lineTo(bx+4,ya);g.moveTo(bx-4,Y(gnd)-2);g.lineTo(bx+4,Y(gnd)-2);g.stroke();}
// the height she is set to hold
if(up){var yt=Y(tgt);g.strokeStyle=C.fg;g.fillStyle=C.bg;g.lineWidth=2;g.beginPath();g.moveTo(ax+2,yt);g.lineTo(ax+11,yt-6);g.lineTo(ax+11,yt+6);g.closePath();g.fill();g.stroke();
if(Math.abs(yt-ya)>=24&&tgt>gnd){g.font='bold 10px '+FONT;g.fillStyle=C.fg;g.textAlign='left';g.fillText('TARGET '+num(tgt),ax+16,yt+3.5);}}
// her own height
var col=up?C.hot:C.dim;g.fillStyle=col;g.beginPath();g.moveTo(ax+2,ya);g.lineTo(ax+14,ya-15);g.lineTo(ax+86,ya-15);g.lineTo(ax+86,ya+15);g.lineTo(ax+14,ya+15);g.closePath();g.fill();
g.fillStyle=C.bg;g.font='bold 24px '+FONT;g.textAlign='center';g.fillText(num(alt),ax+50,ya+8.5);
}

// ---- ILS
function atune(i){var as=(R.d&&R.d.approaches)||[];if(R.kind=='aircraft'&&R.page=='ILS'&&R.d.pilot&&i>=0&&i<as.length&&as[i].key!=R.d.tuned)go('tune',as[i].key);}
function acall(i){var cs=(R.d&&R.d.calls)||[];if(R.kind=='aircraft'&&R.page=='ILS'&&R.d.pilot&&i>=0&&i<cs.length)go('call',cs[i][1]);}
function ils(d){
var i,h='',p=!!d.pilot,tuned=d.tuned!==undefined&&d.tuned!==null,sig=tuned&&!!d.signal,gs=sig&&!!d.gs,as=d.approaches||[],cs=d.calls||[],cur=-1;
for(i=0;i<as.length;i++)if(tuned&&as[i].key==d.tuned)cur=i;
var name=tuned?String(d.name||(cur>=0?as[cur].name:'')||''):'',ld=Number(d.loc_dev)||0,gd=Number(d.gs_dev)||0;
$('i_sig').innerHTML=!tuned?'RECEIVER OFF':!sig?'NO SIGNAL':gs?'COURSE AND GLIDE PATH':'COURSE ONLY';
xpointer(d,tuned,sig,gs,ld,gd);
// approach mode's lamps and the markers
$('i_ga').innerHTML=d.go_arounds?num(d.go_arounds)+(d.go_arounds==1?' GO-AROUND':' GO-AROUNDS'):'';
$('i_mode').innerHTML=lampH('ARMED',d.coupled?'lit':'')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+lampH('SLOW',d.slow?'green':'');
$('i_mk').innerHTML=lampH('OM OUTER',d.marker>=1?'lit':'')+lampH('MM MIDDLE',d.marker==2?'amber':'');
h=cell('GO-AROUNDS',num(d.go_arounds||0),d.go_arounds?'amb':'','wide')+cell('LANDING THROTTLE','GEAR '+num(d.land_gear)+' <small>OR UNDER</small>',d.slow?'ok':'amb','wide');
h+=cell('FLIGHT PLAN',d.plan?'SET':'<small>NONE</small>',d.plan?'ok':'','wide');
$('i_slow').innerHTML=h;
// the tuned approach
$('i_land').innerHTML=tuned?'LAND HEADING '+esc(d.land||'- -'):'';
$('i_name').innerHTML=tuned?esc(name):'<span class="dim">NONE TUNED</span>';
h=cell(tuned&&!d.has_gs?'ALONG THE BEAM':'TO TOUCHDOWN',sig?num(d.dist)+' <small>tiles</small>':'<small>- -</small>','','wide');
h+=cell('GLIDE PATH',gs?num(d.gs_path):'<small>'+(tuned&&!d.has_gs?'NONE HERE':'- -')+'</small>','','wide');
h+=cell('HEIGHT',d.airborne?num(d.alt):'<small>ON THE GROUND</small>',gs&&gd!=0?'amb':gs?'ok':'','wide');
h+=cell('HEADING',esc(d.heading||'- -'),sig&&!d.heading_ok?'amb':sig?'ok':'','wide');
$('i_figs').innerHTML=h;
var b=$('i_band'),bc='off',bt='NOT TUNED',bs=as.length?'Click an approach to tune it.':'No approach to be had here.';
if(tuned&&!sig){bc='amber';bt='NO SIGNAL';bs=cur>=0&&!as[cur].lit?'Its localizer is dark.':'Fly into the beam over the approach.';}
else if(sig&&!d.heading_ok){bc='amber';bt='TURN TO RUNWAY';bs='Land heading '+String(d.land||'').toLowerCase()+'.';}
else if(sig&&d.flare){bc='green';bt='FLARE';bs='Landing.';}
else if(sig){bc='green';bt='ON COURSE';bs=!gs?(d.has_gs?'No glide path yet.':'Course only: no glide path here.'):gd>0?fig(gd)+' above the glide path: descend.':gd<0?fig(-gd)+' below the glide path: climb.':'On the glide path.';}
b.className='an '+bc;b.innerHTML='<b>'+bt+'</b>'+esc(bs);
// the receiver's keys
h='';
if(d.fixed)h+=key('ik_appr',d.coupled?'DISC':'APPR','','go(\'approach\')',p,d.coupled?'on':'');
h+=key('ik_off','ILS OFF','','go(\'ils_off\')',p&&(tuned||!!d.plan),d.fixed?'':'wide');
for(i=0;i<cs.length&&i<4;i++)h+='<button id="ic'+i+'" class="wide tall'+(p?'':' dis')+'"'+(p?' onclick="acall('+i+')"':'')+' title="'+esc(cs[i][0])+'">SEND WORD<small>'+esc(cs[i][0])+'</small></button>';
$('i_ctl').innerHTML=h;$('i_who').innerHTML=p?'PILOT':'WATCHING';$('i_note').innerHTML=watching(d);
var e=d.edge;
$('i_edge').style.display=e?'block':'none';
$('i_edge').innerHTML=e?'<span class="k">EDGE AHEAD &middot; '+num(e.tiles)+' TILES</span><span class="v '+(e.state=='READY'?'ok':e.state=='CLOSED'?'bad':'amb')+'" title="'+esc(e.place)+'">'+esc(e.place).toUpperCase()+' &middot; '+esc(borderWord(e))+'</span>':'';
// what she can tune, nearest first
var room=Math.max(2,Math.floor(($('i_list').clientHeight-8)/32)),show=[];
for(i=0;i<as.length;i++)show.push(i);
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(cur>=room-1)show[room-2]=cur;}
h='';for(i=0;i<show.length;i++){var a=as[show[i]];h+='<div class="tg'+(show[i]==cur?' on':'')+(a.lit?'':' dark')+(p?'':' ro')+'"'+(p?' onclick="atune('+show[i]+')"':'')+' title="'+esc(a.name)+'"><span class="tk">'+esc(a.land||'')+'</span><span class="tn">'+esc(a.name)+'</span><span class="tw">'+(a.lit?(a.gs?'GS':'LOC'):'DARK')+'</span><span class="ta">'+num(a.dist)+'</span></div>';}
if(more>0)h+='<div class="tg more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('i_list').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">No approach is to be had in this land.</div>';
}
function xpointer(d,tuned,sig,gs,ld,gd){
var box=$('i_xpbox'),cv=$('i_xp'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.min(W,H)/2-10,f=r*0.76,i;
function flag(t,x,y){g.font='bold 12px '+FONT;var w=g.measureText(t).width+12;g.fillStyle=C.red;g.fillRect(x-w/2,y-9,w,18);g.fillStyle=C.bg;g.textAlign='center';g.fillText(t,x,y+4);}
// the face: a dot a tile off the centreline, a dot a level off the path
g.fillStyle='#050d12';g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.fill();
g.strokeStyle=C.ring;g.lineWidth=2;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.moveTo(cx-f,cy+0.5);g.lineTo(cx+f,cy+0.5);g.moveTo(cx+0.5,cy-f);g.lineTo(cx+0.5,cy+f);g.stroke();
g.strokeStyle=C.dim;g.lineWidth=1.5;
for(i=-5;i<=5;i++){if(!i)continue;g.beginPath();g.arc(cx+i*f/5,cy,3,0,Math.PI*2);g.stroke();}
for(i=-4;i<=4;i++){if(!i)continue;g.beginPath();g.arc(cx,cy+i*f/4,3,0,Math.PI*2);g.stroke();}
// the needles: where the path and the beam lie from her
if(gs){var ys=cy+Math.max(-1,Math.min(1,gd/4))*f;g.strokeStyle=Math.abs(gd)>=4?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(cx-f-8,ys);g.lineTo(cx+f+8,ys);g.stroke();}
if(sig){var xs=cx-Math.max(-1,Math.min(1,ld/5))*f;g.strokeStyle=Math.abs(ld)>=5?C.amber:C.hot;g.lineWidth=3;g.beginPath();g.moveTo(xs,cy-f-8);g.lineTo(xs,cy+f+8);g.stroke();}
// her own mark
g.strokeStyle=C.amber;g.lineWidth=3;g.beginPath();g.moveTo(cx-26,cy);g.lineTo(cx-9,cy);g.moveTo(cx+9,cy);g.lineTo(cx+26,cy);g.moveTo(cx,cy-9);g.lineTo(cx,cy-16);g.stroke();
g.lineWidth=2;g.beginPath();g.arc(cx,cy,6,0,Math.PI*2);g.stroke();
if(!sig)flag('LOC',cx,cy-f*0.62);
if(!gs)flag('GS',cx+f*0.62,cy);
if(!tuned){g.font='12px '+FONT;g.fillStyle='#050d12';g.fillRect(cx-70,cy+f*0.62-12,140,17);g.fillStyle=C.amber;g.textAlign='center';g.fillText('NO APPROACH TUNED',cx,cy+f*0.62);}
// what the needles say, in the corners
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';g.fillText('LOCALIZER',6,13);g.textAlign='right';g.fillText('GLIDE PATH',W-6,13);
g.font='bold 11px '+FONT;
g.textAlign='left';g.fillStyle=sig?(ld?C.amber:C.green):C.dim;g.fillText(sig?(ld?fig(Math.abs(ld))+(ld>0?' RIGHT':' LEFT'):'CENTRE'):'- -',6,27);
g.textAlign='right';g.fillStyle=gs?(gd?C.amber:C.green):C.dim;g.fillText(gs?(gd?fig(Math.abs(gd))+(gd>0?' HIGH':' LOW'):'ON PATH'):'- -',W-6,27);
g.fillStyle=C.amber;
if(sig&&ld){g.textAlign='left';g.fillText(ld>0?'FLY LEFT':'FLY RIGHT',6,H-8);}
if(gs&&gd){g.textAlign='right';g.fillText(gd>0?'DESCEND':'CLIMB',W-6,H-8);}
}

// ---- AUTO
function apick(i){var ds=(R.d&&R.d.dests)||[];if(R.kind=='aircraft'&&R.page=='AUTO'&&R.d.pilot&&i>=0&&i<ds.length&&!(R.d.pick&&R.d.pick.key==ds[i].key))go('pick',ds[i].key);}
function auto(d){
var i,h='',p=!!d.pilot,plan=d.plan||null,pk=d.pick||null,ds=d.dests||[],st=String(d.status||'OFF'),cut=st.indexOf(':');
var head=cut>0?st.slice(0,cut):st,tail=cut>0?st.slice(cut+1).replace(/^\s+/,''):st=='OFF'?'No flight plan, no approach: flown by hand.':'';
$('a_stat').className='an '+(st=='OFF'?'off':d.flare?'amber':'green');
$('a_stat').innerHTML='<b>'+esc(head)+'</b>'+esc(tail);
$('a_fuel').innerHTML='<b>'+fig(d.fuel)+' <small>units</small></b>FUEL IN THE TANK';
$('a_size').innerHTML=num(d.w)+' x '+num(d.h)+' tiles &middot; HEADING '+esc(d.heading||'- -');
aplot(d,plan);
// the plan's legs, the runway last
h='';
if(plan){var legs=plan.legs||[],cur=-1,n=4;for(i=0;i<legs.length;i++)if(legs[i].now)cur=i;
var from=Math.max(0,Math.min(cur<0?0:cur,legs.length-n)),to=Math.min(legs.length,from+n);
$('a_pl').innerHTML=legs.length?(cur>=0?'LEG '+(cur+1)+' OF '+legs.length:legs.length+(legs.length==1?' LEG':' LEGS')):'IN THIS LAND';
if(from>0)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+from+(from==1?' leg':' legs')+' before</span></div>';
for(i=from;i<to;i++)h+='<div class="it'+(i==cur?' now':'')+'"><span class="n">'+(i+1)+'</span><span class="t" title="'+esc(legs[i].place)+'">'+esc(legs[i].place).toUpperCase()+' &middot; '+esc(legs[i].side)+' EDGE</span></div>';
if(to<legs.length)h+='<div class="it dim"><span class="n dim">..</span><span class="t">'+(legs.length-to)+(legs.length-to==1?' leg':' legs')+' more</span></div>';
h+='<div class="it'+(cur<0&&plan.here?' now':'')+'" style="border-bottom:0"><span class="n">END</span><span class="t" title="'+esc(plan.runway)+'">'+esc(plan.runway)+' &middot; LAND '+esc(plan.land)+(plan.here?'':' &middot; '+esc(plan.place).toUpperCase())+'</span></div>';}
else{$('a_pl').innerHTML='';h='<div class="it dim" style="border-bottom:0"><span class="t">'+(d.coupled?'No flight plan: approach mode flies her.':'No flight plan is set.')+'</span></div>';}
if(d.coupled)h+='<div class="lamps" style="margin-top:5px;margin-bottom:-4px">'+lampH('ARMED','lit')+lampH('LOC',d.captured?'green':'')+lampH('GS',d.gs_captured?'green':'')+lampH('FLARE',d.flare?'amber':'')+(d.go_arounds?lampH(num(d.go_arounds)+' ROUND','amber'):'')+'</div>';
$('a_legs').innerHTML=h;
// the trip to the runway picked, before it is set
if(pk){var need=Number(pk.need)||0,held=Number(pk.held)||0,full=Math.max(need,held,1)*1.08,x=Number(pk.crossings)||0;
$('a_trip').innerHTML=num(pk.tiles)+' tiles'+(x?' &middot; '+x+(x==1?' crossing':' crossings'):'');
h='<div class="gr"><span class="k">FUEL NEEDED</span><span class="v'+(pk.short?' bad':'')+'">'+fig(need)+' <small>/ '+fig(held)+' held'+(pk.short?' - SHORT':'')+'</small></span></div>';
h+='<div class="bar" style="margin-bottom:6px"><i style="width:'+(need/full*100)+'%;background:'+(pk.short?C.red:C.fg)+'"></i><b class="g2" style="left:'+(held/full*100)+'%"></b></div>';
h+='<div id="a_sum" title="'+esc(pk.summary||'')+'">'+esc(pk.summary||'')+'</div>';}
else{$('a_trip').innerHTML='';h='<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:2px">'+(ds.length?'Click a runway above to reckon the trip and its fuel before the plan is set.':'No runway to fly to is known. REFRESH looks again.')+'</div>';}
$('a_pick').innerHTML=h;
// the keys
h=key('ak_set','SET PLAN','','go(\'set\')',p&&!!pk)+key('ak_force','SET ANYWAY','','go(\'force\')',p&&!!pk&&!!pk.short,'stop');
h+=key('ak_cancel','CANCEL','','go(\'cancel\')',p&&(!!plan||!!d.coupled))+key('ak_refresh','REFRESH','','go(\'refresh\')',p);
$('a_ctl').innerHTML=h;$('a_who').innerHTML=p?'PILOT':'WATCHING';$('a_note').innerHTML=watching(d);
// the runways a plan can end on
var room=Math.max(2,Math.floor(($('a_dests').clientHeight-8)/27)),show=[],sel=-1;
for(i=0;i<ds.length;i++){show.push(i);if(pk&&ds[i].key==pk.key)sel=i;}
var more=show.length-room;if(more>0){show=show.slice(0,room-1);if(sel>=room-1)show[room-2]=sel;}
h='';for(i=0;i<show.length;i++){var t=ds[show[i]],tx=Number(t.crossings)||0;h+='<div class="tg sm'+(show[i]==sel?' on':'')+(p?'':' ro')+'"'+(p?' onclick="apick('+show[i]+')"':'')+' title="'+esc(t.place)+': '+esc(t.runway)+'"><span class="tk">'+(tx?'AWAY':'HERE')+'</span><span class="tn">'+esc(t.runway)+(tx?' &middot; '+esc(t.place).toUpperCase():'')+'</span><span class="ta">'+tx+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('a_dests').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">No runway is known in this land or the lands she can reach.</div>';
}
function aplot(d,plan){
var box=$('a_plotbox'),cv=$('a_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,w=Math.max(1,Number(d.w)||1),hh=Math.max(1,Number(d.h)||1),pad=24,S=Math.min((W-pad*2)/w,(H-pad*2)/hh),x0=Math.round((W-w*S)/2),y0=Math.round((H+hh*S)/2),x1=x0+w*S,yt=y0-hh*S,i,v;
function P(x,y){return [x0+(Math.max(0.5,Math.min(w+0.5,x))-0.5)*S,y0-(Math.max(0.5,Math.min(hh+0.5,y))-0.5)*S];}
var taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>x1-2)lx=x-tw-24;if(lx<x0+2)lx=x0+2;
if(y<yt+12)y=yt+12;if(y>y0-4)y=y0-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);
g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// the land, north up
var step=w>320?100:w>130?50:w>60?20:10;
g.fillStyle='#050d12';g.fillRect(x0,yt,w*S,hh*S);
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();
for(v=step;v<w;v+=step){g.moveTo(Math.round(x0+v*S)+0.5,yt);g.lineTo(Math.round(x0+v*S)+0.5,y0);}
for(v=step;v<hh;v+=step){g.moveTo(x0,Math.round(y0-v*S)+0.5);g.lineTo(x1,Math.round(y0-v*S)+0.5);}
g.stroke();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(x0+0.5,yt+0.5,w*S-1,hh*S-1);
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';
g.fillText('N',(x0+x1)/2,yt-7);g.fillText('S',(x0+x1)/2,y0+14);g.fillText('W',x0-11,(yt+y0)/2+3);g.fillText('E',x1+11,(yt+y0)/2+3);
g.textAlign='left';g.fillText('GRID '+step+' TILES',x0,y0+14);
var here=Number(d.x)>0&&Number(d.y)>0?P(Number(d.x),Number(d.y)):null,goal=d.goal&&d.goal.length>1?P(Number(d.goal[0]),Number(d.goal[1])):null;
var td=plan&&plan.here&&plan.tx?P(Number(plan.tx),Number(plan.ty)):null,aim=goal||td;
// the way the plan flies from here
if(here&&aim){g.strokeStyle=C.amber;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([6,5]);g.beginPath();g.moveTo(here[0],here[1]);g.lineTo(aim[0],aim[1]);g.stroke();if(g.setLineDash)g.setLineDash([]);}
// the runways, each with the way it is landed on
var ss=d.strips||[];
for(i=0;i<ss.length;i++){var s=ss[i],sp=P(Number(s.x),Number(s.y)),sv=dirv(s.land),mine=!!td&&plan.runway==s.name,sc=mine?C.amber:C.fg;
g.strokeStyle=sc;g.fillStyle=sc;
if(sv){var fx=sv[0],fy=-sv[1],qx=-fy,qy=fx;
g.lineWidth=3;g.beginPath();g.moveTo(sp[0]+qx*7,sp[1]+qy*7);g.lineTo(sp[0]-qx*7,sp[1]-qy*7);g.stroke();
g.lineWidth=2;g.beginPath();g.moveTo(sp[0],sp[1]);g.lineTo(sp[0]+fx*15,sp[1]+fy*15);g.stroke();
g.beginPath();g.moveTo(sp[0]+fx*21,sp[1]+fy*21);g.lineTo(sp[0]+fx*13+qx*4.5,sp[1]+fy*13+qy*4.5);g.lineTo(sp[0]+fx*13-qx*4.5,sp[1]+fy*13-qy*4.5);g.closePath();g.fill();}
else g.fillRect(sp[0]-4,sp[1]-4,8,8);
label(String(s.name||''),sp[0]+(sv&&sv[0]>0?-10-g.measureText(String(s.name||'')).width-6:12),sp[1]+(sv&&sv[0]?-8:4),sc,mine);}
// where the plan lands, or the edge this leg flies for
if(td){g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.arc(td[0],td[1],10,0,Math.PI*2);g.stroke();
var known=false;for(i=0;i<ss.length;i++)if(ss[i].name==plan.runway)known=true;
if(!known)label(String(plan.runway||'LAND'),td[0]+14,td[1]+4,C.amber,1);}
if(goal){g.fillStyle=C.bg;g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(goal[0],goal[1]-8);g.lineTo(goal[0]+8,goal[1]);g.lineTo(goal[0],goal[1]+8);g.lineTo(goal[0]-8,goal[1]);g.closePath();g.fill();g.stroke();
var side='';if(plan&&plan.legs)for(i=0;i<plan.legs.length;i++)if(plan.legs[i].now)side=String(plan.legs[i].side||'')+' ';
label(side+'EDGE',goal[0]+13,goal[1]+4,C.amber,1);}
// her
if(here){var hv=dirv(d.heading);if(hv)dart(g,here[0],here[1],hv,8,C.hot);else{g.fillStyle=C.hot;g.beginPath();g.arc(here[0],here[1],5,0,Math.PI*2);g.fill();}
label(d.airborne?'HER':'HER, ON THE GROUND',here[0]+14,here[1]+16,C.hot);}
else{g.fillStyle=C.dim;g.textAlign='center';g.font='11px '+FONT;g.fillText('HER PLACE IS NOT KNOWN',(x0+x1)/2,(yt+y0)/2);}
}
// ---- TRAFFIC
function tfAnswer(v){if(R.kind=='aircraft'&&R.page=='TRAFFIC'&&R.d&&R.d.pilot)go('answer',v);}
function tfRel(c){if(c.bare)return '- -';var r=Number(c.rel)||0;return r>0?'+'+fig(r):r<0?'-'+fig(-r):'LEVEL';}
function tfCol(c){return c.level>1?C.red:c.level?C.amber:c.bare?C.dim:C.fg;}
function traffic(d){
var i,h='',p=!!d.pilot,cs=d.contacts||[],al=Number(d.alert)||0,x=!!d.xpdr,worst=null,st=$('tf_stat');
for(i=0;i<cs.length;i++)if(!worst||(Number(cs[i].level)||0)>(Number(worst.level)||0))worst=cs[i];
var line=worst?(worst.bare?'Unidentified':String(worst.name||''))+': '+num(worst.dist)+' tiles'+(worst.bare?'':', '+(Number(worst.rel)>0?fig(worst.rel)+' above':Number(worst.rel)<0?fig(-worst.rel)+' below':'at her height')):'';
if(!x){st.className='an amber';st.innerHTML='<b>NO TRANSPONDER</b>Fit one to see the aircraft near her.';}
else if(al>1){st.className='an red';st.innerHTML='<b>TRAFFIC CLOSE</b>'+esc(line);}
else if(al){st.className='an amber';st.innerHTML='<b>TRAFFIC NEAR</b>'+esc(line);}
else if(cs.length){st.className='an green';st.innerHTML='<b>'+cs.length+' IN RANGE</b>Nearest: '+esc(line);}
else{st.className='an off';st.innerHTML='<b>CLEAR</b>No aircraft within '+num(d.range)+' tiles.';}
$('tf_own').innerHTML='<b>'+(d.airborne?fig(d.alt):'<small>GROUND</small>')+'</b>'+(d.airborne?'HER HEIGHT':'NOT FLYING');
$('tf_rng').innerHTML=num(d.range)+' TILES &middot; '+(!x?'RECEIVER DARK':d.radar?'WITH GROUND RADAR':'TRANSPONDERS ONLY');
tfPlot(d,cs);
// the aircraft near her, nearest first
var room=Math.max(2,Math.floor(($('tf_list').clientHeight-8)/27)),more=cs.length-room,n=more>0?room-1:cs.length;
for(i=0;i<n;i++){var c=cs[i],col=tfCol(c);h+='<div class="tg sm ro" style="border-color:'+(c.level?col:'#0e2a33')+'" title="'+esc(c.bare?'Unidentified aircraft':c.name+', '+c.type)+'"><span class="tk" style="color:'+col+'">'+tfRel(c)+'</span><span class="tn">'+(c.bare?'UNIDENTIFIED':up(c.name)+' &middot; '+up(c.type))+'</span><span class="tw">'+up(c.heading||'')+'</span><span class="ta">'+num(c.dist)+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('tf_list').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">'+(x?'No aircraft in range.':'Nothing shows without a transponder.')+'</div>';
// the tower's last call and the pilot's answers
h=d.call?'<div class="lk">THE TOWER CALLED</div><div id="tf_words" title="'+esc(d.call)+'">'+esc(d.call)+'</div>':'<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:4px">'+(d.tower?'A tower has her on its picture. No call yet.':'No tower has her on its picture.')+'</div>';
if(d.answer)h+='<div class="lk" style="margin-top:4px">ANSWERED: <span style="color:'+C.green+'">'+up(d.answer)+'</span></div>';
$('tf_call').innerHTML=h;
var on=p&&x&&!!d.tower;
h=key('tfk_wilco','WILCO','','tfAnswer(\'wilco\')',on&&!!d.call)+key('tfk_unable','UNABLE','','tfAnswer(\'unable\')',on&&!!d.call);
h+=key('tfk_again','SAY AGAIN','','tfAnswer(\'again\')',on&&!!d.call)+key('tfk_land','REQ LAND','','tfAnswer(\'land\')',on);
$('tf_ctl').innerHTML=h;$('tf_who').innerHTML=p?'PILOT':'WATCHING';$('tf_note').innerHTML=watching(d);
}
// ---- WEAPONS
function wp(order,v){if(R.kind=='aircraft'&&R.page=='WEAPONS'&&R.d&&R.d.pilot)go(order,v);}
function wpDrop(v){wp('weapon',v);}
function wpKind(i){var ks=(R.d&&R.d.kinds)||[];if(i<0)wp('bomb_kind','any');else if(i<ks.length)wp('bomb_kind',ks[i].key);}
function wpMode(v){wp('bomb_mode',v);}
function weapons(d){
var i,j,h='',p=!!d.pilot,air=!!d.airborne,rs=d.racks||[],ks=d.kinds||[],any=!d.choice;
for(i=0;i<rs.length;i++){var r=rs[i],hs=r.held||[],t='';for(j=0;j<hs.length;j++)t+=(j?', ':'')+(hs[j][1]>1?hs[j][1]+' x ':'')+esc(hs[j][0]);
h+='<div class="tg sm ro" title="'+t+'"><span class="tk">'+esc(r.side)+'</span><span class="tn"'+(t?'':' style="color:'+C.dim+'"')+'>'+(t||'Empty')+'</span><span class="ta">'+num(r.used)+'<small>/'+num(r.room)+'</small></span></div>';}
$('wp_racks').innerHTML=h||'<div class="dim" style="padding:4px 2px">She has no racks.</div>';
h='';
for(i=-1;i<ks.length;i++){var on=i<0?any:ks[i].key==d.choice;if(i<0&&ks.length<2)continue;
h+='<div class="tg sm'+(on?' on':'')+(p?'':' ro')+'"'+(p?' onclick="wpKind('+i+')"':'')+'><span class="tn">'+(i<0?'Whatever hangs first':esc(ks[i].name))+'</span>'+(i<0?'':'<span class="ta">'+num(ks[i].count)+'</span>')+'</div>';}
$('wp_kinds').innerHTML=h||'<div class="dim" style="padding:2px 2px 6px">No bombs aboard.</div>';
$('wp_next').innerHTML=d.train>0?num(d.train)+' TO GO':'';
var ms=[['single','ONE'],['pair','TWO'],['train','TRAIN'],['salvo','ALL']];h='';
for(i=0;i<ms.length;i++)h+=key('wpm_'+ms[i][0],ms[i][1],'','wpMode(\''+ms[i][0]+'\')',p,d.mode==ms[i][0]?'on':'');
$('wp_modes').innerHTML=h;
$('wp_sight').innerHTML=d.sight?'BOMBSIGHT':'BY EYE';
var none='<small>- -</small>',f=d.fall!==undefined&&d.fall!==null;
h=cell('AHEAD',f?num(d.ahead)+' <small>tiles</small>':none,'','odd')+cell('FALL',f?num(d.fall,1)+' <small>s</small>':none,'','even');
h+=cell('SCATTER',f?(Number(d.scatter)>0?'+/- '+num(d.scatter):'NONE'):none,f&&Number(d.scatter)>1?'amb':'','odd');
var m=d.mark,far=m&&m[2]!==null&&m[2]!==undefined;
h+=cell('MARK',m?(far?num(m[2])+' <small>off</small>':'SET'):none,far?(m[2]<=m[3]?'ok':'amb'):'','even');
$('wp_aim').innerHTML=h;
h=cell('GUN',d.guns===null||d.guns===undefined?none:num(d.guns)+' <small>rounds</small>',d.guns===0?'bad':'','odd')+cell('ROCKETS',d.rockets?num(d.rockets):none,'','even');
h+=cell('MISSILES',d.missiles?num(d.missiles):none,'','odd')+cell('FLARES',d.flares===null||d.flares===undefined?none:num(d.flares),d.flares===0?'bad':'','even');
$('wp_left_g').innerHTML=h;
h=key('wpk_bomb',d.train>0?'STOP THE TRAIN':'DROP BOMBS','','wpDrop(\'bomb\')',p&&air&&ks.length>0,'wide'+(d.train>0?' on':''));
h+=key('wpk_guns','FIRE GUN','','wpDrop(\'guns\')',p&&d.guns>0&&!d.high)+key('wpk_rockets','ROCKETS','','wpDrop(\'rockets\')',p&&air&&d.rockets>0&&!d.high);
h+=key('wpk_flares','FLARES','','wpDrop(\'flares\')',p&&air&&d.flares>0)+key('wpk_unmark','CLEAR MARK','','wpDrop(\'unmark\')',p&&!!m);
$('wp_ctl').innerHTML=h;$('wp_who').innerHTML=p?'PILOT':'WATCHING';$('wp_note').innerHTML=watching(d);
}
function tfPlot(d,cs){
var box=$('tf_plotbox'),cv=$('tf_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),rg=Math.max(1,Number(d.range)||40),S=(Math.min(W,H)/2-20)/rg,i,r,taken=[];
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>W-2)lx=x-tw-22;if(lx<2)lx=2;if(y<12)y=12;if(y>H-4)y=H-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
// the air round her, north up: a square as far as she sees, a ring where the warning starts
g.fillStyle='#050d12';g.fillRect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);
g.strokeStyle=C.grid;g.lineWidth=1;
for(r=10;r<rg;r+=10){g.strokeRect(Math.round(cx-r*S)+0.5,Math.round(cy-r*S)+0.5,Math.round(r*S*2),Math.round(r*S*2));}
g.beginPath();g.moveTo(cx+0.5,cy-rg*S);g.lineTo(cx+0.5,cy+rg*S);g.moveTo(cx-rg*S,cy+0.5);g.lineTo(cx+rg*S,cy+0.5);g.stroke();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(Math.round(cx-rg*S)+0.5,Math.round(cy-rg*S)+0.5,Math.round(rg*S*2),Math.round(rg*S*2));
var nr=Number(d.near)||0;if(nr){g.strokeStyle=C.amber;g.globalAlpha=0.55;g.lineWidth=1;if(g.setLineDash)g.setLineDash([4,4]);g.strokeRect(Math.round(cx-nr*S)+0.5,Math.round(cy-nr*S)+0.5,Math.round(nr*S*2),Math.round(nr*S*2));if(g.setLineDash)g.setLineDash([]);g.globalAlpha=1;}
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';g.fillText('N',cx,cy-rg*S-6);g.fillText('S',cx,cy+rg*S+13);
g.textAlign='left';for(r=10;r<=rg;r+=10)g.fillText(String(r),cx+r*S-(r==rg?16:14),cy+11);
// the others: a diamond that answers, a ring that does not
for(i=0;i<cs.length;i++){var c=cs[i],x=cx+Math.max(-rg,Math.min(rg,Number(c.dx)||0))*S,y=cy-Math.max(-rg,Math.min(rg,Number(c.dy)||0))*S,col=tfCol(c),v=dirv(c.heading);
if(v){g.strokeStyle=col;g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+v[0]*16,y-v[1]*16);g.stroke();}
if(c.bare){g.strokeStyle=col;g.lineWidth=2;g.fillStyle=C.bg;g.beginPath();g.arc(x,y,5,0,Math.PI*2);g.fill();g.stroke();label('UNIDENTIFIED',x+10,y+4,col);}
else{g.fillStyle=c.level?col:C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.moveTo(x,y-7);g.lineTo(x+7,y);g.lineTo(x,y+7);g.lineTo(x-7,y);g.closePath();g.fill();g.stroke();
label(String(c.name||'').toUpperCase()+' '+tfRel(c),x+11,y+4,col,c.level>0);}}
// her
var hv=dirv(d.heading);if(hv)dart(g,cx,cy,hv,8,C.hot);else{g.fillStyle=C.hot;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();}
if(!d.xpdr){g.font='12px '+FONT;g.fillStyle='#050d12';g.fillRect(cx-78,cy+rg*S*0.5-12,156,17);g.fillStyle=C.amber;g.textAlign='center';g.fillText('NO TRANSPONDER FITTED',cx,cy+rg*S*0.5);}
}
// ---- diving: the board of a diving hull (hull/DIVE) and the personal submersible (submersible/DIVE)
var DVZ=['the shelf','open water','the deep','the abyss'];
function dvZone(name){var i;for(i=0;i<DVZ.length;i++)if(DVZ[i]==name)return i;return -1;}
function dvIn(z){return z=='the shelf'?'ON THE SHELF':'IN '+up(z);}
function dvN(n){n=Number(n)||0;return num(n,n%1?1:0);}
function dvOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}
// a narrow window sets tighter words (the dvs rules in the style sheet)
function dvSlim(id){var e=$(id),slim=e.clientWidth<720;e.className='pg'+(slim?' dvs':'');return slim;}
// what stops her, in a box of its own, over the other notices; as much of both as leaves the section sec inside its
// column, after the note under the keys (its id in note) has gone to make room
function dvBoard(pre,rb,ws,sec,note){
var rf=$(pre+'ref'),id=pre+'warns',cnt=pre+'wn',n=ws.length,total=rb?1:0,i,over=function(){return sec.scrollHeight>sec.clientHeight+1;};
function put(k,tight){if(k>0)asWarns(id,cnt,ws,k,tight);else $(id).innerHTML=rb?'':'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';$(cnt).innerHTML=total?String(total):'';}
for(i=0;i<ws.length;i++)if(ws[i][1]!=C.green)total++;
rf.innerHTML=rb;put(n,0);
if(note&&over())$(note).innerHTML='';
if(n&&over())put(n,1);
while(n>1&&over()){n--;put(n,1);}
if(rb&&over())put(0,1);
// still too much: the box keeps as many whole lines as fit, and its title the rest
if(rb&&over()&&rf.firstChild){var bx=rf.firstChild,keep=bx.clientHeight-10-(sec.scrollHeight-sec.clientHeight);bx.style.paddingBottom='0';bx.style.maxHeight=(14+Math.max(1,Math.floor((keep-14)/15))*15)+'px';}
}
// the sea in section from the surface to the abyss: o.zone the water she lies in or over (-1 not known), o.rating the
// deepest zone her hull is built for, o.at surface, dived, bottom or docked, o.bad too deep, o.boat sub or pod
function dvColumn(box,cv,o){
var g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,pt=36,pb=5,bh=(H-pt-pb)/4,i,x,y,zi=o.zone,ri=o.rating,gx=Math.round(W*0.7),names=['THE SHELF','OPEN WATER','THE DEEP','THE ABYSS'],shade=['#0d2a36','#0a202a','#07161e','#050e14'];
function Y(n){return Math.round(pt+n*bh);}
function tag(text,xr,yb,col){g.font='10px '+FONT;g.textAlign='right';var w=g.measureText(text).width;g.fillStyle=C.bg;g.fillRect(xr-w-3,yb-10,w+6,13);g.fillStyle=col;g.fillText(text,xr,yb);}
// the zones: water down to the seabed here, the ground under it, and red across what her hull is not built for
for(i=0;i<4;i++){var wet=zi<0||i<=zi,y0=Y(i),y1=Y(i+1);
g.fillStyle=wet?shade[i]:'#06090b';g.fillRect(0,y0,W,y1-y0);
g.save();g.beginPath();g.rect(0,y0,W,y1-y0);g.clip();
if(!wet){g.strokeStyle=C.grid;g.lineWidth=1;for(x=-(y1-y0);x<W;x+=9){g.beginPath();g.moveTo(x,y1);g.lineTo(x+(y1-y0),y0);g.stroke();}}
if(i>ri){g.strokeStyle='rgba(255,93,74,0.2)';g.lineWidth=2;for(x=-(y1-y0);x<W;x+=14){g.beginPath();g.moveTo(x,y0);g.lineTo(x+(y1-y0),y1);g.stroke();}}
g.restore();
if(i>0){g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.moveTo(0,y0+0.5);g.lineTo(W,y0+0.5);g.stroke();}
g.font=(i==zi?'bold ':'')+'11px '+FONT;g.textAlign='left';g.fillStyle=i>ri?'#c9685b':i==zi?C.hot:wet?C.dim:C.mid;g.fillText(names[i],9,y0+16);
if(i>ri&&bh>=44){g.font='10px '+FONT;g.fillText(o.beyond,9,y0+29);}}
// the surface
y=Y(0);g.strokeStyle=o.at=='surface'?C.hot:C.fg;g.lineWidth=1.5;g.beginPath();for(x=0;x<=W;x+=2){if(x==0)g.moveTo(x,y+Math.sin(x/5)*2);else g.lineTo(x,y+Math.sin(x/5)*2);}g.stroke();
g.font='11px '+FONT;g.textAlign='left';g.fillStyle=o.at=='surface'?C.hot:C.dim;g.fillText('SURFACE',9,y-10);
// the seabed here, and the mark of her rating over it
if(zi>=0){y=Y(zi+1);g.strokeStyle=C.stub;g.lineWidth=2;g.beginPath();g.moveTo(0,y);g.lineTo(W,y);g.stroke();
if(zi<3){g.font='10px '+FONT;g.textAlign='right';g.fillStyle=C.stub;g.fillText('SEABED',W-7,y+13);}}
if(ri>=0&&ri<3){y=Y(ri+1);g.strokeStyle=C.green;g.lineWidth=2;if(g.setLineDash)g.setLineDash([8,5]);g.beginPath();g.moveTo(0,y);g.lineTo(W,y);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.font='10px '+FONT;g.textAlign='left';var rw=g.measureText('RATED').width;g.fillStyle=C.bg;g.fillRect(6,y-15,rw+6,13);g.fillStyle=C.green;g.fillText('RATED',9,y-5);}
// her: on the surface with a line down to what lies under her, in the zone she is dived in, or on the bottom
var band=zi<0?0:zi,cy=o.at=='surface'?Y(0)-4:o.at=='bottom'?Y(band+1)-11:Y(band)+Math.round(bh*0.56),col=o.bad||o.at=='bottom'?C.red:C.hot,s=W<220?0.8:1;
if(o.at=='surface'&&zi>=0){y=Y(zi+1)-3;g.strokeStyle=col;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,4]);g.beginPath();g.moveTo(gx+0.5,cy+12);g.lineTo(gx+0.5,y-7);g.stroke();if(g.setLineDash)g.setLineDash([]);
g.fillStyle=col;g.beginPath();g.moveTo(gx+0.5,y);g.lineTo(gx-4,y-8);g.lineTo(gx+5,y-8);g.closePath();g.fill();tag(o.bad?'TOO DEEP':o.under,gx-9,y-3,col);}
if(o.at=='surface'&&zi<0&&o.none){g.font='10px '+FONT;var nt=g.measureText(o.none[0]).width<W-16?o.none[0]:o.none[1],nw=g.measureText(nt).width;y=Y(1)+Math.round(bh*0.6)+4;
g.fillStyle=C.bg;g.fillRect(Math.round(W/2-nw/2)-5,y-11,nw+10,15);g.textAlign='center';g.fillStyle=C.dim;g.fillText(nt,W/2,y);}
if(o.at=='docked'){g.strokeStyle=C.amber;g.lineWidth=2;g.beginPath();g.moveTo(gx-27*s,cy+13*s);g.lineTo(gx-27*s,cy-15*s);g.lineTo(gx+27*s,cy-15*s);g.lineTo(gx+27*s,cy+13*s);g.stroke();
g.font='10px '+FONT;g.textAlign='center';g.fillStyle=C.amber;g.fillText('BAY',gx,cy-19*s);}
g.save();g.translate(gx,cy);if(o.at=='bottom')g.rotate(0.16);g.scale(s,s);g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=3;
if(o.boat=='pod'){g.beginPath();g.moveTo(-15,0);g.bezierCurveTo(-15,-12,13,-12,18,0);g.bezierCurveTo(13,12,-15,12,-15,0);g.closePath();g.stroke();g.fill();
g.fillRect(-22,-7,5,14);g.fillStyle=C.bg;g.beginPath();g.arc(9,-1,4.5,0,Math.PI*2);g.fill();}
else{g.beginPath();g.moveTo(-30,0);g.quadraticCurveTo(-24,-8,-8,-8);g.lineTo(14,-8);g.quadraticCurveTo(28,-7,32,0);g.quadraticCurveTo(28,7,14,8);g.lineTo(-8,8);g.quadraticCurveTo(-24,8,-30,0);g.closePath();g.stroke();g.fill();
g.fillRect(-3,-15,12,8);g.fillRect(4,-21,2,7);g.beginPath();g.moveTo(-26,0);g.lineTo(-36,-7);g.lineTo(-36,7);g.closePath();g.fill();}
g.restore();
}
// ---- DIVE (hull)
function dvHull(d){
var h='',i,slim=dvSlim('p_hull_DIVE'),cs=d.controls||[],dived=!!d.dived,lost=!!d.lost_trim,why=d.refusal?String(d.refusal):'',zi=dvZone(d.zone),ri=dvZone(d.rating);
// her state, large
var a=$('dv_state'),ac,al,ar;
if(lost){ac='red';al='LOST TRIM';ar='ON THE BOTTOM';}
else if(dived){al='DIVED';ac=why?'red':'lit';ar=why?'CANNOT SURFACE':d.zone?dvIn(d.zone):'';}
else{al='SURFACED';ac=why?'amber':'green';ar=why?'CANNOT DIVE':'READY TO DIVE';}
a.className='band '+ac;a.innerHTML='<b>'+al+'</b><span>'+ar+'</span>';
// the air bank against what it takes to blow her tanks: red when it will not bring her up
var bank=Number(d.air_bank)||0,amax=Math.max(1,Number(d.air_max)||0),cost=Number(d.blow_cost)||0,lowAir=bank<cost&&(dived||amax<cost),blows=cost>0?Math.floor(bank/cost):0;
var ap=Math.max(0,Math.min(100,bank/amax*100)),mp=Math.max(0,Math.min(100,cost/amax*100));
h='<div class="bar dvb '+(lowAir?'low':'ok')+'"><i style="width:'+ap+'%"></i><b style="left:'+mp+'%"></b></div>';
h+='<div class="sx"><span class="'+(lowAir?'bad':'dim')+'" style="'+(mp>50?'right:'+(100-mp)+'%':'left:'+mp+'%')+'">'+(slim?'TO BLOW':'TO BLOW HER TANKS')+'</span></div>';
var left=cell(lowAir?'SHORT BY':slim?'IN HAND':'SURFACINGS IN HAND',lowAir?dvN(cost-bank)+(slim?'':' <small>air</small>'):String(blows),lowAir?'bad':blows<2?'amb':'ok',slim?'even':'wide');
h+='<div class="g">'+cell('BANK',dvN(bank)+' <small>/ '+dvN(amax)+'</small>',lowAir?'bad':'',slim?'wide':'odd')+cell(slim?'TO BLOW':'TO SURFACE',dvN(cost),'',slim?'odd':'even')+left+'</div>';
$('dv_air').innerHTML=h;
$('dv_an').innerHTML=lowAir?'TOO LOW TO SURFACE':bank>=amax?'FULL':dived?(d.powered?'REFILLING':'NOT REFILLING'):'FILLS AS SHE DIVES';
// her ballast tanks against her tiles of hull
var bal=Number(d.ballast)||0,tiles=Number(d.tiles)||0,trimmed=tiles>0&&bal>=tiles,unit=slim?'':' <small>tiles</small>';
h='<div class="bar dvb '+(trimmed?'ok':'low')+'"><i style="width:'+(tiles>0?Math.min(100,bal/tiles*100):0)+'%"></i></div>';
h+='<div class="g" style="margin-top:-5px">'+cell('TANKS',dvN(bal)+unit,trimmed?'':'bad','odd')+cell('HULL',dvN(tiles)+unit,'','even');
h+=cell(trimmed?'TRIM':'SHORT BY',trimmed?'TRIMMED':dvN(tiles-bal)+' <small>tiles</small>',trimmed?'ok':'bad','wide')+'</div>';
$('dv_trim').innerHTML=h;$('dv_bn').innerHTML=trimmed?'':'NOT TRIMMED';
// the bilge, with the most she may carry down and the mark where she loses her trim
var fill=Math.max(0,Math.min(1,Number(d.fill)||0)),df=Number(d.dive_fill)||0,ff=Number(d.founder_fill)||0,holes=Number(d.holes)||0,wet=df>0&&fill>=df,heavy=ff>0&&fill>=ff;
h='<div class="bar dvb'+(heavy?' low':wet?' amb':'')+'"><i style="width:'+pct(fill)+'%"></i>'+(df>0?'<b class="g2" style="left:'+df*100+'%"></b>':'')+(ff>0?'<b style="left:'+ff*100+'%;background:#ff5d4a"></b>':'')+'</div>';
h+='<div class="sx">'+(df>0?'<span class="ok" style="left:'+df*100+'%;margin-left:3px">'+(slim?'DIVE':'TO DIVE')+'</span>':'')+(ff>0?'<span class="bad" style="right:'+(100-ff*100)+'%;margin-right:3px">LOSES TRIM</span>':'')+'</div>';
h+='<div class="g">'+cell('WATER',pct(fill)+' <small>%</small>',heavy?'bad':wet?'amb':'','odd')+cell('HOLES',String(holes),holes?'bad':'ok','even');
h+=lost?cell('TO RAISE HER','PATCH, PUMP','bad','wide'):dived?cell('HER TRIM',heavy?'LOSING IT':'HOLDING',heavy?'bad':'ok','wide'):cell('TO DIVE',holes?'PATCH HER':wet?'PUMP HER OUT':'DRY ENOUGH',holes||wet?'bad':'ok','wide');
$('dv_bilge').innerHTML=h+'</div>';$('dv_fn').innerHTML=pct(fill)+' %';
// the air in her sealed compartments, the lowest first; on the surface whether she is sealed
var rs=(d.rooms||[]).slice(0),rmax=Math.max(1,Number(d.room_max)||0);h='';
if(dived){rs.sort(function(p,q){return (Number(p)||0)-(Number(q)||0);});
var most=slim?8:12,show=rs.length>most?most-1:rs.length,low=0;
for(i=0;i<rs.length;i++)if((Number(rs[i])||0)<rmax/3)low++;
for(i=0;i<show;i++){var v=Number(rs[i])||0;h+='<div class="'+(v<rmax/3?'bad':v<rmax*2/3?'amb':'')+'" title="'+dvN(v)+' of '+dvN(rmax)+' breaths"><i style="width:'+Math.max(0,Math.min(100,v/rmax*100))+'%"></i><span>'+num(v)+'</span></div>';}
if(show<rs.length)h+='<div class="more"><span>+'+(rs.length-show)+'</span></div>';
h=rs.length?'<div class="dvrm">'+h+'</div><div class="gr" style="margin-bottom:2px"><span class="k">'+(slim?'BREATHS':'BREATHS, LOWEST FIRST')+'</span><span class="k">FULL AT '+dvN(rmax)+'</span></div>':'<div class="txt bad" style="padding:0 2px 3px 2px">No sealed compartment holds air.</div>';
$('dv_rn').innerHTML=rs.length?(low?low+' LOW':rs.length+' SEALED'):'NONE';}
else{h='<div class="g">'+cell(slim?'HULL':'HER HULL',d.unsealed?'OPEN AT '+esc(d.unsealed):'SEALED',d.unsealed?'bad':'ok','wide')+'</div>'+(slim?'':'<div class="k" style="padding:0 2px 3px 2px">THEIR AIR IS READ WHEN SHE IS DIVED</div>');
$('dv_rn').innerHTML=d.unsealed?'NOT SEALED':'';}
// the deep plating that rates her for the deep: a section of its own, or a line under the compartments in a narrow window
var pl=Number(d.plates)||0,pn=Math.max(1,Number(d.plates_needed)||0);
if(slim)h+='<div class="g">'+cell('DEEP PLATING',d.deep_rated?'FITTED':pl+' <small>/ '+pn+'</small>',d.deep_rated?'ok':'','wide')+'</div>';
$('dv_rooms').innerHTML=h;$('dv_psec').style.display=slim?'none':'';
if(d.deep_rated)h='<div class="g">'+cell('RATED FOR',up(d.rating),'ok','wide')+'</div>';
else h='<div class="gr"><span class="k">'+(slim?'PLATING':'DEEP PLATING')+'</span><span class="v">'+pl+' <small>/ '+pn+(pn==1?' sheet':' sheets')+'</small></span></div><div class="bar dvb"><i style="width:'+Math.min(100,pl/pn*100)+'%"></i></div><div class="g" style="margin-top:-5px">'+cell('RATED FOR',up(d.rating),'','wide')+'</div>';
$('dv_plate').innerHTML=h;$('dv_pn').innerHTML=d.deep_rated?'DEEP RATED':(pn-pl)+' TO THE DEEP';
// the station, and the key that dives or surfaces her
$('dv_lamps').innerHTML=lampH('STATION',d.station?'lit':'red')+lampH(d.powered?'POWERED':'NO POWER',d.powered?'green':d.station?'amber':'')+(slim?'':lampH('AIR REFILL',dived&&d.powered?'green':''));
h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),sub=c=='Dive'?'flood her ballast tanks':c=='Surface'?'blow her tanks: '+dvN(cost)+' air':'';
h+='<button id="dvk'+i+'" class="wide tall dvkey'+(why?' stop':'')+'" onclick="dvOrd('+i+')" title="'+esc(c)+'">'+up(c)+(sub?'<small>'+sub+'</small>':'')+'</button>';}
$('dv_ctl').innerHTML=h;$('dv_sn').innerHTML=cs.length?'AT THE BOARD':'READ ONLY';
$('dv_note').innerHTML=cs.length?'':'<div class="watch">READ ONLY - '+(d.station?'dive and surface her at the diving station.':'she has no diving station to dive her from.')+'</div>';
// what stops her, then whatever else the board has to say
var rb='',ws=[];
if(lost)rb='<div class="dvref red"><b>LOST TRIM</b>'+esc(why||'She is too heavy with water to hold her trim. Patch and pump her out to raise her.')+'</div>';
else if(why)rb='<div class="dvref'+(dived?' red':'')+'" title="'+esc(why)+'"><b>'+(dived?'CANNOT SURFACE':'CANNOT DIVE')+'</b>'+esc(why)+'</div>';
if(d.too_deep&&!/deeper than her hull/.test(why))ws.push(['The water '+(dived||lost?'here':'under her')+' is deeper than her hull is built for.',C.red,0,'TOO DEEP FOR HER']);
if(holes&&!lost&&!/hole/.test(why))ws.push([holes+(holes==1?' hole':' holes')+' in her hull.',C.red,0,holes+(holes==1?' HOLE':' HOLES')]);
if(d.unsealed&&!/not sealed/.test(why))ws.push(['Her hull is not sealed at '+d.unsealed+'.',C.amber,0,'OPEN AT '+d.unsealed]);
if(!d.station&&!/no diving station/.test(why))ws.push(['She has no diving station.',C.amber,0,'NO DIVING STATION']);
if(dived&&d.station&&!d.powered&&bank<amax)ws.push(['The diving station has no power: her air bank does not refill under water.',C.amber,0,'BANK NOT REFILLING']);
if(!rb&&!ws.length)ws.push([dived?'She can surface: her bank holds the air to blow her tanks.':'She is ready to dive.',C.green,0,dived?'READY TO SURFACE':'READY TO DIVE']);
dvBoard('dv_',rb,ws,$('dv_osec'));
// the column last, once its box has its height
$('dv_rt').innerHTML=d.rating?'RATED: '+up(d.rating):'';
dvColumn($('dv_colbox'),$('dv_col'),{zone:zi,rating:ri,at:lost?'bottom':dived?'dived':'surface',bad:!!d.too_deep,boat:'sub',under:'UNDER HER',beyond:'BEYOND HER HULL',none:['NO OPEN WATER UNDER HER','NO SEA BELOW']});
}
// ---- DIVE (submersible)
function sbOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='submersible'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}
// the last ping as tiles to the echo north, east, south and west, 0 for open water, or null when it never pinged.
// A ping that met open water all round may come as a plain list of the four words.
function sbSonar(s){
var out=[],i,v;if(!s||typeof s!='object')return null;
if(s instanceof Array){if(!s.length)return null;return [0,0,0,0];}
for(i=0;i<4;i++){v=s[CARD[i]];out.push(known(v)&&Number(v)>0?Number(v):0);}
return out;
}
// the sonar rose, north up: a beam each way out to the rock it met, or to the rim over open water
function sbRose(d,sn){
var cv=$('sbm_rose'),g=canvasIn($('sbm_rosebox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(24,Math.min(W/2-20,H/2-18)),range=Math.max(1,Number(d.sonar_range)||0),S=r/range,i,p,q,ls=['N','E','S','W'],rad=Math.PI/180;
function pt(deg,far){var t=deg*rad;return [cx+Math.sin(t)*far,cy-Math.cos(t)*far];}
function seg(m,n){g.beginPath();g.moveTo(m[0],m[1]);g.lineTo(n[0],n[1]);g.stroke();}
function wedge(deg,r0,r1,half){g.beginPath();g.arc(cx,cy,r1,(deg-half-90)*rad,(deg+half-90)*rad);g.arc(cx,cy,r0,(deg+half-90)*rad,(deg-half-90)*rad,true);g.closePath();}
// beside a beam, clear of it: text for the beam at deg, far out along it and off pixels to its side
function beside(text,deg,far,off,col,font){p=pt(deg,far);g.font=font;g.fillStyle=col;if(deg%180==0){g.textAlign='left';g.fillText(text,p[0]+off,p[1]+4);}else{g.textAlign='center';g.fillText(text,p[0],p[1]-off);}}
g.strokeStyle=C.grid;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r/2,0,Math.PI*2);g.stroke();
g.strokeStyle=C.ring;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?8:i%45==0?6:3)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<4;i++){p=pt(i*90,r+10);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='left';
p=pt(45,r/2);g.fillText(dvN(range/2),p[0]+4,p[1]-3);p=pt(45,r);g.fillText(dvN(range),p[0]+4,p[1]-3);
if(sn)for(i=0;i<4;i++){var e=sn[i],deg=i*90,re=e>0?Math.min(r,e*S):r,near=e>0&&e<=3,col=e>0?(near?C.red:C.amber):C.fg;
g.globalAlpha=0.16;g.fillStyle=C.fg;wedge(deg,0,re,9);g.fill();g.globalAlpha=1;
g.strokeStyle=C.mid;g.lineWidth=1;seg(pt(deg,0),pt(deg,re));
if(e>0){var half=Math.max(16,Math.min(60,Math.asin(Math.min(1,7/re))/rad)),wide=Math.sin(half*rad)*re;
if(re<r-2){g.fillStyle=near?'#1d0b09':'#1f1a0a';wedge(deg,re,r-1,half);g.fill();}
g.strokeStyle=col;g.lineWidth=4;g.beginPath();g.arc(cx,cy,re,(deg-half-90)*rad,(deg+half-90)*rad);g.stroke();
beside(String(e),deg,re,wide+7,col,'bold 12px '+FONT);}
else{p=pt(deg,r-3);q=pt(deg,r-13);var sx=Math.cos(deg*rad)*5,sy=Math.sin(deg*rad)*5;g.fillStyle=C.fg;g.beginPath();g.moveTo(p[0],p[1]);g.lineTo(q[0]+sx,q[1]+sy);g.lineTo(q[0]-sx,q[1]-sy);g.closePath();g.fill();
if(r>=70)beside('OPEN',deg,r-13,10,C.dim,'10px '+FONT);}}
// her, in the middle
g.fillStyle=C.bg;g.strokeStyle=sn?C.hot:C.dim;g.lineWidth=2;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=sn?C.hot:C.dim;g.beginPath();g.arc(cx,cy,2,0,Math.PI*2);g.fill();
if(!sn){g.font='11px '+FONT;g.textAlign='center';g.fillStyle=C.dim;g.fillText('NO PING YET',cx,cy+r/2+16);}
}
function sbDive(d){
var h='',i,slim=dvSlim('p_submersible_DIVE'),cs=d.controls||[],st=String(d.state||'surface'),under=st=='submerged',dock=st=='docked',why=d.dive_refusal?String(d.dive_refusal):'';
var bat=Number(d.battery)||0,hl=Number(d.hull)||0,fl=Number(d.flask)||0,foul=!d.breathable,sn=sbSonar(d.sonar),range=Number(d.sonar_range)||0,cr=d.crew||[];
// where she is, large
var e=$('sbm_state');e.className='an '+(d.busy||dock?'amber':under?(d.too_deep?'red':'cyan'):'green');
e.innerHTML=(d.busy?'CHANGING DEPTH':dock?'IN '+up(d.docked_in||'a bay'):under?(d.zone?dvIn(d.zone):'UNDER WATER'):'AFLOAT')+'<b>'+(dock?'DOCKED':under?'SUBMERGED':'SURFACE')+'</b>';
// the seats, the pilot's marked
var seats=Math.max(Number(d.seats)||0,cr.length),pilot=false;
for(i=0;i<seats;i++){var m=cr[i];
if(!m){h+='<div class="cw vno"><span class="vd"></span><span class="cm dim">EMPTY SEAT</span></div>';continue;}
if(m.pilot)pilot=true;
h+='<div class="cw sbc'+(m.awake?(m.pilot?' key':''):' vdn')+'"><span class="vd '+(m.awake?'g':'r')+'"></span><span class="cm" title="'+esc(m.name)+'">'+up(m.name)+'</span><span class="cs '+(m.awake?(m.pilot?'':'dim'):'bad')+'">'+(m.awake?(m.pilot?'PILOT':'ABOARD'):(m.pilot?'PILOT, OUT':'OUT COLD'))+'</span></div>';}
$('sbm_crew').innerHTML=h;$('sbm_cn').innerHTML=cr.length+' OF '+seats;
// the last ping, in figures under the rose
h='';
for(i=0;i<4;i++){var t=sn?sn[i]:0;h+='<div class="ft'+(i?' r':'')+'"><span class="k">'+(slim?CARD[i].charAt(0).toUpperCase():CARD[i].toUpperCase())+'</span>'+(!sn?'<b class="dim sbo">- -</b>':t>0?'<b class="'+(t<=3?'bad':'amb')+'">'+dvN(t)+'</b>':'<b class="ok sbo">OPEN</b>')+'</div>';}
$('sbm_echo').innerHTML=h;
$('sbm_sn').innerHTML=!sn?'NO PING YET':(under?'':'LAST PING &middot; ')+'RANGE '+dvN(range)+(slim&&!under?'':' TILES');
// the cabin air and the lamps
var o2=Number(d.oxygen)||0,fresh=Math.max(1,Number(d.oxygen_fresh)||0);
h=bar('OXYGEN',o2/fresh,num(o2,1)+' <small>/ '+dvN(fresh)+' kPa</small>');
h+='<div class="g" style="margin-top:-5px">'+cell('CO2',num(d.co2,1)+' <small>kPa</small>','','odd')+cell(slim?'TEMP':'CABIN',num(d.cabin_temp,1)+' <small>&deg;C</small>','','even')+'</div>';
$('sbm_air').innerHTML=h;$('sbm_an').innerHTML=foul?'FOUL':'BREATHABLE';
$('sbm_lamps').innerHTML=lampH(foul?'AIR FOUL':'AIR GOOD',foul?'red':'green')+lampH(d.lamps?'LAMPS LIT':'LAMPS OUT',d.lamps?'lit':'');
// battery, hull and flask: the battery warns under a fifth, the hull is rated a zone shallower under half
$('sbm_gauges').innerHTML=bar('BATTERY',bat,pct(bat)+' <small>%</small>',[[0.2,0]],0.2)+bar('HULL',hl,pct(hl)+' <small>%</small>',[[0.5,0]],0.5)+bar('OXYGEN FLASK',fl,pct(fl)+' <small>%</small>',null,0.1);
$('sbm_gn').innerHTML=bat<=0?'BATTERY FLAT':'';
// the keys this seat has
var mine=false;h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),big=/^(Dive|Surface|Dock|Launch)$/.test(c);if(big)mine=true;
h+='<button id="sbmk'+i+'" class="'+(big?'stop':c=='Lamps off'?'on':'')+(cs.length%2&&i==cs.length-1?' wide':'')+'" onclick="sbOrd('+i+')" title="'+esc(c)+'">'+esc(c)+'</button>';}
$('sbm_ctl').innerHTML=h;$('sbm_who').innerHTML=!cs.length?(d.busy?'BUSY':'WATCHING'):mine?'PILOT':'CREW';
$('sbm_note').innerHTML=cs.length?(mine?'':'<div class="watch">The pilot dives, surfaces, docks and launches her.</div>'):'<div class="watch">'+(d.busy?'She is changing depth: the keys come back when she is there.':'No key is to hand just now.')+'</div>';
// what stops a dive, then the notices
var rb='',ws=[];
if(why&&!dock)rb='<div class="dvref" title="'+esc(why)+'"><b>CANNOT DIVE</b>'+esc(why)+'</div>';
if(foul)ws.push(['The cabin air is foul.',C.red,1,'AIR FOUL']);
if(d.too_deep)ws.push(['The water here is deeper than the hull is rated for.',C.red,0,'TOO DEEP']);
if(bat<=0){if(!/battery is flat/.test(why)||dock)ws.push(['The battery is flat. Find a charger.',C.red,0,'BATTERY FLAT']);}
else if(bat<0.2)ws.push(['The battery is low.',C.amber,0,'BATTERY LOW']);
if(hl<0.5)ws.push(['The hull is battered: it is rated for '+String(d.rating||'less')+' until it is mended.',C.amber,0,'HULL BATTERED']);
if(fl<=0)ws.push(['The oxygen flask is empty.',C.amber,0,'FLASK EMPTY']);
if(cr.length&&!pilot)ws.push(['Nobody has the pilot\'s seat.',C.amber,0,'NO PILOT']);
if(d.bay_near)ws.push(['A docking bay is close: '+d.bay_near+'.',C.green,0,'BAY CLOSE']);
if(d.busy)ws.push(['She is changing depth.',C.fg,0,'CHANGING DEPTH']);
dvBoard('sbm_',rb,ws,$('sbm_osec'),'sbm_note');
// the canvases last, once their boxes have their size
$('sbm_rt').innerHTML=d.rating?'RATED: '+up(d.rating):'';
dvColumn($('sbm_colbox'),$('sbm_col'),{zone:dvZone(d.zone),rating:dvZone(d.rating),at:dock?'docked':under?'dived':'surface',bad:!!d.too_deep,boat:'pod',under:'UNDER HER',beyond:'BEYOND THE HULL',none:['HER DEPTH READS WHEN SHE IS DOWN','READS WHEN DOWN']});
sbRose(d,sn);
}
// ---- an airship (kind airship): HELM and GAS
function asOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='airship'&&R.page=='HELM'&&i>=0&&i<cs.length)go('control',cs[i]);}
function asTel(n){asOrd(hasCtl(TEL[n]));}
// the order a key gives at her helm: the telegraph and the turns of a ship's helm, nothing else
function asKey(k){return k==65?null:helmOrder(k);}
function asKeyOf(text){var ks=[[87,'W'],[83,'S'],[81,'Q'],[69,'E']],i;for(i=0;i<ks.length;i++)if(helmOrder(ks[i][0])==text)return ks[i][1];return '';}
function asN(n){n=Number(n)||0;return num(n,n%1?1:0);}
// a narrow window sets tighter words (the ass rules in the style sheet)
function asSlim(page){var e=$('p_airship_'+page),slim=e.clientWidth<720;e.className='pg'+(slim?' ass':'');return slim;}
// lift as a bar against the mark of her load: green with lift to spare, red under her load, flashing when she falls
function asLift(id,cnt,lift,load,landed,more){
var full=Math.max(lift,load)*1.15||1,low=lift<load,fall=!landed&&lift*2<load,m=lift-load,lp=Math.max(0,Math.min(100,lift/full*100)),mp=Math.max(0,Math.min(100,load/full*100));
var h='<div class="bar aslb'+(low?' low':'')+(fall?' fall':'')+'"><i style="width:'+lp+'%"></i><b style="left:'+mp+'%"></b></div>';
h+='<div class="sx"><span class="dim" style="'+(mp>30?'right:'+(100-mp)+'%;margin-right:-12px':'left:'+mp+'%')+'">LOAD</span></div>';
h+='<div class="g">'+cell('LIFT',asN(lift),low?'bad':'','odd')+cell('LOAD',asN(load),'','even');
h+=cell(m<0?'SHORT BY':'TO SPARE',asN(Math.abs(m))+(load>0?' <small>'+Math.round(Math.abs(m)/load*100)+' %</small>':''),m<0?'bad':m<load*0.1?'amb':'ok','wide')+(more||'')+'</div>';
$(id).innerHTML=h;
$(cnt).innerHTML=fall?'FALLING':low&&!landed?'SINKING':low?'SHORT':'';
}
// the first n of the warnings, the rest counted; a third entry sets one in strong red, tight keeps each to one line, in the short words of a fourth entry when it has them
function asWarns(id,cnt,ws,n,tight){
var i,h='',show=ws.length>n?Math.max(1,n-1):ws.length;
$(cnt).innerHTML=ws.length?String(ws.length):'';
for(i=0;i<show;i++)h+='<div class="w'+(tight?'':' wr')+(ws[i][2]?' asf':'')+'" style="color:'+ws[i][1]+';border-left-color:'+ws[i][1]+'" title="'+esc(ws[i][0])+'">'+esc(tight&&ws[i][3]?ws[i][3]:ws[i][0])+'</div>';
if(show<ws.length)h+='<div class="w dim" style="border-left-color:#1c4a55">+ '+(ws.length-show)+' MORE</div>';
$(id).innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}
// as many warnings as leave the section sec inside its column: wrapped, else a line each, else the first of them
function asFit(id,cnt,ws,sec){var n=ws.length,over=function(){return sec.scrollHeight>sec.clientHeight+1;};asWarns(id,cnt,ws,n);if(!over())return;asWarns(id,cnt,ws,n,1);while(n>1&&over()){n--;asWarns(id,cnt,ws,n,1);}}
// her engines: each with its fuel bar while they fit, then without the bar, then a line each
function asDrives(ds,box,slim){
var i,h='',room=box.clientHeight-10,need=0,tier=0,ready=0,D,eng,shown=0,used=0;
for(i=0;i<ds.length;i++){if(ds[i].ready)ready++;need+=known(ds[i].fuel)?52:40;}
if(need>room)tier=ds.length*40<=room?1:2;
for(i=0;i<ds.length;i++){D=ds[i];eng=known(D.fuel);var one=tier==2?21:tier==1||!eng?40:52,lowf=eng&&D.fuel<0.15;
if(used+one>room-(i<ds.length-1?21:0))break;used+=one;shown++;
if(tier==2){h+='<div class="vw"><span class="vd '+(D.ready?'g':'r')+'"></span><span class="t" title="'+esc(D.name)+'">'+up(D.name)+'</span>'+(eng?'<span class="s'+(lowf?' bad':' dim')+'">'+(slim?'':'FUEL ')+pct(D.fuel)+' %</span>':'')+'<span class="p'+(D.ready?'':' dim')+'">'+num(D.push)+'</span></div>';continue;}
h+='<div class="dv"><div class="gr"><span class="dn" title="'+esc(D.name)+'">'+up(D.name)+'</span><span class="'+(D.ready?'ok':'bad')+'">'+(D.ready?'READY':'NOT READY')+'</span></div>';
h+='<div class="gr"><span class="k">'+(eng?'FUEL <span class="'+(lowf?'bad':'')+'">'+pct(D.fuel)+' %</span>':up(D.kind))+'</span><span class="k">PUSH <span class="v'+(D.ready?'':' dim')+'">'+num(D.push)+'</span></span></div>';
if(eng&&tier==0)h+='<div class="bar thin"><i style="width:'+pct(D.fuel)+'%;background:'+(lowf?C.red:C.fg)+'"></i><b style="left:15%"></b></div>';
h+='</div>';}
if(shown<ds.length)h+='<div class="vw"><span class="t dim">'+(ds.length-shown)+' more not shown</span></div>';
if(!ds.length)h='<div class="txt dim" style="padding:2px">No engine is fitted. With none to drive her she drifts at slow ahead.</div>';
box.innerHTML=h;
return ready;
}
// the compass: the airship on her heading, the heading she comes round to and the wind blowing in
function asRose(d){
var cv=$('ash_rose'),g=canvasIn($('ash_rosebox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round((H-12)/2),r=Math.max(26,Math.min(W/2-22,(H-12)/2-19)),k=r/76,i,p,q;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)*Math.max(0.6,k)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,r+11);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=BRG[d.heading],tn=d.turning?BRG[d.turning]:undefined,wf=d.wind_from?BRG[d.wind_from]:undefined,blows=wf!==undefined&&Number(d.wind)>0;
if(tn!==undefined&&hd!==undefined&&tn!=hd){var way=((tn-hd+540)%360)-180,a0=(hd-90)*Math.PI/180,a1=(tn-90)*Math.PI/180;
g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);g.beginPath();g.arc(cx,cy,r*0.55,a0,a1,way<0);g.stroke();seg(pt(tn,r*0.55),pt(tn,r-12*k));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.amber;head(tn,r-3,Math.max(6,9*k),true);}
if(hd!==undefined){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(hd,36*k),pt(hd,r-12*k));if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.hot;head(hd,r-11*k,Math.max(5,7*k),false);}
if(blows){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,r*0.55+11*k);
var off=(hd!==undefined&&(wf==hd||wf==tn))?7:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,r*0.55+12*k,Math.max(6,9*k),true);g.restore();}
// the airship: her envelope nose first, the fins at her tail
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.scale(k,k);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-33);g.bezierCurveTo(14,-24,14,12,0,30);g.bezierCurveTo(-14,12,-14,-24,0,-33);g.closePath();g.fill();
g.beginPath();g.moveTo(3,18);g.lineTo(15,24);g.lineTo(15,33);g.lineTo(2,29);g.closePath();g.fill();
g.beginPath();g.moveTo(-3,18);g.lineTo(-15,24);g.lineTo(-15,33);g.lineTo(-2,29);g.closePath();g.fill();
g.fillStyle=C.bg;g.fillRect(-3,-12,6,13);g.restore();
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=blows?C.fg:C.dim;g.fillText(blows?'WIND':'NO WIND',4,H-4);
if(tn!==undefined&&tn!=hd){g.textAlign='right';g.fillStyle=C.amber;g.fillText((W<210?'TO ':'COMING TO ')+String(d.turning).toUpperCase(),W-4,H-4);}
}
function asHelm(d){
var i,j,h='',t=Number(d.telegraph)||0,best=Number(d.best)||0,cs=d.controls||[],slim=asSlim('HELM'),landed=!!d.landed,chg=!!d.changing_level,hold=!!d.holding;
var lift=Number(d.lift)||0,load=Number(d.load)||0,sink=!landed&&lift<load,fall=!landed&&lift*2<load;
// the telegraph, full ahead at the top
for(i=3;i>=0;i--){var can=hasCtl(TEL[i])>=0,lit=i==t,no=i>best,key=asKeyOf(TEL[i]);
h+='<div id="ast'+i+'" class="tl'+(i==0?' zero last':'')+(lit?' lit':no?' no':can?'':' off')+'"'+(can&&!lit?' onclick="asTel('+i+')" title="'+esc(TEL[i])+'"':'')+'><span>'+TELW[i]+'</span><small>'+(lit?'ORDERED':no?(slim?'NONE':'NOT TO BE HAD'):key)+'</small></div>';}
$('ash_tel').innerHTML=h;
$('ash_best').innerHTML=best>0?'UP TO '+(slim?['STOP','SLOW','HALF','FULL']:TELW)[Math.min(3,best)]:'NO WAY';
// aloft or on the ground, and whether she holds her position
var iu=hasCtl('Lift off'),il=hasCtl('Land'),ih=hasCtl('Hold position'),now=chg?'CHANGING HEIGHT':'NOW';
h='<div class="tl'+(!landed?' lit'+(fall?' asr asf':sink?' asr':chg?'':' zero'):iu>=0?'':' off')+'"'+(landed&&iu>=0?' onclick="asOrd('+iu+')" title="Lift off"':'')+'><span>ALOFT</span><small>'+(!landed?(fall?'FALLING':sink?'SINKING':now):iu>=0?'LIFT OFF':'')+'</small></div>';
h+='<div class="tl'+(landed?' lit'+(chg?'':' asc'):il>=0?'':' off')+'"'+(!landed&&il>=0?' onclick="asOrd('+il+')" title="Land"':'')+'><span>LANDED</span><small>'+(landed?now:il>=0?'LAND':'')+'</small></div>';
h+='<div class="tl last'+(hold?' lit':ih>=0?'':' off')+'"'+(!hold&&ih>=0?' onclick="asOrd('+ih+')" title="Hold position"':'')+'><span>HOLDING</span><small>'+(hold?'POSITION HELD':ih>=0?'HOLD POSITION':'')+'</small></div>';
$('ash_state').innerHTML=h;
$('ash_hs').innerHTML=d.voyage?'SETTING OUT':chg?'CHANGING':landed?'ON THE GROUND':hold?'HOLDING':'';
// lift against load, the wind
asLift('ash_lift','ash_lw',lift,load,landed,'');
$('ash_hd').innerHTML=up(d.heading)+(d.turning&&d.turning!=d.heading?' &rarr; '+up(d.turning):'');
var blows=d.wind_from&&Number(d.wind)>0;
$('ash_wind').innerHTML=cell('WIND',d.wind_word?up(d.wind_word):'<small>- -</small>','','wide')+cell('FROM',blows?up(d.wind_from)+' <small>FORCE '+num(d.wind)+'</small>':'<small>- -</small>','','wide');
// a key for every order of the helm's menu that the telegraph and the height block do not show as words
var pad=$('ash_ctl'),one=pad.clientWidth<236,hdg=d.turning||d.heading;h='';
for(i=0;i<cs.length;i++){var c=String(cs[i]),step=false;for(j=0;j<4;j++)if(TEL[j]==c)step=true;if(step)continue;
var m=/^Head (north|east|south|west)$/.exec(c),k2=asKeyOf(c),on=c=='Head '+hdg,stop=/^(Cast off|Hold position|Lift off|Land)$/.test(c),q4=m&&one;
h+='<button id="ask'+i+'" class="'+(on?'on':stop?'stop':'')+(q4?' q4':one||c.length>20?' wide':'')+'" onclick="asOrd('+i+')" title="'+esc(c)+'">'+(k2&&!q4?'<u>'+k2+'</u>':'')+esc(q4?m[1].charAt(0).toUpperCase():c)+'</button>';}
$('ash_os').innerHTML=cs.length?'AT THE HELM':'';
pad.innerHTML=h||(cs.length?'':'<div class="watch">No order can be given from here just now.</div>');
$('ash_khelp').innerHTML=cs.length?(slim?'W S: the telegraph. Q E: port, starboard.':'Keys work while this window has the focus. W S or up down: the telegraph, a step at a time. Q E or left right: bring her round to port or starboard.'):'';
// what the helm has to say, as much of it as leaves the orders in sight
var ds=d.drives||[],ready=0;for(i=0;i<ds.length;i++)if(ds[i].ready)ready++;
var ws=[];
if(fall)ws.push(['FALLING: her lift is under half her load.',C.red,1,'FALLING']);
else if(sink)ws.push(['SINKING: her lift is under her load.',C.red,0,'SINKING']);
else if(landed&&lift<load)ws.push(['Her lift is under her load.',C.amber,0,'LIFT UNDER LOAD']);
if(d.voyage)ws.push(['Setting out on a voyage: nobody steers her.',C.red,0,'SETTING OUT']);
if(d.refusal)ws.push(['Refused: '+d.refusal,C.amber]);
if(!ready)ws.push([ds.length?'No engine is ready: she drifts at slow ahead.':'No engine is fitted: she drifts at slow ahead.',C.amber,0,'NO ENGINE: DRIFTS']);
if(chg)ws.push(['She is changing height.',C.fg,0,'CHANGING HEIGHT']);
var sec=$('ash_osec');
asWarns('ash_warns','ash_wn',ws,ws.length);
if(sec.scrollHeight>sec.clientHeight+1)$('ash_khelp').innerHTML='';
asFit('ash_warns','ash_wn',ws,sec);
// her engines, and the rose once its box has its size
var box=$('ash_drives');ready=asDrives(ds,box,slim);
$('ash_dn').innerHTML=ds.length?ready+' OF '+ds.length+' READY':'NONE';
asRose(d);
}
// ---- GAS
function asRank(c){return c.burnt?3:Number(c.holes)>0?2:(!c.gas||(Number(c.fill)||0)<0.35)?1:0;}
function asWhere(c){var a=Number(c.along)||0,x=Number(c.across)||0,t=[];if(a)t.push(Math.abs(a)+(a>0?' FWD':' AFT'));if(x)t.push(Math.abs(x)+(x>0?' STBD':' PORT'));return t.length?t.join(' '):'AT THE HELM';}
// her gas cells from above, bow up, each where it hangs from the helm: list holds {c: the cell, n: its number}
function asPlan(list){
var cv=$('asg_plan'),g=canvasIn($('asg_planbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,i,j,c,x0=0,x1=0,y0=0,y1=0,a0=null,a1=0,b0=0,b1=0;
for(i=0;i<list.length;i++){c=list[i].c;var ax=Number(c.across)||0,al=Number(c.along)||0;if(ax<x0)x0=ax;if(ax>x1)x1=ax;if(al<y0)y0=al;if(al>y1)y1=al;
if(a0===null){a0=a1=ax;b0=b1=al;}else{if(ax<a0)a0=ax;if(ax>a1)a1=ax;if(al<b0)b0=al;if(al>b1)b1=al;}}
var cols=x1-x0+1,rows=y1-y0+1,pt=22,S=Math.max(4,Math.min(64,Math.floor(Math.min((W-30)/cols,(H-pt-22)/rows)))),ox=Math.round((W-cols*S)/2),oy=pt+6+Math.round((H-pt-22-rows*S)/2),gap=S>=14?2:1;
function X(a){return ox+(a-x0)*S;}
function Y(a){return oy+(y1-a)*S;}
function dash(on){if(g.setLineDash)g.setLineDash(on?[3,3]:[]);}
if(!list.length){g.fillStyle=C.dim;g.textAlign='center';g.font='11px '+FONT;g.fillText('NO GAS CELL IS FITTED',W/2,H/2-S);}
else{
// her envelope around them, and which end is the bow
var ex=X(a0)-5.5,ey=Y(b1)-5.5,ew=(a1-a0+1)*S+11,eh=(b1-b0+1)*S+11,er=Math.min(ew,eh)*0.3;
g.strokeStyle=C.ring;g.lineWidth=1;dash(1);g.beginPath();g.moveTo(ex+er,ey);g.lineTo(ex+ew-er,ey);g.quadraticCurveTo(ex+ew,ey,ex+ew,ey+er);g.lineTo(ex+ew,ey+eh-er);g.quadraticCurveTo(ex+ew,ey+eh,ex+ew-er,ey+eh);g.lineTo(ex+er,ey+eh);g.quadraticCurveTo(ex,ey+eh,ex,ey+eh-er);g.lineTo(ex,ey+er);g.quadraticCurveTo(ex,ey,ex+er,ey);g.stroke();dash(0);
var bx=ex+ew/2,by=Math.max(15,ey-7);g.fillStyle=C.dim;g.font='10px '+FONT;g.textAlign='left';g.fillText('BOW',bx+1,by);g.beginPath();g.moveTo(bx-12,by-9);g.lineTo(bx-7,by);g.lineTo(bx-17,by);g.closePath();g.fill();
}
for(i=0;i<list.length;i++){c=list[i].c;
var x=X(Number(c.across)||0)+gap,y=Y(Number(c.along)||0)+gap,s=S-2*gap,f=Math.max(0,Math.min(1,Number(c.fill)||0)),hyd=c.gas=='hydrogen',hl=Number(c.holes)||0;
if(c.burnt){g.fillStyle='#1d0b09';g.fillRect(x,y,s,s);g.strokeStyle=C.red;g.lineWidth=1;dash(1);g.strokeRect(x+0.5,y+0.5,s-1,s-1);dash(0);
g.beginPath();g.moveTo(x+2,y+2);g.lineTo(x+s-2,y+s-2);g.moveTo(x+s-2,y+2);g.lineTo(x+2,y+s-2);g.stroke();}
else{g.fillStyle='#07121a';g.fillRect(x,y,s,s);
// the gas stands in it from the foot: amber for hydrogen, which burns
if(c.gas&&f>0){var fh=Math.max(1,Math.round((s-2)*f));g.globalAlpha=0.85;g.fillStyle=hyd?C.amber:C.fg;g.fillRect(x+1,y+s-1-fh,s-2,fh);g.globalAlpha=1;}
var lw=hl>0?2:1;g.strokeStyle=hl>0?C.red:!c.gas?C.dim:hyd?C.amber:C.mid;g.lineWidth=lw;dash(!c.gas&&!hl);g.strokeRect(x+lw/2,y+lw/2,s-lw,s-lw);dash(0);
if(hyd&&s>=12){var fl=Math.max(4,Math.round(s*0.3));g.fillStyle=C.amber;g.beginPath();g.moveTo(x,y);g.lineTo(x+fl,y);g.lineTo(x,y+fl);g.closePath();g.fill();}
// a red mark for each hole, up to three
var hs=Math.max(2,Math.round(s*0.14));for(j=0;j<hl&&j<3&&s>=8;j++){var px=x+s-3-(j+1)*hs-j*2;g.fillStyle=C.bg;g.fillRect(px-1,y+2,hs+2,hs+2);g.fillStyle=C.red;g.fillRect(px,y+3,hs,hs);}}
if(S>=18){g.font='bold '+(S>=30?12:10)+'px '+FONT;g.textAlign='center';g.textBaseline='middle';g.lineJoin='round';g.lineWidth=3;g.strokeStyle=C.bg;g.strokeText(String(list[i].n),x+s/2,y+s/2+1);g.fillStyle=c.burnt?C.red:C.hot;g.fillText(String(list[i].n),x+s/2,y+s/2+1);g.textBaseline='alphabetic';g.lineJoin='miter';}}
// the helm
var hx=X(0)+S/2,hy=Y(0)+S/2,hr=Math.max(4,Math.min(9,S*0.3));
g.fillStyle=C.bg;g.strokeStyle=C.hot;g.lineWidth=2;g.beginPath();g.moveTo(hx,hy-hr);g.lineTo(hx+hr,hy);g.lineTo(hx,hy+hr);g.lineTo(hx-hr,hy);g.closePath();g.fill();g.stroke();
}
function asGas(d){
var i,h='',src=d.cells||[],list=[],slim=asSlim('GAS'),read=known(d.landed),landed=!!d.landed,lift=Number(d.lift)||0,load=Number(d.load)||0,sink=!!d.sinking,fall=!!d.falling,hyd=Number(d.hydrogen)||0,burnt=0,holed=0,holes=0,c;
// numbered from the bow aft and from port to starboard, then listed worst first
for(i=0;i<src.length;i++)list.push({c:src[i],n:0});
list.sort(function(a,b){return ((Number(b.c.along)||0)-(Number(a.c.along)||0))||((Number(a.c.across)||0)-(Number(b.c.across)||0));});
for(i=0;i<list.length;i++){c=list[i].c;list[i].n=i+1;if(c.burnt)burnt++;else if(Number(c.holes)>0){holed++;holes+=Number(c.holes);}}
var worst=list.slice(0);
worst.sort(function(a,b){return (asRank(b.c)-asRank(a.c))||((Number(a.c.fill)||0)-(Number(b.c.fill)||0))||(a.n-b.n);});
var box=$('asg_cells'),room=Math.max(2,Math.floor((box.clientHeight-8)/21)),show=worst.length>room?room-1:worst.length;
for(i=0;i<show;i++){c=worst[i].c;var f=Number(c.fill)||0,hl=Number(c.holes)||0,gt=c.gas=='hydrogen'?['H2','amb']:c.gas=='helium'?['HE','']:c.gas?[String(c.gas).slice(0,2).toUpperCase(),'']:['--','dim'];
var st=c.burnt?'BURNT':hl>0?hl+(hl==1?' HOLE':' HOLES'):!c.gas?'EMPTY':'',fc=c.burnt||f<0.35?'bad':f<0.75?'amb':'ok';
h+='<div class="vw'+(c.burnt?' asd':'')+'"><span class="q asq">'+worst[i].n+'</span><span class="s asgt '+gt[1]+'">'+gt[0]+'</span><span class="t" title="'+esc(c.name)+', '+asWhere(c).toLowerCase()+(c.gas?', '+esc(c.gas):'')+', lifts '+asN(c.lift)+' of '+asN(c.max_lift)+'">'+(slim&&st?'<span class="'+(st=='EMPTY'?'dim':'bad')+'">'+st+'</span>':asWhere(c)+(slim?'':'<small>'+up(c.name)+'</small>'))+'</span>'+(st&&!slim?'<span class="s '+(st=='EMPTY'?'dim':'bad')+'">'+st+'</span>':'')+'<span class="p '+fc+'">'+pct(f)+' %</span></div>';}
if(show<worst.length)h+='<div class="vw"><span class="t dim">'+(worst.length-show)+(slim?' more, none worse':' more, none of them worse')+'</span></div>';
box.innerHTML=h||'<div class="line dim"><span>No gas cell is fitted.</span></div>';
$('asg_cn').innerHTML=list.length?'WORST FIRST':'';
// the worst of it
var a=$('asg_alert'),ac='green',al2='ALOFT',ar=slim?(lift>=load?'+':'-')+asN(Math.abs(lift-load)):lift>=load?asN(lift-load)+' to spare':'short by '+asN(load-lift);
if(!read){ac='';al2='NO READING';ar='';}
else if(fall){ac='red asf';al2='FALLING';if(!slim)ar='she will crash';}
else if(sink){ac='red';al2='SINKING';}
else if(landed){ac=lift<load?'amber':'lit';al2='LANDED';}
a.className='band '+ac;a.innerHTML='<b>'+al2+'</b><span>'+esc(ar)+'</span>';
asLift('asg_lift','asg_lw',lift,load,landed||!read,cell('CELLS',String(list.length),'','odd')+cell('TILES',num(d.tiles),'','even'));
var ws=[];
if(fall)ws.push(['FALLING: her lift is under half her load. She will crash.',C.red,1,'SHE WILL CRASH']);
else if(sink)ws.push(['SINKING: her lift is under her load.',C.red,0,'SINKING']);
else if(read&&landed&&lift<load)ws.push(['Her lift is under her load.',C.amber,0,'LIFT UNDER LOAD']);
if(burnt)ws.push([burnt+(burnt==1?' cell is':' cells are')+' burnt out.',C.red,0,burnt+(burnt==1?' CELL':' CELLS')+' BURNT']);
if(holes)ws.push([holes+(holes==1?' hole':' holes')+' open in '+holed+(holed==1?' cell.':' cells.'),C.amber,0,holes+(holes==1?' HOLE':' HOLES')+' IN '+holed+(holed==1?' CELL':' CELLS')]);
if(hyd)ws.push(['HYDROGEN in '+hyd+(hyd==1?' cell':' cells')+': it can burn.',C.amber,0,'HYDROGEN: '+hyd+(hyd==1?' CELL':' CELLS')]);
if(read&&!list.length)ws.push(['No gas cell is fitted.',C.amber]);
asFit('asg_warns','asg_wn',ws,$('asg_wsec'));
$('asg_leg').innerHTML='<span><i class="he"></i>HELIUM</span><span><i class="h2"></i>HYDROGEN, BURNS</span><span><i class="ho"></i>HOLED</span><span><i class="bu"></i>BURNT</span><span><i class="hm"></i>HELM</span>';
asPlan(list);
}
// ---- a car, truck, APC or tank (kind vehicle): DRIVE, HULL, GUN and CREW
var VSIDE=['front','back','left','right'],VSIDEW={front:'FRONT',back:'REAR',left:'LEFT',right:'RIGHT'};
var VARM=['INTACT','DAMAGED','CRITICAL','BREACHED'],VARMC=['ok','amb','bad','bad'];
var VBAND={good:['GOOD','ok'],worn:['WORN','amb'],failing:['FAILING','bad'],broken:['BROKEN','bad']};
var VCREW=[['driver','DRIVER'],['gunner','GUNNER'],['loader','LOADER'],['commander','COMMANDER']];
var VARC=['OVER THE NOSE','RIGHT FRONT','RIGHT SIDE','RIGHT REAR','OVER THE REAR','LEFT REAR','LEFT SIDE','LEFT FRONT'];
function vCtl(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='vehicle'&&(R.page=='DRIVE'||R.page=='GUN')&&i>=0&&i<cs.length)go('control',cs[i]);}
function vTurn(n){return ((Math.round(Number(n)||0)%360)+360)%360;}
function vDeg(n){n=vTurn(n);return (n<10?'00':n<100?'0':'')+n;}
function vPoint(n){return ['N','NE','E','SE','S','SW','W','NW'][Math.round(vTurn(n)/45)%8];}
function vDist(t){t=Math.max(0,Math.round(Number(t)||0));return t<1000?t+' <small>m</small>':num(t/1000,t<10000?2:1)+' <small>km</small>';}
function vEngine(s){return s=='on'?['RUNNING','green','ok']:s=='off'?['OFF','off','']:s=='broken'?['DAMAGED','red','bad']:['NONE FITTED','red','bad'];}
function vWorst(sd){var i,w=-1,s;for(i=0;i<4;i++){s=sd?sd[VSIDE[i]]:null;if(known(s)&&Number(s)>w)w=Math.min(3,Number(s));}return w;}
function vRoom(page){return $('p_vehicle_'+page).clientHeight-14;}
// a narrow window sets smaller figures (the vs rules in the style sheet)
function vSlim(page){var e=$('p_vehicle_'+page),slim=e.clientWidth<720;e.className='pg'+(slim?' vs':'');return slim;}
// a key for each control of the station; the last of an odd count, and Fire, run the full width,
// and in a narrow column every key does. Returns the rows they take.
function vKeys(id,cs,pre){
var i,h='',n=cs.length,fire=n&&cs[n-1]=='Fire'?1:0,odd=(n-fire)%2==1,one=$(id).clientWidth<236;
for(i=0;i<n;i++){var wide=one||(fire&&i==n-1)||(odd&&i==n-1-fire),cls=cs[i]=='Fire'?'now':/^(Stop the engine|Shift to )/.test(cs[i])?'stop':'';
h+='<button id="'+pre+i+'" class="'+cls+(wide?' wide':'')+'" onclick="vCtl('+i+')" title="'+esc(cs[i])+'">'+esc(cs[i])+'</button>';}
$(id).innerHTML=h;
return one?n:Math.ceil((n-fire)/2)+fire;
}
// every warning that fits room pixels: one column, two when it must, then a count of the rest
function vWarns(id,cnt,ws,room){
var e=$(id),i,h='',per=Math.max(2,Math.floor(room/27)),two=ws.length>per,most=two?per*2:per,show=ws.length>most?most-1:ws.length;
$(cnt).innerHTML=ws.length?String(ws.length):'';
for(i=0;i<show;i++){var wc=colour(ws[i][1],'#ffc040');h+='<div class="w" style="color:'+wc+';border-left-color:'+wc+'" title="'+esc(ws[i][0])+'">'+esc(ws[i][0])+'</div>';}
if(show<ws.length)h+='<div class="w dim" style="border-left-color:#1c4a55">+ '+(ws.length-show)+' MORE</div>';
e.className=two?'wg vt':'';
e.innerHTML=h||'<div class="w ok" style="border-left-color:#7be495">ALL IN ORDER</div>';
}
// the vehicle from above, nose up: o.sides, o.wheels or o.gear, o.engine, o.leaking, o.bearing
function vPlan(box,cv,o){
var g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,i,sd=o.sides||{},ws=o.wheels||null,pt=8,pb=o.legend&&W>=240?30:8;
var hh=Math.max(40,H-pt-pb-44),hw=Math.max(24,Math.min(hh*0.5,(W-72)/1.5));hh=Math.min(hh,hw*2.3);
var tw=Math.max(6,Math.round(hw*0.17)),gap=Math.max(3,Math.round(hw*0.05)),cx=Math.round(W/2),x0=Math.round(cx-hw/2),x1=x0+Math.round(hw),y0=Math.round(pt+22+(H-pt-pb-44-hh)/2),y1=y0+Math.round(hh),cy=(y0+y1)/2,at=Math.max(5,Math.round(hw*0.085)),ch=Math.round(hw*0.2);
var SC=[C.green,C.amber,C.red,C.red];
function box4(x,y,w,h2,r){g.beginPath();g.moveTo(x+r,y);g.lineTo(x+w-r,y);g.lineTo(x+w,y+r);g.lineTo(x+w,y+h2-r);g.lineTo(x+w-r,y+h2);g.lineTo(x+r,y+h2);g.lineTo(x,y+h2-r);g.lineTo(x,y+r);g.closePath();}
function dash(on){if(g.setLineDash)g.setLineDash(on?[5,4]:[]);}
function fit(text,max){return g.measureText(text).width<=max?text:'';}
function part(x,y,w,h2,band){
var col=band=='good'?C.green:band=='worn'?C.amber:band=='plain'?C.mid:C.red,q;
box4(x,y,w,h2,Math.min(3,w/3));
if(band=='broken'){g.fillStyle=C.bg;g.fill();g.strokeStyle=C.red;g.lineWidth=2;dash(1);g.stroke();dash(0);
g.lineWidth=1.5;g.beginPath();g.moveTo(x+2,y+2);g.lineTo(x+w-2,y+h2-2);g.moveTo(x+w-2,y+2);g.lineTo(x+2,y+h2-2);g.stroke();return;}
g.fillStyle=col;g.fill();g.strokeStyle=C.bg;g.lineWidth=1;
for(q=y+4;q<y+h2-2;q+=4){g.beginPath();g.moveTo(x+1,Math.round(q)+0.5);g.lineTo(x+w-1,Math.round(q)+0.5);g.stroke();}
}
// the running gear: every wheel and track where it runs (a track runs the length of its tile, a
// wheel is short), or a track a side when only the sides are known
var mid=[];
if(ws&&ws.length){var lo=null,hi=null;
for(i=0;i<ws.length;i++){var al=Number(ws[i].along)||0;if(lo===null||al<lo)lo=al;if(hi===null||al>hi)hi=al;}
var span=hi-lo,rows=Math.round(span)+1,sh=Math.max(6,Math.min(hh*0.34,(hh-4)/rows-3));
for(i=0;i<ws.length;i++){var w=ws[i],ph=/track/i.test(String(w.name))?sh:Math.min(sh,Math.max(8,tw*2)),fr=span>0?(hi-(Number(w.along)||0))/span:0.5,wy=Math.round(y0+2+fr*(hh-4-ph));
if(w.side=='left')part(x0-gap-tw,wy,tw,ph,w.band);else if(w.side=='right')part(x1+gap,wy,tw,ph,w.band);else mid.push([wy,w.band,ph]);}}
else if(o.gear){part(x0-gap-tw,y0+2,tw,hh-4,o.gear.left?'broken':'plain');part(x1+gap,y0+2,tw,hh-4,o.gear.right?'broken':'plain');}
// the hull, its nose cut at the corners
g.beginPath();g.moveTo(x0+ch,y0);g.lineTo(x1-ch,y0);g.lineTo(x1,y0+ch);g.lineTo(x1,y1);g.lineTo(x0,y1);g.lineTo(x0,y0+ch);g.closePath();g.fillStyle='#07121a';g.fill();g.strokeStyle=C.ring;g.lineWidth=1;g.stroke();
for(i=0;i<mid.length;i++)part(Math.round(cx-tw/2),mid[i][0],tw,mid[i][2],mid[i][1]);
// each side in the colour of its worst plate
function plate(side,trace){
var s=sd[side],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));
g.lineJoin='miter';g.lineCap='butt';
if(!kn){g.strokeStyle=C.ring;g.lineWidth=1;dash(1);trace();g.stroke();dash(0);return;}
g.strokeStyle=SC[s];g.lineWidth=at;trace();g.stroke();
if(s==3){g.strokeStyle=C.bg;g.lineWidth=Math.max(1,at-4);trace();g.stroke();g.strokeStyle=C.red;g.lineWidth=1;dash(1);trace();g.stroke();dash(0);}
}
var hf=at/2;
plate('front',function(){g.beginPath();g.moveTo(x0+hf,y0+ch+1);g.lineTo(x0+ch+hf*0.4,y0+hf);g.lineTo(x1-ch-hf*0.4,y0+hf);g.lineTo(x1-hf,y0+ch+1);});
plate('left',function(){g.beginPath();g.moveTo(x0+hf,y0+ch+4);g.lineTo(x0+hf,y1-at-3);});
plate('right',function(){g.beginPath();g.moveTo(x1-hf,y0+ch+4);g.lineTo(x1-hf,y1-at-3);});
plate('back',function(){g.beginPath();g.moveTo(x0,y1-hf);g.lineTo(x1,y1-hf);});
// the engine in the tail and the tank before it
var iw=x1-x0-2*at-10,ex=x0+at+5,eh=Math.round(Math.min(30,hh*0.14)),ey=y1-at-5-eh,th=Math.round(Math.min(22,hh*0.1)),ty=ey-5-th,st=o.engine,label;
if(st&&iw>12){g.font='10px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ec=st=='on'?C.green:st=='broken'?C.red:st=='off'?C.dim:C.ring;
if(st=='broken'){g.fillStyle=C.red;g.fillRect(ex,ey,iw,eh);}
g.strokeStyle=ec;g.lineWidth=1;dash(st=='none');g.strokeRect(ex+0.5,ey+0.5,iw-1,eh-1);dash(0);
label=fit(st=='none'?'NO ENGINE':st=='broken'?'ENGINE OUT':'ENGINE',iw-4)||fit('ENG',iw-4);
g.fillStyle=st=='broken'?C.bg:ec==C.ring?C.dim:ec;if(label&&eh>=11)g.fillText(label,cx,ey+eh/2+1);
g.strokeStyle=o.leaking?C.amber:C.ring;g.strokeRect(ex+0.5,ty+0.5,iw-1,th-1);
label=fit(o.leaking?'TANK LEAKS':'TANK',iw-4)||fit(o.leaking?'LEAK':'',iw-4);
g.fillStyle=o.leaking?C.amber:C.dim;if(label&&th>=11)g.fillText(label,cx,ty+th/2+1);}
// the gun where it bears from the nose
if(known(o.bearing)){var a=vTurn(o.bearing)*Math.PI/180,tr=Math.max(6,hw*0.22),gy=y0+hh*0.4,gl=Math.max(tr+10,hh*0.4),gc=o.traversing?C.amber:C.hot,bx=cx+Math.sin(a)*gl,by=gy-Math.cos(a)*gl;
g.lineCap='butt';g.strokeStyle=C.bg;g.lineWidth=8;g.beginPath();g.moveTo(cx,gy);g.lineTo(bx,by);g.stroke();
g.strokeStyle=gc;g.lineWidth=4;g.beginPath();g.moveTo(cx,gy);g.lineTo(bx,by);g.stroke();
g.fillStyle='#0b1d26';g.strokeStyle=gc;g.lineWidth=2;g.beginPath();g.arc(cx,gy,tr,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=gc;g.beginPath();g.arc(cx,gy,2.5,0,Math.PI*2);g.fill();}
// what each side reads
function tag(side,x,y,turn){
var s=sd[side],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillStyle=kn?SC[s]:C.dim;
g.save();g.translate(x,y);if(turn)g.rotate(turn);g.fillText(VSIDEW[side]+' '+(kn?VARM[s]:'NO PLATE'),0,0);g.restore();
}
tag('front',cx,y0-11,0);tag('back',cx,y1+12,0);
tag('left',x0-gap-tw-11,cy,-Math.PI/2);tag('right',x1+gap+tw+11,cy,Math.PI/2);
// the colours
if(pb>=30){var ks=[['GOOD',C.green,0],['WORN',C.amber,0],['CRITICAL',C.red,0],['GONE',C.red,1]],kw=0,kx;
g.font='10px '+FONT;g.textAlign='left';g.textBaseline='middle';
for(i=0;i<ks.length;i++)kw+=14+g.measureText(ks[i][0]).width+(i<ks.length-1?12:0);
kx=Math.round((W-kw)/2);
for(i=0;i<ks.length;i++){if(ks[i][2]){g.strokeStyle=ks[i][1];g.lineWidth=1;dash(1);g.strokeRect(kx+0.5,H-18.5,9,9);dash(0);}else{g.fillStyle=ks[i][1];g.fillRect(kx,H-19,10,10);}
g.fillStyle=C.dim;g.fillText(ks[i][0],kx+14,H-13);kx+=14+g.measureText(ks[i][0]).width+12;}}
}

// ---- DRIVE (vehicle)
function vDial(d){
var cv=$('vd_dial'),g=canvasIn($('vd_dialbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,top=Number(d.top_kmh)||0,sp=Number(d.kmh)||0,v,a,b;
var full=Math.max(10,Math.ceil(Math.max(top,sp)/10)*10),r=Math.max(34,Math.min(W/2-14,(H-16)/1.92)),cx=W/2,cy=Math.round((H-r*1.92)/2+r)+2,share=Math.max(0,Math.min(1,sp/full));
var step=full<=40?5:full<=80?10:full<=160?20:50,minor=step==5?1:step/2,small=r<70;
function ang(s){return (-120+240*s)*Math.PI/180;}
function pt(s,rad){var q=ang(s);return [cx+Math.sin(q)*rad,cy-Math.cos(q)*rad];}
// the scale: a dim arc, lit as far as the needle, the top gear's speed marked
g.lineWidth=small?5:7;g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(1)-Math.PI/2);g.stroke();
if(share>0){g.strokeStyle=d.reverse?C.amber:C.mid;g.beginPath();g.arc(cx,cy,r,ang(0)-Math.PI/2,ang(share)-Math.PI/2);g.stroke();}
g.font=(small?'10px ':'11px ')+FONT;g.textAlign='center';g.textBaseline='middle';
for(v=0;v<=full+0.001;v+=minor){var major=Math.abs(v/step-Math.round(v/step))<0.001;if(small&&!major)continue;
a=pt(v/full,r-4);b=pt(v/full,r-(major?14:9));g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();
if(major&&(!small||Math.round(v/step)%2==0)){b=pt(v/full,r-(small?22:27));g.fillStyle=C.dim;g.fillText(String(Math.round(v)),b[0],b[1]);}}
if(top>0&&top<=full){a=pt(top/full,r+7);b=pt(top/full,r-7);g.strokeStyle=C.green;g.lineWidth=3;g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
// the needle and the figure
a=pt(share,r-16);b=pt(share,-r*0.13);g.strokeStyle=C.hot;g.lineWidth=3;g.beginPath();g.moveTo(b[0],b[1]);g.lineTo(a[0],a[1]);g.stroke();
g.fillStyle=C.amber;g.beginPath();g.arc(cx,cy,small?4:5,0,Math.PI*2);g.fill();
g.fillStyle=d.reverse&&sp>0?C.amber:C.hot;g.font='bold '+Math.round(r*0.42)+'px '+FONT;g.textBaseline='alphabetic';g.fillText(num(sp,sp>0&&sp<10?1:0),cx,cy+r*0.73);
g.fillStyle=C.dim;g.font='11px '+FONT;g.fillText(d.reverse&&sp>0?'km/h IN REVERSE':'km/h',cx,cy+r*0.73+16);
}
function vDrive(d){
var i,h='',st=String(d.engine||'none'),gear=known(d.gear)?Number(d.gear)||0:null,top=Math.max(1,Number(d.top)||0,gear||0),rev=!!d.reverse,cs=d.controls||[],kmh=Number(d.kmh)||0,en=vEngine(st);
vSlim('DRIVE');
$('vd_on').innerHTML=d.moving&&kmh>0?(rev?'BACKING':'UNDER WAY'):'STANDING';
$('vd_gear').innerHTML=gear===null?(st=='on'?'':'ENGINE '+(st=='off'?'OFF':'OUT')):gear>0?'GEAR '+gear+' OF '+top:'NEUTRAL';
for(i=0;i<=top;i++)h+='<div class="nt'+(i==0?' zero':'')+(i==top?' last':'')+(gear!==null&&i<=gear&&(i>0||gear==0)?' lit':'')+'">'+(i==0?'N':i)+'</div>';
$('vd_notches').innerHTML=h;
$('vd_way').innerHTML=rev?'REVERSE':'FORWARD';
$('vd_dir').innerHTML='<div class="gr"><span><span class="big'+(rev?'':' lit')+'">F</span><span class="big'+(rev?' amber':'')+'">R</span></span><span class="k">TOP <span class="v">'+num(d.top_kmh,Number(d.top_kmh)%1?1:0)+' <small>km/h</small></span></span></div>';
// the engine and what it has to burn
var e=$('vd_eng');e.className='an '+en[1];
e.innerHTML=(d.steam?'STEAM ':'')+'ENGINE'+(d.engine_name?' &middot; '+up(d.engine_name):'')+'<b>'+en[0]+'</b>';
var share=d.fuel,tank=Number(d.fuel_max)||0,left=Number(d.fuel_left)||0,has=known(share)&&tank>0,ls=d.lines||[];
$('vd_fp').innerHTML=has?pct(share)+' %':'';
if(has){h=bar('IN THE TANK',share,num(left,left<100&&left%1?1:0)+' <small>/ '+fig(tank)+' L</small>',[[0.15,0]],0.15);
h+='<div class="fts" style="margin-top:0"><div class="ft"><span class="k">RANGE</span><b'+(share<0.15?' class="bad"':'')+'>'+vDist(d.range)+'</b></div><div class="ft r"><span class="k">LEFT</span><b'+(share<0.15?' class="bad"':'')+'>'+num(left,left<100&&left%1?1:0)+' <small>L</small></b></div></div>';}
else h='<div class="line dim"><span>No fuel tank is connected to the engine.</span></div>';
$('vd_fuel').innerHTML=h;
h='';for(i=has?1:0;i<ls.length;i++)h+='<div class="note">'+esc(ls[i])+'</div>';
$('vd_lines').innerHTML=h||'<div class="line dim"><span>The gauge reads nothing more.</span></div>';
// every warning, and the driver's keys
var rows=vKeys('vd_ctl',cs,'vdk');
vWarns('vd_warns','vd_wn',d.warn||[],vRoom('DRIVE')-(cs.length?rows*42+12:44)-76);
$('vd_who').innerHTML=cs.length?'DRIVER':'WATCHING';
$('vd_note').innerHTML=cs.length?'':'<div class="watch">WATCHING - the driver has the wheel and the lever</div>';
// the dial last, once the boxes under it have their height
vDial(d);
}

// ---- HULL (vehicle)
function vHull(d){
var i,h='',sd=d.sides||{},ws=(d.wheels||[]).slice(0),st=String(d.engine||'none'),en=vEngine(st),worst=vWorst(sd),br=[],crit=[],out=0,bad=0;
vSlim('HULL');
$('vh_hd').innerHTML=d.heading?'NOSE '+up(d.heading):'';
for(i=0;i<4;i++){var s=sd[VSIDE[i]],kn=known(s);s=Math.max(0,Math.min(3,Number(s)||0));if(kn&&s>=3)br.push(VSIDEW[VSIDE[i]]);else if(kn&&s==2)crit.push(VSIDEW[VSIDE[i]]);
h+=cell(VSIDEW[VSIDE[i]],kn?VARM[s]:'<small>NO PLATE</small>',kn?VARMC[s]:'dim','wide');}
$('vh_sides').innerHTML=h;
// the running gear, the worst first
for(i=0;i<ws.length;i++){if(ws[i].band=='broken')out++;else if(ws[i].band=='failing')bad++;}
ws.sort(function(a,b){return (Number(a.condition)||0)-(Number(b.condition)||0);});
$('vh_wn').innerHTML=ws.length?(out?out+'/'+ws.length+' OUT':ws.length+' FITTED'):'';
var box=$('vh_wheels'),slim=box.clientWidth<230,room=Math.max(2,Math.floor((box.clientHeight-8)/21)),show=ws.length>room?room-1:ws.length;h='';
for(i=0;i<show;i++){var w=ws[i],b=VBAND[w.band]||['- -','dim'],al=Number(w.along)||0;
h+='<div class="vw"><span class="q">'+(w.side=='left'?'L':w.side=='right'?'R':'C')+'</span><span class="t" title="'+esc(w.name)+'">'+up(w.name)+'<small>'+(al>0.4?'FRONT':al<-0.4?'REAR':'MID')+'</small></span>'+(slim?'':'<span class="s '+b[1]+'">'+b[0]+'</span>')+'<span class="p '+b[1]+'">'+pct(w.condition)+' %</span></div>';}
if(show<ws.length)h+='<div class="vw"><span class="t dim">'+(ws.length-show)+' more, none of them worse</span></div>';
box.innerHTML=h||'<div class="line dim"><span>No wheel or track is fitted.</span></div>';
$('vh_eng').innerHTML=cell('ENGINE',en[0],en[2],'wide')+cell('FUEL TANK',d.leaking?'LEAKING':'TIGHT',d.leaking?'amb':'ok','wide')+cell('FRAMES',num(d.frames),'','wide');
// the worst of it
var a=$('vh_alert'),ac='green',al2='SOUND',ar=num(d.frames)+' frames';
if(br.length){ac='red';al2='BREACHED';ar=br.join(', ');}
else if(out){ac='red';al2='RUNNING GEAR';ar=out+' OUT OF '+ws.length;}
else if(st=='broken'||st=='none'){ac='red';al2='ENGINE';ar=en[0];}
else if(crit.length){ac='amber';al2='CRITICAL';ar=crit.join(', ');}
else if(d.leaking){ac='amber';al2='FUEL TANK';ar='LEAKING';}
else if(bad){ac='amber';al2='RUNNING GEAR';ar=bad+' FAILING';}
else if(worst==1){ac='amber';al2='DAMAGED';ar='armour';}
a.className='band '+ac;a.innerHTML='<b>'+al2+'</b><span>'+esc(ar)+'</span>';
vWarns('vh_warns','vh_an',d.warn||[],vRoom('HULL')-232);
vPlan($('vh_planbox'),$('vh_plan'),{sides:sd,wheels:d.wheels||[],engine:st,leaking:!!d.leaking,legend:1});
}

// ---- GUN (vehicle)
function vBearing(d){
var cv=$('vg_dial'),g=canvasIn($('vg_dialbox'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(30,Math.min(W,H)/2-24),i,p,q,brg=vTurn(d.bearing),hd=vTurn(d.hull_heading),col=d.traversing?C.amber:C.hot;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
// the rim, in degrees off the nose
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,r*0.55,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?12:i%45==0?8:5)));}
g.font='11px '+FONT;g.textAlign='center';g.textBaseline='middle';
if(r>=70)for(i=0;i<4;i++){p=pt(i*90,r-24);g.fillStyle=i==0?C.hot:C.dim;g.fillText(vDeg(i*90),p[0],p[1]+1);}
// north, on the rim
p=pt(-hd,r+3);q=pt(-hd,r+9);g.strokeStyle=C.green;g.lineWidth=2;seg(p,q);
p=pt(-hd,r+16);g.fillStyle=C.green;g.font='bold 11px '+FONT;g.fillText('N',p[0],p[1]+1);
// the arc the gun lies in
var a0=(brg-7.5-90)*Math.PI/180,a1=(brg+7.5-90)*Math.PI/180;
g.globalAlpha=0.16;g.fillStyle=col;g.beginPath();g.moveTo(cx,cy);g.arc(cx,cy,r-13,a0,a1);g.closePath();g.fill();g.globalAlpha=1;
// the hull, nose up
var hw=Math.round(r*0.34),hh=Math.round(r*0.66),x0=cx-hw/2,y0=cy-hh/2,tw=Math.max(3,Math.round(hw*0.18)),ch=Math.round(hw*0.22);
g.fillStyle=C.ring;g.fillRect(x0-tw-2,y0+2,tw,hh-4);g.fillRect(x0+hw+2,y0+2,tw,hh-4);
g.beginPath();g.moveTo(x0+ch,y0);g.lineTo(x0+hw-ch,y0);g.lineTo(x0+hw,y0+ch);g.lineTo(x0+hw,y0+hh);g.lineTo(x0,y0+hh);g.lineTo(x0,y0+ch);g.closePath();g.fillStyle='#07121a';g.fill();g.strokeStyle=C.mid;g.lineWidth=1;g.stroke();
g.strokeStyle=C.fg;g.lineWidth=2;g.beginPath();g.moveTo(x0+ch,y0+1);g.lineTo(x0+hw-ch,y0+1);g.stroke();
// the gun
p=pt(brg,r-15);g.lineCap='butt';g.strokeStyle=C.bg;g.lineWidth=9;seg([cx,cy],p);g.strokeStyle=col;g.lineWidth=5;seg([cx,cy],p);
g.fillStyle='#0b1d26';g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.arc(cx,cy,Math.max(6,hw*0.36),0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=col;g.beginPath();g.arc(cx,cy,3,0,Math.PI*2);g.fill();
}
function vGun(d){
var has=!!d.turret&&known(d.bearing);
$('vg_none').style.display=has?'none':'block';$('vg_main').style.display=has?'flex':'none';if(!has)return;
var h='',w=d.weapon||{},brg=vTurn(d.bearing),rng=Number(d.range)||0,mx=Number(d.max_range)||0,cs=d.controls||[],st=String(d.engine||'none'),en=vEngine(st),sd=d.hull||{},worst=vWorst(sd),n=Number(d.weapons)||0,sp=Number(d.speed)||0;
vSlim('GUN');
$('vg_brg').innerHTML=VARC[Math.round(brg/45)%8]+(d.traversing?' &middot; TRAVERSING':'');
$('vg_figs').innerHTML='<div class="ft"><span class="k">GUN</span><b'+(d.traversing?' class="amb"':'')+'>'+vDeg(brg)+'</b></div><div class="ft r"><span class="k">TRUE '+vPoint(d.azimuth)+'</span><b>'+vDeg(d.azimuth)+'</b></div><div class="ft r"><span class="k">HULL '+vPoint(d.hull_heading)+'</span><b>'+vDeg(d.hull_heading)+'</b></div>';
// the breech and the weapon
var b=$('vg_breech'),bc='',bt='EMPTY',bs='BREECH',bb=' class="bad"';
if(!w.name){bc='off';bt='NO WEAPON';bb='';}else if(w.loading){bc='amber';bt='LOADING';bb='';}else if(w.loaded){bc='green';bt=up(w.loaded);bs='BREECH &middot; LOADED';bb='';}
b.className='an '+bc;b.innerHTML=bs+'<b'+bb+'>'+bt+'</b>';
$('vg_wn').innerHTML=n>1?n+' FITTED':'';
$('vg_wname').innerHTML=w.name?up(w.name):'<span class="dim">NONE</span>';
h='';
if(w.cannon)h+=cell('WITHIN REACH',num(w.reach)+' <small>'+(Number(w.reach)==1?'round':'rounds')+'</small>',Number(w.reach)>0?'':'bad','wide');
$('vg_weapon').innerHTML=h;
$('vg_range').innerHTML=bar('SET',mx>0?rng/mx:0,num(rng)+' <small>/ '+num(mx)+' m</small>');
// the vehicle under the gun
$('vg_lamps').innerHTML=lampH('TRAVERSING',d.traversing?'amber':'')+lampH('FIRING',d.firing?'red':'');
h=cell('ENGINE',en[0],en[2],'wide')+cell('UNDER WAY',sp>0?'GEAR '+sp+(d.reverse?' <small>REVERSE</small>':''):'<small>STANDING</small>',sp>0&&d.reverse?'amb':'','wide');
h+=cell('FUEL',known(d.fuel)?pct(d.fuel)+' <small>%</small>':'<small>- -</small>',known(d.fuel)&&d.fuel<0.15?'bad':'','wide')+cell('ARMOUR',worst<0?'<small>NO PLATE</small>':VARM[worst],worst<0?'dim':VARMC[worst],'wide');
$('vg_veh').innerHTML=h;
// the keys of the station
vKeys('vg_ctl',cs,'vgk');
var who=String(d.station||'');
$('vg_who').innerHTML=cs.length?up(who):'WATCHING';
$('vg_note').innerHTML=cs.length?(who=='loader'?'<div class="watch">The gunner lays and fires the gun.</div>':''):'<div class="watch">WATCHING - the gunner lays and fires the gun</div>';
vBearing(d);
}

// ---- CREW (vehicle)
function vCrew(d){
var i,h='',cr=d.crew||{},st=String(d.engine||'none'),en=vEngine(st),w=d.weapon||{},ws=d.warn||[],sd=d.hull||{},worst=vWorst(sd),fit=0,seats=0,leak=false,sp=Number(d.speed)||0,has=known(d.bearing);
vSlim('CREW');
for(i=0;i<ws.length;i++)if(/LEAK/.test(String(ws[i][0])))leak=true;
for(i=0;i<VCREW.length;i++){var s=String(cr[VCREW[i][0]]||'none'),cls=s=='fit'?'ok':s=='down'?'bad':'dim',wd=s=='fit'?'FIT':s=='down'?'DOWN':s=='empty'?'EMPTY':'NO SEAT';
if(s!='none')seats++;if(s=='fit')fit++;
h+='<div class="cw'+(s=='fit'?' key':s=='down'?' vdn':s=='none'?' vno':'')+'"><span class="vd'+(s=='fit'?' g':s=='down'?' r':s=='empty'?' e':'')+'"></span><span class="cm'+(s=='fit'||s=='down'?'':' dim')+'">'+VCREW[i][1]+'</span><span class="cs '+cls+'">'+wd+'</span></div>';}
$('vc_crew').innerHTML=h;$('vc_n').innerHTML=fit+' OF '+seats+' FIT';
// the gun
$('vc_gh').innerHTML=has?(d.traversing?'TRAVERSING':VARC[Math.round(vTurn(d.bearing)/45)%8]):'';
$('vc_wname').innerHTML=w.name?up(w.name):'<span class="dim">'+(has?'NO WEAPON':'NO TURRET')+'</span>';
h='';
if(has){h=cell('OFF NOSE',vDeg(d.bearing),d.traversing?'amb':'','wide')+cell('RANGE',num(d.range)+' <small>/ '+num(d.max_range)+' m</small>','','wide');
h+=cell('BREECH',!w.name?'<small>- -</small>':w.loading?'LOADING':w.loaded?up(w.loaded):'EMPTY',!w.name?'':w.loading?'amb':w.loaded?'ok':'bad','wide');
if(w.cannon)h+=cell('WITHIN REACH',num(w.reach)+' <small>'+(Number(w.reach)==1?'round':'rounds')+'</small>',Number(w.reach)>0?'':'bad','wide');}
$('vc_gun').innerHTML=h;
// from above
vPlan($('vc_planbox'),$('vc_plan'),{sides:sd,gear:d.gear||{},engine:st,leaking:leak,bearing:has?d.bearing:null,traversing:!!d.traversing,legend:1});
$('vc_ph').innerHTML=worst<0?'':VARM[worst];
// what is left to run on
var e=$('vc_eng');e.className='an vh '+en[1];e.innerHTML='ENGINE<b>'+(st=='none'?'NONE':en[0])+'</b>';
e=$('vc_way');e.className='an vh r '+(sp>0?(d.reverse?'amber':'cyan'):'off');e.innerHTML='UNDER WAY<b>'+(sp>0?(d.reverse?'REV ':'GEAR ')+sp:'HALTED')+'</b>';
var share=d.fuel,fk=known(share);
$('vc_fp').innerHTML=fk?pct(share)+' %':'';
h=fk?bar('IN THE TANK',share,pct(share)+' <small>%</small>',[[0.15,0]],0.15)+'<div class="gr" style="margin-top:-2px"><span class="k">RANGE LEFT</span><span class="v'+(share<0.15?' bad':'')+'">'+vDist(d.range_left)+'</span></div>':'<div class="line dim"><span>No fuel tank is connected to the engine.</span></div>';
$('vc_fuel').innerHTML=h;
vWarns('vc_warns','vc_wn',ws,vRoom('CREW')-(fk?192:150));
}
// ---- STORES (vehicle): read only, it sends no orders
function vWeight(n){n=Math.round((Number(n)||0)*10)/10;return num(n,n%1?1:0);}
// a line for each kind of thing: "3 x wrench"; the server's last line may sum the rest as "other things"
function vItems(its){
var i,h='';
for(i=0;its&&i<its.length;i++){var X=its[i]||{},nm=String(X.name===null||X.name===undefined?'':X.name);
h+='<div class="vsi'+(nm=='other things'?' o':'')+'"><span class="q">'+num(X.count)+'<small>x</small></span><span class="t" title="'+esc(nm)+'">'+esc(nm)+'</span></div>';}
return h;
}
// a list keeps its place while the readings come
function vList(id,h){var e=$(id),s=e.scrollTop;put(id,h);if(s&&e.scrollTop!=s)e.scrollTop=s;}
function vStores(d){
var ss=d.stores||[],ls=d.loose||[],i,h='',lk=0,ln=0,slim,w=Number(d.weight)||0,vw=Number(d.vehicle_weight)||0,lw=Number(d.loose_weight)||0,none=!ss.length&&!ls.length;
$('vs_none').style.display=none?'block':'none';$('vs_main').style.display=none?'none':'flex';if(none)return;
slim=vSlim('STORES')?'wide':'';
for(i=0;i<ss.length;i++){var S=ss[i]||{},L=S.liquid,its=S.items||[],b='';
if(S.locked){lk++;b='<div class="vsn">'+tag('locked',C.amber)+'Only its weight shows.</div>';}
else{b=vItems(its);
if(L){var cap=Number(L.capacity)||0,vol=Number(L.volume)||0;b+='<div class="gr"><span class="k">'+(vol>0?up(L.name):'EMPTY')+'</span><span class="v">'+num(vol)+' <small>/ '+num(cap)+'</small></span></div><div class="bar thin"><i style="width:'+pct(cap>0?vol/cap:0)+'%"></i></div>';}
if(!its.length&&!L)b='<div class="vsn">Empty.</div>';}
h+='<div class="vst'+(S.locked?' vlk':'')+'"><div class="vsh">'+tag(S.kind||'store',C.fg)+'<span class="t" title="'+esc(S.name||'')+'">'+up(S.name||'store')+'</span>'+'<span class="p"><small>WEIGHT</small>'+vWeight(S.weight)+'</span></div><div class="vsb">'+b+'</div></div>';}
vList('vs_list',ss.length?'<div id="vs_cols">'+h+'</div>':'<div class="evnone">NO STORES ABOARD<small>No crate, locker, hold or barrel is aboard.</small></div>');
put('vs_n',ss.length?String(ss.length):'');
// all that is stowed against the whole vehicle
var share=vw>0?w/vw:0;
put('vs_pc',vw>0?pct(share)+' %':'');
put('vs_load',bar('STOWED WEIGHT',share,vWeight(w)+' <small>/ '+vWeight(vw)+'</small>'));
put('vs_figs',cell('IN STORES',vWeight(Math.max(0,w-lw)),w-lw>0?'':'dim',slim)+cell('LOOSE',vWeight(lw),lw>0?'':'dim',slim)+cell('STORES',String(ss.length),ss.length?'':'dim',slim)+cell('LOCKED',String(lk),lk?'amb':'dim',slim));
for(i=0;i<ls.length;i++)ln+=Math.max(0,Math.round(Number((ls[i]||{}).count)||0));
put('vs_ln',ln?String(ln):'');
vList('vs_loose',vItems(ls)||'<div class="vsn">Nothing lies loose.</div>');
}

var PAGES={'home/HOME':home,'train/DRIVE':drive,'train/LINE':line,'train/STOP':stopPage,'train/TRAIN':trainPage,'hull/HELM':helm,'hull/HULL':hullPage,'hull/WATCH':watch,'hull/CHART':chart,'aircraft/FLIGHT':flight,'aircraft/ILS':ils,'aircraft/AUTO':auto,'aircraft/TRAFFIC':traffic,'aircraft/WEAPONS':weapons,'vehicle/DRIVE':vDrive,'vehicle/HULL':vHull,'vehicle/GUN':vGun,'vehicle/CREW':vCrew,'vehicle/STORES':vStores,'airship/HELM':asHelm,'airship/GAS':asGas,'hull/DIVE':dvHull,'submersible/DIVE':sbDive,'personal/HEALTH':health,'personal/NEEDS':needs,'personal/GEAR':gear,'personal/CONDITIONS':conds,'building/PLAN':building,'building/SUPPORT':building,'building/SERVICES':building,'building/WATER':building,'building/EXITS':building,'building/SHEET':building,'room/ROOM':room,'travel/TRAVEL':travel,'work/WORK':work,'spacecraft/DOCK':dock,'spacecraft/TRAFFIC':spTraffic,'evidence/PEOPLE':evPeople,'evidence/THINGS':evThings,'evidence/RECORDS':evRecords,'evidence/CASE':evCase,'grid/GRID':gridPage,'hull/SONAR':snSonar,'reactor/REACTOR':rpReactor};

// ---- a character's own pages (personal_mfd.dm): HEALTH, NEEDS, GEAR, CONDITIONS
// A panel is rewritten only when what it shows changes: the readings come
// twice a second, and a click or a scrolled list must outlast them.
var PUT={};
function put(id,h){if(PUT[id]===h)return;PUT[id]=h;$(id).innerHTML=h;}
function up(t){return esc(t===null||t===undefined?'':t).toUpperCase();}
function has(a,w){for(var i=0;a&&i<a.length;i++)if(a[i]==w)return true;return false;}
function thou(n){return String(Math.round(Number(n)||0)).replace(/\B(?=(\d{3})+$)/g,' ');}
function own(o,k){return Object.prototype.hasOwnProperty.call(o,k)?o[k]:undefined;}
var ORANGE='#ff9a3d';
var GC=[C.mid,C.green,'#ffe066',ORANGE,C.red],GW=['UNHURT','LIGHT','HURT','BAD','GRAVE'];
// the doll faces the viewer: its right side is on the left of the screen
var DOLL={head:[78,0,44,42],chest:[62,46,76,78],groin:[62,128,76,40],r_arm:[32,46,26,84],l_arm:[142,46,26,84],r_hand:[26,134,32,28],l_hand:[142,134,32,28],r_leg:[62,172,36,100],l_leg:[102,172,36,100],r_foot:[50,276,48,22],l_foot:[102,276,48,22]};
var FEEL={none:'ok',fine:'ok',numbed:'dim',sore:'',aching:'amb',pain:'amb','light-headed':'amb','short of breath':'amb','sick all over':'amb','severe pain':'bad',agony:'bad',faint:'bad',fading:'bad',gasping:'bad','very sick':'bad'};
var FEELC={ok:C.green,dim:C.dim,amb:C.amber,bad:C.red};
function feel(w){return own(FEEL,String(w))||'';}
function markC(m){m=String(m);return /^(bleeding|broken|necrotic|useless)$/.test(m)?C.red:/^(dislocated|deep ache)/.test(m)?C.amber:m=='splinted'?C.fg:m=='bandaged'?C.green:'#8d979c';}
function tag(t,col){return '<span class="tag" style="color:'+col+'">'+up(t)+'</span>';}
function limbsHurt(d){var ls=d.limbs||[],i,n=0;for(i=0;i<ls.length;i++)if(ls[i].missing||ls[i].grade>0)n++;return n;}

// ---- HEALTH
function health(d){
var ls=d.limbs||[],i,j,h='',dh='',L,g,ms,col,p,any,hurt=limbsHurt(d);
for(i=0;i<ls.length;i++){L=ls[i];g=Math.max(0,Math.min(4,Math.round(Number(L.grade)||0)));ms=L.marks||[];col=GC[g];
p=own(DOLL,String(L.part));
if(p){var box='left:'+Math.round(p[0]*1.2-20)+'px;top:'+Math.round(p[1]*1.2)+'px;width:'+Math.round(p[2]*1.2-2)+'px;height:'+Math.round(p[3]*1.2-2)+'px';
if(L.missing)dh+='<div class="dp gone" style="'+box+'" title="'+esc(L.name)+': missing"></div>';
else dh+='<div class="dp" style="'+box+';border-color:'+col+(g?';background:'+col:'')+'" title="'+esc(L.name)+': '+GW[g].toLowerCase()+'">'+(has(ms,'bleeding')?'<b>&bull;</b>':'')+(has(ms,'broken')?'<b class="bk">&times;</b>':'')+'</div>';}
h+='<div class="hl"><div class="hn"><div class="hname">'+up(L.name)+'</div><div class="hg" style="color:'+(L.missing?C.red:g?col:C.dim)+'">';
if(L.missing)h+='GONE';
else{for(j=1;j<=4;j++)h+='<i class="pip"'+(j<=g?' style="background:'+col+'"':'')+'></i>';h+=' '+GW[g];}
h+='</div></div><div class="hm">';any=false;
if(L.missing){h+=tag('missing',C.red);any=true;}
else{if(L.pain){h+='<span class="tag" style="border-color:transparent;padding-left:0;color:'+(FEELC[feel(L.pain)]||C.hot)+'">'+up(L.pain)+'</span>';any=true;}
for(j=0;j<ms.length;j++){h+=tag(ms[j],markC(ms[j]));any=true;}}
if(!any)h+='<span class="tag" style="border-color:transparent;padding-left:0;color:#35626c">NOTHING TO NOTE</span>';
h+='</div></div>';}
put('h_doll','<span class="dside" style="left:0">RIGHT</span><span class="dside" style="right:0">LEFT</span>'+dh);
if(!PUT.h_key){h_key();}
put('h_limbs',h||'<div class="dim" style="padding:6px 2px">No limbs to read.</div>');
put('h_hurt',hurt?hurt+' HURT':'SOUND');
put('h_ln',d.bleeding?d.bleeding+' BLEEDING':'');
// the body as a whole
var bl=Number(d.bleeding)||0;
h=cell('PAIN',up(d.pain||'-'),feel(d.pain),'wide')+cell('BLOOD',up(d.blood||'-'),feel(d.blood),'wide')+cell('BREATH',up(d.breath||'-'),feel(d.breath),'wide')+cell('SICKNESS',up(d.sick||'-'),feel(d.sick),'wide');
h+=cell('BLEEDING',bl?bl+' <small>'+(bl>1?'PLACES':'PLACE')+'</small>':'NO',bl?'bad':'ok','wide');
put('h_vit',h);
var st=d.stamina;
put('h_sta',st===undefined||st===null?'<div class="dim" style="padding-bottom:6px">No reading.</div>':bar('STAMINA',st/100,Math.round(st)+' <small>%</small>',[[0.25,0]],0.25));
var t=Math.max(-4,Math.min(4,Math.round(Number(d.temp)||0))),a=Math.abs(t),tc=a==0?C.green:a==1?C.fg:a==2?C.amber:C.red;
h='<div id="h_temp">';
for(i=-4;i<=4;i++){var lit=i==t,mid=(t<0&&i>t&&i<0)||(t>0&&i<t&&i>0);
h+='<div class="tc'+(i==0?' z':'')+(i==4?' last':'')+'" style="'+(lit?'background:'+tc+';border-color:'+tc+';color:#04090c':mid?'border-color:'+tc+';color:'+tc:'')+'">'+(i>0?'+':'')+i+'</div>';}
h+='</div><div class="gr"><span class="k">COLD</span><span class="v" style="color:'+tc+'">'+up(d.temp_word||'')+'</span><span class="k">HOT</span></div>';
put('h_warm',h);
}
function h_key(){
var i,h='';
for(i=0;i<5;i++)h+='<div class="ky"><i style="border-color:'+GC[i]+(i?';background:'+GC[i]:'')+'"></i>'+GW[i]+'</div>';
h+='<div class="ky"><i style="border:1px dashed #4f8f9a"></i>GONE</div><div class="ky"><b>&bull;</b>BLEEDING</div><div class="ky"><b class="bk">&times;</b>BROKEN</div>';
put('h_key',h);
}
function healthSay(d){
var n=limbsHurt(d),bl=Number(d.bleeding)||0,t=n?n+' of '+(d.limbs||[]).length+' parts hurt':'No part of you is hurt';
t+=bl?', '+bl+' bleeding. ':'. ';
t+='Pain: '+(d.pain||'-')+'. ';
if(d.stamina!==undefined&&d.stamina!==null)t+='Stamina '+Math.round(d.stamina)+'%. ';
t+='Warmth: '+(d.temp_word||'-')+'. Blood: '+(d.blood||'-')+'. Breath: '+(d.breath||'-')+'.';
if(d.sick&&d.sick!='fine')t+=' Feeling '+d.sick+'.';
return t;
}

// ---- NEEDS
function marked(share,col,marks,tall){
var i,h='<div class="bar'+(tall?' tall':'')+'"><i style="width:'+pct(share)+'%;background:'+col+'"></i>',l='';
for(i=0;marks&&i<marks.length;i++){h+='<b style="left:'+(marks[i][0]*100)+'%;background:'+marks[i][1]+'"></b>';if(marks[i][2])l+='<span style="left:'+(marks[i][0]*100)+'%">'+marks[i][2]+'</span>';}
return h+'</div>'+(l?'<div class="mk">'+l+'</div>':'');
}
function urge(label,o){
var s=Math.max(0,Math.min(3,Math.round(Number(o&&o.stage)||0))),w=['NO URGE','NEED TO GO','REALLY NEED TO GO','URGENT'],c=[C.green,C.fg,C.amber,C.red],i,h='<div class="gr"><span class="k">'+label+'</span><span class="v" style="color:'+c[s]+'">'+w[s]+'</span></div><div class="stg">';
for(i=1;i<=3;i++)h+='<div class="nt'+(i==3?' last':'')+'" style="'+(i<=s?'background:'+c[s]+';border-color:'+c[s]+';color:#04090c':'')+'">'+i+'</div>';
return h+'</div>';
}
function needs(d){
var h,i,cm=Number(d.calories_max)||1,cal=Number(d.calories)||0,mk=d.calories_marks||{},ms=[];
var cc=cal<(Number(mk.low)||0)?C.red:cal<(Number(mk.lean)||0)?C.amber:C.fg;
var nm=[['low',C.red,'LOW'],['lean',C.amber,'LEAN'],['healthy',C.green,'HEALTHY'],['set_point',C.hot,'SET POINT']];
for(i=0;i<nm.length;i++)if(Number(mk[nm[i][0]])>0)ms.push([Math.min(1,Number(mk[nm[i][0]])/cm),nm[i][1],nm[i][2]]);
put('n_cw',up(d.calories_word||''));
h='<div class="gr"><span class="k">CALORIES</span><span class="v" style="color:'+(cc==C.fg?C.hot:cc)+'">'+thou(cal)+' <small>/ '+thou(cm)+' kcal</small></span></div>'+marked(cal/cm,cc,ms,1);
h+='<div class="gr"><span class="k">WORK IN HAND</span><span class="v">'+(d.work_hours===undefined||d.work_hours===null?'<small>- -</small>':'about '+esc(d.work_hours)+' <small>'+(d.work_hours==1?'hour':'hours')+'</small>')+'</span></div>';
put('n_cal',h);
// water and the stomach, which fills past full
var wa=Number(d.water)||0,sm=Math.max(100,Number(d.stomach_max)||100),sto=Number(d.stomach)||0;
h=bar('WATER',wa/100,Math.round(wa)+' <small>%</small>',[[0.25,0]],0.25);
h+='<div class="gr"><span class="k">STOMACH</span><span class="v'+(d.stuffed?' amb':'')+'">'+(d.stuffed?'<small class="amb">STUFFED</small> ':'')+Math.round(sto)+' <small>%</small></span></div>'+marked(sto/sm,d.stuffed||sto>100?C.amber:C.fg,sm>100?[[100/sm,C.green,'FULL']]:null);
put('n_ws',h);
var mal=Number(d.malnourishment)||0,mw=d.malnourish_word,mc=!mw?C.fg:/severe/.test(String(mw))?C.red:C.amber;
put('n_mw',mw?up(mw):'NOURISHED');
h='<div class="gr"><span class="k">MALNOURISHMENT</span><span class="v" style="color:'+(mw?mc:C.green)+'">'+Math.round(mal)+' <small>/ 100</small></span></div>'+marked(mal/100,mc,null);
h+='<div class="w" style="margin:-4px 0 0 0;white-space:normal;color:'+(d.scurvy?C.amber:C.dim)+';border-left-color:'+(d.scurvy?C.amber:C.ring)+'">'+(d.scurvy?esc(d.scurvy):'No scurvy.')+'</div>';
put('n_mal',h);
var tiers=['horrible','bad','neutral','good','excellent'],tcol=[C.red,C.amber,C.fg,C.green,C.green];
h='';for(i=0;i<5;i++)h+='<div class="tier'+(i==4?' last':'')+'" style="'+(tiers[i]==d.mood_word?'background:'+tcol[i]+';border-color:'+tcol[i]+';color:#04090c':'')+'">'+tiers[i].toUpperCase()+'</div>';
put('n_tiers',h);
put('n_mv',up(d.mood_word||''));
put('n_fv',d.focus_word?'FOCUS '+up(d.focus_word)+' '+Math.round(Number(d.focus)||0)+'%':'');
put('n_toilet',urge('BLADDER',d.bladder)+urge('BOWELS',d.bowels));
// cleanliness
var hy=Number(d.hygiene)||0,hm=d.hygiene_marks||{},hw=String(d.hygiene_word||''),hc=hw=='filthy'?C.red:hw=='a bit dirty'?C.amber:hw=='very clean'?C.green:C.fg;ms=[];
if(Number(hm.dirty)>0)ms.push([Number(hm.dirty)/100,C.red,'DIRTY']);
if(Number(hm.clean)>0)ms.push([Number(hm.clean)/100,C.green,'CLEAN']);
put('n_hw',up(hw));
h='<div class="gr"><span class="k">HYGIENE</span><span class="v" style="color:'+(hc==C.fg?C.hot:hc)+'">'+Math.round(hy)+' <small>%</small></span></div>'+marked(hy/100,hc,ms);
h+='<div class="lamps">'+lampH(d.fleas?'FLEAS':'NO FLEAS',d.fleas?'red':'')+'</div>';
put('n_hyg',h);
var dp=d.dirty_parts||[];h='';
for(i=0;i<dp.length;i++){var dt=String(dp[i].dirt||'').replace(/\s*\(covered\)/,'');
h+='<div class="dr"><span>'+up(dp[i].name)+'</span><span class="'+(/filthy|waste|blood/.test(dt)?'bad':'amb')+'">'+up(dt)+(dp[i].covered?' <small class="dim">UNDER CLOTHES</small>':'')+'</span></div>';}
put('n_dirty',h||'<div class="dr dim" style="border:0"><span>No part of you is dirty.</span></div>');
}
function needsSay(d){
var t='Energy: '+(d.calories_word||'-')+', '+thou(d.calories)+' kcal';
if(d.work_hours!==undefined&&d.work_hours!==null)t+=', about '+d.work_hours+(d.work_hours==1?' hour':' hours')+' of work in hand';
t+='. Water '+Math.round(Number(d.water)||0)+'%. Stomach '+Math.round(Number(d.stomach)||0)+'%'+(d.stuffed?', stuffed':'')+'. ';
if(d.malnourish_word)t+='You are '+d.malnourish_word+'. ';
t+='You are '+(d.hygiene_word||'-')+(d.fleas?' and have fleas':'')+'. Mood: '+(d.mood_word||'-')+'.';
if(d.focus_word)t+=' Focus: '+d.focus_word+' '+Math.round(Number(d.focus)||0)+'%.';
return t;
}

// ---- GEAR
function condC(p){return p<=30?C.red:p<=55?ORANGE:p<=75?C.amber:p<=90?C.fg:C.green;}
function mini(p,w){p=Math.max(0,Math.min(100,Number(p)||0));return '<span class="mb" style="width:'+w+'px"><i style="width:'+p+'%;background:'+condC(p)+'"></i></span>';}
function look(i){var it=(R.d&&R.d.items)||[];if(R.kind=='personal'&&R.page=='GEAR'&&i>=0&&i<it.length)go('look',it[i].slot);}
function gear(d){
var it=d.items||[],i,j,h='',I,p,ps,c,dw;
for(i=0;i<it.length;i++){I=it[i];p=I.condition;ps=I.parts||[];dw=String(I.dirt_word||'');
h+='<div class="qi" onclick="look('+i+')" title="Look at '+esc(I.name)+'"><div class="qm"><span class="q1">'+up(I.slot)+'</span><span class="q2">'+esc(I.name)+'</span>';
if(p===undefined||p===null)h+='<span class="q3 dim">-</span><span class="q4"></span><span class="q5"></span>';
else{p=Math.round(Number(p)||0);c=condC(p);h+='<span class="q3">'+mini(p,110)+'</span><span class="q4" style="color:'+c+'">'+p+'%</span><span class="q5" style="color:'+c+'">'+up(I.word||'')+'</span>';}
h+='<span class="q6 '+(dw=='clean'?'dim':dw=='a bit dirty'?'amb':dw?'bad':'')+'">'+up(dw)+(dw&&dw!='clean'&&I.dirt!==undefined&&I.dirt!==null?' <small>'+Math.round(I.dirt)+'%</small>':'')+'</span>';
h+='<span class="q7">'+(I.fleas?tag('fleas',C.red):'')+'</span></div>';
if(ps.length){h+='<div class="qs">';
for(j=0;j<ps.length;j++){var pp=Math.round(Number(ps[j].condition)||0);h+='<span class="qp"><span class="k">'+up(ps[j].name)+'</span> '+mini(pp,40)+' <span style="color:'+condC(pp)+'">'+pp+'%</span></span>';}
h+='</div>';}
h+='</div>';}
put('q_n',it.length?it.length+(it.length==1?' ITEM':' ITEMS'):'');
put('q_list',h||'<div class="dim" style="padding:8px 2px">You wear and hold nothing.</div>');
}
function gearSay(d){
var it=d.items||[],i,j,w=null,wp=101,ps,fl=0,t;
if(!it.length)return 'You wear and hold nothing.';
for(i=0;i<it.length;i++){if(it[i].fleas)fl++;
if(typeof it[i].condition=='number'&&it[i].condition<wp){wp=it[i].condition;w=it[i].name+' ('+(it[i].word||wp+'%')+')';}
ps=it[i].parts||[];for(j=0;j<ps.length;j++)if(typeof ps[j].condition=='number'&&ps[j].condition<wp){wp=ps[j].condition;w='the '+String(ps[j].name).toLowerCase()+' of '+it[i].name+' ('+wp+'%)';}}
t=it.length+(it.length==1?' item':' items')+' worn or held.';
if(w&&wp<=75)t+=' In the worst state: '+w+'.';
if(fl)t+=' Fleas in '+fl+(fl==1?' garment.':' garments.');
return t+' Click a row to look at the item.';
}

// ---- CONDITIONS
function condCount(d){var ls=d.list||[],i,n={bad:0,warn:0,note:0};for(i=0;i<ls.length;i++){if(ls[i].level=='bad')n.bad++;else if(ls[i].level=='warn')n.warn++;else n.note++;}return n;}
function conds(d){
var ls=d.list||[],nm=['SERIOUS','WATCH','NOTE'],cc=[C.red,C.amber,C.fg],n=condCount(d),i,k,h='',lv,two=ls.length>16,half=Math.ceil(ls.length/2),m=0;
// a long list goes in two columns, read down the left one first
for(k=0;k<3;k++)for(i=0;i<ls.length;i++){lv=ls[i].level=='bad'?0:ls[i].level=='warn'?1:2;if(lv!=k)continue;
if(two&&m==half)h+='</div><div class="ccol last">';m++;
h+='<div class="cs'+(two?' c2':'')+'" style="border-left-color:'+cc[k]+'"><span class="cl" style="color:'+cc[k]+'">'+nm[k]+'</span><span class="ct" title="'+esc(ls[i].text)+'">'+esc(ls[i].text)+'</span><span class="ch" title="'+esc(ls[i].help||'')+'">'+esc(ls[i].help||'')+'</span></div>';}
put('c_n',ls.length?(n.bad?n.bad+' SERIOUS &middot; ':'')+(n.warn?n.warn+' TO WATCH &middot; ':'')+(n.note?n.note+(n.note==1?' NOTE':' NOTES'):'')+(n.note?'':'&nbsp;'):'');
if(two)h='<div class="ccols"><div class="ccol">'+h+'</div></div>';
put('c_list',h||'<div id="c_clear"><div class="cbig">ALL CLEAR</div>Nothing ails you just now.</div>');
}
function condSay(d){
var n=condCount(d),t=[];
if(!(d.list||[]).length)return 'Nothing ails you just now.';
if(n.bad)t.push(n.bad+' serious');if(n.warn)t.push(n.warn+' to watch');if(n.note)t.push(n.note+(n.note==1?' note':' notes'));
return t.join(', ')+'. The worst come first, each with what helps.';
}
var PSTAT={HEALTH:healthSay,NEEDS:needsSay,GEAR:gearSay,CONDITIONS:condSay};

// ---- the building plan (storey_plan_mfd.dm): PLAN, SUPPORT, SERVICES, WATER, EXITS and SHEET
// One body serves the six pages: it is moved into the page that shows. The rows
// of the storeys come only when they change, so the last ones are kept here.
// The symbols are the house designer's (house_designer.dm), on dark glass.
var BLD={storeys:null,supports:null,shown:0,size:'',sel:null,ask:0,askw:4000,said:'',geo:null,E:null,page:'',here:0};
var BINK='#04090c',BLIGHT='#e7dcc0';
var BWALL={T:'#8a5a2b',S:'#77726a',C:'#b5b2a8',X:'#5f5145',N:'#8a5a2b',M:'#77726a',D:'#c98f4e',B:'#77726a',F:'#77726a',K:'#77726a',W:'#8a5a2b'};
var BFLOOR={n:'#14221b',w:'#4d3b22',s:'#3c4144',c:'#565a5b',e:'#33291f',k:'#261f19'};
var BKIND={T:'wall',S:'wall',C:'wall',X:'wall',D:'door',N:'window',M:'window',R:'pillar',P:'pillar',Y:'pillar',Q:'pillar',B:'brace',K:'brace',W:'brace',F:'brace',U:'stairs','^':'stairs',f:'stairs',H:'ladder',v:'down',x:'land',E:'fit'};
var BPN={T:'timber wall',S:'stone wall',C:'concrete wall',X:'solid wall',D:'door',N:'timber window',M:'stone window',R:'roof support',P:'stone pillar',Y:'wooden prop',Q:'concrete pillar',B:'buttress',K:'stone corbel',W:'wooden corbel',F:'flying buttress',U:'stairs',H:'ladder','^':'way up',v:'way down',x:'stairs arrive',f:'folded stairs',E:'fitting'};
var BFN={o:'open air',n:'ground',w:'boards',s:'stone floor',c:'concrete floor',e:'dug earth',k:'crawlspace'};
// grade: the floor's tint, the colour of its words, the words
var BGR={g:['#1d5a34',C.green,'HELD, ROOM TO SPARE'],a:['#8a6a1c',C.amber,'HELD AT ITS LIMIT'],r:['#8f2f25',C.red,'SAGGING OR HELD BY NOTHING'],n:['#1c4a55',C.fg,'HELD BY A HULL OR AS LAID']};
// what a click asks of a tile, by page
var BASK={PLAN:'what stands on it',SUPPORT:'what holds it up',SERVICES:'what runs through it',WATER:'how deep the water stands',EXITS:'what way off it is',SHEET:'what the sheet wants on it'};
// services: cables and their risers, line shafts and their gear boxes
var BSV={cable:'#ffd84a',shaft:'#c3cdd1',pipe:'#5fb4f0',floor:'#12303a'};
var BVN={c:'cable',p:'pipe',s:'line shaft',u:'cable riser',d:'cable riser',b:'cable riser','!':'cable riser',U:'gear box',D:'gear box',B:'gear box','?':'gear box'};
var BVJ={u:'JOINS THE STOREY ABOVE',d:'JOINS THE STOREY BELOW',b:'JOINS ABOVE AND BELOW','!':'JOINED TO NOTHING',U:'DRIVES THE STOREY ABOVE',D:'DRIVES THE STOREY BELOW',B:'DRIVES ABOVE AND BELOW','?':'MESHES WITH NOTHING'};
var BVK={c:'CABLE',p:'PIPE',s:'LINE SHAFT',u:'RISER, JOINS ABOVE',d:'RISER, JOINS BELOW',b:'RISER, JOINS BOTH','!':'RISER, JOINS NOTHING',U:'GEAR BOX, ABOVE',D:'GEAR BOX, BELOW',B:'GEAR BOX, BOTH','?':'GEAR BOX, NO PARTNER'};
// water: the floor's tint, the colour of its words, the words (storey_water_text's bands)
var BWA={'0':['#20282b',C.dim,'DRY'],'1':['#143e5a','#6fbcf5','A FEW INCHES'],'2':['#1c5f9c','#6fbcf5','KNEE-DEEP'],'3':['#2f8fe6',C.red,'CHEST-DEEP'],'4':['#b4e6ff',C.red,'FULL TO THE CEILING']};
// exits: what a way is, said under its name
var BXW={'^':'A WAY UP',v:'A WAY DOWN',x:'A WAY TO ANOTHER STOREY',f:'FOLDED UP: PULL IT DOWN',U:'A WAY TO ANOTHER LEVEL',H:'A WAY TO ANOTHER LEVEL',D:'A WAY THROUGH THE WALL'};
// the plan sheet: the tile's tint, the colour of its frame and words, the words (the ps rows of storey_plan_sheet_layers)
var BSH={'+':['rgba(123,228,149,0.24)',C.green,'BUILT AS PLANNED'],'~':['rgba(255,181,61,0.24)',C.amber,'PARTLY BUILT'],'-':['rgba(159,232,240,0.06)',C.hot,'NOT YET BUILT']};
// what the plan asks of a tile with no piece on it (the pp rows)
var BSN={l:'loft boards',r:'roofing',f:'floor'};
function bch(rows,c,r){var s=rows&&rows[r];if(typeof s!='string'||c<0||c>=s.length)return ' ';return s.charAt(c);}
function bKind(p){return own(BKIND,p)||'';}
function bWallish(p){var d=bKind(p);return d=='wall'||d=='window'||d=='door';}
function bGo(o,v){BLD.ask=0;go(o,v);}
// Whether a door or window runs west to east: a wall stands beside it there.
function bAcross(P,c,r){return bWallish(bch(P,c-1,r))||bWallish(bch(P,c+1,r))||!(bWallish(bch(P,c,r-1))||bWallish(bch(P,c,r+1)));}
// The way from a brace to the wall it serves, [dx,dy]: a flying buttress stands two tiles out.
function bFace(P,c,r,p){var D=[[0,-1],[0,1],[1,0],[-1,0]],i,n=p=='F'?2:1;if(bKind(p)!='brace')return null;
for(i=0;i<4;i++)if(bKind(bch(P,c+D[i][0]*n,r+D[i][1]*n))=='wall')return D[i];return [0,-1];}
function bHatch(g,px,py,k,st){var i;g.save();g.beginPath();g.rect(px,py,k,k);g.clip();g.beginPath();for(i=-k;i<k;i+=st){g.moveTo(px+i+0.5,py+k);g.lineTo(px+i+k+0.5,py);}g.stroke();g.restore();}
function bFloor(g,f,px,py,k){var i,n;
if(f=='o'){g.fillStyle='#0a1318';g.fillRect(px,py,k,k);g.fillStyle=C.ring;g.fillRect(px+Math.round(k/2)-1,py+Math.round(k/2)-1,2,2);return;}
g.fillStyle=own(BFLOOR,f)||C.bed;g.fillRect(px,py,k,k);g.strokeStyle='rgba(0,0,0,0.42)';g.lineWidth=1;
if(f=='k'){bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));return;}
g.beginPath();
if(f=='w'){n=Math.max(2,Math.round(k/8));for(i=1;i<n;i++){g.moveTo(px,py+Math.round(i*k/n)+0.5);g.lineTo(px+k,py+Math.round(i*k/n)+0.5);}}
else if(f=='s'){g.moveTo(px,py+Math.round(k/2)+0.5);g.lineTo(px+k,py+Math.round(k/2)+0.5);g.moveTo(px+Math.round(k/3)+0.5,py);g.lineTo(px+Math.round(k/3)+0.5,py+k/2);g.moveTo(px+Math.round(2*k/3)+0.5,py+k/2);g.lineTo(px+Math.round(2*k/3)+0.5,py+k);}
g.stroke();
if(f=='e'||f=='n'){g.fillStyle=f=='e'?'rgba(0,0,0,0.45)':'rgba(123,228,149,0.2)';g.fillRect(px+Math.round(k*0.24),py+Math.round(k*0.3),2,2);g.fillRect(px+Math.round(k*0.64),py+Math.round(k*0.62),2,2);g.fillRect(px+Math.round(k*0.4),py+Math.round(k*0.8),1,1);}
}
// One piece on a tile k pixels a side. across: a door or window runs west to east; face: the way a brace looks to its wall.
function bPiece(g,p,px,py,k,across,faint,face){var d=bKind(p),col=own(BWALL,p)||BLIGHT,m,i,t;g.save();if(faint)g.globalAlpha=g.globalAlpha*faint;g.lineWidth=1;g.strokeStyle=BINK;
if(d=='wall'){g.fillStyle=col;g.fillRect(px,py,k,k);
if(p=='X'){g.strokeStyle='rgba(0,0,0,0.4)';bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));g.strokeStyle=BINK;}
g.strokeRect(px+0.5,py+0.5,k-1,k-1);g.strokeStyle='rgba(0,0,0,0.45)';g.beginPath();
if(p=='T'){g.moveTo(px+1,py+Math.round(k/2)+0.5);g.lineTo(px+k-1,py+Math.round(k/2)+0.5);}
if(p=='S'){g.moveTo(px+1,py+Math.round(k/2)+0.5);g.lineTo(px+k-1,py+Math.round(k/2)+0.5);g.moveTo(px+Math.round(k/2)+0.5,py+1);g.lineTo(px+Math.round(k/2)+0.5,py+k/2);}
g.stroke();}
else if(d=='window'){t=Math.max(4,Math.round(k/3));m=Math.round((k-t)/2);g.fillStyle=col;
if(across){g.fillRect(px,py+m,k,t);g.strokeRect(px+0.5,py+m+0.5,k-1,t-1);g.fillStyle='#bfe3f2';g.fillRect(px+3,py+m+2,k-6,t-4);}
else{g.fillRect(px+m,py,t,k);g.strokeRect(px+m+0.5,py+0.5,t-1,k-1);g.fillStyle='#bfe3f2';g.fillRect(px+m+2,py+3,t-4,k-6);}}
else if(d=='door'){t=Math.max(3,Math.round(k/6));g.fillStyle=col;g.strokeStyle=col;g.lineWidth=Math.max(1.5,k/14);g.beginPath();
if(across){g.fillRect(px,py+k/2-t/2,t,t);g.fillRect(px+k-t,py+k/2-t/2,t,t);g.moveTo(px+t,py+k/2);g.lineTo(px+t,py+2);g.stroke();g.lineWidth=1;g.beginPath();g.arc(px+t,py+k/2,k/2-2,-Math.PI/2,0);g.stroke();}
else{g.fillRect(px+k/2-t/2,py,t,t);g.fillRect(px+k/2-t/2,py+k-t,t,t);g.moveTo(px+k/2,py+t);g.lineTo(px+k-2,py+t);g.stroke();g.lineWidth=1;g.beginPath();g.arc(px+k/2,py+t,k/2-2,0,Math.PI/2);g.stroke();}}
else if(d=='pillar'){g.strokeStyle=BLIGHT;
if(p=='R'){m=Math.round(k*0.26);g.fillStyle='#8a5a2b';g.fillRect(px+m,py+m,k-2*m,k-2*m);g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);g.beginPath();g.moveTo(px+m,py+m);g.lineTo(px+k-m,py+k-m);g.moveTo(px+k-m,py+m);g.lineTo(px+m,py+k-m);g.stroke();}
else if(p=='Y'){m=Math.round(k*0.14);t=Math.max(3,Math.round(k*0.2));g.fillStyle='#8a5a2b';g.beginPath();g.rect(px+m+0.5,py+m+0.5,k-2*m-1,t);g.rect(px+Math.round(k/2-t/2)+0.5,py+m+t+0.5,t,k-2*m-t-1);g.fill();g.stroke();g.beginPath();g.moveTo(px+m+2,py+m+t+1);g.lineTo(px+Math.round(k/2-t/2),py+k*0.6);g.moveTo(px+k-m-2,py+m+t+1);g.lineTo(px+Math.round(k/2-t/2)+t+1,py+k*0.6);g.stroke();}
else{g.fillStyle=p=='Q'?'#b5b2a8':'#77726a';g.beginPath();g.arc(px+k/2,py+k/2,k*0.32,0,Math.PI*2);g.fill();g.stroke();if(p=='Q'){g.strokeStyle=BINK;g.beginPath();g.arc(px+k/2,py+k/2,k*0.14,0,Math.PI*2);g.stroke();}}}
else if(d=='stairs'){g.strokeStyle=p=='f'?BLIGHT:BINK;
if(p=='f'){if(g.setLineDash)g.setLineDash([3,2]);}else{g.fillStyle=BLIGHT;g.fillRect(px+2,py+2,k-4,k-4);}
g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);g.beginPath();for(i=1;i<5;i++){m=Math.round(2+i*(k-4)/5)+0.5;g.moveTo(px+2,py+m);g.lineTo(px+k-2,py+m);}g.stroke();
g.fillStyle=p=='f'?BLIGHT:BINK;g.beginPath();g.moveTo(px+k/2,py+3);g.lineTo(px+k/2-k*0.16,py+3+k*0.22);g.lineTo(px+k/2+k*0.16,py+3+k*0.22);g.closePath();g.fill();}
else if(d=='ladder'){m=Math.round(k*0.3);g.lineWidth=Math.max(1.5,k/13);g.strokeStyle='#c98f4e';g.beginPath();g.moveTo(px+m,py+2);g.lineTo(px+m,py+k-2);g.moveTo(px+k-m,py+2);g.lineTo(px+k-m,py+k-2);
for(i=1;i<5;i++){t=Math.round(i*k/5)+0.5;g.moveTo(px+m,py+t);g.lineTo(px+k-m,py+t);}g.stroke();}
else if(d=='brace'){m=k/2;g.translate(px+m,py+m);if(face)g.rotate(Math.atan2(face[0],-face[1]));g.fillStyle=col;g.strokeStyle=BLIGHT;g.beginPath();
// Drawn with the wall side up: a pier and its arch, a wedge, or a bracket.
if(p=='F'){i=k*0.2;g.moveTo(-i,m-2-2*i);g.lineTo(-k*0.07,-m);g.lineTo(k*0.07,-m);g.lineTo(i,m-2-2*i);g.closePath();g.rect(-i,m-2-2*i,2*i,2*i);}
else if(p=='B'){g.moveTo(-k*0.38,-m);g.lineTo(k*0.38,-m);g.lineTo(k*0.15,m-2);g.lineTo(-k*0.15,m-2);g.closePath();}
else{g.moveTo(-k*0.3,-m);g.lineTo(k*0.3,-m);g.lineTo(k*0.1,-m+k*0.36);g.lineTo(-k*0.1,-m+k*0.36);g.closePath();}
g.fill();g.stroke();}
else if(d=='down')bOpening(g,px,py,k);
else if(d=='land'){g.strokeStyle=BLIGHT;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);m=Math.max(2,Math.round(k*0.14));g.fillStyle=BLIGHT;g.fillRect(px+Math.round(k/2)-m,py+Math.round(k/2)-m,2*m,2*m);}
else if(d=='fit'){m=Math.round(k*0.22);g.fillStyle=C.ring;g.fillRect(px+m,py+m,k-2*m,k-2*m);g.strokeStyle=C.stub;g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);}
g.restore();}
// A way down: the opening over stairs or a ladder of the storey below.
function bOpening(g,px,py,k){g.save();g.strokeStyle=BLIGHT;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+2.5,py+2.5,k-5,k-5);if(g.setLineDash)g.setLineDash([]);
g.fillStyle=BLIGHT;g.beginPath();g.moveTo(px+k/2,py+k-4);g.lineTo(px+k/2-k*0.16,py+k-4-k*0.22);g.lineTo(px+k/2+k*0.16,py+k-4-k*0.22);g.closePath();g.fill();g.beginPath();g.moveTo(px+k/2,py+5);g.lineTo(px+k/2,py+k-8);g.stroke();g.restore();}
function bMe(g,cx,cy,k){g.save();g.fillStyle=C.amber;g.strokeStyle=BINK;g.lineWidth=Math.max(1.5,k/14);g.beginPath();g.arc(cx,cy,k*0.24,0,Math.PI*2);g.fill();g.stroke();g.strokeStyle=C.amber;g.lineWidth=1.5;g.beginPath();g.arc(cx,cy,k*0.4,0,Math.PI*2);g.stroke();g.restore();}
// The supports that hold the floor of entry E: those of the storey under it on its level, and under an upper level's own floor those of the level below.
function bHolders(E){var a=BLD.supports||[],o=[],i,q,s=Number(E.s)||0,lv=Number(E.lv)||0;
for(i=0;i<a.length;i++){q=a[i];if(!q||q.length<5)continue;
if(s?(q[2]==lv&&q[3]==s-1):(lv>0&&q[2]==lv-1&&q[3]==0))o.push(q);}
return o;}
function bRings(g,hs,q,F){var w=q.w,h=q.h,k=q.k,m=[],i,c,r,s,n,x0,y0,x1,y1;
for(i=0;i<hs.length;i++){s=hs[i];n=Math.max(0,Number(s[4])||0);for(r=Math.max(0,s[1]-n);r<=Math.min(h-1,s[1]+n);r++)for(c=Math.max(0,s[0]-n);c<=Math.min(w-1,s[0]+n);c++)m[r*w+c]=1;}
function at(c,r){return c>=0&&r>=0&&c<w&&r<h&&m[r*w+c];}
// everything they reach between them: lit where no floor is laid yet, and its edge
g.save();g.fillStyle='rgba(159,232,240,0.13)';
for(r=0;r<h;r++)for(c=0;c<w;c++)if(at(c,r)&&(bch(F,c,r)==' '||bch(F,c,r)=='o'))g.fillRect(q.ox+c*k,q.oy+r*k,k,k);
g.strokeStyle=C.mid;g.lineWidth=1;g.beginPath();
for(r=0;r<h;r++)for(c=0;c<w;c++){if(!at(c,r))continue;x0=q.ox+c*k;y0=q.oy+r*k;x1=x0+k;y1=y0+k;
if(!at(c,r-1)){g.moveTo(x0,y0);g.lineTo(x1,y0);}if(!at(c,r+1)){g.moveTo(x0,y1);g.lineTo(x1,y1);}
if(!at(c-1,r)){g.moveTo(x0,y0);g.lineTo(x0,y1);}if(!at(c+1,r)){g.moveTo(x1,y0);g.lineTo(x1,y1);}}
g.stroke();
// a pillar or beam reaches further than a wall: its own square
g.strokeStyle=C.hot;g.fillStyle=C.hot;g.lineWidth=1;
for(i=0;i<hs.length;i++){s=hs[i];n=Number(s[4])||0;if(n<2)continue;
x0=Math.max(0,s[0]-n);y0=Math.max(0,s[1]-n);x1=Math.min(w-1,s[0]+n);y1=Math.min(h-1,s[1]+n);
if(g.setLineDash)g.setLineDash([4,3]);g.strokeRect(q.ox+x0*k+3.5,q.oy+y0*k+3.5,(x1-x0+1)*k-7,(y1-y0+1)*k-7);if(g.setLineDash)g.setLineDash([]);
c=q.ox+s[0]*k+k/2;r=q.oy+s[1]*k+k/2;n=Math.max(3,k*0.12);g.beginPath();g.moveTo(c,r-n);g.lineTo(c+n,r);g.lineTo(c,r+n);g.lineTo(c-n,r);g.closePath();g.fill();}
g.restore();}
function bCab(v){return v=='c'||v=='u'||v=='d'||v=='b'||v=='!';}
function bSha(v){return v=='s'||v=='U'||v=='D'||v=='B'||v=='?';}
function bPip(v){return v=='p';}
// A run of pipe: a blue bar with a dark bore.
function bPSeg(g,x0,y0,x1,y1,k){var lw=Math.max(3,Math.round(k*0.14));g.save();g.lineCap='butt';g.strokeStyle=BSV.pipe;g.lineWidth=lw;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();
if(lw>=4){g.strokeStyle=BINK;g.lineWidth=Math.max(1,Math.round(lw/3));g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();}g.restore();}
// A run of cable or line shaft from x0,y0 to x1,y1 on tiles k a side: a shaft is a pale bar with a dark core.
function bSeg(g,cab,x0,y0,x1,y1,k){var lw=cab?Math.max(2,Math.round(k/11)):Math.max(3,Math.round(k*0.2));g.save();g.lineCap='butt';
g.strokeStyle=cab?BSV.cable:BSV.shaft;g.lineWidth=lw;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();
if(!cab&&lw>=3){g.strokeStyle=BINK;g.lineWidth=1;g.beginPath();g.moveTo(x0,y0);g.lineTo(x1,y1);g.stroke();}
g.restore();}
// What runs through a tile: toward each neighbour of its own sort, or a short piece of it alone.
function bRun(g,V,c,r,px,py,k){var v=bch(V,c,r),D=[[0,-1],[1,0],[0,1],[-1,0]],i,n=0,cab=bCab(v),pip=bPip(v),is=cab?bCab:pip?bPip:bSha,cx=px+Math.round(k/2),cy=py+Math.round(k/2),lw,seg=pip?function(a,b,x,y){bPSeg(g,a,b,x,y,k);}:function(a,b,x,y){bSeg(g,cab,a,b,x,y,k);};
if(!cab&&!pip&&!bSha(v))return;
for(i=0;i<4;i++)if(is(bch(V,c+D[i][0],r+D[i][1]))){n++;seg(cx,cy,D[i][0]?(D[i][0]>0?px+k:px):cx,D[i][1]?(D[i][1]>0?py+k:py):cy);}
if(!n)seg(px+Math.round(k*0.2),cy,px+k-Math.round(k*0.2),cy);
if(cab){lw=Math.max(2,Math.round(k/11));g.fillStyle=BSV.cable;g.fillRect(cx-lw/2,cy-lw/2,lw,lw);}}
function bTri(g,cx,tip,base,hw){g.beginPath();g.moveTo(cx,tip);g.lineTo(cx-hw,base);g.lineTo(cx+hw,base);g.closePath();g.fill();}
// A cable riser (a ring) or a gear box (a square) with the storeys it joins: up, down, both, or in red none.
function bSvSym(g,v,px,py,k){var ring=bCab(v),bad=v=='!'||v=='?',col=bad?C.red:ring?BSV.cable:BSV.shaft,cx=px+k/2,cy=py+k/2,m=Math.round(k*0.16),upw=v=='u'||v=='U'||v=='b'||v=='B',dn=v=='d'||v=='D'||v=='b'||v=='B';
if(v=='c'||v=='s'||v=='p'||(!ring&&!bSha(v)))return;
g.save();g.fillStyle=bad?'#3a0f0b':BINK;g.strokeStyle=col;g.lineWidth=Math.max(1.5,k/14);g.beginPath();
if(ring)g.arc(cx,cy,k*0.36,0,Math.PI*2);else g.rect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);
g.fill();g.stroke();g.fillStyle=col;
if(bad){g.font='bold '+Math.max(8,Math.round(k*0.56))+'px '+FONT;g.textAlign='center';g.textBaseline='middle';g.fillText(v,cx,cy+Math.max(1,k*0.03));}
else if(upw&&dn){bTri(g,cx,cy-k*0.27,cy-k*0.06,k*0.15);bTri(g,cx,cy+k*0.27,cy+k*0.06,k*0.15);}
else if(upw)bTri(g,cx,cy-k*0.2,cy+k*0.13,k*0.19);
else if(dn)bTri(g,cx,cy+k*0.2,cy-k*0.13,k*0.19);
g.restore();}
// A floor by the water standing on it: full to the ceiling is pale, hatched and framed.
function bWater(g,a,px,py,k){var W=own(BWA,a)||BWA['0'];g.fillStyle=W[0];g.fillRect(px,py,k,k);
if(a=='4'){g.save();g.strokeStyle='#1c5f9c';g.lineWidth=Math.max(1,k/16);bHatch(g,px,py,k,Math.max(4,Math.round(k/4)));g.strokeStyle=C.hot;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);g.restore();}}
function bWay(p){return p=='^'||p=='v'||p=='x'||p=='f'||p=='U'||p=='H'||p=='D';}
// The frame of a way off the storey: green, or amber for stairs still folded up.
function bWayMark(g,p,px,py,k){g.save();g.strokeStyle=p=='f'?C.amber:C.green;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);g.restore();}
// The way out of a tile with a hill step, [dx,dy]: toward the side with no floor.
function bOut(F,c,r){var D=[[0,-1],[1,0],[0,1],[-1,0]],i,f;for(i=0;i<4;i++){f=bch(F,c+D[i][0],r+D[i][1]);if(f==' '||f=='o')return D[i];}return [0,-1];}
// A step off onto the hill beside: an arrow out over the edge of the floor.
function bStep(g,px,py,k,dir){var m=k/2;g.save();g.translate(px+m,py+m);g.rotate(Math.atan2(dir[0],-dir[1]));
g.fillStyle='rgba(123,228,149,0.2)';g.fillRect(-m,-m,k,k);g.fillStyle=C.green;g.strokeStyle=C.green;
g.lineWidth=Math.max(2,k/9);g.beginPath();g.moveTo(0,m-k*0.2);g.lineTo(0,-k*0.1);g.stroke();
g.beginPath();g.moveTo(0,-m+k*0.1);g.lineTo(-k*0.24,-k*0.08);g.lineTo(k*0.24,-k*0.08);g.closePath();g.fill();
g.lineWidth=2;g.beginPath();g.moveTo(-m+2,-m+1);g.lineTo(m-2,-m+1);g.stroke();g.restore();}
// A tile the plan sheet asks something of: its tint and its frame, dashed where nothing is built yet.
function bSheetMark(g,v,px,py,k){var S=own(BSH,v);if(!S)return;g.save();g.fillStyle=S[0];g.fillRect(px,py,k,k);g.strokeStyle=S[1];
if(v=='-'){g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(px+1.5,py+1.5,k-3,k-3);}
else{g.lineWidth=v=='~'?2:1;g.strokeRect(px+g.lineWidth/2+1,py+g.lineWidth/2+1,k-g.lineWidth-2,k-g.lineWidth-2);}
g.restore();}
// What the plan asks of the tile: its piece, or for boards, roofing or a floor alone a small mark of it.
function bPlanned(g,P,c,r,px,py,k,faint){var p=bch(P,c,r),m=Math.round(k*0.3),i,n;
if(!own(BSN,p)){if(bKind(p))bPiece(g,p,px,py,k,bAcross(P,c,r),faint,bFace(P,c,r,p));return;}
g.save();g.globalAlpha=g.globalAlpha*(faint||1)*0.7;g.strokeStyle=BLIGHT;g.fillStyle=BLIGHT;g.lineWidth=1;g.beginPath();
if(p=='r'){g.moveTo(px+k/2,py+m);g.lineTo(px+k-m,py+k-m);g.lineTo(px+m,py+k-m);g.closePath();g.stroke();}
else if(p=='l'){n=Math.max(2,Math.round((k-2*m)/4));for(i=0;i<=n;i++){g.moveTo(px+m,py+m+Math.round(i*(k-2*m)/n)+0.5);g.lineTo(px+k-m,py+m+Math.round(i*(k-2*m)/n)+0.5);}g.stroke();}
else g.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);
g.restore();}
// Words in the middle of the glass, broken to its width.
function bWords(g,t,W,H){var w=String(t).toUpperCase().split(' '),L=[],l='',i;g.fillStyle=C.dim;g.textAlign='center';g.textBaseline='middle';g.font='13px '+FONT;
for(i=0;i<w.length;i++){if(l&&g.measureText(l+' '+w[i]).width>W-24){L.push(l);l=w[i];}else l=l?l+' '+w[i]:w[i];}
if(l)L.push(l);for(i=0;i<L.length;i++)g.fillText(L[i],W/2,H/2+(i-(L.length-1)/2)*18);}
function bDraw(d,E,G,over,pg,hs){
var sup=pg=='SUPPORT',svc=pg=='SERVICES',wat=pg=='WATER',exi=pg=='EXITS',she=pg=='SHEET',flat=svc||exi||she,a,v;
var box=$('bp_box'),cv=$('bp_cv'),W=box.clientWidth,H=box.clientHeight,w=Number(d.w)||0,h=Number(d.h)||0,c,r,f,p,gr,px,py,gf,gp,i;
BLD.geo=null;if(W<50||H<50)return;
if(cv.width!=W||cv.height!=H){cv.width=W;cv.height=H;}
var g=cv.getContext('2d');g.setTransform(1,0,0,1,0,0);g.globalAlpha=1;g.fillStyle=C.bg;g.fillRect(0,0,W,H);
g.lineJoin='miter';g.lineCap='butt';if(g.setLineDash)g.setLineDash([]);
if(!E||w<1||h<1){g.fillStyle=C.dim;g.textAlign='center';g.textBaseline='middle';g.font='13px '+FONT;g.fillText(String(d.none||'Reading the building...').toUpperCase(),W/2,H/2);return;}
if(she&&!d.sheet){bWords(g,'Hold a pegged-out or traced house plan to check it against the building',W,H);return;}
var k=Math.max(6,Math.min(46,Math.floor((W-16)/w),Math.floor((H-16)/h))),ox=Math.round((W-k*w)/2),oy=Math.round((H-k*h)/2),q={ox:ox,oy:oy,k:k,w:w,h:h};
BLD.geo=q;
var held={};for(i=0;i<hs.length;i++)held[hs[i][0]+','+hs[i][1]]=1;
for(r=0;r<h;r++)for(c=0;c<w;c++){px=ox+c*k;py=oy+r*k;f=bch(E.f,c,r);p=bch(E.p,c,r);gr=bch(E.g,c,r);
gf=G?bch(G.f,c,r):' ';gp=G?bch(G.p,c,r):' ';
if(f!=' '){if(sup&&f!='o'){g.fillStyle=own(BGR,gr)?BGR[gr][0]:'#0d1c24';g.fillRect(px,py,k,k);}
else if(wat&&f!='o')bWater(g,bch(E.a,c,r),px,py,k);
else if(flat&&f!='o'){g.fillStyle=BSV.floor;g.fillRect(px,py,k,k);}
else bFloor(g,f,px,py,k);}
else if(gf!=' '&&gf!='o'&&!over){g.globalAlpha=flat?0.1:sup||wat?0.14:0.26;bFloor(g,gf,px,py,k);g.globalAlpha=1;}
if(p==' '&&gp!=' '){
if(!over&&(gp=='U'||gp=='H'||gp=='^')){g.globalAlpha=svc||wat?0.3:0.75;bOpening(g,px,py,k);g.globalAlpha=1;if(exi)bWayMark(g,'v',px,py,k);}
else if(gp!='v'&&gp!='x'&&gp!='f'&&gp!='E')bPiece(g,gp,px,py,k,bAcross(G.p,c,r),sup&&held[c+','+r]?0.7:wat||flat?0.16:0.3,bFace(G.p,c,r,gp));}
if(p!=' ')bPiece(g,p,px,py,k,bAcross(E.p,c,r),sup?0.8:svc||she?0.3:wat?0.55:exi&&!bWay(p)?0.3:0,bFace(E.p,c,r,p));}
// the grid, the sheet's edge and the tiles at fault
g.strokeStyle='rgba(159,232,240,0.07)';g.lineWidth=1;g.beginPath();
for(i=1;i<w;i++){g.moveTo(ox+i*k+0.5,oy);g.lineTo(ox+i*k+0.5,oy+h*k);}for(i=1;i<h;i++){g.moveTo(ox,oy+i*k+0.5);g.lineTo(ox+w*k,oy+i*k+0.5);}g.stroke();
g.strokeStyle=C.ring;g.strokeRect(ox-0.5,oy-0.5,w*k+1,h*k+1);
if(sup&&hs.length)bRings(g,hs,q,E.f);
if(svc){for(r=0;r<h;r++)for(c=0;c<w;c++)bRun(g,E.v,c,r,ox+c*k,oy+r*k,k);
for(r=0;r<h;r++)for(c=0;c<w;c++){v=bch(E.v,c,r);if(v==' '||v=='c'||v=='s'||v=='p')continue;px=ox+c*k;py=oy+r*k;bSvSym(g,v,px,py,k);
if(v=='!'||v=='?'){g.strokeStyle=C.red;g.lineWidth=2;g.strokeRect(px+1,py+1,k-2,k-2);}}}
if(she&&E.ps instanceof Array)for(r=0;r<h;r++)for(c=0;c<w;c++){v=bch(E.ps,c,r);if(!own(BSH,v))continue;px=ox+c*k;py=oy+r*k;
bSheetMark(g,v,px,py,k);bPlanned(g,E.pp,c,r,px,py,k,v=='+'?0:v=='~'?0.75:0.45);}
if(exi)for(r=0;r<h;r++)for(c=0;c<w;c++){px=ox+c*k;py=oy+r*k;p=bch(E.p,c,r);
if(bch(E.x,c,r)=='h'){bStep(g,px,py,k,bOut(E.f,c,r));bWayMark(g,'h',px,py,k);}else if(bWay(p))bWayMark(g,p,px,py,k);}
g.strokeStyle=C.red;g.lineWidth=2;if(pg=='PLAN'||sup)for(r=0;r<h;r++)for(c=0;c<w;c++)if(bch(E.g,c,r)=='r'){px=ox+c*k;py=oy+r*k;g.strokeRect(px+2,py+2,k-4,k-4);
g.beginPath();g.moveTo(px+2,py+2);g.lineTo(px+k-2,py+k-2);g.moveTo(px+k-2,py+2);g.lineTo(px+2,py+k-2);g.globalAlpha=sup?0.55:0.4;g.stroke();g.globalAlpha=1;}
if(d.me&&Number(d.storey)==Number(d.here)&&d.me[0]>=0&&d.me[1]>=0&&d.me[0]<w&&d.me[1]<h)bMe(g,ox+d.me[0]*k+k/2,oy+d.me[1]*k+k/2,k);
if(BLD.sel){g.strokeStyle=C.hot;g.lineWidth=2;g.strokeRect(ox+BLD.sel[0]*k+1,oy+BLD.sel[1]*k+1,k-2,k-2);}
// north
g.fillStyle=C.dim;g.font='10px '+FONT;g.textAlign='center';g.textBaseline='alphabetic';if(oy>=14)g.fillText('N',ox+w*k/2,oy-4);
}
function bTile(){
var s=BLD.sel,E=BLD.E,pg=BLD.page,h,f,p,G,v,t1='',t2='',c2=C.fg;
if(!s||!E){put('bp_tn','');put('bp_tile','<div class="hint" style="margin:0">Click a tile of the plan to ask '+(own(BASK,pg)||BASK.PLAN)+'.</div>');return;}
f=bch(E.f,s[0],s[1]);p=bch(E.p,s[0],s[1]);
put('bp_tn',(s[0]+1)+', '+(s[1]+1));
// the first line names the tile, the second is what this page says of it
if(pg=='SERVICES'){v=bch(E.v,s[0],s[1]);if(own(BVN,v)){t1=up(BVN[v]);if(own(BVJ,v)){t2=BVJ[v];c2=v=='!'||v=='?'?C.red:bCab(v)?BSV.cable:BSV.shaft;}}else if(f!=' ')t2='NOTHING RUNS HERE',c2=C.dim;}
else if(pg=='WATER'){G=f!=' '&&f!='o'?own(BWA,bch(E.a,s[0],s[1])):null;if(G){t2=G[2];c2=G[1];}}
else if(pg=='SHEET'){v=bch(E.ps,s[0],s[1]);G=own(BSH,v);if(G){p=bch(E.pp,s[0],s[1]);t1='PLAN: '+up(own(BSN,p)||own(BPN,p)||'');t2=G[2];c2=G[1];}else t2=E.plan===undefined||E.plan===null?'THE PLAN DOES NOT REACH THIS STOREY':'NOTHING PLANNED HERE',c2=C.dim;p=bch(E.p,s[0],s[1]);}
else if(pg=='EXITS'){if(bch(E.x,s[0],s[1])=='h'){t1='STEP ONTO THE HILL';t2='A WAY OFF THIS STOREY';c2=C.green;}else if(own(BXW,p)){t2=BXW[p];c2=p=='f'?C.amber:C.green;}}
else{G=own(BGR,bch(E.g,s[0],s[1]));if(G){t2=G[2];c2=G[1];}}
h='<div class="bt1">'+(t1||up(p!=' '?own(BPN,p)||'':f!=' '?own(BFN,f)||'':'nothing here')+(p!=' '&&f!=' '&&f!='o'?' <small>ON '+up(own(BFN,f)||'')+'</small>':''))+'</div>';
if(t2)h+='<div class="bt2" style="color:'+c2+'">'+t2+'</div>';
if(bFishable(pg,p))h+='<div class="bfk"><button id="bp_fc" onclick="bFish(\'fish_cable\')" title="Fish a cable through this wall from a coil you carry, cutting a chase first if it has none: C"><u>C</u>FISH CABLE</button><button id="bp_fp" onclick="bFish(\'fish_pipe\')" title="Work the pipe beside this wall into it with a wrench you carry, cutting a chase first if it has none: P"><u>P</u>FISH PIPE</button></div>';
h+='<div class="bt3">'+esc(BLD.said||'')+'</div>';
put('bp_tile',h);
}
// The answer to a tile asked about stays in the TILE box after the status line lets it go.
function bSaid(t){if(R.kind!='building'||!BLD.ask||!t)return;if(new Date().getTime()-BLD.ask<BLD.askw){BLD.said=String(t);bTile();}BLD.ask=0;BLD.askw=4000;}
// A built wall of the storey stood on, picked on SERVICES: a cable or a pipe can be fished through it.
function bFishable(pg,p){return pg=='SERVICES'&&bKind(p)=='wall'&&p!='X'&&BLD.shown==BLD.here&&!!BLD.sel;}
// Fishing takes a while (a chase first, then the run): its answer may come long after the click.
function bFish(o){var s=BLD.sel;if(!s||!bFishable(BLD.page,bch(BLD.E&&BLD.E.p,s[0],s[1])))return;BLD.said='Working on the wall...';BLD.ask=new Date().getTime();BLD.askw=40000;bTile();go(o,s[0]+','+s[1]);flash(o=='fish_cable'?'bp_fc':'bp_fp');}
function bClick(e){e=e||window.event;var q=BLD.geo,cv=$('bp_cv');if(!q||R.kind!='building')return;
var b=cv.getBoundingClientRect(),c=Math.floor((e.clientX-b.left-q.ox)/q.k),r=Math.floor((e.clientY-b.top-q.oy)/q.k);
if(c<0||r<0||c>=q.w||r>=q.h)return;
BLD.sel=[c,r];BLD.said='';BLD.ask=new Date().getTime();go('inspect',c+','+r);render();}
function bKey(E,G,over,pg,hs,me){
var sup=pg=='SUPPORT',it=[],i,c,vs,strip=false,far=false,order='TSCXDNMRPYQBKWFUH^vxfE',fl='wscneko',h='',note='',room=Math.max(1,Math.floor(($('bp_ksec').clientHeight-22)/17));
if(sup){it.push(['g','g','ROOM TO SPARE'],['g','a','AT ITS LIMIT'],['g','r','SAGGING, HELD BY NOTHING'],['g','n','HULL OR AS LAID']);
for(i=0;i<hs.length;i++)if(Number(hs[i][4])>=2)far=true;
if(hs.length)it.push(['u','','IN REACH OF A SUPPORT']);
if(far)it.push(['d','','A PILLAR OR BEAM']);
if(!hs.length)note=(Number(E.s)||0)<0||!(Number(E.lv)||0)&&!(Number(E.s)||0)?'The ground carries this storey.':'No support is seen under this storey.';}
else if(pg=='SERVICES'){vs=E.v instanceof Array?E.v.join(''):'';order='cpsudb!UDB?';
for(i=0;i<order.length;i++){c=order.charAt(i);if(vs.indexOf(c)>=0)it.push(['v',c,BVK[c]]);}
if(!it.length)note='Nothing runs through this storey.';
// a short key keeps the faults: they go first
if(it.length>room)it.sort(function(x,y){return (y[1]=='!'||y[1]=='?'?1:0)-(x[1]=='!'||x[1]=='?'?1:0);});}
else if(pg=='WATER'){for(i=0;i<5;i++)it.push(['a',String(i),BWA[i][2]]);
// no room for the five bands: one row of them, shallow to deep
if(room<5){for(i=0;i<5;i++)h+='<canvas id="bpk'+i+'" width="16" height="16" style="margin-right:'+(i<4?2:7)+'px"></canvas>';h='<div class="bl">'+h+'<span>DRY TO FULL</span></div>';room=5;strip=true;}}
else if(pg=='SHEET'){if(E.ps instanceof Array)it.push(['q','+',BSH['+'][2]],['q','~',BSH['~'][2]],['q','-',BSH['-'][2]]);
else note='Not on the plan.';
if(me)it.push(['m','','YOU']);}
else if(pg=='EXITS'){order='^vxfUHD';vs=E.p.join('');
if(E.x instanceof Array&&E.x.join('').indexOf('h')>=0)it.push(['h','','STEP ONTO THE HILL']);
for(i=0;i<order.length;i++){c=order.charAt(i);if(vs.indexOf(c)>=0)it.push(['w',c,up(BPN[c])]);}
if(!it.length)note='No way up, down or out is seen on this storey.';
if(me)it.push(['m','','YOU']);}
else{if(me)it.push(['m','','YOU']);
for(i=0;i<order.length;i++){c=order.charAt(i);if(E.p.join('').indexOf(c)>=0)it.push(['p',c,up(BPN[c])]);}
for(i=0;i<fl.length;i++){c=fl.charAt(i);if(own(BFN,c)&&E.f.join('').indexOf(c)>=0)it.push(['f',c,up(BFN[c])]);}
if(G)it.push(['b','',over?'GROUND FLOOR, FAINT':'STOREY BELOW, FAINT']);}
if(note)room--;if(it.length>room)it=it.slice(0,Math.max(0,room));
if(!strip)for(i=0;i<it.length;i++)h+='<div class="bl"><canvas id="bpk'+i+'" width="16" height="16"></canvas><span>'+it[i][2]+'</span></div>';
if(note)h+='<div class="hint" style="margin-top:3px">'+note+'</div>';
if(PUT.bp_key===h)return;put('bp_key',h);
for(i=0;i<it.length;i++){var g=$('bpk'+i).getContext('2d'),t=it[i][0];c=it[i][1];g.fillStyle=t=='p'||t=='m'||t=='b'?'#0d1c24':t=='v'||t=='w'||t=='h'||t=='q'?BSV.floor:C.bg;g.fillRect(0,0,16,16);
if(t=='q')bSheetMark(g,c,0,0,16);else
if(t=='v'){if(c=='c'||c=='s')bSeg(g,c=='c',0,8,16,8,16);else if(c=='p')bPSeg(g,0,8,16,8,16);else bSvSym(g,c,0,0,16);}
else if(t=='a')bWater(g,c,0,0,16);
else if(t=='h'){bStep(g,0,0,16,[0,-1]);}
else if(t=='w'){bPiece(g,c,0,0,16,true,0,[0,-1]);bWayMark(g,c,0,0,16);}
else if(t=='g'){g.fillStyle=BGR[c][0];g.fillRect(0,0,16,16);if(c=='r'){g.strokeStyle=C.red;g.lineWidth=2;g.strokeRect(2,2,12,12);}}
else if(t=='u'){g.fillStyle='rgba(159,232,240,0.2)';g.fillRect(0,0,16,16);g.strokeStyle=C.mid;g.lineWidth=1;g.strokeRect(0.5,0.5,15,15);}
else if(t=='d'){g.strokeStyle=C.hot;g.lineWidth=1;if(g.setLineDash)g.setLineDash([3,2]);g.strokeRect(2.5,2.5,11,11);if(g.setLineDash)g.setLineDash([]);g.fillStyle=C.hot;g.beginPath();g.moveTo(8,5);g.lineTo(11,8);g.lineTo(8,11);g.lineTo(5,8);g.closePath();g.fill();}
else if(t=='m')bMe(g,8,8,16);
else if(t=='p')bPiece(g,c,0,0,16,true,0,[0,-1]);
else if(t=='f')bFloor(g,c,0,0,16);
else if(t=='b')bPiece(g,'S',0,0,16,true,0.3,null);}
}
function building(d){
var pg=own(BASK,String(R.page))?String(R.page):'PLAN',sup=pg=='SUPPORT',host=$('p_building_'+pg),body=$('bp_body'),i,h='',fn;
if(BLD.page!=pg){BLD.page=pg;BLD.said='';BLD.ask=0;}
if(body.parentNode!=host)host.appendChild(body);
if(d.storeys instanceof Array){BLD.storeys=d.storeys;}
if(d.supports instanceof Array)BLD.supports=d.supports;
// the faults of the page shown; a reading without them falls back to SUPPORT's
var fby=d.faults_by&&own(d.faults_by,pg);
var S=BLD.storeys||[],names=d.names||[],faults=fby instanceof Array?fby:d.faults||[],n=Number(d.storey)||1,here=Number(d.here)||0,E=d.none?null:S[n-1]||null,size=d.w+'x'+d.h;
if(E&&!(E.f instanceof Array&&E.p instanceof Array))E=null;
if(BLD.shown!=n||BLD.size!=size||!E){BLD.shown=n;BLD.size=size;BLD.sel=null;BLD.said='';BLD.ask=0;}
BLD.here=here;
BLD.E=E;
// what shows faint under it: the storey below, or over a storey under the floor the ground floor's walls
var G=null,over=false,bad=E?(pg=='EXITS'?(E.noexit?1:0):Number(faults[n-1])||0):0;
if(E){if((Number(E.s)||0)<0){over=true;for(i=0;i<S.length;i++)if(S[i]&&S[i].lv==E.lv&&!S[i].s)G=S[i];}
else if((Number(E.s)||0)>0||(Number(E.lv)||0)>0)G=S[n-2]||null;}
if(G&&!(G.f instanceof Array&&G.p instanceof Array))G=null;
var hs=E&&sup?bHolders(E):[];
var slim=$('bp_main').clientWidth<520;
var sub={SUPPORT:'WHAT HOLDS IT UP',SERVICES:'CABLES, PIPES AND SHAFTS',WATER:'STANDING WATER',EXITS:'WAYS OFF IT'};
// the sheet and the plan storey it shows here; a long name gives way to the storey alone
if(pg=='SHEET'&&E&&d.sheet){var ps=E.plan===undefined||E.plan===null?'':up(E.plan_name||'storey '+E.plan);
sub.SHEET=!ps?'THE PLAN DOES NOT REACH THIS STOREY':(String(d.sheet).length+ps.length>Math.floor(($('bp_main').clientWidth-200)/8.8)-String(names[n-1]||'').length-5?'PLAN':up(d.sheet))+', '+ps;}
var bw=!bad?'':pg=='SHEET'?bad+(slim?' LEFT':' TO BUILD'):pg=='EXITS'?'NO WAY OFF':pg=='WATER'?bad+(slim?' DEEP':bad==1?' TILE IN DEEP WATER':' TILES IN DEEP WATER'):pg=='SERVICES'?bad+(slim?' LOOSE':' JOINED TO NOTHING'):bad+(slim?'':bad==1?' TILE':' TILES')+' AT FAULT';
put('bp_h',(E?up(names[n-1]||'Storey '+n):pg)+(E&&own(sub,pg)&&!slim?' - '+sub[pg]:'')+'<span>'+bw+(bad&&E&&!slim?' &middot; ':'')+(E&&!(slim&&bad)?d.w+' x '+d.h+(slim?'':' TILES'):'')+'</span>');
for(i=names.length-1;i>=0;i--){fn=Number(faults[i])||0;h+='<div class="bs'+(i+1==n?' on':'')+'" onclick="bGo(\'storey\','+(i+1)+')" title="'+esc(names[i])+(i+1==here?', where you are':'')+(fn>0?pg=='EXITS'?', no way off':pg=='SHEET'?', '+fn+' to build':', '+fn+' at fault':'')+'"><span class="bn">'+up(names[i])+'</span>'+(fn>0?'<span class="bf"'+(pg=='SHEET'?' style="color:#ffb53d"':'')+'><i'+(pg=='EXITS'?' style="margin-right:0"':pg=='SHEET'?' style="background:#ffb53d"':'')+'></i>'+(pg=='EXITS'?'':fn)+'</span>':'')+(i+1==here?'<span class="bu">YOU</span>':'')+'</div>';}
var list=$('bp_list'),ksec=$('bp_ksec'),Hs=$('bp_side').clientHeight,was=PUT.bp_list,on,warn=$('bp_warn'),won=!!(E&&pg=='EXITS'&&E.noexit),cv=$('bp_cv'),ask='Click a tile to ask '+BASK[pg];
if(warn.style.display!=(won?'':'none'))warn.style.display=won?'':'none';
if(cv.title!=ask)cv.title=ask;
put('bp_list',h||'<div class="hint" style="margin:0 0 4px 0">No storey to list.</div>');
// a short window or a tall building: the tile box shrinks, then the key gives way to the list, then the list scrolls
$('bp_tile').style.height=((Hs<400?56:108)+(BLD.sel&&E&&bFishable(pg,bch(E.p,BLD.sel[0],BLD.sel[1]))?(Hs<400?32:44):0))+'px';
var avail=Hs-($('bp_ssec').offsetHeight-list.offsetHeight+6)-($('bp_tsec').offsetHeight+6)-(won?warn.offsetHeight+6:0),need=Math.max(1,names.length)*23,keyOn=avail-need>=56;
ksec.style.display=keyOn?'':'none';list.style.maxHeight=Math.max(46,keyOn?need:avail)+'px';
if(was!==h&&list.scrollHeight>list.clientHeight){on=(names.length-n)*23;if(on<list.scrollTop||on+21>list.scrollTop+list.clientHeight)list.scrollTop=Math.max(0,on-Math.floor(list.clientHeight/2)+10);}
put('bp_sn',names.length?n+' OF '+names.length:'');
var cls=function(id,off){var e=$(id),w=(id=='bp_here'?'wide':'')+(off?' dimk':'');if(e.className.replace(' hit','')!=w)e.className=w;};
cls('bp_up',!E||n>=names.length);cls('bp_down',!E||n<=1);cls('bp_here',!E||n==here);cls('bp_trace',!E||n!=here);cls('bp_designer',!E);
bDraw(d,E,G,over,pg,hs);
bTile();
if(E&&keyOn&&(pg!='SHEET'||d.sheet))bKey(E,G,over,pg,hs,n==here);else put('bp_key','');
}
function bSay(d){
if(d.none)return String(d.none);
if(R.page=='SUPPORT')return 'Floors by how they are held: green with a storey to spare, amber at the limit, red sagging or held by nothing. Lit tiles are within reach of the supports under this storey.';
if(R.page=='SERVICES')return 'Cables are yellow lines, pipes blue and line shafts pale bars. A ring is a cable riser, a square a gear box, its arrow the storey it joins. Red joins nothing. Click a wall near you to fish a cable or pipe through it.';
if(R.page=='WATER')return 'Floors by the water standing on them, from dry through deepening blue to full to the ceiling. Click a tile to ask how deep it stands.';
if(R.page=='SHEET')return d.sheet?'The house plan in your hand against what stands here: green is built as planned, amber partly, a dashed frame not yet. Click a tile to ask what is still wanted.':'Hold a pegged-out or traced house plan to check it against the building.';
if(R.page=='EXITS')return 'The ways off this storey in green, the rest faint: ways up and down, stairs, ladders, doors and steps onto the hill beside. Folded stairs are amber.';
return 'One storey as a floor plan, north up, the storey under it drawn faint. Click a tile to ask what stands on it. PageUp and PageDown change the storey, Home is your own.';
}

// ---- the room the character stands in (context_room.dm): ROOM, on the context display
// Names, descriptions, details, exits and fixtures are players' words: always through esc(), never into a script.
var RDIR={north:0,northeast:45,east:90,southeast:135,south:180,southwest:225,west:270,northwest:315};
function rmDir(w){var t=String(w||'');if(t=='here')return '<i class="ra at"></i><span class="rdw amb">HERE</span>';var a=own(RDIR,t);return (a===undefined?'<i class="ra" style="visibility:hidden"></i>':'<i class="ra" style="-ms-transform:rotate('+a+'deg);transform:rotate('+a+'deg)"></i>')+'<span class="rdw">'+up(t)+'</span>';}
function rmDist(n,w){n=Math.round(Number(n)||0);return String(w)=='here'||n<=0?'':n+(n==1?' TILE':' TILES');}
// a row's order carries the row's own key, looked up in the reading the row was drawn from
function rmGo(o,i){var d=R.d||{},l=o=='exit'?d.exits:o=='detail'?d.details:d.fixtures,x=l?l[i]:null;if(x===undefined||x===null)return;go(o,o=='exit'?x.key:o=='detail'?x:x.id);}
function rmKey(o){go(o);flash('rm_'+o);}
function room(d){
var ex=d.exits||[],fx=d.fixtures||[],dt=d.details||[],i,h='',X,in_room=!!(d.size||ex.length||fx.length),named=!!(d.name&&String(d.name).length),txt=String(d.text||''),more=Math.round(Number(d.more)||0),w;
put('rm_hn',!in_room?'':d.described?'DESCRIBED':'NOT DESCRIBED');
$('rm_name').className=!named?'un':String(d.name).length>22?'lg':'';put('rm_name',named?esc(d.name):!in_room?'NO ROOM HERE':'UNNAMED ROOM');
put('rm_meta',in_room?'<span class="s"><span class="k">STOREY</span>'+up(d.storey_word||'')+'</span><span class="s"><span class="k">SIZE</span>'+Math.round(Number(d.size)||0)+(d.size==1?' TILE':' TILES')+'</span>':'<span class="dim">Stand in a closed room to read it.</span>');
$('rm_text').className='scr'+(txt?'':' un');
put('rm_text',!txt&&!in_room?'':'<div>'+(txt?esc(txt):d.described?'Nobody has written what this room looks like. <b>Describe This Room</b> (IC tab) can add it.':'Nobody has described this room. <b>Describe This Room</b> (IC tab) gives it a name, a sentence or two of description and details a visitor can look at.')+'</div>');
$('rm_more').style.display=more>0?'block':'none';put('rm_more','+'+more+' MORE DESCRIPTION'+(more==1?'':'S')+' - KEEP ONE IN DESCRIBE THIS ROOM');
for(i=0;i<dt.length;i++)h+='<button class="rk" onclick="rmGo(\'detail\','+i+')" title=\'Look at this detail: '+esc(dt[i])+'\'>'+esc(dt[i])+'</button>';
put('rm_dn',dt.length?String(dt.length):'');put('rm_det',h||'<div class="rnone" style="padding-top:2px">'+(d.described?'No details to look at.':'None: details come with a description.')+'</div>');
h='';for(i=0;i<ex.length;i++){X=ex[i]||{};w=rmDist(X.dist,X.dir);h+='<div class="rx" onclick="rmGo(\'exit\','+i+')" title=\'Walk to this way out: '+esc(X.name)+'\'>'+rmDir(X.dir)+'<span class="rn">'+esc(X.name)+'</span><span class="rdd">'+w+'</span><span class="rgo">WALK &gt;</span></div>';}
put('rm_xn',ex.length?String(ex.length):'');put('rm_exits',h||'<div class="rnone">'+(in_room?'No way out of this room was found.':'-')+'</div>');
h='';for(i=0;i<fx.length;i++){X=fx[i]||{};w=rmDist(X.dist,X.dir);h+='<div class="rf"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(X.name)+'</span><span class="rc">'+(Number(X.count)>1?'x'+Math.round(Number(X.count)):'')+'</span>'+rmDir(X.dir)+'<span class="rdd">'+w+'</span><button class="rk first" onclick="rmGo(\'walk\','+i+')" title="Walk to it">WALK</button><button class="rk" onclick="rmGo(\'look\','+i+')" title="Look at it, as examining it does">LOOK</button></div>';}
put('rm_fn',fx.length?(fx.length>=20?'NEAREST ':'')+fx.length:'');put('rm_fix',h||'<div class="rnone">'+(in_room?'Nothing stands in this room.':'-')+'</div>');
$('rm_plan').className=d.plan?'last':'last dis';$('rm_plan').title=d.plan?'Open the building plan: B':'No building plan to show from here';
$('rm_home').style.display=d.home?'block':'none';
}
function roomSay(d){
if(!d.size&&!(d.exits||[]).length)return 'You are not standing in a closed room.';
return (d.described?'The room you stand in, as Look Around reads it.':'Nobody has described this room: Describe This Room (IC tab) names it.')+' A way out walks you to it; WALK goes to a fixture and LOOK examines it; a detail key reads it. L opens Look Around, B the building plan'+(d.home?', H your safehouse.':'.');
}

// ---- the safehouse (home_mfd.dm): HOME
// Names are players' words: always through esc(), never into a script. A row's order is found by its number in the reading.
// Orders that take something away go only on a second press of the same key within three seconds.
var HMASK=null;
function hmAsking(k){if(HMASK&&new Date().getTime()-HMASK.t>=3000)HMASK=null;return !!HMASK&&HMASK.k==k;}
function hmTwice(k){if(hmAsking(k)){HMASK=null;return true;}HMASK={k:k,t:new Date().getTime()};setTimeout(function(){if(SHOWN=='home/HOME')render();},3050);render();return false;}
function hmClaim(){var d=R.d||{};if(d.why||d.here!='free'){if(d.why)mfdSay(d.why);return;}go('claim');flash('hm_claim');}
function hmGo(){var H=(R.d||{}).home;if(!H)return;var o=H.keeper?'giveup':'leave';if(hmTwice(o)){go(o);flash('hm_go');}}
function hmFight(){var F=(R.d||{}).fight;if(!F||!F.can)return;if(hmTwice('fight')){go('fight');flash('hm_fight');}}
function hmRow(l,i,o){var x=l?l[i]:null;if(!x)return;if(o=='remove'&&!hmTwice('r'+x.id))return;go(o,x.id);}
function hmPerson(i){hmRow(((R.d||{}).home||{}).people,i,'remove');}
function hmNear(i){hmRow((R.d||{}).near,i,'ask');}
function hmAnswer(i,o){hmRow((R.d||{}).asks,i,o);}
function home(d){
var H=d.home,ps=H?H.people||[]:[],ns=d.near||[],as=d.asks||[],i,h='',X,ask,free=d.inside&&d.here=='free',e=$('hm_here');
e.className=!d.inside?'un':d.here=='yours'?'ok':d.here=='taken'?'no':'';
put('hm_here',!d.inside?'NOT IN A BUILDING':d.here=='yours'?'YOUR SAFEHOUSE':d.here=='taken'?'SOMEONE LIVES HERE':'UNCLAIMED');
put('hm_size',d.inside&&d.size?'<span class="k">SIZE</span>'+Math.round(Number(d.size[0])||0)+' x '+Math.round(Number(d.size[1])||0)+' TILES':'');
put('hm_text',!d.inside?'Go into a building to see whether it can be claimed.':free?(d.why?esc(d.why):'Claim it and you can ask others to live here with you.'):'');
$('hm_text').style.display=!d.inside||free?'block':'none';
var F=d.fight||null;put('hm_ft',F?esc(F.text):'');$('hm_ft').style.display=F?'block':'none';ask=hmAsking('fight');e=$('hm_fight');e.style.display=F&&F.can?'block':'none';e.className=ask?'ask':'';put('hm_fight',ask?'SURE? PRESS AGAIN':'FIGHT FOR THIS PLACE');
$('hm_claim').style.display=free?'block':'none';$('hm_claim').className=d.why?'dis':'';
put('hm_way',H?'<span class="k">WHERE</span>'+rmDir(H.dir)+(H.dir=='here'?'':'<span class="rdd" style="margin-left:8px">'+up(H.rough)+'</span>'):'<span class="dim">NONE</span>');
put('hm_mt',!H?'Claim a building, or have someone who keeps one ask you in.':(H.keeper?'You keep it: you say who lives there. Giving it up ends it for everyone.':'Its keeper says who lives there.')+(Number(H.days)>0?' If nobody who lives there comes online for '+Math.round(Number(H.days))+' real days, it can be claimed again.':''));
e=$('hm_go');e.style.display=H?'block':'none';
if(H){ask=hmAsking(H.keeper?'giveup':'leave');e.className=ask?'ask':'';put('hm_go','<small>G</small>'+(ask?'SURE? PRESS AGAIN':H.keeper?'GIVE IT UP':'LEAVE IT'));}
for(i=0;i<ps.length;i++){X=ps[i]||{};ask=hmAsking('r'+X.id);h+='<div class="hmr"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(X.name)+'</span>'+(X.you?tag('you',C.green):'')+(X.keeper?tag('keeper',C.amber):'')+(H.keeper&&!X.you?'<button class="rk'+(ask?' ask':'')+'" onclick="hmPerson('+i+')" title="Take them off the list: press twice">'+(ask?'SURE?':'REMOVE')+'</button>':'')+'</div>';}
put('hm_pn',ps.length?String(ps.length):'');put('hm_people',h||'<div class="rnone">You have no safehouse.</div>');
h='';for(i=0;i<ns.length;i++){X=ns[i]||{};h+='<div class="hmr"><span class="rn" title=\''+esc(X.name)+'\'>'+esc(cap(X.name))+'</span>'+(X.asked?tag('asked',C.dim):'<button class="rk" onclick="hmNear('+i+')" title="Ask them to live there with you">ASK IN</button>')+'</div>';}
$('hm_nsec').style.display=H&&H.keeper?'block':'none';put('hm_nn',ns.length?String(ns.length):'');put('hm_near',h||'<div class="rnone">Stand beside someone to ask them in.</div>');
h='';for(i=0;i<as.length;i++){X=as[i]||{};h+='<div class="hmr"><span class="rn" title=\''+esc(X.by)+'\'>'+esc(cap(X.by))+'</span>'+rmDir(X.dir)+'<button class="rk" onclick="hmAnswer('+i+',\'accept\')" title="Live there. Everyone who lives there will read your name.">ACCEPT</button><button class="rk" onclick="hmAnswer('+i+',\'decline\')">DECLINE</button></div>';}
$('hm_ask').style.display=as.length?'block':'none';put('hm_an',as.length>1?String(as.length):'');put('hm_asks',h);
}

// ---- the character out on foot (context_travel.dm): TRAVEL, on the context display
// Land names, the names on the marks, the places and the finds are players' words: always through esc(), never into a script.
var TVASK=0,TVPASK=null;
// a distance the character can measure (a compass: dist >= 0) in tiles, else the reading's rough word; nothing for what lies here
function tvHas(X){return typeof X.dist=='number'&&X.dist>=0;}
function tvDd(X,w){X=X||{};if(String(w)=='here')return '<span class="rdd"></span>';if(tvHas(X))return '<span class="rdd">'+rmDist(X.dist,w)+'</span>';return '<span class="rdd"'+(X.rough?' title="Roughly: a compass gives the distance"':'')+'>'+up(X.rough||'')+'</span>';}
// A local bearing includes the floor when the destination is above or below the walker.
function tvBearing(X,w){var flat=rmDir(w)+tvDd(X,w);if(!X.floor)return flat;return (w=='here'?'':flat+' ')+'<span class="rdw">'+up(X.floor)+'</span>';}
// in this land (a way and a distance or a rough word to it), or the land it lies in
function tvNear(X){return (tvHas(X)||!!X.rough)&&(X.where=='here'||own(RDIR,String(X.where))!==undefined);}
function tvWhere(X){return tvNear(X)?tvBearing(X,X.where):'<span class="far">'+(X.where&&X.where!='elsewhere'?'IN '+up(X.where):'ELSEWHERE')+'</span>';}
// the remembered places: a row is found by its number in the reading and sends the place's own number
// its FORGET asks first, like the finds': the order goes only on a second press of the same place within three seconds
function tvPlaces(){var ps=(R.d||{}).places||[],i,h='',X,now=new Date().getTime();if(TVPASK&&now-TVPASK.t>=3000)TVPASK=null;
for(i=0;i<ps.length;i++){X=ps[i]||{};var near=tvNear(X),ask=TVPASK&&TVPASK.i==X.i&&TVPASK.n==X.name;
h+='<div class="tvp"><div class="pm'+(near?' go" onclick="tvPlace('+i+')" title="Walk to this place':'" title="Not in this land')+'"><span class="pn">'+esc(X.name)+'</span><span class="w0">'+tvWhere(X)+'</span></div><button class="rk'+(ask?' ask':'')+'" onclick="tvUnrem('+i+')" title="'+(ask?'Press again to forget this place':'Forget this place: press twice')+'">'+(ask?'SURE?':'FORGET')+'</button></div>';}
put('tv_pn',ps.length?String(ps.length):'');put('tv_places',h||'<div class="rnone">NO PLACES REMEMBERED<br><span style="font-size:11px">R remembers this spot under a name, to find the way back.</span></div>');}
function tvPlace(n){var x=((R.d||{}).places||[])[n];if(!x||!tvNear(x))return;go('goplace',x.i);}
function tvUnrem(n){var x=((R.d||{}).places||[])[n],now=new Date().getTime();if(!x)return;if(TVPASK&&TVPASK.i==x.i&&TVPASK.n==x.name&&now-TVPASK.t<3000){TVPASK=null;go('unremember',x.i);}else{TVPASK={i:x.i,n:x.name,t:now};setTimeout(tvPlaces,3050);}tvPlaces();}
// REMEMBER sends no name: the game asks for it
function tvRemember(){go('remember');flash('tv_rem');}
function tvTime(s){s=Math.max(0,Math.round(Number(s)||0));var m=Math.floor(s/60),r=s%60;return m+':'+(r<10?'0':'')+r;}
// a walk key carries the mark's own id, looked up in the reading the row was drawn from: only a rally point is walked to
function tvGo(i){var ms=(R.d||{}).marks,x=ms?ms[i]:null;if(!x||x.kind!='rally')return;go('mark',x.id);}
function tvStop(){if(!(R.d||{}).route)return;go('stop');flash('tv_stop');}
// FORGET asks first: the order goes only on a second press within three seconds
function tvAsk(){var b=$('tv_forget'),any=((R.d||{}).finds||[]).length>0,ask=any&&TVASK&&new Date().getTime()-TVASK<3000;if(!ask)TVASK=0;b.className=!any?'dis':ask?'ask':'';put('tv_forget','<small>F</small>'+(ask?'FORGET ALL?':'FORGET'));b.title=!any?'No finds to forget':ask?'Press again to forget every find':'Forget every find: F, then F again';}
function tvForget(){var now=new Date().getTime();if(!((R.d||{}).finds||[]).length)return;if(TVASK&&now-TVASK<3000){TVASK=0;go('forget');flash('tv_forget');}else{TVASK=now;setTimeout(tvAsk,3050);}tvAsk();}
function tvRose(d){
var cv=$('tv_rose'),g=cv.getContext('2d'),W=248,H=190,dp=Math.max(1,Math.min(3,Math.round(window.devicePixelRatio||1))),cx=W/2,cy=88,r=66,ri=r*0.55,i,p,q,sky=d.sky||{},ms=d.marks||[],rt=d.route;
function pt(deg,rad){var a=deg*Math.PI/180;return [cx+Math.sin(a)*rad,cy-Math.cos(a)*rad];}
function seg(a,b){g.beginPath();g.moveTo(a[0],a[1]);g.lineTo(b[0],b[1]);g.stroke();}
function head(deg,rad,size,inward){var a=deg*Math.PI/180,s=inward?-1:1,x=cx+Math.sin(a)*rad,y=cy-Math.cos(a)*rad,ux=Math.sin(a)*s,uy=-Math.cos(a)*s;
g.beginPath();g.moveTo(x+ux*size,y+uy*size);g.lineTo(x-uy*size*0.6,y+ux*size*0.6);g.lineTo(x+uy*size*0.6,y-ux*size*0.6);g.closePath();g.fill();}
// drawn at the screen's own pixels, so the rose stays sharp on a scaled display
if(cv.width!=W*dp){cv.width=W*dp;cv.height=H*dp;}
g.setTransform(dp,0,0,dp,0,0);g.clearRect(0,0,W,H);g.lineCap='butt';g.lineJoin='miter';if(g.setLineDash)g.setLineDash([]);
g.strokeStyle=C.ring;g.lineWidth=1;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
g.strokeStyle=C.grid;g.beginPath();g.arc(cx,cy,ri,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0,half=i%45==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?10:half?7:4)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
var ls=d.relative?['BOW','STBD','AFT','PORT']:['N','E','S','W'];for(i=0;i<4;i++){p=pt(i*90,r+12);g.fillStyle=i==0?C.hot:C.dim;g.fillText(ls[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
var hd=own(RDIR,String(d.heading)),wf=sky.wind_from?own(RDIR,String(sky.wind_from)):undefined,rd=rt?own(RDIR,String(rt.dir)):undefined;
// the walk in progress, out to the rim
if(rd!==undefined){g.strokeStyle=C.amber;g.lineWidth=2;if(g.setLineDash)g.setLineDash([4,4]);seg(pt(rd,22),pt(rd,r-12));if(g.setLineDash)g.setLineDash([]);g.fillStyle=C.amber;head(rd,r-9,7,false);}
// the wind, blowing in from where it comes
if(wf!==undefined){g.strokeStyle=C.fg;g.lineWidth=3;p=pt(wf,r+2);q=pt(wf,ri+11);
var off=wf===rd?8:0,ox=Math.cos(wf*Math.PI/180)*off,oy=Math.sin(wf*Math.PI/180)*off;
g.save();g.translate(ox,oy);seg(p,q);g.fillStyle=C.fg;head(wf,ri+12,9,true);g.restore();}
// the marks, each on the inner ring where it lies: a rally point green, an enemy spotted red
for(i=ms.length-1;i>=0;i--){var M=ms[i]||{},md=own(RDIR,String(M.dir)),spot=M.kind!='rally';if(md===undefined&&M.dir!='here')continue;p=md===undefined?[cx,cy+20]:pt(md,ri);
g.fillStyle=C.bg;g.fillRect(p[0]-5,p[1]-5,10,10);g.fillStyle=spot?C.red:C.green;
if(spot){g.beginPath();g.moveTo(p[0],p[1]-5);g.lineTo(p[0]+5,p[1]);g.lineTo(p[0],p[1]+5);g.lineTo(p[0]-5,p[1]);g.closePath();g.fill();}else{g.beginPath();g.arc(p[0],p[1],4,0,Math.PI*2);g.fill();}}
// the character, a dart the way they face
g.save();g.translate(cx,cy);g.rotate((hd||0)*Math.PI/180);g.fillStyle=hd===undefined?C.dim:C.hot;
g.beginPath();g.moveTo(0,-17);g.lineTo(10,11);g.lineTo(0,5);g.lineTo(-10,11);g.closePath();g.fill();g.restore();
// the legends
g.font='10px '+FONT;g.textAlign='left';g.fillStyle=wf!==undefined?C.fg:C.dim;g.fillText(wf!==undefined?'WIND FROM '+BRGS[sky.wind_from]:sky.wind=='calm'?'CALM':'NO WIND TO READ',6,H-5);
if(rd!==undefined){g.textAlign='right';g.fillStyle=C.amber;g.fillText('WALKING '+BRGS[rt.dir],W-6,H-5);}
}
function travel(d){
var sky=d.sky||{},gr=d.ground||[],ms=d.marks||[],ed=d.edges||[],fs=d.finds||[],rt=d.route,G=d.gear,i,h='',X,w,most=1,spots=0;
put('tv_hn',up(d.heading||''));tvRose(d);
put('tv_at','<div><span class="k">LAND</span><span class="n">'+up(d.land||'')+'</span></div><div><span class="k">UNDERFOOT</span><span class="n">'+up(d.here||'')+'</span></div>'
// what is carried of the gear that makes the page exact: lit when carried
+(G?'<div><span class="k">CARRIED</span>'+tvGear(G.compass,'COMPASS','distances in tiles','distances are rough')+tvGear(G.radio,'RADIO','the marks your group shares','only your own marks show')+tvGear(G.thermometer,'THERMO','the air temperature','the air is told by feel')+'</div>':''));
// the sky
put('tv_sn',up(sky.time||'')+(sky.time&&sky.season?' &middot; ':'')+up(sky.season||''));
$('tv_wx').className=sky.sheltered?'un':'';put('tv_wx',sky.sheltered?'UNDER COVER':up(sky.weather||'-'));
// the air: a temperature only when the character can measure it, else how it feels
var hasT=typeof sky.temp=='number',t=hasT?sky.temp:NaN,feel=String(sky.feel||'');
put('tv_skv','<div class="tvs"><span class="k">AIR</span><span class="n'+((hasT?t<=0:feel=='bitter'||feel=='freezing')?' amb':t>=35?' bad':'')+'"'+(!hasT&&feel?' title="How it feels: a thermometer gives the temperature"':'')+'>'+(hasT?Math.round(t)+' &deg;C':feel?up(feel):'-')+'</span></div><div class="tvs"><span class="k">WIND</span><span class="n">'+up(sky.wind||'-')+'</span></div><div class="tvs"><span class="k">FROM</span>'+(sky.wind_from?rmDir(sky.wind_from):'<span class="n dim">-</span>')+'</div>');
$('tv_out').className='scr'+(sky.outlook?'':' un');put('tv_out','<div>'+(sky.outlook?esc(sky.outlook):sky.sheltered?'No sky to read from under cover.':'No outlook to read.')+'</div>');
// the ground in sight
for(i=0;i<gr.length;i++)most=Math.max(most,Number((gr[i]||{}).count)||0);
for(i=0;i<gr.length&&i<4;i++){X=gr[i]||{};h+='<div class="rf"><span class="rn">'+esc(X.name)+'</span><span class="tvb"><i style="width:'+Math.round(100*(Number(X.count)||0)/most)+'%"></i></span><span class="tvc">'+Math.round(Number(X.count)||0)+'</span>'+rmDir(X.dir)+'</div>';}
put('tv_gn',gr.length?'TILES &middot; NEAREST':'');put('tv_ground',h||'<div class="rnone">NOTHING IN SIGHT</div>');
// the edges of this land that lead on
h='';for(i=0;i<ed.length;i++){X=ed[i]||{};h+='<div class="rf">'+rmDir(X.side)+'<span class="rn">'+esc(X.to)+'</span>'+tvDd(X,'')+'</div>';}
put('tv_en',ed.length?String(ed.length):'');put('tv_edges',h||'<div class="rnone">NO EDGE LEADS ON FROM HERE</div>');
// the walk and the marks
$('tv_route').className=rt?'on':'';$('tv_stop').className=rt?'stop':'dis';$('tv_stop').title=rt?'Stop walking: X':'You are not walking anywhere';
put('tv_rt',rt?'<span class="k amb">WALKING</span>'+tvBearing(rt,rt.dir)+'<span class="k">'+Math.round(Number(rt.steps)||0)+(rt.steps==1?' STEP':' STEPS')+' LEFT</span>':'<span class="k">NOT WALKING</span><span class="dim">Click the ground, or WALK to a rally point.</span>');
h='';for(i=0;i<ms.length;i++){X=ms[i]||{};var rally=X.kind=='rally';if(!rally)spots++;
h+='<div class="rf tvm'+(rally?'':' spot')+'"><span class="tvk">'+(rally?'RALLY':'ENEMY')+'</span><span class="rn">'+(X.by?'<small>BY</small>'+esc(X.by):'')+'</span>'+rmDir(X.dir)+tvDd(X,X.dir)+'<span class="tvl" title="Until it fades">'+tvTime(X.left)+'</span>'+(rally?'<button class="rk" onclick="tvGo('+i+')" title="Walk to this rally point">WALK</button>':'<span class="nok"></span>')+'</div>';}
put('tv_mn',ms.length?(spots?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+spots+(spots==1?' ENEMY':' ENEMIES')+'</b> ':'')+ms.length:'');put('tv_marks',h||(G&&!G.radio?'<div class="rnone">NO MARKS OF YOUR OWN<br><span style="font-size:11px">A radio brings the marks your group shares.</span></div>':'<div class="rnone">NO MARKS</div>'));
// the remembered places
tvPlaces();
// the finds
h='';for(i=0;i<fs.length;i++){X=fs[i]||{};
h+='<div class="tvf"><span class="w0">'+tvWhere(X)+'</span><span class="tx">'+esc(X.text)+'</span></div>';}
put('tv_fn',fs.length?String(fs.length):'');put('tv_finds',h||'<div class="rnone">NO FINDS YET<br><span style="font-size:11px">What a prospector\'s kit, a survey, an oil seep or foraging tells you is kept here.</span></div>');
tvAsk();
}
function tvGear(has,name,gives,without){return '<span class="tvg'+(has?' on':'')+'" title="'+(has?'Carried: gives '+gives:'Not carried: '+without)+'">'+name+'</span>';}
// said in words too, for a reader that cannot see which tags are lit
function travelSay(d){
var G=d.gear,m=[];if(G){if(!G.compass)m.push('compass (distances)');if(!G.radio)m.push('radio (shared marks)');if(!G.thermometer)m.push('thermometer (air)');}
return 'The land as you know it, north up.'+(m.length?' Not carried: '+m.join(', ')+'.':G?' Compass, radio and thermometer carried.':'')+(d.route?' X stops your walk.':'')+' WALK goes to a rally point.'+' R remembers this spot'+((d.places||[]).length?'; click a place to walk there.':'.')+((d.finds||[]).length?' F twice forgets your finds.':'');
}

// ---- the character at work (context_work.dm): WORK, on the context display
// The names of what is worked on and with, the station and its job are the game's and players' words: always through esc(), never into a script.
function wkFrac(p){p=Number(p);return isNaN(p)?0:Math.max(0,Math.min(1,p));}
function wkTime(s){s=Math.max(0,Number(s)||0);return s>=60?tvTime(s)+'<span class="k">LEFT</span>':(s<10&&Math.round(s*10)%10?s.toFixed(1):String(Math.round(s)))+' S<span class="k">LEFT</span>';}
function wkOpen(){var S=(R.d||{}).station;if(!S||!S.menu)return;go('open');flash('wk_open');}
function work(d){
var A=d.action,S=d.station,h,p,t;
$('wk_asec').style.display=A?'':'none';$('wk_ssec').style.display=S?'':'none';$('wk_none').style.display=A||S?'none':'block';
if(A){p=wkFrac(A.progress);
put('wk_an','TIMED ACTION');
put('wk_act','<div id="wk_ahead"><span id="wk_pct">'+Math.round(p*100)+'%<small>DONE</small></span><span id="wk_left">'+wkTime(A.left)+'</span></div><div class="bar"><i style="width:'+Math.round(p*1000)/10+'%"></i></div>'
+'<div class="tvs"><span class="k">ON</span><span class="n'+(A.on?'':' dim')+'">'+(A.on?esc(A.on):'-')+'</span></div><div class="tvs"><span class="k">WITH</span><span class="n'+(A['with']?'':' dim')+'">'+(A['with']?esc(A['with']):'BARE HANDS')+'</span></div>');}
if(S){p=Number(S.progress);t=Number(S.left);
put('wk_sn',S.blocked?'<b style="font-weight:normal;background:#04090c;color:#ffc869;padding:0 5px">BLOCKED</b>':'');
h='<div id="wk_shead"><span id="wk_name" title=\''+esc(S.name)+'\'>'+esc(S.name)+'</span>'+rmDir(S.dir)+'</div>';
h+='<div id="wk_job"><div class="tvs"><span class="k">JOB</span><span class="n'+(S.job?'':' dim')+'">'+(S.job?esc(S.job):'NONE')+'</span></div>';
if(p>=0||t>=0)h+='<div class="wkm">'+(p>=0?'<div class="bar tall"><i style="width:'+Math.round(wkFrac(p)*1000)/10+'%"></i></div><span class="wkt">'+Math.round(wkFrac(p)*100)+'%</span>':'')+(t>=0?'<span class="wkt"'+(p>=0?'':' style="margin-left:0"')+'>'+wkTime(t)+'</span>':'')+'</div>';
h+='</div>';
if(S.blocked)h+='<div id="wk_blk"><b>BLOCKED</b>'+esc(S.blocked)+'</div>';
h+='<div id="wk_gap"></div><div id="wk_foot">'+(S.menu?'<button id="wk_open" onclick="wkOpen()" title="Open this station\'s own menu: O"><small>O</small>OPEN</button><div class="hint">Opens the station\'s own menu.</div>':'<div class="hint lone">WORKED BY HAND</div>')+'</div>';
put('wk_st',h);}
}
function workSay(d){
var A=d.action,S=d.station;
if(!A&&!S)return 'No work in hand.';
return (A?'The action in hand: how far along it is and the time left.':'')+(S?(A?' ':'')+'The station you work, its job'+(S.blocked?' and what stops it':'')+'.'+(S.menu?' O opens its menu.':' It is worked by hand.'):'');
}

// ---- the orbital pod or the spacecraft's helm (docking_view.dm): DOCK, on the context display
// The page only reads: she is flown from the docking view, which OPEN calls. Names, lamps and warnings are the game's and players' words: always through esc(), never into a script.
function dkOpen(){var d=R.d||{};if(!d.can_open)return;go('open');flash('dk_open');}
function dkSign(n,p){n=Number(n)||0;return (n>0?'+':n<0?'-':'')+num(Math.abs(n),p);}
function dkCell(k,v,c){return '<div class="dkc"><span class="k">'+k+'</span><span class="v'+(c?' '+c:'')+'">'+v+'</span></div>';}
function dock(d){
var pod=d.kind=='pod',tank=Number(d.tank)||0,prop=Number(d.propellant)||0,f=tank>0?wkFrac(prop/tank):0,low=tank>0&&prop<tank*0.15,t=d.target,ls=d.lamps||[],ws=d.warn||[],i,h,st='',c;
if(pod)st=d.clamped?'<span class="tag ok">CLAMPED IN</span>':'<span class="tag dim">ALONGSIDE</span>';
else st=d.docked?'<span class="tag ok">DOCKED</span>':d.lanes?'<span class="tag dim">IN THE LANES</span>':'<span class="tag dim">FREE</span>';
put('dk_cn',pod?'ORBITAL POD':'SPACECRAFT');
h='<div id="dk_head"><span id="dk_name" title=\''+esc(d.name||'')+'\'>'+esc(d.name||'-')+'</span><span class="dks">'+st+'</span></div>';
h+='<div class="dkp"><span class="k">PROPELLANT</span><div class="bar tall"><i style="width:'+Math.round(f*1000)/10+'%'+(low?';background:#ffb53d':'')+'"></i></div><span class="wkt'+(low?' amb':'')+'">'+num(prop,1)+'<small>OF '+num(tank,0)+'</small></span></div>';
h+='<div class="dkr">'+dkCell(pod?'DRIFT':'PACE',num(d.speed,2)+'<small>M/S</small>');
if(pod){c=Number(d.frame);h+=dkCell('FRAME',isNaN(c)?'-':num(c,0)+'<small>%</small>',c<50?'bad':c<100?'amb':'');
h+=dkCell('HEADING',num(d.heading,0)+'<small>DEG</small>');
c=Number(d.square)||0;h+=dkCell('OFF SQUARE',dkSign(c,0)+'<small>DEG</small>',Math.abs(c)>=1?'amb':'ok');}
else h+=dkCell('HULL',d.docked?'DOCKED':'FREE',d.docked?'ok':'')+dkCell('THRUSTERS',Number(d.run)>0?'FIRING':'AT REST',Number(d.run)>0?'amb':'');
h+='</div>';
put('dk_cr',h);
put('dk_tn',t?((d.targets||[]).length>1?(d.targets.length-1)+' MORE NEAR':''):'');
if(t){c=Number(t.closing)||0;
h='<div id="dk_thead"><span id="dk_tname" title=\''+esc(t.name||'')+'\'>'+esc(t.name||'-')+'</span>'+(t.welcome===0?'<span class="dks"><span class="tag amb">SHUT TO YOU</span></span>':'')+'</div>';
h+='<div class="dkr">'+dkCell('RANGE',num(t.range,1)+'<small>M</small>')+dkCell('CLOSING',dkSign(c,2)+'<small>M/S</small>',pod&&Number(d.ram)>0&&c>Number(d.ram)?'bad':'')+dkCell('ACROSS',dkSign(t.dx,pod?2:0)+'<small>M</small>','sm')+dkCell('ALONG',dkSign(t.dy,pod?2:0)+'<small>M</small>','sm')+'</div>';
if(ls.length){h+='<div class="lamps" id="dk_lamps">';for(i=0;i<ls.length;i++)h+='<span class="lamp'+(ls[i][1]?' lit':'')+'" title=\''+(ls[i][1]?'':esc(ls[i][2]||''))+'\'>'+esc(ls[i][0])+'</span>';h+='</div>';}
}
var G=d.guide&&d.guide.lit?d.guide:null,lim,off;
if(t&&G){lim=Number(G.width)||1;off=Math.max(-1,Math.min(1,Number(G.cross)/lim));c=Number(G.closing)||0;
h+='<div class="dkn"><span class="k">CENTRE LINE</span><div class="nb"><i style="left:50%;width:1px;background:#4f8f9a"></i><i style="left:'+(49-off*46)+'%;width:2%;background:'+(G.off?C.red:C.amber)+'"></i></div><span class="wkt'+(G.off?' bad':'')+'">'+(Number(G.cross)?num(Math.abs(G.cross),0)+'<small>M '+(G.cross>0?'RIGHT':'LEFT')+'</small>':'<small>ON IT</small>')+'</span></div>';
h+='<div class="dkn"><span class="k">CLOSING</span><div class="nb"><i style="left:0;width:'+Math.max(0,Math.min(100,c/3*100))+'%;background:'+(G.fast?C.red:C.green)+'"></i><i style="left:'+Math.min(100,Number(G.limit)/3*100)+'%;width:2px;background:'+C.amber+'"></i></div><span class="wkt'+(G.fast?' bad':'')+'">'+num(c,1)+'<small>MOST '+num(G.limit,1)+'</small></span></div>';}
if(!t)h='<div id="dk_quiet">'+(d.lanes?'NOTHING NEAR TO DOCK WITH':pod?'NO DOCKING SITE IN REACH':'NO PORT IN REACH')+'</div>';
put('dk_tg',h);
h='';
if(d.dead)h+='<div class="dead"><b>THRUSTERS DEAD</b>'+esc(d.dead)+'</div>';
for(i=0;i<ws.length;i++)h+='<div>'+esc(ws[i])+'</div>';
if(d.auto)h+='<div class="ok" style="color:'+C.green+'">Autopilot: '+esc(d.auto)+'</div>';
else if(d.auto_why)h+='<div>Autopilot off: '+esc(d.auto_why)+'</div>';
put('dk_msgs',h);
put('dk_foot','<button id="dk_open"'+(d.can_open?'':' class="dis"')+' onclick="dkOpen()" title="Open the docking view: O"><small>O</small>DOCKING VIEW</button>'+(d.can_auto?'<button id="dk_auto" onclick="xtAuto()" title="Her docking autopilot: A"><small>A</small>'+XTA[d.can_auto]+'</button>':'')+'<div class="hint">'+(d.can_open?(d.kind=='pod'?'It is':'She is')+' flown from the docking view.':d.lanes?'Nothing to close with out here.':'The docking view is not to be had here.')+'</div>');
}
// ---- TRAFFIC: what flies and drifts round a spacecraft or a pod (space_traffic_page.dm). Names and calls are players' words: always through esc() or fillText.
var XTA={'in':'AUTODOCK','out':'UNDOCK, FLY OUT','stop':'TAKE CONTROL'};
function xtAuto(){if(R.kind!='spacecraft'||!R.d||!R.d.can_auto)return;go('auto');flash(R.page=='DOCK'?'dk_auto':'xk_auto');}
function xtAnswer(v){if(R.kind=='spacecraft'&&R.page=='TRAFFIC')go('answer',v);}
function xtXpdr(){if(R.kind=='spacecraft'&&R.page=='TRAFFIC')go('xpdr');}
// What she is, unless her name says it already.
function xtTy(c){return String(c.name).toLowerCase().indexOf(String(c.type).toLowerCase())<0;}
function xtSp(n){n=Number(n)||0;return (n>0?'+':n<0?'-':'')+fig(Math.abs(n));}
function spTraffic(d){
var i,h='',cs=d.contacts||[],al=Number(d.alert)||0,x=d.xpdr=='on',st=$('xt_stat'),c,col;
if(al){st.className='an '+(al>1?'red':'amber');st.innerHTML='<b>'+(al>1?'COLLISION':'CONVERGING')+'</b>'+esc(d.alert_words||'');}
else if(cs.length){st.className='an green';st.innerHTML='<b>'+cs.length+' NEAR</b>Nearest: '+esc(cs[0].name)+', '+num(cs[0].dist)+' m';}
else{st.className='an off';st.innerHTML='<b>CLEAR</b>No craft within '+num(d.range)+' m.';}
$('xt_xp').className='an fix r '+(x?'cyan':'amber');$('xt_xp').innerHTML='<b>'+(x?'XPDR ON':d.xpdr=='off'?'XPDR OFF':'NO XPDR')+'</b>'+(x?'SHOWS HER NAME':'A BARE BLIP');
$('xt_rng').innerHTML=num(d.range)+' M &middot; '+(x?'TRANSPONDERS':'RADAR ALONE '+num(d.near)+' M');
xtPlot(d,cs);
var room=Math.max(2,Math.floor(($('xt_list').clientHeight-8)/27)),more=cs.length-room,n=more>0?room-1:cs.length;
for(i=0;i<n;i++){c=cs[i];col=tfCol(c);h+='<div class="tg sm ro" style="border-color:'+(c.level?col:'#0e2a33')+'" title="'+esc((c.bare?'Unidentified craft':c.name+(xtTy(c)?', '+c.type:''))+(c.plan?', bound for '+c.plan:''))+'"><span class="tn" style="color:'+col+'">'+(c.bare?'UNIDENTIFIED':up(c.name)+(xtTy(c)?' &middot; '+up(c.type):''))+'</span><span class="tw">'+xtSp(c.closing)+'</span><span class="ta">'+num(c.dist)+'</span></div>';}
if(more>0)h+='<div class="tg sm more"><span class="tn">'+(more+1)+' more beyond</span></div>';
$('xt_list').innerHTML=h||'<div class="dim" style="padding:4px 2px;line-height:16px">No craft in range.</div>';
h=d.call?'<div class="lk">TRAFFIC CONTROL CALLED</div><div id="xt_words" title="'+esc(d.call)+'">'+esc(d.call)+'</div>':'<div class="dim" style="font-size:11px;line-height:14px;padding-bottom:4px">'+(d.tower?'A traffic console has her on its picture. No call yet.':'No traffic console has her on its picture.')+'</div>';
if(d.answer)h+='<div class="lk" style="margin-top:4px">ANSWERED: <span style="color:'+C.green+'">'+up(d.answer)+'</span></div>';
if(d.auto)h+='<div class="lk" style="margin-top:4px">AUTOPILOT: <span style="color:'+C.green+'">'+up(d.auto)+'</span></div>';
$('xt_call').innerHTML=h;$('xt_who').innerHTML=d.port?'PORT '+up(d.port)+' IS HERS':'';
var on=x&&!!d.tower,cl=on&&!!d.call;
$('xt_ctl').innerHTML=key('xk_wilco','WILCO','','xtAnswer(\'wilco\')',cl)+key('xk_unable','UNABLE','','xtAnswer(\'unable\')',cl)+key('xk_again','SAY AGAIN','','xtAnswer(\'again\')',cl);
$('xt_sys').innerHTML=key('xk_dock','REQ DOCK','','xtAnswer(\'dock\')',on)+key('xk_dep','REQ LEAVE','','xtAnswer(\'depart\')',on)+key('xk_xp',x?'XPDR OFF':'XPDR ON','','xtXpdr()',d.xpdr!='none')+key('xk_auto',d.can_auto=='stop'?'TAKE OVER':d.can_auto=='out'?'FLY OUT':'AUTODOCK','A','xtAuto()',!!d.can_auto);
}
function xtPlot(d,cs){
var box=$('xt_plotbox'),cv=$('xt_plot'),g=canvasIn(box,cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),rg=Math.max(1,Number(d.range)||60),S=(Math.min(W,H)/2-20)/rg,st=rg>100?40:20,i,r,x,y,o,col,taken=[];
function X(n){return cx+(Number(n)||0)*S;}function Y(n){return cy-(Number(n)||0)*S;}
function lev(l){return l>1?C.red:l?C.amber:'';}
function label(text,x,y,col,bold){
g.font=(bold?'bold ':'')+'11px '+FONT;var tw=g.measureText(text).width+6,lx=x,k,m,hit;
if(lx+tw>W-2)lx=x-tw-22;if(lx<2)lx=2;if(y<12)y=12;if(y>H-4)y=H-4;
for(k=0;k<8;k++){hit=false;for(m=0;m<taken.length;m++)if(lx<taken[m][0]+taken[m][2]&&lx+tw>taken[m][0]&&y-11<taken[m][1]+2&&y+2>taken[m][1]-11){hit=true;break;}if(!hit)break;y+=13;}
taken.push([lx,y,tw]);g.fillStyle='rgba(3,7,10,0.82)';g.fillRect(lx,y-10,tw,13);g.fillStyle=col;g.textAlign='left';g.fillText(text,lx+3,y);
}
g.fillStyle='#050d12';g.fillRect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);
g.save();g.beginPath();g.rect(cx-rg*S,cy-rg*S,rg*S*2,rg*S*2);g.clip();
// the lanes: the chart's fields and storms under everything else
for(i=0;i<(d.hazards||[]).length;i++){o=d.hazards[i];r=o[2]*S;g.globalAlpha=0.16;g.fillStyle=lev(o[4])||C.dim;g.fillRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.globalAlpha=0.8;g.strokeStyle=lev(o[4])||C.dim;g.lineWidth=1;g.strokeRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.globalAlpha=1;}
g.strokeStyle=C.grid;g.lineWidth=1;
for(r=st;r<rg;r+=st)g.strokeRect(Math.round(cx-r*S)+0.5,Math.round(cy-r*S)+0.5,Math.round(r*S*2),Math.round(r*S*2));
g.beginPath();g.moveTo(cx+0.5,cy-rg*S);g.lineTo(cx+0.5,cy+rg*S);g.moveTo(cx-rg*S,cy+0.5);g.lineTo(cx+rg*S,cy+0.5);g.stroke();
// the station: its modules and its lit corridors
for(i=0;i<(d.modules||[]).length;i++){o=d.modules[i];r=o[2]*S;g.fillStyle='#12303a';g.strokeStyle=C.mid;g.fillRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);g.strokeRect(X(o[0])-r,Y(o[1])-r,r*2,r*2);}
if(g.setLineDash)g.setLineDash([5,4]);g.strokeStyle='#5fb4e6';g.lineWidth=1.5;
for(i=0;i<(d.corridors||[]).length;i++){o=d.corridors[i];g.beginPath();g.moveTo(X(o[0]),Y(o[1]));g.lineTo(X(o[2]),Y(o[3]));g.stroke();}
if(g.setLineDash)g.setLineDash([]);
// rocks as rings, satellites as bars
for(i=0;i<(d.rocks||[]).length;i++){o=d.rocks[i];x=X(o[0]);y=Y(o[1]);col=lev(o[4])||'#8a7f72';g.strokeStyle=col;g.fillStyle=col;g.lineWidth=1.5;g.beginPath();
if(o[3]=='sat'){g.moveTo(x-6,y);g.lineTo(x+6,y);g.stroke();g.fillRect(x-2,y-2,4,4);}else{g.arc(x,y,Math.max(3,o[2]*S),0,Math.PI*2);g.stroke();}if(o[4])label(o[3]=='sat'?'SATELLITE':'ROCK',x+9,y+4,col,true);}
g.restore();
g.strokeStyle=C.mid;g.lineWidth=1.5;g.strokeRect(Math.round(cx-rg*S)+0.5,Math.round(cy-rg*S)+0.5,Math.round(rg*S*2),Math.round(rg*S*2));
g.font='10px '+FONT;g.fillStyle=C.dim;g.textAlign='center';g.fillText('N',cx,cy-rg*S-6);g.fillText('S',cx,cy+rg*S+13);
g.textAlign='left';for(r=st;r<=rg;r+=st)g.fillText(String(r),cx+r*S-(r==rg?22:20),cy+11);
for(i=0;i<(d.hazards||[]).length;i++){o=d.hazards[i];label(String(o[3]).toUpperCase(),Math.max(cx-rg*S,Math.min(cx+rg*S-60,X(o[0])-20)),Math.max(cy-rg*S+14,Math.min(cy+rg*S-4,Y(o[1]))),lev(o[4])||C.dim);}
for(i=0;i<(d.corridors||[]).length;i++){o=d.corridors[i];if(Math.abs(o[2])<rg&&Math.abs(o[3])<rg)label('PORT '+o[4],X(o[2])+4,Y(o[3])-4,'#5fb4e6');}
// the others: a diamond that answers, a ring that does not, each with where it goes in five seconds
for(i=0;i<cs.length;i++){var c=cs[i];x=X(Math.max(-rg,Math.min(rg,c.dx)));y=Y(Math.max(-rg,Math.min(rg,c.dy)));col=tfCol(c);
if(Number(c.vx)||Number(c.vy)){g.strokeStyle=col;g.lineWidth=1.5;g.beginPath();g.moveTo(x,y);g.lineTo(x+c.vx*5*S,y-c.vy*5*S);g.stroke();}
if(c.bare){g.strokeStyle=col;g.lineWidth=2;g.fillStyle=C.bg;g.beginPath();g.arc(x,y,5,0,Math.PI*2);g.fill();g.stroke();if(c.level)label('UNIDENTIFIED',x+10,y+4,col,true);}
else{g.fillStyle=c.level?col:C.bg;g.strokeStyle=col;g.lineWidth=2;g.beginPath();g.moveTo(x,y-7);g.lineTo(x+7,y);g.lineTo(x,y+7);g.lineTo(x-7,y);g.closePath();g.fill();g.stroke();
label(String(c.name||'').toUpperCase(),x+11,y+4,col,c.level>0);}}
// her, and where she goes in five seconds
if(Number(d.vx)||Number(d.vy)){g.strokeStyle=C.hot;g.lineWidth=2;g.beginPath();g.moveTo(cx,cy);g.lineTo(X(d.vx*5),Y(d.vy*5));g.stroke();}
g.fillStyle=C.hot;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();
}
function dockSay(d){
var t=d.target,ls=d.lamps||[],dark=[],i;
for(i=0;i<ls.length;i++)if(!ls[i][1])dark.push(ls[i][0]);
return (d.kind=='pod'?'The pod':'The spacecraft')+': propellant, speed'+(t?', the range and closing speed to '+t.name:'')+'.'+(d.lanes?' Nothing near to dock with.':'')+(dark.length?' Dark lamps: '+dark.join(', ')+'.':t&&ls.length?' Every lamp is lit.':'')+(d.dead?' '+d.dead:'')+(d.can_open?' O opens the docking view, where she is flown.':'')+(d.can_auto?' A: '+(d.can_auto=='in'?'the autopilot flies her in and docks.':d.can_auto=='out'?'the autopilot undocks and flies her out.':'take her back from the autopilot.'):'');
}

// ---- the evidence display (evidence_mfd.dm): PEOPLE, THINGS, RECORDS, CASE
// Names, looks, labels, notes and places are players' words, and some arrive html-encoded
// already: evT() decodes and escapes them again, and they never go into a script. A row's
// order is found by the row's number in the reading. What is selected (EV.p the person,
// EV.cs the pins, at most two, in the order picked) outlasts the readings and is dropped
// when its id is gone; EV.ask is the order that waits for its second press.
var EV={p:null,cs:[],ask:null,sig:''},EVME='#b3a4e8';
function evDec(t){return String(t===null||t===undefined?'':t).replace(/&(amp|lt|gt|quot|apos|#\d{1,6});/g,function(m,w){return w=='amp'?'&':w=='lt'?'<':w=='gt'?'>':w=='quot'?'"':w=='apos'?'\'':String.fromCharCode(Number(w.slice(1))||32);});}
function evT(t){return esc(evDec(t));}
function evOn(p){return R.kind=='evidence'&&R.page==p&&!!R.d;}
// a list keeps its place when it is rewritten
function evPut(id,h){if(PUT[id]===h)return;var e=$(id),s=e.scrollTop;PUT[id]=h;e.innerHTML=h;if(s)e.scrollTop=s;}
function evCls(id,c){var e=$(id);if(e&&e.className!=c&&e.className!=c+' hit')e.className=c;}
// an order that asks first: it goes only on a second press of the same key within three seconds
function evAsking(k){if(EV.ask&&new Date().getTime()-EV.ask.t>=3000)EV.ask=null;return !!EV.ask&&EV.ask.k==k;}
function evAsk(k){if(evAsking(k)){EV.ask=null;return true;}EV.ask={k:k,t:new Date().getTime()};setTimeout(function(){if(SHOWN.indexOf('evidence/')==0)render();},3050);render();return false;}

// PEOPLE: the list on the left, the person picked on the right with the keys
function evPerson(){var ps=(R.d||{}).people||[],i;for(i=0;i<ps.length;i++)if(ps[i]&&ps[i].id===EV.p)return i;return -1;}
function evSel(i){var ps=(R.d||{}).people||[];if(!evOn('PEOPLE')||!ps[i])return;EV.p=ps[i].id;evPeople(R.d);}
function evStep(by){var ps=(R.d||{}).people||[],i,e,b=$('ev_plist');if(!evOn('PEOPLE')||!ps.length)return;i=Math.max(0,Math.min(ps.length-1,evPerson()+by));if(!ps[i])return;EV.p=ps[i].id;evPeople(R.d);
e=$('evp'+i);if(!e)return;if(e.offsetTop<b.scrollTop)b.scrollTop=e.offsetTop-2;else if(e.offsetTop+e.offsetHeight>b.scrollTop+b.clientHeight)b.scrollTop=e.offsetTop+e.offsetHeight-b.clientHeight+2;}
function evPin(){var i=evPerson();if(!evOn('PEOPLE')||i<0||R.d.people[i].pinned)return;go('pin',R.d.people[i].id);flash('ev_ppin');}
function evRec(){var i=evPerson();if(!evOn('PEOPLE')||i<0)return;if(!R.d.paper){mfdSay('Hold a blank sheet of paper to write a record.');return;}go('record',R.d.people[i].id);flash('ev_prec');}
function evForget(){var i=evPerson();if(!evOn('PEOPLE')||i<0)return;if(R.d.people[i].self){mfdSay("You can't forget yourself.");return;}if(evAsk('p'+R.d.people[i].id)){go('forget',R.d.people[i].id);flash('ev_pfor');}}
function evPeople(d){
var ps=d.people||[],i,X,h='',g,sel=evPerson(),nm,ask;
if(sel<0){EV.p=ps.length&&ps[0]?ps[0].id:null;sel=EV.p===null?-1:0;}
for(i=0;i<ps.length;i++){X=ps[i]||{};
g=(X.self?tag('you',EVME):X.name?'':tag('stranger',C.dim))+(X.faded?tag('fading',C.amber):'')+(X.masked?tag('masked',C.fg):'')+(X.pinned?tag('pinned',C.green):'');
h+='<div class="evr" id="evp'+i+'" onclick="evSel('+i+')"><div class="evm"><span class="evn">'+(X.name?evT(X.name)+(X.look?'<em>'+evT(X.look)+'</em>':''):evT(cap(evDec(X.look||(X.self?'yourself':'someone')))))+'</span><span class="evs">'+(X.self?'<span class="k">YOURSELF</span>':X.seen?'<span class="k">SEEN</span>'+evT(X.seen):'<span class="k">NOT SEEN</span>')+(X.where?'<span class="k at">AT</span>'+evT(X.where):'')+'</span></div><div class="evg">'+g+'</div></div>';}
put('ev_pn',ps.length?ps.length+(d.max?' / '+Math.round(Number(d.max)||0):''):'');
evPut('ev_plist',h||'<div class="evnone">NOBODY REMEMBERED<small>The people you take note of and those whose names you learn are kept here.</small></div>');
for(i=0;i<ps.length;i++)evCls('evp'+i,'evr'+(ps[i]&&ps[i].self?' me':ps[i]&&ps[i].name?'':' un')+(i==sel?' sel':''));
X=sel>=0?ps[sel]||{}:null;h='';
if(X){nm=X.names||[];
h='<div id="ev_pname"'+(X.name?'':' class="un"')+'>'+(X.name?evT(X.name):X.self?'YOU':'STRANGER')+'</div>';
if(X.look)h+='<div id="ev_plook">'+evT(cap(evDec(X.look)))+'</div>';
if(X.self)h+='<div class="evb"><div class="evme">This is you.</div></div>';
else h+='<div class="evb"><div class="evk"><span class="k">LAST SEEN</span><span class="v">'+(X.seen?evT(X.seen):'-')+'</span></div><div class="evk"><span class="k">WHERE</span><span class="v">'+(X.where?evT(X.where):'-')+'</span></div></div>';
h+='<div class="evb"><span class="k evh">NAMES YOU KNOW</span>';
for(i=0;i<nm.length;i++)h+='<div class="evk"><span class="k">'+up(evDec((nm[i]||{}).k))+'</span><span class="v">'+evT((nm[i]||{}).v)+'</span>'+(X.self?'':'<span class="t">'+up(evDec((nm[i]||{}).t))+'</span>')+'</div>';
if(!nm.length)h+='<div class="dim">'+(X.name||X.self?'-':'You have not learned their name.')+'</div>';
h+='</div>';
if(X.faded&&!X.self)h+='<div class="evw"><b>FADING</b>Your memory of them is fading: it takes a close look to know them.</div>';
if(X.masked)h+='<div class="evw cy"><b>MASKED</b>You saw them put on a mask.</div>';}
else h='<div class="evnone">NOBODY PICKED</div>';
put('ev_pd',h);put('ev_pk',X?(X.pinned?'ON THE CASE BOARD':''):'');
ask=!!X&&evAsking('p'+X.id);
evCls('ev_ppin',!X||X.pinned?'dis':'');put('ev_ppin','<small>P</small>'+(X&&X.pinned?'PINNED':'PIN TO CASE'));$('ev_ppin').title=X&&X.pinned?'Already on your case board':X&&X.self?'Pin yourself to your case board: P':'Pin them to your case board: P';
evCls('ev_prec','last'+(!X||!d.paper?' dis':''));$('ev_prec').title=d.paper?'Write what you know of '+(X&&X.self?'yourself':'them')+' on the blank sheet you hold: R':'Hold a blank sheet of paper to write a record';
ask=ask&&!X.self;
evCls('ev_pfor','last'+(!X||X.self?' dis':ask?' ask':''));put('ev_pfor','<small>F</small>'+(ask?'SURE? PRESS AGAIN TO FORGET':'FORGET'));$('ev_pfor').title=X&&X.self?'You cannot forget yourself':'Forget them, with every name you know: F, then F again';
put('ev_phint',!X?'':d.paper?'A blank sheet is in your hand: WRITE RECORD sets down what you know of '+(X.self?'yourself':'them')+'.':'Hold a blank sheet of paper to write a record.');
}

// THINGS: a row a thing, with its own keys
function evThing(i){return evOn('THINGS')?(R.d.things||[])[i]:null;}
function evTPin(i){var X=evThing(i);if(X&&!X.pinned)go('pin',X.id);}
function evTForget(i){var X=evThing(i);if(X&&evAsk('t'+X.id))go('forget',X.id);}
function evThings(d){
var ts=d.things||[],i,X,h='',ask;
for(i=0;i<ts.length;i++){X=ts[i]||{};ask=evAsking('t'+X.id);
h+='<div class="evt"><span class="e1" title=\''+evT(X.label)+'\'>'+evT(X.label)+'</span><span class="e2">'+(X.where?evT(X.where):'-')+'</span><span class="e3">'+(X.seen?evT(X.seen):'-')+'</span><button class="rk'+(X.pinned?' dis':'')+'" onclick="evTPin('+i+')" title="'+(X.pinned?'Already on your case board':'Pin it to your case board')+'">'+(X.pinned?'PINNED':'PIN')+'</button><button class="rk'+(ask?' ask':'')+'" onclick="evTForget('+i+')" title="'+(ask?'Press again to forget it':'Forget it: press twice')+'">'+(ask?'SURE?':'FORGET')+'</button></div>';}
put('ev_tn',ts.length?String(ts.length):'');
evPut('ev_tlist',h||'<div class="evnone">NOTHING REMEMBERED<small>The things you choose to remember are kept here.</small></div>');
}

// RECORDS: the person records carried or within reach
function evRecord(i){return evOn('RECORDS')?(R.d.records||[])[i]:null;}
function evRead(i){var X=evRecord(i);if(X)go('read',X.ref);}
function evCopy(i){var X=evRecord(i);if(!X)return;if(!R.d.paper){mfdSay('Hold a blank sheet of paper to copy a record.');return;}go('copy',X.ref);}
function evRecords(d){
var rs=d.records||[],i,X,h='',n;
for(i=0;i<rs.length;i++){X=rs[i]||{};n=Math.round(Number(X.prints)||0);
h+='<div class="evt'+(X.readable?'':' nr')+'"><span class="e1" title=\''+evT(X.name)+'\'>'+(X.readable?'':tag('cannot read',C.amber))+evT(X.name)+'</span><span class="e4">'+(X.written?evT(X.written):'-')+'</span><span class="e5'+(n?'':' dim')+'">'+(n?n+(n==1?' CARD':' CARDS'):'-')+'</span><span class="e6'+(X.notes?'':' dim')+'">'+(X.notes?'YES':'-')+'</span><span class="e7'+(X.carried?'':' dim')+'">'+(X.carried?'CARRIED':'IN REACH')+'</span><span class="e8 '+(X.known?'ok':'dim')+'">'+(X.known?'YES':'NO')+'</span><button class="rk" onclick="evRead('+i+')" title="'+(X.readable?'Take it in hand and read it':'It is written in a language you do not know')+'">READ</button><button class="rk'+(d.paper?'':' dis')+'" onclick="evCopy('+i+')" title="'+(d.paper?'Copy it onto the blank sheet you hold':'Hold a blank sheet of paper to copy a record')+'">COPY</button></div>';}
put('ev_rn',rs.length?String(rs.length):'');
evPut('ev_rlist',h||'<div class="evnone">NO RECORDS AT HAND<small>The person records you carry or that lie within reach are listed here.</small></div>');
put('ev_rfoot','<span class="tvg'+(d.paper?' on':'')+'">'+(d.paper?'BLANK SHEET IN HAND':'NO BLANK SHEET IN HAND')+'</span><div class="hint">'+(d.paper?'COPY writes a record out again on the sheet you hold.':'Hold a blank sheet of paper to copy a record.')+' KNOWN: you remember the person it is about.</div>');
}

// CASE: the board. The pins hang round its edge in the order pinned, clockwise from the
// top left, so the strings cross the open middle; a string between two pins of one side sags inward.
function evPinAt(id){var ps=evOn('CASE')?R.d.pins||[]:[],i;for(i=0;i<ps.length;i++)if(ps[i]&&ps[i].id===id)return i;return -1;}
function evLinkOf(a,b){var ls=(R.d||{}).links||[],i,L;for(i=0;i<ls.length;i++){L=ls[i]||{};if((L.a===a&&L.b===b)||(L.a===b&&L.b===a))return L;}return null;}
function evPick(i){var X=evOn('CASE')?(R.d.pins||[])[i]:null,j;if(!X)return;for(j=0;j<EV.cs.length;j++)if(EV.cs[j]===X.id){EV.cs.splice(j,1);evCase(R.d);return;}EV.cs.push(X.id);if(EV.cs.length>2)EV.cs.shift();evCase(R.d);}
function evNone(){if(!EV.cs.length)return;EV.cs=[];if(evOn('CASE'))evCase(R.d);}
function evLinkSel(i){var L=evOn('CASE')?(R.d.links||[])[i]:null;if(!L||evPinAt(L.a)<0||evPinAt(L.b)<0)return;EV.cs=[L.a,L.b];evCase(R.d);}
function evLink(){var s=EV.cs,v;if(!evOn('CASE')||s.length!=2||evLinkOf(s[0],s[1]))return;v=s[0]+'|'+s[1];if(v.length>60){mfdSay('Those two pins cannot be linked from this display.');return;}go('link',v);flash('ev_klink');}
function evNote(){if(!evOn('CASE')||EV.cs.length!=1)return;go('note',EV.cs[0]);flash('ev_knote');}
function evUnpin(){if(!evOn('CASE')||EV.cs.length!=1)return;go('unpin',EV.cs[0]);flash('ev_kunpin');}
function evCut(i){var L=evOn('CASE')?(R.d.links||[])[i]:null;if(L)go('unlink',L.i);}
function evClear(){if(!evOn('CASE')||!(R.d.pins||[]).length)return;if(evAsk('clear')){EV.cs=[];go('clear');flash('ev_clear');}}
function evLay(n,W,H){
var out=[],pad=12,ch=40,gx=8,gy=10,room=Math.max(0,H-2*pad-2*(ch+gy*2)),maxRow=Math.max(1,Math.floor((W-2*pad+gx)/(104+gx))),maxSide=Math.max(1,Math.floor((room+gy)/(ch+gy))),rows,sides,top,bot,rgt,lft,cw,y0=pad+ch+gy*2,y1=H-pad-ch-gy*2,i,x,y;
if(!n)return out;
rows=n==1||n==3?1:n==2?0:Math.round(n*W/(W+room));rows=Math.min(rows,2*maxRow);sides=n-rows;
if(sides>2*maxSide){sides=2*maxSide;rows=n-sides;}
top=Math.ceil(rows/2);bot=rows-top;rgt=Math.ceil(sides/2);lft=sides-rgt;
cw=Math.max(40,Math.floor(Math.min(172,W*0.3,(W-2*pad-(Math.max(top,1)-1)*gx)/Math.max(top,1))));
for(i=0;i<top;i++){x=Math.round(pad+(i+0.5)*(W-2*pad)/top-cw/2);out.push({x:x,y:pad,w:cw,ax:x+cw/2,ay:pad+ch+7,s:0});}
for(i=0;i<rgt;i++){y=Math.round(y0+(i+0.5)*(y1-y0)/rgt-ch/2);out.push({x:W-pad-cw,y:y,w:cw,ax:W-pad-cw-7,ay:y+ch/2,s:1});}
for(i=0;i<bot;i++){x=Math.round(W-pad-(i+0.5)*(W-2*pad)/bot-cw/2);out.push({x:x,y:H-pad-ch,w:cw,ax:x+cw/2,ay:H-pad-ch-7,s:2});}
for(i=0;i<lft;i++){y=Math.round(y1-(i+0.5)*(y1-y0)/lft-ch/2);out.push({x:pad,y:y,w:cw,ax:pad+cw+7,ay:y+ch/2,s:3});}
return out;
}
function evCase(d){
var ps=d.pins||[],ls=d.links||[],n=ps.length,i,X,L,P,o,th,h='',s=[],box=$('ev_box'),W=box.clientWidth,H=box.clientHeight,lay=evLay(n,W,H),a,b,pair,ask,mp=Math.round(Number(d.max_pins)||0),ml=Math.round(Number(d.max_links)||0);
for(i=0;i<EV.cs.length;i++)if(evPinAt(EV.cs[i])>=0)s.push(EV.cs[i]);EV.cs=s;
for(i=0;i<n;i++){X=ps[i]||{};P=lay[i];o=s[0]===X.id?1:s[1]===X.id?2:0;th=X.kind=='thing';
h+='<div class="evc'+(o?' s':'')+'" style="left:'+P.x+'px;top:'+P.y+'px;width:'+P.w+'px" onclick="evPick('+i+')" title=\''+evT(X.label)+(X.note?': '+evT(X.note):'')+'\'><span class="a"><i class="'+(th?'t':'p')+'"></i>'+evT(X.label)+'</span><span class="b'+(X.note?'':' no')+'">'+(X.note?evT(X.note):th?'THING':'PERSON')+'</span>'+(o&&s.length>1?'<b>'+o+'</b>':'')+'</div>';}
put('ev_pins',h);$('ev_empty').style.display=n?'none':'block';
put('ev_cn',n+(mp?' / '+mp:'')+(n==1?' PIN':' PINS'));
a=s.length?ps[evPinAt(s[0])]:null;b=s.length>1?ps[evPinAt(s[1])]:null;pair=b?evLinkOf(a.id,b.id):null;h='';
if(b){h='<div class="evsl"><span class="n">1</span><span class="l">'+evT(a.label)+'</span></div><div class="evsl"><span class="n">2</span><span class="l">'+evT(b.label)+'</span></div><div id="ev_spair">'+(pair?'<span class="k">TIED BY</span>'+(pair.label?evT(pair.label):'<span class="dim">a string with no label</span>'):'<span class="k">NOT TIED</span><span class="dim">LINK ties a string between them and asks what links them.</span>')+'</div>';}
else if(a){o=0;for(i=0;i<ls.length;i++)if(ls[i]&&(ls[i].a===a.id||ls[i].b===a.id))o++;
h='<div class="evsl"><i class="'+(a.kind=='thing'?'t':'p')+'"></i><span class="l">'+evT(a.label)+'</span><span class="k">'+(a.kind=='thing'?'THING':'PERSON')+'</span></div><div id="ev_snote"'+(a.note?'':' class="no"')+'>'+(a.note?evT(a.note):'No note. NOTE writes a few words under this pin.')+'</div><div id="ev_sfoot">'+(o?o+(o==1?' STRING':' STRINGS')+' TIED TO IT':'NO STRING TIED TO IT')+'</div>';}
else h='<div class="evnone">'+(n?'NO PIN PICKED<small>Click a pin to pick it. Pick two and LINK ties a string between them.</small>':'-')+'</div>';
put('ev_sel',h);put('ev_sn',b?'2 PINS':a?'1 PIN':'');
evCls('ev_klink',b&&!pair&&(!ml||ls.length<ml)?'':'dis');$('ev_klink').title=pair?'These two are tied already':b?'Tie a string between the two pins: L':'Pick two pins to link them';
evCls('ev_knote',a&&!b?'':'dis');$('ev_knote').title='Write a short note under the pin picked: N';
evCls('ev_kunpin','last'+(a&&!b?'':' dis'));$('ev_kunpin').title='Take the pin picked off the board, with its strings: U';
h='';for(i=0;i<ls.length;i++){L=ls[i]||{};o=evPinAt(L.a);th=evPinAt(L.b);P=(s[0]===L.a||s[1]===L.a?1:0)+(s[0]===L.b||s[1]===L.b?1:0);
h+='<div class="evl'+(P==2?' sel':P?' tch':'')+'"><div class="pm" onclick="evLinkSel('+i+')" title="Pick the two pins of this string"><span class="pn">'+evT(o>=0?ps[o].label:'?')+'<u>-</u>'+evT(th>=0?ps[th].label:'?')+'</span><span class="pl'+(L.label?'':' no')+'">'+(L.label?evT(L.label):'NO LABEL')+'</span></div><button class="rk" onclick="evCut('+i+')" title="Cut this string">CUT</button></div>';}
put('ev_ln',ls.length+(ml?' / '+ml:''));
evPut('ev_links',h||'<div class="rnone">NO STRINGS TIED<br><span style="font-size:11px">Pick two pins and press LINK.</span></div>');
ask=n>0&&evAsking('clear');
put('ev_cft',ask?'PRESS AGAIN TO TAKE IT ALL DOWN':ls.length?'A ROW PICKS ITS PINS':'');
evCls('ev_clear',!n?'dis':ask?'ask':'');put('ev_clear',ask?'SURE?':'CLEAR BOARD');$('ev_clear').title='Take every pin and string off the board: press twice';
evBoard(ps,ls,lay,s,W,H,!!pair);
}
function evBoard(ps,ls,lay,s,W,H,tied){
var cv=$('ev_cv'),dp=Math.max(1,Math.min(3,Math.round(window.devicePixelRatio||1))),sig,g,i,j,k,L,a,b,A,B,mx,my,q,geo=[],taken=[],x,y,w,t,T=[0.5,0.42,0.58,0.34,0.66,0.26,0.74,0.2,0.8,0.14,0.86],hit,lv,p,cx=W/2,cy=H/2;
if(W<50||H<50)return;
for(i=0;i<ls.length;i++){L=ls[i]||{};a=evPinAt(L.a);b=evPinAt(L.b);if(a<0||b<0||a==b||!lay[a]||!lay[b])continue;A=lay[a];B=lay[b];
mx=(A.ax+B.ax)/2;my=(A.ay+B.ay)/2;k=A.s==B.s?0.5:0.1;
lv=(s[0]===L.a||s[1]===L.a?1:0)+(s[0]===L.b||s[1]===L.b?1:0);
geo.push({A:A,B:B,qx:mx+(cx-mx)*k,qy:my+(cy-my)*k,lv:lv,t:evDec(L.label||'')});}
sig=JSON.stringify([W,H,dp,lay,geo,s,tied]);if(sig===EV.sig&&cv.width==W*dp)return;EV.sig=sig;
if(cv.width!=W*dp||cv.height!=H*dp){cv.width=W*dp;cv.height=H*dp;}
cv.style.width=W+'px';cv.style.height=H+'px';
g=cv.getContext('2d');g.setTransform(dp,0,0,dp,0,0);g.globalAlpha=1;if(g.setLineDash)g.setLineDash([]);
g.fillStyle=C.bg;g.fillRect(0,0,W,H);g.lineCap='round';g.lineJoin='round';g.textBaseline='alphabetic';g.textAlign='center';
g.fillStyle=C.grid;for(y=15;y<H;y+=24)for(x=15;x<W;x+=24)g.fillRect(x,y,1,1);
var col=[s.length?C.ring:C.mid,C.fg,C.hot],wid=[1.25,1.5,2.25];
for(lv=0;lv<3;lv++)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv)continue;g.strokeStyle=col[lv];g.lineWidth=wid[lv];g.beginPath();g.moveTo(q.A.ax,q.A.ay);g.quadraticCurveTo(q.qx,q.qy,q.B.ax,q.B.ay);g.stroke();}
// the two picked, not tied yet: where the string would run
if(s.length==2&&!tied){A=lay[evPinAt(s[0])];B=lay[evPinAt(s[1])];if(A&&B){g.strokeStyle=C.hot;g.lineWidth=1.5;if(g.setLineDash)g.setLineDash([5,5]);g.beginPath();g.moveTo(A.ax,A.ay);g.lineTo(B.ax,B.ay);g.stroke();if(g.setLineDash)g.setLineDash([]);}}
// the labels: the lit strings choose their place first, and each keeps clear of the pins and of the labels set down
g.font='11px '+FONT;
for(i=0;i<lay.length;i++)taken.push([lay[i].x-3,lay[i].y-3,lay[i].x+lay[i].w+3,lay[i].y+43]);
for(lv=2;lv>=0;lv--)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv||!q.t)continue;t=q.t;
while(t.length>4&&g.measureText(t).width>Math.min(190,W*0.36))t=t.slice(0,-3)+'..';
w=Math.ceil(g.measureText(t).width)+12;p=null;
for(j=0;j<T.length;j++){k=T[j];x=(1-k)*(1-k)*q.A.ax+2*k*(1-k)*q.qx+k*k*q.B.ax;y=(1-k)*(1-k)*q.A.ay+2*k*(1-k)*q.qy+k*k*q.B.ay;
x=Math.max(w/2+3,Math.min(W-w/2-3,x));hit=false;
for(a=0;a<taken.length;a++)if(x-w/2<taken[a][2]&&x+w/2>taken[a][0]&&y-9<taken[a][3]&&y+9>taken[a][1]){hit=true;break;}
if(!p||!hit)p=[x,y];if(!hit)break;}
taken.push([p[0]-w/2-2,p[1]-10,p[0]+w/2+2,p[1]+10]);q.p=p;q.w=w;q.s=t;}
for(lv=0;lv<3;lv++)for(i=0;i<geo.length;i++){q=geo[i];if(q.lv!=lv||!q.p)continue;x=Math.round(q.p[0]-q.w/2)+0.5;y=Math.round(q.p[1]-8)+0.5;
g.fillStyle=lv?'#0d2630':C.bg;g.fillRect(x,y,q.w,16);g.strokeStyle=lv==2?C.hot:lv?C.fg:s.length?C.ring:C.mid;g.lineWidth=1;g.strokeRect(x,y,q.w,16);
g.fillStyle=lv?C.hot:s.length?C.stub:C.fg;g.fillText(q.s,x+q.w/2,y+12);}
// the pin each card hangs by, where its strings are tied
for(i=0;i<lay.length;i++){p=ps[i]&&(s[0]===ps[i].id||s[1]===ps[i].id);g.beginPath();g.arc(lay[i].ax,lay[i].ay,p?4.5:3.5,0,Math.PI*2);g.fillStyle=p?C.hot:C.fg;g.fill();g.lineWidth=1.5;g.strokeStyle=C.bg;g.stroke();}
}
function evSay(d){
if(R.page=='PEOPLE')return (d.masked_world===false?'Names are not hidden in this land. ':'')+'Everyone you remember, the last seen first. Click a row for what you know of them; up and down move along the list. P pins them to the case, R writes a record on a blank sheet in hand, F forgets them.';
if(R.page=='THINGS')return 'The things you chose to remember, the last seen first. PIN puts one on the case board; FORGET asks again before it lets it go.';
if(R.page=='RECORDS')return 'The person records you carry or that lie within reach. READ takes one in hand and opens it; COPY writes it out again on a blank sheet you hold.';
if(R.page=='CASE')return 'Your case board. Click a pin to pick it and a second to pair them: L ties a string between the two and asks what links them, N writes a note under one pin, U takes it down, Esc lets go.';
return '';
}
function evKey(k,rep){
if(SHOWN=='evidence/PEOPLE'){if(k==38||k==40){evStep(k==40?1:-1);return true;}
if(k==80||k==82||k==70){if(!rep){if(k==80)evPin();else if(k==82)evRec();else evForget();}return true;}}
else if(SHOWN=='evidence/CASE'&&(k==76||k==78||k==85||k==27)){if(!rep){if(k==76)evLink();else if(k==78)evNote();else if(k==85)evUnpin();else evNone();}return true;}
return false;
}

// ---- the grid control panel (/obj/structure/grid_panel): GRID
// One electrical grid from the operator's console. Names and statuses are the game's and
// players' words: always through esc(), never into a script. A row's order is found by the
// row's number in the reading. Nothing is kept in the window between readings.
var GDIR={north:'N',northeast:'NE',east:'E',southeast:'SE',south:'S',southwest:'SW',west:'W',northwest:'NW'};
var GTIER={LV:'LOW VOLTAGE',MV:'MEDIUM VOLTAGE',HV:'HIGH VOLTAGE'};
var GHZ=[45,51,50,49.5,50.1];
function gdN(n){n=Number(n);return isNaN(n)?0:n;}
function gdFig(n){n=gdN(n);var a=Math.abs(n);return a>=10000?num(n/1000,1):num(n,a<100&&Math.round(n*10)%10?1:0);}
function gdUnit(n){return Math.abs(gdN(n))>=10000?'MW':'KW';}
function gdKw(n){return gdFig(n)+'<small>'+gdUnit(n)+'</small>';}
function gdSign(n,p){n=gdN(n);return (n>0?'+':n<0?'-':'')+num(Math.abs(n),p);}
function gdCell(k,v,c){return '<div class="gdc"><span class="k">'+k+'</span><span class="v'+(c?' '+c:'')+'">'+v+'</span></div>';}
function gdToggle(i){var ds=(R.d||{}).devices||[],X=ds[i];if(R.kind!='grid'||R.page!='GRID'||!X||!gdN(X.switchable))return;go('toggle',X.id);flash('gd_t'+i);}
function gdDevice(X,i){
var kind=String(X.kind||''),k=kind=='fuse'||kind=='breaker'||kind=='isolator'?kind:'breaker',trip=!!gdN(X.tripped),open=trip||!!gdN(X.open),set=gdN(X.setting),S=X.sync,dir=String(X.dir||''),a=own(RDIR,dir),dist=Math.round(gdN(X.dist)),here=dir=='here',h,st,ang,ok;
st=trip?(k=='fuse'?'BLOWN':'TRIPPED'):open?'OPEN':'CLOSED';
h='<div class="gdd"><div class="gdr"><i class="gsy '+k+' '+(trip?'o t':open?'o':'c')+'" title="'+up(kind||k)+', '+st+'"><u></u><b></b></i>';
h+='<div class="gdn"><span class="a" title=\''+esc(X.name||'')+'\'>'+esc(X.name||k)+'</span><span class="b">'+up(kind||k)+'</span></div>';
h+='<span class="gdst"><span class="tag'+(trip?' bad':open?' dim':'')+'">'+st+'</span></span>';
h+='<span class="gdset">'+(set>0?gdKw(set):'')+'</span>';
h+=here?'<i class="ra at"></i>':a===undefined?'<i class="ra" style="visibility:hidden"></i>':'<i class="ra" title="'+up(dir)+'" style="-ms-transform:rotate('+a+'deg);transform:rotate('+a+'deg)"></i>';
h+='<span class="gdw'+(here?' amb':'')+'">'+(here?'HERE':(own(GDIR,dir)||'')+(dist>0?' '+dist:''))+'</span>';
if(gdN(X.switchable)){ok=!open||!S||!!gdN(S.ok);
h+='<button class="rk'+(ok?'':' warn')+'" id="gd_t'+i+'" onclick="gdToggle('+i+')" title="'+(open?(ok?'Close it from here':'Out of step: closing it now trips it at once'):'Open it from here')+'">'+(open?'CLOSE':'OPEN')+'</button>';}
else h+='<span class="gdh" title="Worked by hand at the device">BY HAND</span>';
h+='</div>';
if(open&&S&&typeof S=='object'){ok=!!gdN(S.ok);ang=Math.max(-180,Math.min(180,gdN(S.angle)));
h+='<div class="gdy'+(ok?' ok':'')+'"><span class="gdsc" title="Synchroscope: in step at the top"><b style="-ms-transform:rotate('+ang+'deg);transform:rotate('+ang+'deg)"></b></span><span class="f">'+num(S.a,2)+' / '+num(S.b,2)+'<small>HZ</small></span><span class="gdg"><span class="k">SLIP</span>'+num(Math.abs(gdN(S.a)-gdN(S.b)),2)+'<span class="k" style="margin-left:12px">ANGLE</span>'+gdSign(ang,0)+'<small>DEG</small></span><span class="tag">'+(ok?'IN STEP':'OUT OF STEP')+'</span></div>';}
return h+'</div>';
}
function gdConverter(X){
var feeds=String(X.side||'')=='in',out=Math.max(0,gdN(X.output)),inp=Math.max(0,gdN(X.input)),rat=Math.max(0,gdN(X.rating)),f=rat>0?out/rat:0,st=String(X.status===null||X.status===undefined?'':X.status),h;
h='<div class="gdv"><div class="gdvh"><i class="gda '+(feeds?'fi':'fo')+'"><u></u><b></b></i><span class="gdvd'+(feeds?' fi':'')+'" title="'+(feeds?'Feeds this grid':'Draws from this grid')+'">'+(feeds?'IN':'OUT')+'</span><span class="rn" title=\''+esc(X.name||'')+'\'>'+esc(X.name||'converter')+'</span></div>';
h+='<div class="gdvm"><div class="bar"><i style="width:'+Math.round(wkFrac(f)*1000)/10+'%'+(f>1?';background:#ff5d4a':f>0.85?';background:#ffb53d':'')+'"></i></div><span'+(f>1?' class="bad"':f>0.85?' class="amb"':'')+'>'+(rat>0?Math.round(f*100)+'%':'-')+'</span></div>';
h+='<div class="gdvf"><span><span class="k">DRAWS</span>'+gdFig(inp)+'</span><span><span class="k">GIVES</span>'+gdFig(out)+'</span><span><span class="k">RATED</span>'+(rat>0?gdFig(rat)+' '+gdUnit(rat):'-')+'</span></div>';
h+='<div class="gdvs'+(st?'':' run')+'">'+(st?esc(cap(st)):'RUNNING')+'</div>';
return h+'</div>';
}
function gridPage(d){
var cur=String(d.current||''),dead=cur!='AC'&&cur!='DC',tier=String(d.tier||''),sup=Math.max(0,gdN(d.supply)),dem=Math.max(0,gdN(d.demand)),rat=Math.max(0,gdN(d.rating)),hz=gdN(d.frequency),sag=!!gdN(d.sagging),ov=!!gdN(d.overload),idle=Math.max(0,gdN(d.idle)),loss=Math.max(0,gdN(d.loss)),ds=d.devices||[],cs=d.converters||[],top=Math.max(sup,dem,rat),ld=rat>0?dem/rat:-1,sh=dem>sup,i,h,n,c,X;
put('gd_bn',dead?'DEAD':sh||ov?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+(ov?'OVERLOAD':'SHORT OF SUPPLY')+'</b>':sag?'<b style="font-weight:normal;background:#04090c;color:#ffc869;padding:0 5px">SAGGING</b>':'LIVE');
put('gd_b1','<div id="gd_cur"'+(dead?' class="dead"':'')+'>'+(dead?'DEAD':cur)+'</div><span class="k">'+(dead?'NO CURRENT':cur=='AC'?'ALTERNATING CURRENT':'DIRECT CURRENT')+'</span><div id="gd_tier">'+(own(GTIER,tier)?'<span class="tag">'+tier+'</span>'+GTIER[tier]:'')+'</div>');
if(cur=='AC'&&hz>0){h='<div id="gd_hzh"><span class="k">FREQUENCY</span>'+(sag?'<span class="tag">SAGGING</span>':'')+'</div><div id="gd_hz"'+(sag?' class="amb"':'')+'>'+num(hz,2)+'<small>HZ</small></div><div class="gdfs'+(sag?' sag':'')+'"><u style="left:'+(GHZ[3]-GHZ[0])/(GHZ[1]-GHZ[0])*100+'%;width:'+(GHZ[4]-GHZ[3])/(GHZ[1]-GHZ[0])*100+'%"></u>';
for(n=GHZ[0];n<=GHZ[1];n++){c=(n-GHZ[0])/(GHZ[1]-GHZ[0])*100;h+='<i'+(n==GHZ[2]?' class="n"':'')+' style="left:'+c+'%"></i><em style="left:'+c+'%">'+n+'</em>';}
h+='<b style="left:'+Math.round(wkFrac((hz-GHZ[0])/(GHZ[1]-GHZ[0]))*1000)/10+'%"></b></div>';}
else h='<div id="gd_hzh"><span class="k">FREQUENCY</span></div><div id="gd_hz" class="no">'+(dead?'- -':'NONE')+'</div><div class="hint" style="margin-top:2px">'+(dead?'A dead grid has no frequency.':cur=='DC'?'Direct current has no frequency.':'No frequency is read.')+'</div>';
put('gd_b2',h);
c=ov||sh||ld>1?'#ff5d4a':ld>0.85?'#ffb53d':'';
h='<div class="gr"><span class="k">DEMAND AGAINST SUPPLY</span><span class="v'+(sh?' bad':'')+'">'+gdFig(dem)+'<small>OF</small> '+gdKw(sup)+'</span></div>';
h+='<div class="bar"><i style="width:'+(top>0?Math.round(wkFrac(dem/top)*1000)/10:0)+'%'+(c?';background:'+c:'')+'"></i>'+(top>0?'<b class="g2" style="left:'+sup/top*100+'%"></b>':'')+(rat>0?'<b style="left:'+rat/top*100+'%"></b>':'')+'</div>';
h+='<div id="gd_leg"><span><i></i>SUPPLY '+gdFig(sup)+' '+gdUnit(sup)+'</span><span><i class="r"></i>'+(rat>0?'WEAKEST CABLE '+gdFig(rat)+' '+gdUnit(rat):'CABLE RATING UNKNOWN')+'</span></div>';
h+='<div class="gdcs">'+gdCell('LOADING',ld<0?'-':Math.round(ld*100)+'<small>%</small>',ld>1||ov?'bad':ld>0.85?'amb':'')+gdCell(sh?'SHORT':'SPARE',gdKw(Math.abs(sup-dem)),sh?'bad':'')+gdCell('LINE LOSS',num(loss,loss<10&&Math.round(loss*10)%10?1:0)+'<small>%</small>',loss>=10?'amb':'')+gdCell('IDLE',gdKw(idle),idle>0?'amb':'dim')+'</div>';
put('gd_b3',h);
h='';
if(ov)h+='<div class="w bad">CABLE OVERLOAD &middot; the weakest cable is overheating: shed load or open a breaker</div>';
if(sh)h+='<div class="w bad">SHORT OF SUPPLY &middot; the loads ask '+gdFig(dem-sup)+' '+gdUnit(dem-sup)+' more than the grid has</div>';
if(sag)h+='<div class="w amb">FREQUENCY SAGGING &middot; loads are about to be shed: raise the supply or drop load</div>';
if(idle>0)h+='<div class="w amb">'+gdFig(idle)+' '+gdUnit(idle)+' IDLE &middot; sources on the wrong current give this grid nothing</div>';
put('gd_msgs',h);
h='';n=0;for(i=0;i<ds.length;i++){X=ds[i]||{};if(gdN(X.tripped))n++;h+=gdDevice(X,i);}
put('gd_dn',ds.length?(n?'<b style="font-weight:normal;background:#04090c;color:#ff7a66;padding:0 5px">'+n+' TRIPPED</b> ':'')+ds.length:'');
put('gd_dev',h||'<div class="gdnone">NO SWITCHGEAR<small>The fuses, breakers and isolators on this grid or at its edge are listed here.</small></div>');
h='';for(i=0;i<cs.length;i++)h+=gdConverter(cs[i]||{});
put('gd_cn',cs.length?String(cs.length):'');
put('gd_conv',h||'<div class="gdnone">NONE<small>Transformers and converters that feed this grid or draw from it are listed here.</small></div>');
}
function gridSay(d){
var cur=String(d.current||'');
if(cur!='AC'&&cur!='DC')return 'The grid is dead: nothing feeds it. Its switchgear is still listed, and a breaker or isolator can be closed from here.';
return 'On the bar the green mark is the supply and the red one the weakest cable. OPEN and CLOSE work a breaker or isolator from here; a fuse is changed by hand. Close on a green synchroscope only.';
}
// ---- the crew stations of a submarine: the sonar station (hull/SONAR) and the reactor desk (reactor/REACTOR)
var SND=['north','northeast','east','southeast','south','southwest','west','northwest'],SNS=['N','NE','E','SE','S','SW','W','NW'];
function snOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='SONAR'&&i>=0&&i<cs.length)go('control',cs[i]);}
// where a contact bears, in degrees clockwise from north: from its offset when it has one, else from its bearing word; null overhead
function snDeg(c){
var dx=Number(c.dx),dy=Number(c.dy),i;
if(!isNaN(dx)&&!isNaN(dy)&&(dx||dy))return Math.atan2(dx,dy)*180/Math.PI;
for(i=0;i<8;i++)if(SND[i]==c.bearing)return i*45;
return null;
}
function snAgo(s){s=Math.max(0,Math.round(Number(s)||0));return s<60?s+' s AGO':s<3600?Math.floor(s/60)+' min AGO':'OVER AN HOUR AGO';}
// an old sweep dims on the scope: full for five seconds, then down to about half over a minute
function snFade(age){age=Number(age)||0;return age<=5?1:Math.max(0.55,1-(age-5)/120);}
// a contact's mark at x,y: a diamond for a boat and a disc for an animal, with a dart over it when it lies above and under it when below
function snMark(g,c,x,y){
var boat=c.kind!='animal',col=boat?C.amber:C.green,s=boat?6:5,lv=String(c.level||'');
g.fillStyle=col;g.strokeStyle=C.bg;g.lineWidth=2;g.beginPath();
if(boat){g.moveTo(x,y-s);g.lineTo(x+s,y);g.lineTo(x,y+s);g.lineTo(x-s,y);g.closePath();}else g.arc(x,y,s,0,Math.PI*2);
g.stroke();g.fill();
if(lv=='above'||lv=='below'){var u=lv=='above'?-1:1,b=y+u*(s+3);g.beginPath();g.moveTo(x-4,b);g.lineTo(x+4,b);g.lineTo(x,b+u*5);g.closePath();g.fill();}
}
// the scope, north up, the boat in the middle: rings of range, the rock a ping met as arcs, the contacts as numbered marks
function snScope(d,cs,es,range,live){
var cv=$('sn_cv'),g=canvasIn($('sn_box'),cv);if(!g)return;
var W=cv.width,H=cv.height,cx=Math.round(W/2),cy=Math.round(H/2),r=Math.max(30,Math.min(W/2-22,H/2-20)),S=r/range,rad=Math.PI/180,i,k,p,q,step=range%3==0?range/3:range/2,fade=live?snFade(d.age):1;
function pt(deg,far){var t=deg*rad;return [cx+Math.sin(t)*far,cy-Math.cos(t)*far];}
function seg(m,n){g.beginPath();g.moveTo(m[0],m[1]);g.lineTo(n[0],n[1]);g.stroke();}
function wedge(deg,r0,r1,half){g.beginPath();g.arc(cx,cy,r1,(deg-half-90)*rad,(deg+half-90)*rad);g.arc(cx,cy,r0,(deg+half-90)*rad,(deg-half-90)*rad,true);g.closePath();}
function tag(text,x,y,col,font){g.font=font;g.textAlign='center';var w=g.measureText(text).width;g.fillStyle=C.bg;g.fillRect(x-w/2-2,y-9,w+4,12);g.fillStyle=col;g.fillText(text,x,y);}
// the water, the cross and the rings
g.fillStyle='#041018';g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.fill();
g.strokeStyle=C.grid;g.lineWidth=1;
for(i=0;i<8;i++)seg(pt(i*45,i%2?step*S:0),pt(i*45,r));
for(k=step;k<range;k+=step){g.beginPath();g.arc(cx,cy,k*S,0,Math.PI*2);g.stroke();}
g.strokeStyle=C.ring;g.beginPath();g.arc(cx,cy,r,0,Math.PI*2);g.stroke();
for(i=0;i<360;i+=15){var major=i%90==0;g.strokeStyle=major?C.fg:C.dim;g.lineWidth=major?2:1;seg(pt(i,r),pt(i,r-(major?8:i%45==0?6:3)));}
g.font='bold 12px '+FONT;g.textAlign='center';g.textBaseline='middle';
for(i=0;i<8;i+=(r>=110?1:2)){p=pt(i*45,r+(i%2?13:10));g.font=(i%2?'10px ':'bold 12px ')+FONT;g.fillStyle=i==0?C.hot:C.dim;g.fillText(SNS[i],p[0],p[1]+1);}
g.textBaseline='alphabetic';
// the rock and the bottom a ping came back from, each way: the arc where it met them, shaded beyond
if(live&&es){g.globalAlpha=fade;
for(i=0;i<8;i++){var e=Number(es[SND[i]])||0;if(e<=0)continue;
var deg=i*45,re=Math.min(r,e*S),near=e<=3,col=near?C.red:C.amber;
if(re<r-2){g.fillStyle=near?'#2a0f0c':'#2a220c';wedge(deg,re,r-1,22.5);g.fill();}
g.strokeStyle=col;g.lineWidth=3;g.beginPath();g.arc(cx,cy,re,(deg-22.5-90)*rad,(deg+22.5-90)*rad);g.stroke();}
g.globalAlpha=1;}
// the rings' ranges, over the rock
for(k=step;k<=range;k+=step){p=pt(22.5,k*S);tag(dvN(k),p[0],p[1]+(k>=range?12:4),C.dim,'10px '+FONT);}
if(live&&es){g.globalAlpha=fade;
for(i=0;i<8;i++){var t=Number(es[SND[i]])||0;if(t<=0)continue;var te=Math.min(r,t*S);p=pt(i*45,te<r-26?te+13:te-12);tag(dvN(t),p[0],p[1]+4,t<=3?C.red:C.amber,'bold 11px '+FONT);}
g.globalAlpha=1;}
// the contacts, the farthest first so the nearest lies on top
if(live){g.globalAlpha=fade;
for(i=cs.length-1;i>=0;i--){var c=cs[i]||{},cd=snDeg(c),far=Math.min(range,Math.max(1,Number(c.tiles)||0))*S;
p=cd===null?[cx,cy-17]:pt(cd,far);
if(cd!==null){g.strokeStyle=C.mid;g.lineWidth=1;if(g.setLineDash)g.setLineDash([2,4]);seg(pt(cd,8),pt(cd,Math.max(8,far-9)));if(g.setLineDash)g.setLineDash([]);}
snMark(g,c,p[0],p[1]);
tag(String(i+1),p[0]+(p[0]>cx+r-24?-14:14),p[1]+4,C.hot,'bold 11px '+FONT);}
g.globalAlpha=1;}
// the boat, in the middle
g.fillStyle=C.bg;g.strokeStyle=live?C.hot:C.dim;g.lineWidth=2;g.beginPath();g.arc(cx,cy,5,0,Math.PI*2);g.fill();g.stroke();
g.fillStyle=live?C.hot:C.dim;g.beginPath();g.arc(cx,cy,2,0,Math.PI*2);g.fill();
if(!live){tag('NO SWEEP YET',cx,cy+r/2+4,C.fg,'bold 12px '+FONT);tag('LISTEN OR PING TO FILL THE SCOPE',cx,cy+r/2+20,C.dim,'10px '+FONT);}
// what the marks mean, in the corners the scope leaves free
if(W-2*r>=120){var kx=8,ky=H-40;g.font='10px '+FONT;g.textAlign='left';
snMark(g,{kind:'boat'},kx+6,ky);g.fillStyle=C.dim;g.fillText('BOAT',kx+18,ky+4);
snMark(g,{kind:'animal'},kx+6,ky+15);g.fillStyle=C.dim;g.fillText('ANIMAL',kx+18,ky+19);
g.strokeStyle=C.amber;g.lineWidth=3;g.beginPath();g.moveTo(kx,ky+30);g.lineTo(kx+12,ky+30);g.stroke();g.fillStyle=C.dim;g.fillText('ROCK',kx+18,ky+34);
g.textAlign='right';kx=W-8;g.fillText('ABOVE HER',kx,ky+19);g.fillText('BELOW HER',kx,ky+34);
g.fillStyle=C.fg;g.beginPath();g.moveTo(kx-66,ky+18);g.lineTo(kx-58,ky+18);g.lineTo(kx-62,ky+12);g.closePath();g.fill();
g.beginPath();g.moveTo(kx-66,ky+27);g.lineTo(kx-58,ky+27);g.lineTo(kx-62,ky+33);g.closePath();g.fill();}
}
function snSonar(d){
var h='',i,slim=dvSlim('p_hull_SONAR'),cs=d.controls||[],why=d.refusal?String(d.refusal):'',live=!why&&known(d.mode),ping=d.mode=='PING',con=live&&d.contacts instanceof Array?d.contacts:[],es=live&&ping&&d.echoes&&typeof d.echoes=='object'?d.echoes:null;
var lr=Math.max(1,Number(d.listen_range)||0),pr=Math.max(1,Number(d.ping_range)||0),range=live&&ping?pr:lr,st=Math.abs(Number(d.storey)||0),trip=d.breaker=='tripped';
// the last sweep, large
var e=$('sn_mode');e.className='an '+(why?'red':live?(ping?'amber':'cyan'):'off');
e.innerHTML=why?'SONAR<b>CANNOT SWEEP</b>':live?'LAST SWEEP &middot; '+snAgo(d.age)+'<b>'+(ping?'PING':'LISTEN')+'</b>':'LAST SWEEP<b>NONE YET</b>';
$('sn_sh').innerHTML=why?'':live?'NORTH UP &middot; '+(slim?'':'OUT TO ')+dvN(range)+' TILES':'NORTH UP';
// the station's figures and lamps
put('sn_figs',cell('LISTENS AT',st+(st==1?' STOREY':' STOREYS')+' DOWN','','wide')+(slim?cell('RANGE','<small>LISTEN</small> '+dvN(lr)+' <small>&middot; PING</small> '+dvN(pr),'','wide'):cell('LISTEN RANGE',dvN(lr)+' <small>tiles</small>','','wide')+cell('PING RANGE',dvN(pr)+' <small>tiles</small>','','wide')));
put('sn_lamps',lampH(d.ping_ready?'PING READY':'PING RINGING',d.ping_ready?'green':'amber')+lampH(trip?'BREAKER TRIPPED':'BREAKER CLOSED',trip?'red':'green'));
// the contacts, nearest first as the station lists them, numbered as on the scope
for(i=0;i<con.length;i++){var c=con[i]||{},t=Math.max(1,Number(c.tiles)||0),lv=String(c.level||'level'),br=String(c.bearing||'');
h+='<div class="snr" title="'+esc(cap(c.what||''))+'"><span class="n">'+(i+1)+'</span><span class="sng '+(c.kind=='animal'?'a':'b')+'"></span><span class="t"><b>'+up(c.what||'contact')+'</b><small>'+up(br)+' &middot; '+dvN(t)+(t==1?' TILE':' TILES')+'</small></span><span class="l" title="'+(lv=='above'?'Above her':lv=='below'?'Below her':'At her depth')+'">'+(lv=='above'?'&#9650;'+(slim?'':' ABOVE'):lv=='below'?'&#9660;'+(slim?'':' BELOW'):slim?'=':'LEVEL')+'</span></div>';}
if(!con.length)h='<div class="snn">'+(why?'The board shows nothing.':!live?'Nothing swept yet.':ping?'The pulse comes back from nothing out to '+dvN(pr)+' tiles.':'Only the sea.')+'</div>';
vList('sn_list',h);$('sn_cn').innerHTML=con.length?String(con.length):'';
// the rock each way, in figures under the scope
h='';
for(i=0;i<8;i++){var v=es?Number(es[SND[i]])||0:0;h+='<div'+(i?'':' class="first"')+'><span class="k">'+SNS[i]+'</span>'+(!es?'<b class="dim sno">- -</b>':v>0?'<b class="'+(v<=3?'bad':'amb')+'">'+dvN(v)+'</b>':'<b class="ok sno">'+(slim?'CLR':'OPEN')+'</b>')+'</div>';}
put('sn_echo',h);$('sn_en').innerHTML=es?'TILES TO THE ROCK':why?'':'SHOWS ON A PING';
// the keys the board offers
h='';
for(i=0;i<cs.length;i++){var n=String(cs[i]);h+='<button id="snk'+i+'" class="'+(n=='Ping'||/^Reset/.test(n)?'stop':'')+(/^Reset/.test(n)||(cs.length%2&&i==cs.length-1)?' wide':'')+'" onclick="snOrd('+i+')" title="'+esc(n)+'">'+esc(n)+'</button>';}
put('sn_ctl',h);put('sn_note',cs.length?(slim?'':'<div class="hint">Everything in the water hears a ping.</div>'):'<div class="watch">No key is to hand just now.</div>');
// what stops the board, in place of the scope
e=$('sn_dark');e.className=why?'on':'';
put('sn_dark',why?'<div class="dvref red">'+esc(why)+'</div>':'');
// the canvas last, once its box has its size
if(!why)snScope(d,con,es,range,live);
}
// ---- REACTOR: the desk of any crewed reactor, its gauges drawn from the list it sends
var RPB=[['NORMAL','green','ok'],['ALARM','amber','amb'],['SCRAM','red','bad'],['BURN-OUT','red','bad']];
function rpOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='reactor'&&R.page=='REACTOR'&&i>=0&&i<cs.length)go('control',cs[i]);}
function rpIsNum(v){return typeof v=='number'&&!isNaN(v);}
function rpVal(g){var u=g.unit?' <small>'+esc(g.unit)+'</small>':'';return rpIsNum(g.value)?fig(g.value)+u:up(g.value)+u;}
// the band a core temperature stands in on the 0 to 100 scale every reactor reads on
// the marks the reactor sends with its gauge (full power, alarm, scram, burn), else the naval plant's
function rpMarks(g){var b=g&&g.bands instanceof Array?g.bands:null,dflt=[30,45,60,80],o=[],i;for(i=0;i<4;i++){var v=b?b[i]:dflt[i];o.push(v===null||v===undefined||isNaN(Number(v))?null:Number(v));}return o;}
function rpBand(t,m){m=m||[30,45,60,80];return m[3]!==null&&t>=m[3]?3:m[2]!==null&&t>=m[2]?2:m[1]!==null&&t>=m[1]?1:0;}
// a gauge with a ceiling as a bar, amber when it warns
function rpBar(g){
var mx=Number(g.max)||0,v=Number(g.value)||0,u=g.unit?String(g.unit):'',right=fig(v)+(u=='%'&&mx==100?' <small>%</small>':' <small>/ '+fig(mx)+(u?' '+esc(u):'')+'</small>');
return '<div class="gr"><span class="k">'+up(g.name)+'</span><span class="v'+(g.warn?' amb':'')+'">'+right+'</span></div><div class="bar tall rpb'+(g.warn?' wn':'')+'"><i style="width:'+pct(v/mx)+'%"></i></div>';
}
// the core temperature, large: its figure, the band it stands in and a bar with the bands marked
function rpTemp(g){
var mx=Number(g.max)||0,v=Number(g.value)||0,banded=mx==100,M=rpMarks(g),bd=banded?rpBand(v,M):(g.warn?1:0),B=banded?RPB[bd]:(g.warn?['HIGH','amber','amb']:RPB[0]),col=bd>=2?C.red:bd==1?C.amber:C.fg,p=pct(v/mx);
var h='<div class="rpf"><span class="rpv '+(bd?B[2]:'')+'">'+fig(v)+'<small>'+(g.unit?esc(g.unit):'')+(banded?'':' / '+fig(mx))+'</small></span>'+lampH(B[0],B[1])+'</div>';
if(banded){
// marks and bands where this reactor puts them; a band runs to the next mark or the top
var F=M[0],A=M[1],S=M[2],U=M[3],top=function(x){var j,n=100;for(j=0;j<4;j++)if(M[j]!==null&&M[j]>x&&M[j]<n)n=M[j];return n;},mk='',bs='',ln='',lb='',lo=A!==null?A:S!==null?S:U!==null?U:100;
if(F!==null){mk+='<span style="left:'+F+'%" class="ok">'+fig(F)+'</span>';ln+='<b class="g" style="left:'+F+'%"></b>';}
if(A!==null){mk+='<span style="left:'+A+'%">'+fig(A)+'</span>';bs+='<s class="a" style="left:'+A+'%;width:'+(top(A)-A)+'%"></s>';ln+='<b style="left:'+A+'%"></b>';lb+='<span style="left:'+((A+top(A))/2)+'%" class="amb">ALARM</span>';}
if(S!==null){mk+='<span style="left:'+S+'%">'+fig(S)+'</span>';bs+='<s class="s" style="left:'+S+'%;width:'+(top(S)-S)+'%"></s>';ln+='<b style="left:'+S+'%"></b>';lb+='<span style="left:'+((S+top(S))/2)+'%" class="bad">SCRAM</span>';}
if(U!==null&&U<100){mk+='<span style="left:'+U+'%">'+fig(U)+'</span>';bs+='<s class="b" style="left:'+U+'%;width:'+(100-U)+'%"></s>';ln+='<b style="left:'+U+'%"></b>';lb+='<span style="left:'+((U+100)/2)+'%" class="bad">BURN-OUT</span>';}
lb='<span style="left:'+(lo/2)+'%">NORMAL</span>'+lb;
h+='<div class="rpm">'+mk+'</div><div class="rpt">'+bs+'<i style="width:'+p+'%;background:'+col+'"></i>'+ln+'<u style="left:'+p+'%"></u></div><div class="rpm">'+lb+'</div>';}
else h+='<div class="rpt"><i style="width:'+p+'%;background:'+col+'"></i><u style="left:'+p+'%"></u></div>';
return h;
}
function rpReactor(d){
var h='',hc='',i,slim=dvSlim('p_reactor_REACTOR'),cs=d.controls||[],gs=d.gauges instanceof Array?d.gauges:[],why=d.refusal?String(d.refusal):'',trip=d.breaker=='tripped',dead=!!why||!known(d.state),st=String(d.state||''),tg=null,ws=[],bars=0;
// what stops the desk, in place of its gauges
$('rp_dead').className=dead?'on':'';$('rp_live').style.display=dead?'none':'';
put('rp_dead',dead?'<div class="sndt">NO READING</div>'+(why?'<div class="dvref red">'+esc(why)+'</div>':'')+'<div class="lamps">'+lampH(trip?'DESK BREAKER TRIPPED':'DESK BREAKER CLOSED',trip?'red':'green')+'</div>':'');
// how the reactor stands, large, and the desk's breaker beside it
var sc=st=='running'?'green':st=='scrammed'||st=='ruined'?'red':st=='shut down'?'off':'cyan';
var e=$('rp_state');e.className='an '+sc;e.innerHTML=up(d.reactor||'reactor')+'<b>'+up(st||'- -')+'</b>';
e=$('rp_brk');e.className='an fix r '+(trip?'red':'green');e.innerHTML='DESK BREAKER<b>'+(trip?'TRIPPED':'CLOSED')+'</b>';
// the core temperature has the large bar; the first gauge named for it with a figure and a ceiling
for(i=0;i<gs.length;i++){var g=gs[i]||{};if(!tg&&/temperature/i.test(String(g.name))&&rpIsNum(g.value)&&Number(g.max)>0){tg=g;continue;}
if(rpIsNum(g.value)&&Number(g.max)>0){h+=rpBar(g);bars++;}
else hc+=cell(up(g.name),rpVal(g),g.warn?'amb':'','wide');
if(g.warn)ws.push([cap(g.name)+': '+(rpIsNum(g.value)?fig(g.value):String(g.value))+(g.unit?' '+g.unit:'')+'.',C.amber,0,String(g.name).toUpperCase()]);}
$('rp_tsec').style.display=tg?'':'none';
if(tg){put('rp_temp',rpTemp(tg));$('rp_tname').innerHTML=up(tg.name);$('rp_tn').innerHTML=Number(tg.max)==100&&rpMarks(tg)[0]!==null?'GREEN MARK: FULL POWER':'';
var bd=Number(tg.max)==100?rpBand(Number(tg.value)||0,rpMarks(tg)):(tg.warn?1:0);
if(bd)ws.unshift([cap(tg.name)+': '+fig(tg.value)+(tg.unit?' '+tg.unit:'')+'.',bd>=2?C.red:C.amber,0,String(tg.name).toUpperCase()]);}
put('rp_gauges',h);put('rp_cells',hc);$('rp_cells').style.display=hc?'':'none';$('rp_gn').innerHTML=gs.length?String(gs.length-(tg?1:0)):'';
if(st=='scrammed')ws.unshift(['Scrammed: the rods are in.',C.red,0,'SCRAMMED']);
if(st=='ruined')ws.unshift(['The core is ruined.',C.red,0,'RUINED']);
$('rp_wsec').style.display=dead?'none':'';
asWarns('rp_warns','rp_wn',ws,ws.length,0);
// gauges too many for the desk close up
var gsec=$('rp_gsec');gsec.className='sec fill secf';if(gsec.scrollHeight>gsec.clientHeight+1||$('rp_gin').scrollHeight>$('rp_gin').clientHeight+1)gsec.className='sec fill secf rpc';
// the keys the desk offers: the scram across the foot, guarded in red
h='';
for(i=0;i<cs.length;i++){var n=String(cs[i]),big=n=='Scram',odd=!big&&((cs.length-(has(cs,'Scram')?1:0))%2)&&i==cs.length-(has(cs,'Scram')?2:1);
h+='<button id="rpk'+i+'" class="'+(big?'rps':/^Reset/.test(n)?'stop':'')+(odd?' wide':'')+'" onclick="rpOrd('+i+')" title="'+esc(n)+'">'+(big?'SCRAM':esc(n))+'</button>';}
put('rp_ctl',h);$('rp_kn').innerHTML=cs.length?String(cs.length):'';
put('rp_note',cs.length?'':'<div class="watch">No key is to hand just now.</div>');
}

document.onkeydown=function(e){e=e||window.event;var t=e.target||e.srcElement;if(t&&(t.tagName=='INPUT'||t.tagName=='TEXTAREA'))return;
if(e.ctrlKey||e.altKey||e.metaKey)return;
var k=e.keyCode,ps=R.pages||[],i,n=k>=49&&k<=57?k-48:k>=97&&k<=105?k-96:0,used=false;
if(n&&n<=ps.length){if(!e.repeat)turn(n-1);used=true;}
// the context display's own two keys, clear of every page's keyboard: backquote is STATUS, P is PIN
else if(R.ctx&&(k==192||k==80)){used=true;if(!e.repeat)go(k==80?'pin':'status');}
else if(R.kind=='train'&&(SHOWN=='train/DRIVE'||SHOWN=='train/STOP')){for(i=0;i<KEYS.length;i++)if(KEYS[i][0]==k){used=true;var c=ctlIndex(KEYS[i][1]);if(c>=0&&!e.repeat){go('control',KEYS[i][1]);flash((SHOWN=='train/STOP'?'sb':'cb')+c);}break;}}
else if(R.kind=='hull'&&SHOWN=='hull/HELM'){var o=helmOrder(k);if(o!==null){used=true;var hc=o?hasCtl(o):-1;if(hc>=0&&!e.repeat){go('control',o);flash('hb'+hc);}}}
else if(R.kind=='hull'&&SHOWN=='hull/CHART'&&k==66){used=true;var bc=hasCtl('Make for a berth');if(bc>=0&&!e.repeat){go('control','Make for a berth');flash('cb_h'+bc);}}
else if(R.kind=='airship'&&SHOWN=='airship/HELM'){var ao=asKey(k);if(ao!==null){used=true;var ai=ao?hasCtl(ao):-1;if(ai>=0&&!e.repeat){go('control',ao);for(i=0;i<4;i++)if(TEL[i]==ao)flash('ast'+i);flash('ask'+ai);}}}
else if(R.kind=='aircraft'&&SHOWN=='aircraft/FLIGHT'){for(i=0;i<FKEYS.length;i++)if(FKEYS[i][0]==k){used=true;if(R.d&&R.d.pilot&&!e.repeat){fly(FKEYS[i][1]);flash('fk_'+FKEYS[i][1]);}break;}}
else if(R.kind=='train'&&SHOWN=='train/TRAIN'&&(k==37||k==39)){used=true;tpage(TPG+(k==39?1:-1));}
else if(R.kind=='building'&&SHOWN.indexOf('building/')==0){var bo=k==33||k==38?'up':k==34||k==40?'down':k==36?'here':k==84?'trace':k==68?'designer':'';if(bo){used=true;if(!e.repeat){bGo(bo);flash('bp_'+bo);}}
else if((k==67||k==80)&&BLD.sel&&BLD.E&&bFishable(BLD.page,bch(BLD.E.p,BLD.sel[0],BLD.sel[1]))){used=true;if(!e.repeat)bFish(k==67?'fish_cable':'fish_pipe');}}
else if(R.kind=='room'&&SHOWN=='room/ROOM'&&(k==76||k==66||(k==72&&R.d&&R.d.home))){used=true;if(!e.repeat)rmKey(k==76?'around':k==66?'plan':'home');}
else if(R.kind=='home'&&SHOWN=='home/HOME'&&(k==67||k==71)){used=true;if(!e.repeat){if(k==67)hmClaim();else hmGo();}}
else if(R.kind=='travel'&&SHOWN=='travel/TRAVEL'&&(k==88||k==70||k==82)){used=true;if(!e.repeat){if(k==88)tvStop();else if(k==70)tvForget();else tvRemember();}}
else if(R.kind=='work'&&SHOWN=='work/WORK'&&k==79){used=true;if(!e.repeat)wkOpen();}
else if(R.kind=='spacecraft'&&SHOWN=='spacecraft/DOCK'&&k==79){used=true;if(!e.repeat)dkOpen();}
else if(R.kind=='spacecraft'&&(SHOWN=='spacecraft/DOCK'||SHOWN=='spacecraft/TRAFFIC')&&k==65){used=true;if(!e.repeat)xtAuto();}
else if(R.kind=='evidence'&&SHOWN.indexOf('evidence/')==0){if(evKey(k,!!e.repeat))used=true;}
if(!used)return;
if(e.preventDefault)e.preventDefault();return false;};
window.onresize=function(){render();};
setInterval(function(){if(SAID&&new Date().getTime()-saidAt>=5000)status();},500);
render();
</script></body></html>"}
