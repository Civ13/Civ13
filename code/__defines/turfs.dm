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

// Water standing on a storey (code/modules/multiz/storey_water.dm), as a share
// of the storey's height: wading from WET, filled to the ceiling at FULL.
#define STOREY_WATER_WET 0.25
#define STOREY_WATER_FULL 0.98
