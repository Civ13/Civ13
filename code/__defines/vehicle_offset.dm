// Vehicle offsets (code/modules/craft/vehicle_offset.dm, docs/vehicle-offset.md).
// Shared with train offsets (code/modules/1713/train_offset.dm).

// Ticks between checks for a player close enough to see the pixels.
#define VEHICLE_OFFSET_WATCH_RECHECK 20
// Tiles from a player within which a vehicle moves by pixels.
#define VEHICLE_OFFSET_WATCH_RANGE 12

// Drawn over a vehicle's roof (9.9) and walls (10) so it shows from outside:
// headlights, a fuel drip and a jacked corner (frame_icons.dm, vehicle_electrics.dm).
#define VEHICLE_EDGE_OVERLAY_LAYER 11.15

/// Floors drawn turned between quarters are drawn this much larger, so they overlap and nothing shows through the seams between them.
#define VEHICLE_TILT_SEAM_SCALE TURN_SWING_SEAM_SCALE // the core's (core/core/__defines/vehicles.dm)

// Land weather traction and amphibious swim delays (vehicle_weather_physics.dm).
#define VEHICLE_GLAZE_COAST_EXTRA 2
#define VEHICLE_GLAZE_SKID_CHANCE 35
#define VEHICLE_AMPHIBIOUS_SWIM_DELAY 1.8
