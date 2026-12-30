// Modular aircraft flight states (code/modules/1713/machinery/modular_vehicles/aircraft/).
// Shared with the vehicle HUD, which is compiled before the aircraft module.
#define AIRCRAFT_GROUND "ground"
#define AIRCRAFT_LOW "low"
#define AIRCRAFT_CRUISE "cruise"
/// Altitude is counted on the terrain height scale of the ground below (0-15,
/// code/modules/1713/terrain_height.dm). Low flight covers that scale; only
/// above its top does the aircraft count as cruising over upper storeys.
#define AIRCRAFT_SURFACE_CEILING 15
#define AIRCRAFT_MAX_ALTITUDE 20
/// How far one press of Climb or Descend moves the target altitude.
#define AIRCRAFT_CLIMB_STEP 5
/// Within this many levels of the ground, Descend tries to land.
#define AIRCRAFT_LANDING_CLEARANCE 2

// Ticks from a strike's drop until its first payload leaves the aircraft
// (turf/airstrike spawns payload i after i * 5 ticks).
#define AIR_SUPPORT_FIRST_RELEASE 5

/// The longest airframe a builder may lay or draw (aircraft_assembly.dm,
/// craft/vehicle_draught.dm): the airliner's six sections, nose to tail.
#define AIRCRAFT_MAX_LENGTH 6

// Bomb racks (aircraft/aircraft_bombs.dm): places for stores under a small
// wing, under an engined or jet wing, and in a bomb bay. A standard bomb, a
// rocket pod and a missile each take two.
#define AIRCRAFT_RACK_WING 2
#define AIRCRAFT_RACK_BIG_WING 4
#define AIRCRAFT_RACK_BAY 8
/// The most bombs one press lets go in train.
#define AIRCRAFT_BOMB_TRAIN 6

// Helicopters (aircraft/helicopter.dm, helicopter_controls.dm and the
// pilot's instrument panel in _onclick/hud/hud_helicopter.dm).
/// Deciseconds the rotor needs to spool up before the skids leave the ground.
#define HELICOPTER_SPOOL_TIME (3 SECONDS)
/// Rotor speed, in percent: flying, drooping under a heavy pull, idling on
/// the ground, and the least that still lands her when the engine is out.
#define HELICOPTER_ROTOR_FLIGHT 100
#define HELICOPTER_ROTOR_DROOP 92
#define HELICOPTER_ROTOR_IDLE 60
#define HELICOPTER_ROTOR_MIN_LAND 70
/// Collective notches either side of a hover.
#define HELICOPTER_COLLECTIVE_MAX 2

// ILS approaches (aircraft_ils.dm, aircraft_runways.dm, aircraft_autopilot.dm).
/// How far out an approach's beam reaches, in tiles along the course.
#define ILS_APPROACH_RANGE 60
/// The beam's half width: this many tiles at its origin, widening by one tile
/// for every ILS_APPROACH_SPREAD tiles out.
#define ILS_APPROACH_HALF_WIDTH 3
#define ILS_APPROACH_SPREAD 3
/// The autopilot captures an approach's course within this many tiles of its centreline.
#define ILS_CAPTURE_WIDTH 6

// Radar station (code/modules/1713/radar_station.dm, radar_scope.dm).
/// How far the array sees aircraft, in tiles from the mast.
#define RADAR_RANGE 60
/// Time between sweeps of the array.
#define RADAR_SWEEP (5 SECONDS)

// Flight on the surface level (aircraft/aircraft_surface_flight.dm).
/// The storey of everything aboard an airborne aircraft flying on the surface
/// level: above every storey a building can have (storey_out_of_reach).
#define AIRCRAFT_SKY_STOREY 1000
/// The storey of everything aboard a submarine dived on the water storeys
/// (naval/hull_sea_storeys.dm): apart from every storey, swimmers and divers.
#define SEA_DIVED_STOREY -1000

// Inflight weather physics (machinery/modular_vehicles/vehicle_weather_physics.dm).
#define AIRCRAFT_WIND_GROUND_MIN 0.75
#define AIRCRAFT_WIND_GROUND_MAX 1.35
#define AIRCRAFT_CROSSWIND_DRIFT_MS 8
#define AIRCRAFT_ICING_TEMP 1
#define AIRCRAFT_STORM_TURBULENCE_INTERVAL (6 SECONDS)
