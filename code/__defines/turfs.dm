#define TURF_REMOVE_CROWBAR	 1
#define TURF_REMOVE_SCREWDRIVER 2
#define TURF_REMOVE_SHOVEL	  4
#define TURF_REMOVE_WRENCH	  8
#define TURF_CAN_BREAK		  16
#define TURF_CAN_BURN		   32
#define TURF_HAS_EDGES		  64
#define TURF_HAS_CORNERS		128
#define TURF_IS_FRAGILE		 256
#define TURF_ACID_IMMUNE		512
#define TURF_USE0ICON		   1024
#define SMOOTH_ONLY_WITH_ITSELF 2048

/// Highest terrain height level (terrain_height.dm); levels come in halves.
#define TERRAIN_MAX_LEVEL 31.5

// River floodwater depth bands (flood_effects.dm), in levels over the ground.
#define FLOOD_BAND_NONE 0
#define FLOOD_BAND_ANKLE 1
#define FLOOD_BAND_KNEE 2
#define FLOOD_BAND_WAIST 3
#define FLOOD_BAND_DEEP 4

// Height of one storey, in terrain height levels (storey_support.dm, storey_water.dm).
#define STOREY_HEIGHT_LEVELS 3
// The highest storey that lies in the rock under the cellars' earth (storey_rock.dm).
#define ROCK_STOREY_TOP -3
// Layer of people up on a storey, and deciseconds of the glide up or down its stairs (loft_storeys.dm, storey_npcs.dm).
#define LOFT_WALKER_LAYER 9.5
#define LOFT_STAIRS_GLIDE 4
// Deciseconds that somebody whom a player can see takes up or down a flight of stairs, and a ladder (storey_climbing.dm).
#define STOREY_STAIRS_TIME 8
#define STOREY_LADDER_TIME 12
// What a climb by hand leads to, for the way it is drawn (hand_climbs.dm).
#define HAND_CLIMB_STOREY 1 // the next storey, which a tilted view shows together with this one
#define HAND_CLIMB_LEVEL 2 // another z-level: whoever watched sees no more of them, and somebody else does
#define HAND_CLIMB_SHOWN 3 // a place a little higher or lower, which the flat map draws higher or lower too
#define HAND_CLIMB_LOW 4 // the same, which only a tilted view shows
// Pixels up the screen that somebody on top of a vehicle is drawn, and their layer (vehicle_decks.dm).
#define VEHICLE_WHEEL_LAYER 6 // the wheels and tracks drawn on a vehicle's frames
#define VEHICLE_DECK_PIXEL_Y 14
#define VEHICLE_DECK_LAYER 11.5

// Water standing on a storey (code/modules/multiz/storey_water.dm), as a share
// of the storey's height: wading from WET, filled to the ceiling at FULL.
#define STOREY_WATER_WET 0.25
#define STOREY_WATER_FULL 0.98

// How a neighbour's flooring meets a floor's own (/decl/flooring/proc/look_meeting()).
// Above FLOOR_LOOK_NAMED it is one whose edge lies on the floor, by its look_number.
#define FLOOR_LOOK_NONE 1
#define FLOOR_LOOK_GROUND 2
#define FLOOR_LOOK_WATER 3
#define FLOOR_LOOK_NAMED 4
