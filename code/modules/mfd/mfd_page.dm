// ============================================================
// The multi-function display's window (mfd.dm, docs/vehicle-mfd.md)
// ------------------------------------------------------------
// A glass screen in a bezel. The strip above it names the display ("MFD 1/2")
// and the vehicle; the soft keys under it turn the pages (one key a page, the
// shown one lit, the number keys do the same) and open the other display.
// The bottom line of the screen is the page's status line, where a refusal
// from the server shows for a few seconds, and in green what an order did.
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
// mfdData(json) with each later reading and mfdSay(text) with a refusal
// or mfdDone(text) (mfd_done()) with what an order did.
// Raw string: no DM interpolation inside, and never a double quote followed
// by a closing brace. Plain ES5 for the embedded browser.
// ============================================================

// Static asset bundle (served once per client via asset_cache browse_rsc and
// versioned by content digest so updated rounds never hit stale browser cache).
var/global/civ13_mfd_assets_version = ""

/datum/asset/simple/civ13_mfd
	var/list/sources = list(
		"mfd-core.css" = 'interface/mfd/mfd-core.css',
		"mfd-core.js" = 'interface/mfd/mfd-core.js',
		"mfd-trains.js" = 'interface/mfd/mfd-trains.js',
		"mfd-naval.js" = 'interface/mfd/mfd-naval.js',
		"mfd-aircraft.js" = 'interface/mfd/mfd-aircraft.js',
		"mfd-vehicles.js" = 'interface/mfd/mfd-vehicles.js',
		"mfd-personal.js" = 'interface/mfd/mfd-personal.js',
		"mfd-building.js" = 'interface/mfd/mfd-building.js',
		"mfd-context.js" = 'interface/mfd/mfd-context.js',
		"mfd-space.js" = 'interface/mfd/mfd-space.js'
	)

/// Returns the current digest version tag for the MFD asset bundle, registering it if needed.
/proc/civ13_mfd_version()
	get_asset_datum(/datum/asset/simple/civ13_mfd)
	return civ13_mfd_assets_version

/// Sends the cached MFD asset bundle to M if not already cached by their client.
/proc/mfd_send_assets(mob/M)
	if (!M || !M.client)
		return
	var/datum/asset/assets = get_asset_datum(/datum/asset/simple/civ13_mfd)
	assets.send(M)

/datum/asset/simple/civ13_mfd/register()
	var/digests = ""
	for (var/name in sources)
		digests += "[md5(sources[name])]"
	civ13_mfd_assets_version = copytext(md5(digests), 1, 13)
	assets = list()
	for (var/name in sources)
		assets[civ13_tgui_versioned_name(name, civ13_mfd_assets_version)] = sources[name]
	..()

/// Returns the compact HTML shell of the multi-function display referencing cached browse_rsc bundles.
/proc/vehicle_mfd_page()
	var/v = civ13_mfd_version()
	var/v2 = "0"
#ifdef CORE_HAS_MFD_V2
	v2 = "1"
#endif
	var/css = civ13_tgui_versioned_name("mfd-core.css", v)
	var/js_core = civ13_tgui_versioned_name("mfd-core.js", v)
	var/js_trains = civ13_tgui_versioned_name("mfd-trains.js", v)
	var/js_naval = civ13_tgui_versioned_name("mfd-naval.js", v)
	var/js_aircraft = civ13_tgui_versioned_name("mfd-aircraft.js", v)
	var/js_vehicles = civ13_tgui_versioned_name("mfd-vehicles.js", v)
	var/js_personal = civ13_tgui_versioned_name("mfd-personal.js", v)
	var/js_building = civ13_tgui_versioned_name("mfd-building.js", v)
	var/js_context = civ13_tgui_versioned_name("mfd-context.js", v)
	var/js_space = civ13_tgui_versioned_name("mfd-space.js", v)
	return {"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Display</title>
<link rel='stylesheet' href='[css]'></head><body><div id='bezel'>
<div id='top'><span id='slot'></span><span id='title'></span><span id='pname'></span></div>
<div id='screen'><div id='view'></div><div id='status'></div></div>
<div id='keys'></div>
</div>
<script>var DATA=@@DATA@@,MFD_V2=[v2];</script>
<script src='[js_core]'></script>
<script src='[js_trains]'></script>
<script src='[js_naval]'></script>
<script src='[js_aircraft]'></script>
<script src='[js_vehicles]'></script>
<script src='[js_personal]'></script>
<script src='[js_building]'></script>
<script src='[js_context]'></script>
<script src='[js_space]'></script>
<script>mfdBoot();</script>
</body></html>"}
