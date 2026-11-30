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
