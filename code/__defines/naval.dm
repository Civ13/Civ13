// Vessels built from decks of turfs (code/modules/naval/): a ship that is too
// large for the modular vehicle system lives on the map as turfs on one level
// per deck and relocates as a block while it sails.

/// Ticks between hops at sea.
#define VESSEL_HOP_INTERVAL 300
/// Tiles moved per hop for each telegraph step (full ahead is 3 steps).
#define VESSEL_TILES_PER_STEP 2
/// Ticks of warning on the water before a hop or a turn covers it.
#define VESSEL_PATH_WARNING 50
/// Tick-compensated smooth-stepping base intervals (deciseconds per tile).
#define VESSEL_BASE_DELAY_DEAD_SLOW 8.0
#define VESSEL_BASE_DELAY_SLOW 2.8
#define VESSEL_BASE_DELAY_HALF 2.0
#define VESSEL_BASE_DELAY_FULL 1.6
/// Open-ocean cruise speed divisors for smooth-stepping built hulls and carriers.
#define VESSEL_OCEAN_CRUISE_DIV 2.0
#define VESSEL_STORM_CRUISE_DIV 1.4
/// Tick-compensated built airship step intervals (deciseconds per tile).
#define AIRSHIP_DELAY_SLOW 2.8
#define AIRSHIP_DELAY_HALF 2.0
#define AIRSHIP_DELAY_FULL 1.2
/// Tick-compensated personal submersible step intervals (deciseconds per tile).
#define SUBMERSIBLE_MOVE_SURFACE 2.0
#define SUBMERSIBLE_MOVE_SUBMERGED 2.4

// How a mast's sail is carried (naval/hull_rigging.dm).
#define SAIL_FURLED 0
#define SAIL_REEFED 1
#define SAIL_FULL 2

#define VESSEL_SPEED_STOP 0
#define VESSEL_SPEED_SLOW 1
#define VESSEL_SPEED_HALF 2
#define VESSEL_SPEED_FULL 3

// Fuel oil (units of diesel or petroleum) a hop burns per telegraph step, and
// how much a carrier's bunkers hold: about 170 hops at full ahead.
#define VESSEL_FUEL_PER_STEP 2
#define VESSEL_FUEL_CAPACITY 1000
/// How far the chart looks ahead of the bow.
#define VESSEL_CHART_RANGE 12
/// Flooded compartments (average water at or over the deck's flooded mark)
/// that sink a vessel; each one before that takes a telegraph step off her.
#define VESSEL_SINK_COMPARTMENTS 3
/// Tiles the island radar picks out ships and aircraft at.
#define VESSEL_RADAR_RANGE 40

// Carrier compartments on the hangar deck, bow to stern.
#define CARRIER_COMP_FORWARD "carrier_forward"
#define CARRIER_COMP_MAGAZINE "carrier_magazine"
#define CARRIER_COMP_HANGAR "carrier_hangar"
#define CARRIER_COMP_QUARTERS "carrier_quarters"
#define CARRIER_COMP_BUNKER "carrier_bunker"
#define CARRIER_COMP_ENGINE_ROOM "carrier_engine_room"

// Motor freighter compartments below the waterline (slipway.dm).
#define FREIGHTER_COMP_HOLD "freighter_hold"
#define FREIGHTER_COMP_ENGINE_ROOM "freighter_engine_room"

// The open sea (code/modules/naval/open_sea.dm): the side of a sea cell in
// tiles and the width of the tide race round each one, how many loaded sites
// the cells hold at once and how many of them a mooring post may keep, and
// the ticks a site nobody is at stays loaded.
#define SEA_CELL_PITCH 100
#define SEA_CELL_MARGIN 7
#define SEA_HOME_SPAN 3 /// The home waters are this many cells on a side, with no tide race between them.
#define SEA_SITE_CAP 8
#define SEA_KEPT_CAP 4
#define SEA_SITE_LINGER 6000
/// How near the water a trail marker must stand on the home island.
#define OPEN_SEA_LANDING_TILES 3

// Points of sail (naval/points_of_sail.dm): the angle between the bow and
// where the wind blows from, and how many times longer a step under sail
// takes there than on a beam reach. No sail drives her within
// SAIL_NO_GO_ANGLE of the wind: there she is in irons, her sails luff and
// she only drifts, so a ship bound upwind tacks across it close-hauled.
#define SAIL_NO_GO_ANGLE 40
#define SAIL_POINT_BEATING 0
#define SAIL_POINT_CLOSE 45
#define SAIL_POINT_BEAM 90
#define SAIL_POINT_BROAD 135
#define SAIL_POINT_RUNNING 180
#define SAIL_DELAY_BEATING 12
#define SAIL_DELAY_CLOSE 2.5
#define SAIL_DELAY_REACH 1
#define SAIL_DELAY_RUNNING 1.3
// Deciseconds before a helm is told again that her sails luff or she has no room to turn.
#define SEA_HELM_TOLD 600

// Rowing benches (naval/rowing_bench.dm): one manned bench pushes this many
// tiles of built hull, and a rower spends this much stamina per telegraph
// step every half minute she is rowed (a rested rower holds about 100 and
// gets back about 30 in that time). Below the last figure nobody can row.
#define CRAFT_OAR_THRUST 4
#define OAR_STAMINA_PER_STEP 20
#define OAR_MIN_STAMINA 10
// Push a tile of hull needs for half and for full ahead, and what one rigged
// mast pushes on a reach (naval/hull_drives.dm; the ship and airship sheets
// reckon a drawn hull with the same figures).
#define CRAFT_THRUST_HALF 1
#define CRAFT_THRUST_FULL 2
#define CRAFT_SAIL_THRUST 31

// Hull classes, seam wear, fouling and bilge depth (hull_ledger.dm)
#define HULL_CLASS_SMALL 1
#define HULL_CLASS_BOAT 2
#define HULL_CLASS_SHIP 3
#define HULL_SEAMS_FAIR (1 / 3)
#define HULL_SEAMS_WORKING 0.6
#define HULL_SEAMS_OPEN 0.9
/// How foul her bottom is where its name changes (hull_fouling.dm).
#define HULL_FOUL_SLIMED 0.1
#define HULL_FOUL_WEEDY 0.4
#define HULL_FOUL_FOUL 0.75
/// How deep the bilge is, for messages: the share of her capacity each begins at.
#define HULL_DEPTH_DRY 0
#define HULL_DEPTH_DAMP 1
#define HULL_DEPTH_ANKLE 2
#define HULL_DEPTH_KNEE 3
#define HULL_DEPTH_AWASH 4
#define HULL_DEPTH_LISTING 5
#define HULL_DEPTH_FULL 6
/// Wood a patch over a hole takes (hull_ledger.dm, berth.dm).
#define HULL_PATCH_PLANKS 2

// Outrigger canoes (naval/outrigger_canoe.dm). The sheet is 96x96 with the
// hull on the middle tile (tests/sprites/create_small_boats.py).
#define OUTRIGGER_ICON 'icons/obj/vehicles/outrigger.dmi'
#define OUTRIGGER_BOOM_WOOD 4   /// Wood for the two booms and the float.
#define OUTRIGGER_LASH_ROPE 3   /// Rope that lashes them on.
#define OUTRIGGER_MIN_ENGINE 100
#define OUTRIGGER_MAX_ENGINE 400
#define OUTRIGGER_MAX_TANK 150

// Hauling small boats over land (naval/boat_hauling.dm): what a boat adds to
// each step of whoever drags her.
#define BOAT_HAUL_LIGHT 1
#define BOAT_HAUL_HEAVY 2
#define BOAT_DRAG_EASY 0.75   /// Afloat, on rollers, or with hands enough.
#define BOAT_DRAG_LIGHT 2
#define BOAT_DRAG_HEAVY 6

// Small boat upkeep (naval/small_boat_upkeep.dm). Wear and soak run 0 to 100.
#define BOAT_WEAR_FRESH 0.05     /// Per tile travelled on fresh water; salt doubles it.
#define BOAT_LASH_SLACK 50       /// Lashings this worn slow her.
#define BOAT_LASH_LOOSE 75       /// And this worn let water in.
#define BOAT_SOAK_HEAVY 50
#define BOAT_SOAK_LOGGED 80
#define BOAT_DRESSING_TILES 600  /// Tiles a dressing of fat or tar lasts.
#define BOAT_DRY_PER_MINUTE 10   /// Soak a hull loses for each minute ashore.
#define BOAT_RAFT_NEW_WEAR 40    /// A new raft is bound with bark and vines, not rope.
#define BOAT_SAIL_CLOTH 2        /// Pieces of cloth that mend a torn outrigger sail.

// Ship's draughts (naval/ship_draught.dm): the sheet is this many tiles each
// way, and a draught keeps to the built hull's limits (craft/built_body.dm).
#define SHIP_DRAUGHT_SIDE 40
#define SHIP_DRAUGHT_MAX_TILES 200
#define SHIP_DRAUGHT_MAX_DECK 300
#define HULL_SMALL_MAX_TILES 12
#define HULL_BOAT_MAX_TILES 40
#define DESIGN_CODE_SHIP_MAX 8000 /// her main deck and every other deck

// Submarine sheets (naval/sub_draught.dm): a submarine is three hull sections
// across and this many long.
#define SUB_DRAUGHT_BEAM 3
#define SUB_DRAUGHT_MIN_LENGTH 4
#define SUB_DRAUGHT_MAX_LENGTH 7
#define DESIGN_CODE_SUB_MAX 800

// Vehicle sheets (craft/vehicle_draught.dm): a hand-built land vehicle is
// this many tiles each way (VEHICLE_CONSTANTS.MAX_VEHICLE_SIZE at most).
#define VEHICLE_DRAUGHT_MIN 2
#define VEHICLE_DRAUGHT_MAX 5
#define DESIGN_CODE_CAR_MAX 1600 // up to 81-tile large planes or 5x5 walled land vehicles with optional body/skin segment

// Airship sheets (naval/air_draught.dm): a crewed airship's deck fits a
// rectangle this many tiles each way, with no more deck tiles than her gas
// cells can hold up (naval/air_hull.dm).
#define AIR_DRAUGHT_MIN 2
#define AIR_DRAUGHT_MAX 12
#define AIR_DRAUGHT_MAX_DECK 60
#define AIR_DRAUGHT_CELL_GAS 60 /// units of gas that fill one cell
#define DESIGN_CODE_AIR_MAX 2400

// Train sheets (1713/train_draught.dm): a train of stock and drawn cars from
// the front. Kept to the cars a sheet can show and the longest train the
// line is meant to run.
#define TRAIN_DRAUGHT_MAX_CARS 16
#define TRAIN_DRAUGHT_MAX_TILES 120
#define DESIGN_CODE_TRAIN_MAX 3600

// The menu labels every kind of sheet uses for its design code
// (naval/draught_kinds.dm), so players meet one wording everywhere.
#define DRAUGHT_EXPORT_LABEL "Export its design code"
#define DRAUGHT_IMPORT_LABEL "Import a design code"

// Breaths of compressed air a submarine's bank holds (naval/hull_diving.dm).
#define HULL_AIR_BANK_MAX 5400 /// about half an hour of breath for a crew of six with no power
// Breaths each sealed cell of a hull pressure pocket holds (naval/hull_pressure.dm).
#define HULL_PRESSURE_CELL_BREATHS 30
// The reserved cross-region channel interconnector stations exchange power
// offers on (space/subsea_interconnector.dm, radio_relay.dm).
#define SUBSEA_INTERCONNECTOR_CHANNEL "interconnector"
// Mail between lands over interconnector stations (space/subsea_interconnector.dm).
#define SUBSEA_INTERCONNECTOR_DATA_CHANNEL "subsea-data"
// The share of what a hull holds that fills one storey below her deck, from
// her bilge (the lowest storey) up (naval/below_deck.dm, hull_bilge.dm).
#define HULL_BILGE_LAYER 0.25
// What the people in her bilge are told as water gathers there.
#define HULL_BILGE_WET_TEXT "Bilge water laps at you down here. She is taking water: pump her out before it rises."
// hull_bilge_build_refusal's answer when a bilge piece may be built: no other check applies.
#define HULL_BILGE_BUILD_OK "ok"

/// The rudder orders at a built hull's helm (naval/hull_course.dm), port to starboard.
#define HULL_RUDDER_ORDERS list("Hard to port", "Port rudder", "Rudder amidships", "Starboard rudder", "Hard to starboard")

/// Stationary step-delay sentinel when water-relative and environmental speed are zero.
#define NAVAL_STATIONARY_DELAY (-1)
/// Hard minimum per-tile step delay floor in deciseconds.
#define NAVAL_MIN_STEP_DELAY 0.4
/// Water-relative coasting speed floor in tiles per second below which hulls settle to zero.
#define NAVAL_COAST_EPSILON 0.025
/// Surface wind leeway drift coupling in tiles per second per m/s of wind.
#define NAVAL_WIND_LEEWAY_COEFF 0.015
/// Hydrodynamic damping multiplier while anchored or moored within holding limits.
#define NAVAL_ANCHOR_DAMP_MULT 12
/// Half-authority water flow over the rudder in tiles per second.
#define NAVAL_RUDDER_FLOW_HALF 2.4
/// High-speed rudder stiffness factor widening turn radius at Full Ahead.
#define NAVAL_RUDDER_HIGH_SPEED_STIFF 0.15
/// Maximum effective screw or oar wash flow over the rudder in tiles per second.
#define NAVAL_RUDDER_PROP_WASH_MAX 0.85
/// Baseline dockside or shallows hull warping rate in degrees per second at zero headway.
#define NAVAL_DOCK_WARP_RATE 3.2
/// Hull push contributed by one crewman actively poling a small boat in shallow water.
#define CRAFT_POLING_THRUST 2
/// Maximum Chebyshev tile gap across which a tug may pass and hold a towing hawser.
#define NAVAL_TUG_TOW_MAX_GAP 4
/// Effective virtual rudder flow in tiles per second provided by an active 360-degree azimuth thruster pod at zero headway.
#define NAVAL_AZIMUTH_PIVOT_FLOW 2.6
/// Nominal lateral crabbing water speed in tiles per second for azimuth thruster docking.
#define NAVAL_AZIMUTH_CRAB_SPEED 1.1
/// Hydrodynamic braking multiplier when a waterjet drops its reverse bucket against forward way.
#define NAVAL_WATERJET_BRAKE_MULT 3.5
/// Turn-rate authority multiplier provided by a steerable waterjet nozzle under thrust.
#define NAVAL_WATERJET_TURN_MULT 1.35
/// Hydrodynamic braking multiplier when conventional screw or oar thrust opposes residual way.
#define NAVAL_REVERSE_BRAKE_MULT 2.5
/// Low-speed harbour skin-damping multiplier below Dead Slow pace when stopped, keeping berthing overshoot under half a tile.
#define NAVAL_DEAD_SLOW_STOP_DAMP 2.2
